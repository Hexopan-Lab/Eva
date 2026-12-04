import AppKit
import EvaBridge
import EvaCore
import Foundation
import Observation
import SwiftUI

enum Route: Hashable {
    /// Eva's home: her, what's on her mind, the day ahead.
    case home
    case chat
    /// What she remembers and her journal.
    case mind
    case tasks
    case calendar
    case notes
    case models
    /// Developer mode: Eva's computer, its terminal and its command log.
    case computer
}

/// Root state of the app: preferences, which brain answers, and the services behind them.
/// Eva herself (her brain, her memory) lives in her own computer, a VM; the app is a window
/// onto her, and on the Mac it runs only the model she thinks with. Quitting stops it all.
@MainActor
@Observable
final class AppModel {
    var route: Route = .home
    var showSettings = false
    var searchText = "" {
        didSet { search() }
    }
    var conversations: [Conversation] = []
    /// The conversation on screen. A new chat isn't saved until its first message.
    var session: ChatSession!
    /// Bumped whenever an API key or address is saved, so views that check them redraw.
    var keysRevision = 0
    /// Live model lists from each provider the user has a key for.
    var cloudModels: [ProviderKind: [String]] = [:]

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: "appearance") }
    }
    var userName: String {
        didSet {
            defaults.set(userName, forKey: "userName")
            pushSettings()
        }
    }
    /// Notes the user wants Eva to always keep in mind.
    var aboutUser: String {
        didSet {
            defaults.set(aboutUser, forKey: "aboutUser")
            pushSettings()
        }
    }
    var tone: Tone {
        didSet {
            defaults.set(tone.rawValue, forKey: "tone")
            pushSettings()
        }
    }
    /// Eva's island in the notch (or at the top of the menu bar on a Mac without one).
    var showNotch: Bool {
        didSet { defaults.set(showNotch, forKey: "showNotch") }
    }
    var onboarded: Bool {
        didSet {
            defaults.set(onboarded, forKey: "onboarded")
            if onboarded { Task { await startEva() } }
        }
    }
    /// What answers. A local model may still be downloading.
    var brain: Brain? {
        didSet { defaults.set(brain?.storageValue, forKey: "brain") }
    }
    /// Eva may run commands, write files and read web pages in her computer.
    var computerEnabled: Bool {
        didSet {
            defaults.set(computerEnabled, forKey: "computerEnabled")
            pushSettings()
        }
    }
    /// Shows Eva's computer, its terminal and every tool call in full.
    var developerMode: Bool {
        didSet {
            defaults.set(developerMode, forKey: "developerMode")
            if !developerMode, route == .computer { route = .chat }
        }
    }
    /// Bumped when Eva changes a to-do, event or note, so their pages reload.
    var organizerRevision = 0
    /// Eva takes to-dos herself when they're due.
    var evaDoesTasks: Bool {
        didSet {
            defaults.set(evaDoesTasks, forKey: "evaDoesTasks")
            pushSettings()
        }
    }

    /// Eva goes over the day when it's quiet: keeps what matters and writes her journal.
    var dreamsEnabled: Bool {
        didSet {
            defaults.set(dreamsEnabled, forKey: "dreamsEnabled")
            pushSettings()
        }
    }
    /// What Eva is doing right now, and how much she remembers.
    var status = EvaStatus()
    /// Bumped when her memory or journal changed, so the pages that show them reload.
    var mindRevision = 0

    /// Eva answers in her computer.
    var agentReady = false
    /// Why Eva couldn't start, shown on the home screen.
    var agentProblem: String?
    /// Conversation ids whose title or messages match the search, while searching.
    var searchMatches: Set<String>?

    @ObservationIgnored let mac = MacProfile.current()
    let engine = LocalEngine()
    let downloads = ModelDownloads()
    let computer = ComputerService()
    let voice = Voice()
    @ObservationIgnored let agent = AgentClient()
    @ObservationIgnored let broker: ModelBroker
    @ObservationIgnored var evaStarting = false
    @ObservationIgnored var notificationListener: Task<Void, Never>?
    @ObservationIgnored var statusWatcher: Task<Void, Never>?
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var sessions: [String: ChatSession] = [:]
    @ObservationIgnored private var launched = false

    init() {
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .dusk
        userName = defaults.string(forKey: "userName") ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        aboutUser = defaults.string(forKey: "aboutUser") ?? ""
        tone = Tone(rawValue: defaults.string(forKey: "tone") ?? "") ?? .friendly
        showNotch = defaults.object(forKey: "showNotch") == nil || defaults.bool(forKey: "showNotch")
        onboarded = defaults.bool(forKey: "onboarded")
        brain = .local(LocalModel.builtIn.id)
        computerEnabled = defaults.object(forKey: "computerEnabled") == nil || defaults.bool(forKey: "computerEnabled")
        developerMode = defaults.bool(forKey: "developerMode")
        evaDoesTasks = defaults.object(forKey: "evaDoesTasks") == nil || defaults.bool(forKey: "evaDoesTasks")
        dreamsEnabled = defaults.object(forKey: "dreamsEnabled") == nil || defaults.bool(forKey: "dreamsEnabled")

        let bridge = BrainBridge()
        broker = ModelBroker(delegate: bridge)
        session = ChatSession(app: self)
        bridge.app = self
        downloads.onInstalled = { [weak self] model in self?.modelInstalled(model) }
        voice.onPartial = { [weak self] words in self?.session.draft = words }
        voice.onHeard = { [weak self] words in
            guard let self else { return }
            self.session.draft = words
            self.session.send()
            if self.route == .home, self.session.isResponding { self.route = .chat }
        }
        if computer.status == .notSetUp {
            onboarded = false
        }
    }

    func launch() async {
        guard !launched else { return }
        launched = true
        FontRegistry.registerBundledFonts()
        brain = .local(LocalModel.builtIn.id)
        DevHooks.run(self)
        await startEva()
    }

    func quit() {
        showSettings = false
        NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0.1)
    }

    func shutdown() async {
        voice.hush()
        await computer.stop()
        await broker.stop()
        engine.stop()
    }

    // MARK: Conversations

    func reloadConversations() async {
        guard agentReady || evaStarting else { return }
        if let found = try? await agent.conversations() { conversations = found }
    }

    var filteredConversations: [Conversation] {
        guard let searchMatches, !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return conversations }
        return conversations.filter { searchMatches.contains($0.id) }
    }

    /// Asks Eva which chats mention the search text (titles and messages).
    func search() {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else {
            searchMatches = nil
            return
        }
        Task {
            if let found = try? await agent.conversations(matching: query), query == searchText.trimmingCharacters(in: .whitespaces) {
                searchMatches = Set(found.map(\.id))
            }
        }
    }

    func newChat() {
        route = .chat
        if session.messages.isEmpty, !session.isSaved { return }
        session = ChatSession(app: self)
    }

    func open(_ conversation: Conversation) {
        route = .chat
        if let existing = sessions[conversation.id] {
            session = existing
            return
        }
        let opened = ChatSession(app: self, conversation: conversation)
        sessions[conversation.id] = opened
        session = opened
    }

    /// Called by a session once its conversation is saved for the first time.
    func remember(_ session: ChatSession) {
        sessions[session.conversation.id] = session
        Task { await reloadConversations() }
    }

    func delete(_ conversation: Conversation) {
        sessions.removeValue(forKey: conversation.id)?.stop()
        if session.conversation.id == conversation.id { session = ChatSession(app: self) }
        conversations.removeAll { $0.id == conversation.id }
        Task {
            try? await agent.deleteConversation(conversation.id)
            await reloadConversations()
        }
    }

    func togglePin(_ conversation: Conversation) {
        var changed = conversation
        changed.pinned.toggle()
        save(changed)
    }

    func rename(_ conversation: Conversation, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var changed = conversation
        changed.title = trimmed
        save(changed)
    }

    private func save(_ conversation: Conversation) {
        sessions[conversation.id]?.conversation = conversation
        if let index = conversations.firstIndex(where: { $0.id == conversation.id }) { conversations[index] = conversation }
        Task {
            try? await agent.save(conversation)
            await reloadConversations()
        }
    }

    func deleteAllConversations() {
        for session in sessions.values { session.stop() }
        sessions.removeAll()
        session = ChatSession(app: self)
        conversations = []
        Task { try? await agent.deleteAllConversations() }
    }

    // MARK: Brain

    /// Whether a provider has its key (or address) saved. Keys live outside SwiftUI's sight,
    /// so this reads `keysRevision` too: saving a key redraws whoever asked.
    func isSetUp(_ provider: ProviderKind) -> Bool {
        _ = keysRevision
        let store = SecretStore.shared
        if provider.needsKey { return store.hasKey(for: provider) }
        if provider == .custom { return store.endpoint(for: provider) != nil && defaults.string(forKey: "customEndpointSet") != nil }
        return defaults.bool(forKey: "ollamaConnected")
    }

    func saveKey(_ key: String, endpoint: String?, for provider: ProviderKind) throws {
        if provider.needsKey || provider == .custom { try SecretStore.shared.setAPIKey(key, for: provider) }
        if provider.hasEditableEndpoint, let endpoint {
            try SecretStore.shared.setEndpoint(endpoint, for: provider)
        }
        if provider == .ollama { defaults.set(true, forKey: "ollamaConnected") }
        if provider == .custom { defaults.set("1", forKey: "customEndpointSet") }
        keysRevision += 1
    }

    func forget(_ provider: ProviderKind) {
        try? SecretStore.shared.setAPIKey("", for: provider)
        if provider.hasEditableEndpoint { try? SecretStore.shared.setEndpoint("", for: provider) }
        if provider == .ollama { defaults.removeObject(forKey: "ollamaConnected") }
        if provider == .custom { defaults.removeObject(forKey: "customEndpointSet") }
        cloudModels[provider] = nil
        if case .cloud(let current, _) = brain, current == provider { brain = nil }
        keysRevision += 1
    }

    func refreshModels(_ provider: ProviderKind) async {
        if let models = try? await ModelCatalog.fetch(provider), !models.isEmpty {
            cloudModels[provider] = models
        }
    }

    /// The models to offer for a provider: its live list, or suggestions until that arrives.
    func models(for provider: ProviderKind) -> [String] {
        cloudModels[provider] ?? provider.suggestedModels
    }

    func use(_ model: LocalModel) {
        brain = .local(model.id)
        if !downloads.isInstalled(model) { downloads.start(model) }
    }

    private func modelInstalled(_ model: LocalModel) {
        if brain == nil { brain = .local(model.id) }
    }

    /// The local model the brain is set to.
    var localModel: LocalModel? {
        LocalModel.builtIn
    }

    /// Eva can answer right now.
    var brainReady: Bool {
        downloads.isInstalled(LocalModel.builtIn)
    }

    /// One line on the brain for the sidebar and the composer.
    var brainStatus: String {
        if !agentReady {
            if agentProblem != nil { return "Eva couldn't start" }
            return computer.status.isBusy ? computer.status.label : "Eva is waking up…"
        }
        switch engine.state {
        case .loading: return "Waking up…"
        case .failed: return "Couldn't start"
        default: return isOnline ? "On this Mac · may look things up online" : "Private · nothing leaves this Mac"
        }
    }

    /// Eva's computer can reach the internet right now.
    var isOnline: Bool { computer.runningWithInternet && computerEnabled }

    /// What she is doing, in her own words, for the home screen and the rail.
    var presenceLine: String {
        if !agentReady {
            if agentProblem != nil { return "I couldn't wake up." }
            return computer.status.isBusy ? computer.status.label : "Waking up…"
        }
        if voice.isListening { return "I'm listening." }
        if voice.isSpeaking { return "Speaking…" }
        switch session.phase {
        case .thinking: return "Thinking…"
        case .using(let what): return what
        case .writing: return "Answering…"
        case .idle: break
        }
        switch status.doing {
        case "dreaming": return "Going over the day…"
        case "working": return status.title.isEmpty ? "Working on something for you…" : "Working on “\(status.title)”…"
        case "answering": return "Answering…"
        default: return "I'm here."
        }
    }

    /// Eva's face and aura follow this.
    var mood: EvaMood {
        if voice.isListening { return .listening }
        if voice.isSpeaking { return .speaking }
        switch session.phase {
        case .using:
            return .thinking
        case .thinking:
            if case .loading = engine.state { return .waking }
            return .thinking
        case .writing:
            return .speaking
        case .idle:
            break
        }
        if !agentReady { return evaStarting || computer.status.isBusy ? .waking : .asleep }
        guard brain != nil, brainReady else { return .asleep }
        if case .loading = engine.state { return .waking }
        switch status.doing {
        case "dreaming": return .dreaming
        case "working": return .thinking
        default: return .idle
        }
    }

    /// A finished answer: when Eva used a tool, her to-dos, calendar or notes may have changed.
    func answered(_ message: Message) {
        if !message.activity.isEmpty { organizerRevision += 1 }
        if message.activity.contains(where: { ["remember", "forget"].contains($0.tool) }) { mindRevision += 1 }
        if voice.conversing || voice.speaksAnswers { voice.speak(message.text) }
    }

    /// The answer ended without words (stopped, or the model failed): a spoken conversation ends too.
    func answerEnded() {
        if voice.conversing { voice.hush() }
    }

    /// The user's answer to something Eva thought of doing: yes makes it a to-do she takes
    /// herself, no puts it aside.
    func decide(_ entry: JournalEntry, idea index: Int, accept: Bool) {
        guard entry.ideas.indices.contains(index) else { return }
        var changed = entry
        changed.ideas[index].state = accept ? "accepted" : "dismissed"
        let todo = accept ? TodoItem(title: entry.ideas[index].text, notes: "Eva's own idea, from her journal.") : nil
        Task {
            if let todo { try? await agent.save(todo) }
            try? await agent.save(changed)
            mindRevision += 1
            if todo != nil { organizerRevision += 1 }
        }
    }

    func goHome() {
        if session.isSaved || !session.messages.isEmpty { session = ChatSession(app: self) }
        route = .home
    }

    /// Talk with Eva out loud: she listens, answers aloud, and listens again.
    func toggleConversation() {
        if voice.conversing || voice.isListening || voice.isSpeaking {
            voice.hush()
        } else {
            voice.listen(conversation: true)
        }
    }
}
