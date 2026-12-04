import EvaBridge
import EvaCore
import Foundation
import Observation

/// One conversation on screen: its messages, the draft, and the answer being written. Eva
/// keeps the conversation in her computer; this draws it and streams her answers in.
///
/// The answer in progress lives apart from `messages`, so each new word redraws only that
/// answer, not the whole conversation.
@MainActor
@Observable
final class ChatSession {
    enum Phase: Equatable {
        case idle
        /// Waiting for the first word (a local model may still be loading).
        case thinking
        /// Running a tool; the text says which, in plain words.
        case using(String)
        case writing
    }

    var conversation: Conversation
    private(set) var messages: [Message] = []
    private(set) var streaming: Message?
    private(set) var phase: Phase = .idle
    var draft = ""
    var attachments: [Attachment] = []
    /// Shown above the composer: a file that couldn't be read, a brain that isn't ready.
    var problem: String?
    private(set) var isSaved: Bool

    @ObservationIgnored private weak var app: AppModel?
    @ObservationIgnored private var task: Task<Void, Never>?

    var id: String { conversation.id }

    init(app: AppModel, conversation: Conversation? = nil) {
        self.app = app
        self.conversation = conversation ?? Conversation()
        isSaved = conversation != nil
        if let conversation {
            Task { [weak self] in
                guard let found = try? await app.agent.messages(conversation.id) else { return }
                self?.messages = found
            }
        }
    }

    var isResponding: Bool { phase != .idle }

    // MARK: Sending

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let app, !isResponding, !text.isEmpty || !attachments.isEmpty else { return }
        guard app.agentReady else {
            problem = app.agentProblem ?? "Eva is still waking up in her computer. One moment."
            return
        }
        let brain = Brain.local(LocalModel.builtIn.id)
        if !app.downloads.isInstalled(LocalModel.builtIn) {
            problem = "Eva's built-in model is missing."
            return
        }
        problem = nil
        // Shown at once; replaced by Eva's saved copy when she confirms it.
        messages.append(Message(conversationId: conversation.id, role: .user, text: text, attachments: attachments))
        let sending = attachments
        draft = ""
        attachments = []
        answer(app.agent.ask(conversation.id, text: text, attachments: sending, brain: brain.storageValue), brain: brain)
    }

    /// Writes the last answer again.
    func retry() {
        guard let app, app.agentReady, !isResponding else { return }
        let brain = Brain.local(LocalModel.builtIn.id)
        while let last = messages.last, last.role != .user { messages.removeLast() }
        guard !messages.isEmpty else { return }
        answer(app.agent.ask(conversation.id, text: "", attachments: [], brain: brain.storageValue, retry: true), brain: brain)
    }

    func stop() {
        guard isResponding, let app else { return }
        let id = conversation.id
        Task { try? await app.agent.stop(id) }
    }

    func addFiles(_ urls: [URL]) {
        let limit = attachmentLimit
        for url in urls {
            do {
                attachments.append(try FileReader.read(url, limit: limit))
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    // MARK: Answering

    /// Draws Eva's answer as she writes it in her computer.
    private func answer(_ events: AsyncThrowingStream<AgentEvent, Error>, brain: Brain) {
        guard let app else { return }
        phase = .thinking
        var reply = Message(conversationId: conversation.id, role: .assistant, text: "", model: nil)
        streaming = reply
        task = Task {
            var pending = ""
            var pendingThought = ""
            var lastFlush = Date()
            var roundTextStart = 0
            do {
                for try await event in events {
                    switch event {
                    case .conversation(let saved):
                        conversation = saved
                        if !isSaved {
                            isSaved = true
                            app.remember(self)
                        }
                    case .user(let saved):
                        if let index = messages.lastIndex(where: { $0.role == .user && $0.text == saved.text }) {
                            var updated = saved
                            updated.id = messages[index].id
                            messages[index] = updated
                        }
                    case .text(let piece):
                        pending += piece
                    case .reasoning(let piece):
                        pendingThought += piece
                    case .usage:
                        break
                    case .using(_, let label):
                        flush(&reply, &pending, &pendingThought)
                        roundTextStart = reply.text.count
                        phase = .using(label)
                    case .did(let activity):
                        reply.activity.append(activity)
                        streaming = reply
                        phase = .thinking
                        roundTextStart = reply.text.count
                    case .retracted:
                        flush(&reply, &pending, &pendingThought)
                        reply.text = String(reply.text.prefix(roundTextStart))
                        streaming = reply
                    case .done(let saved):
                        flush(&reply, &pending, &pendingThought)
                        finish(saved)
                        return
                    case .notice(let saved):
                        flush(&reply, &pending, &pendingThought)
                        if !reply.text.isEmpty { messages.append(reply) }
                        messages.append(saved)
                    }
                    // Many small pieces arrive at once; drawing them ~20 times a second is plenty.
                    if Date().timeIntervalSince(lastFlush) > 0.05 {
                        flush(&reply, &pending, &pendingThought)
                        lastFlush = Date()
                    }
                }
                flush(&reply, &pending, &pendingThought)
                finish(nil)
            } catch {
                flush(&reply, &pending, &pendingThought)
                finish(nil)
                messages.append(Message(conversationId: conversation.id, role: .notice, text: "Lost touch with Eva: \(error.localizedDescription)"))
            }
        }
    }

    private func flush(_ reply: inout Message, _ text: inout String, _ thought: inout String) {
        guard !text.isEmpty || !thought.isEmpty else {
            streaming = reply
            return
        }
        reply.text += text
        reply.reasoning += thought
        text = ""
        thought = ""
        if !reply.text.isEmpty { phase = .writing }
        streaming = reply
    }

    private func finish(_ saved: Message?) {
        streaming = nil
        phase = .idle
        task = nil
        guard let app else { return }
        if let saved {
            messages.append(saved)
            app.answered(saved)
        } else {
            app.answerEnded()
        }
        Task { await app.reloadConversations() }
    }

    /// How much of one shared file to read: a local model's memory is its context, less room
    /// for the answer (about three characters a token).
    private var attachmentLimit: Int {
        guard let app, case .local = app.brain else { return 200_000 }
        let context = app.mac.contextTokens
        return max(3000, (context - min(4096, context / 4) - 500) * 3 / 2)
    }
}
