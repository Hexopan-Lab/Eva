import Foundation
import GRDB

/// What answers: a model on this Mac, or a provider called with the user's key.
public enum Brain: Hashable, Sendable {
    /// A model from `LocalModel.catalog`, run by Eva's built-in model server.
    case local(String)
    case cloud(ProviderKind, String)

    /// Saved in the user's preferences: `local:<id>` or `cloud:<provider>:<model>`.
    public var storageValue: String {
        switch self {
        case .local(let id): "local:\(id)"
        case .cloud(let provider, let model): "cloud:\(provider.rawValue):\(model)"
        }
    }

    public init?(storageValue: String) {
        let parts = storageValue.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        switch parts.first {
        case "local" where parts.count >= 2:
            self = .local(parts[1...].joined(separator: ":"))
        case "cloud" where parts.count == 3:
            guard let provider = ProviderKind(rawValue: parts[1]) else { return nil }
            self = .cloud(provider, parts[2])
        default:
            return nil
        }
    }

    /// Nothing the user types leaves the Mac.
    public var isPrivate: Bool {
        switch self {
        case .local: true
        case .cloud(let provider, _): provider.isOnDevice
        }
    }

    /// Shown in the UI; the underlying model name is kept private.
    public var modelName: String {
        "Eva"
    }

    /// Where the words go, in plain language.
    public var privacyNote: String {
        switch self {
        case .local: "Private · stays on this Mac"
        case .cloud(let provider, _) where provider.isOnDevice: "Private · \(provider.vendorName)"
        case .cloud(let provider, _): "Sent to \(provider.vendorName) with your key"
        }
    }
}

public enum MessageRole: String, Codable, Sendable, DatabaseValueConvertible {
    case user
    case assistant
    /// A note from Eva itself, never sent to the model ("Couldn't reach Claude: …").
    case notice
}

public struct Conversation: Codable, Sendable, Identifiable, Hashable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "conversation"

    public var id: String
    public var title: String
    public var createdAt: Date
    public var updatedAt: Date
    public var pinned: Bool

    public init(id: String = UUID().uuidString, title: String = "", createdAt: Date = Date(), updatedAt: Date = Date(), pinned: Bool = false) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.pinned = pinned
    }

    /// A title from the first thing the user asked: its first line, cut at a word.
    public static func title(from text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        guard line.count > 48 else { return line }
        let cut = line.prefix(48)
        let word = cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut
        return word.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) + "…"
    }
}

/// A file the user shared with a message, read as text.
public struct Attachment: Codable, Sendable, Hashable {
    public var name: String
    public var text: String
    /// The file was longer than Eva sends to the model, so only its beginning was read.
    public var truncated: Bool

    public init(name: String, text: String, truncated: Bool = false) {
        self.name = name
        self.text = text
        self.truncated = truncated
    }
}

/// Something Eva did while answering: added a to-do, ran a command, read a page.
public struct ToolActivity: Codable, Sendable, Hashable {
    /// The tool's name, e.g. `add_task`.
    public var tool: String
    /// One line for anyone: "Added “Call the bank” to your to-dos".
    public var summary: String
    /// For developer mode: the command and what it printed, or the tool's result.
    public var detail: String
    public var failed: Bool

    public init(tool: String, summary: String, detail: String = "", failed: Bool = false) {
        self.tool = tool
        self.summary = summary
        self.detail = detail
        self.failed = failed
    }
}

public struct Message: Codable, Sendable, Identifiable, Hashable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "message"

    public var id: String
    public var conversationId: String
    public var role: MessageRole
    public var text: String
    /// What a reasoning model thought before it answered, shown folded away.
    public var reasoning: String
    public var attachments: [Attachment]
    /// What Eva did with her tools while writing this answer.
    public var activity: [ToolActivity]
    /// The model that wrote an assistant message.
    public var model: String?
    public var createdAt: Date
    public var inputTokens: Int?
    public var outputTokens: Int?
    /// From the first token (thinking included) to the last, for "42 tokens/s".
    public var durationMs: Int?

    public init(
        id: String = UUID().uuidString,
        conversationId: String,
        role: MessageRole,
        text: String,
        reasoning: String = "",
        attachments: [Attachment] = [],
        activity: [ToolActivity] = [],
        model: String? = nil,
        createdAt: Date = Date(),
        inputTokens: Int? = nil,
        outputTokens: Int? = nil,
        durationMs: Int? = nil
    ) {
        self.id = id
        self.conversationId = conversationId
        self.role = role
        self.text = text
        self.reasoning = reasoning
        self.attachments = attachments
        self.activity = activity
        self.model = model
        self.createdAt = createdAt
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.durationMs = durationMs
    }

    /// Tokens a second while the answer was written, when it is known.
    public var tokensPerSecond: Double? {
        guard let outputTokens, let durationMs, durationMs > 0, outputTokens > 0 else { return nil }
        return Double(outputTokens) / (Double(durationMs) / 1000)
    }
}
