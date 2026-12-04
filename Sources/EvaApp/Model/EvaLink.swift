import AppKit
import EvaBridge
import EvaCore
import Foundation
@preconcurrency import UserNotifications

/// Answers the model bridge for Eva in her computer: what brain to use, and where its calls go.
final class BrainBridge: ModelBrokerDelegate, @unchecked Sendable {
    weak var app: AppModel?

    func brokerBrain(_ value: String?) async throws -> BrainInfo {
        try await MainActor.run {
            guard let app else { throw BrokerError("Eva is closing.") }
            return try app.brainInfo(.local(LocalModel.builtIn.id))
        }
    }

    func brokerUpstream(_ route: String) async throws -> BrokerUpstream {
        guard route.hasPrefix("local/") else {
            throw BrokerError("Cloud API calls are disabled. Eva runs only on this Mac.")
        }
        let (engine, context, model) = try await MainActor.run { () throws -> (LocalEngine, Int, LocalModel) in
            guard let app else { throw BrokerError("Eva is closing.") }
            let model = LocalModel.builtIn
            guard app.downloads.isInstalled(model) else { throw BrokerError("Eva's built-in model is missing.") }
            return (app.engine, app.mac.contextTokens, model)
        }
        let (base, key) = try await engine.endpoint(for: model, contextTokens: context)
        // The engine's address ends in /v1; the route's path brings its own.
        return BrokerUpstream(url: base.deletingLastPathComponent(), key: key)
    }
}

extension AppModel {
    /// The brain as Eva in her computer sees it: how to talk to it, through the bridge.
    func brainInfo(_ brain: Brain) throws -> BrainInfo {
        let model = LocalModel.builtIn
        let context = mac.contextTokens
        return BrainInfo(
            name: "Eva", model: model.id, dialect: "openai", base: "/local/\(model.id)/v1",
            maxTokens: 4096 + model.thinkingBudget, limitOutput: true, temperature: 0.3, includeUsage: true,
            usesTools: model.usesTools, historyCharacters: max(4000, (context - min(4096, context / 4) - 500) * 3)
        )
    }

    /// Starts Eva: the model bridge, then her computer (set up the first time), then waits until
    /// she answers, tells her about the user and brings over what the Mac kept before.
    func startEva() async {
        guard !evaStarting, !agentReady else { return }
        evaStarting = true
        agentProblem = nil
        defer { evaStarting = false }
        do {
            try await broker.start()
            try await computer.ensureRunning()
            let started = Date()
            while await !agent.health() {
                guard Date().timeIntervalSince(started) < 60 else {
                    throw BrokerError("Eva didn't wake up in her computer. \(await computer.computer?.agentOutput.suffix(300) ?? "")")
                }
                try await Task.sleep(for: .milliseconds(200))
            }
            try await agent.update(agentSettings)
            await bringOverMacData()
            agentReady = true
            await reloadConversations()
            organizerRevision += 1
            listenForNotifications()
            watchStatus()
            DevHooks.evaReady(self)
        } catch {
            agentProblem = error.localizedDescription
        }
    }

    /// Restarts Eva's computer (and Eva in it), e.g. to apply a new size.
    func restartEva() async {
        agentReady = false
        await computer.stop()
        await startEva()
    }

    /// A fresh computer for Eva; her memory is kept.
    func resetEva() async {
        agentReady = false
        await computer.reset()
        await startEva()
    }

    /// Deletes Eva's computer and her memory with it. She is set up again from scratch.
    func removeEva() async {
        agentReady = false
        onboarded = false
        conversations = []
        newChat()
        await computer.remove()
        // Everything the Mac kept was already brought over once; don't bring it back.
        await startEva()
    }

    var agentSettings: AgentSettings {
        AgentSettings(
            userName: userName, aboutUser: aboutUser, tone: tone.rawValue, timeZone: TimeZone.current.identifier,
            utcOffset: TimeZone.current.secondsFromGMT(), doesTasks: evaDoesTasks, computerTools: computerEnabled,
            webAccess: isOnline, dreams: dreamsEnabled
        )
    }

    /// Follows what Eva is doing (answering, working on a to-do, dreaming) so her face, the
    /// home screen and her journal keep up with her.
    func watchStatus() {
        statusWatcher?.cancel()
        statusWatcher = Task { [weak self] in
            while !Task.isCancelled, let self, self.agentReady {
                if let found = try? await self.agent.status(), !found.sameState(as: self.status) {
                    let before = self.status
                    self.status = found
                    if found.journal != before.journal || found.memories != before.memories { self.mindRevision += 1 }
                    if before.doing == "working", found.doing != "working" { self.organizerRevision += 1 }
                }
                try? await Task.sleep(for: .seconds(found(self) ? 2 : 4))
            }
        }
    }

    /// She is in the middle of something: look again sooner.
    private func found(_ model: AppModel) -> Bool { model.status.doing != "idle" }

    /// Asks Eva to go over things now instead of waiting for a quiet moment.
    func dreamNow() {
        guard agentReady else { return }
        status.doing = "dreaming"
        Task { try? await agent.dream() }
    }

    /// Tells Eva when the user changes something she should know.
    func pushSettings() {
        guard agentReady else { return }
        let settings = agentSettings
        Task { try? await agent.update(settings) }
    }

    /// Chats, to-dos, calendar and notes the Mac kept before Eva moved into her computer go to
    /// her once. The Mac's copy stays where it was.
    private func bringOverMacData() async {
        guard !FileManager.default.fileExists(atPath: EvaPaths.movedToComputer.path),
            FileManager.default.fileExists(atPath: EvaPaths.database.path),
            let database = try? AssistantDatabase()
        else { return }
        let conversations = (try? database.conversations()) ?? []
        let messages = conversations.flatMap { (try? database.messages(conversationId: $0.id)) ?? [] }
        let everything = AgentImport(
            conversations: conversations,
            messages: messages,
            todos: (try? database.allTodos()) ?? [],
            events: (try? database.events(from: .distantPast, to: .distantFuture)) ?? [],
            notes: (try? database.notes()) ?? []
        )
        do {
            try await agent.bringIn(everything)
            try? Data().write(to: EvaPaths.movedToComputer)
        } catch {
            agentProblem = "Eva couldn't bring over your earlier chats and to-dos: \(error.localizedDescription)"
        }
    }

    /// Shows what Eva wants the user to know (a reminder, a to-do she did) as Mac notifications.
    private func listenForNotifications() {
        notificationListener?.cancel()
        notificationListener = Task { [weak self] in
            var after = (try? String(contentsOf: EvaPaths.computerNotified, encoding: .utf8)).flatMap { Int($0) } ?? 0
            while !Task.isCancelled, let self, self.agentReady {
                do {
                    let found = try await self.agent.notifications(after: after)
                    for notification in found {
                        Self.post(notification)
                        after = max(after, notification.id)
                    }
                    if !found.isEmpty {
                        try? String(after).write(to: EvaPaths.computerNotified, atomically: true, encoding: .utf8)
                        self.organizerRevision += 1
                    }
                } catch {
                    try? await Task.sleep(for: .seconds(3))
                }
            }
        }
    }

    private static func post(_ notification: AgentNotification) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { @Sendable granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = notification.title
            content.body = notification.body
            content.sound = .default
            center.add(UNNotificationRequest(identifier: "eva-\(notification.id)", content: content, trigger: nil))
        }
    }
}
