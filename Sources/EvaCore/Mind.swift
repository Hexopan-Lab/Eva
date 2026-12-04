import Foundation

/// One thing Eva remembers about the user between conversations.
public struct Memory: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    /// `fact`, `preference`, `person`, `project` or `plan`.
    public var kind: String
    public var text: String
    /// Where it came from: `chat` (she saved it while talking), `dream` (she kept it while
    /// going over the day) or `user` (written in the app).
    public var source: String
    /// Pinned memories are in every prompt, whatever the question.
    public var pinned: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: String = EvaID.short(), kind: String = "fact", text: String, source: String = "user", pinned: Bool = false, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.kind = kind
        self.text = text
        self.source = source
        self.pinned = pinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public static let kinds = ["fact", "preference", "person", "project", "plan"]
}

/// Something Eva thought of doing for the user while going over the day. The user decides.
public struct JournalIdea: Codable, Sendable, Hashable {
    public var text: String
    /// `open`, `accepted` (it became a to-do) or `dismissed`.
    public var state: String

    public init(text: String, state: String = "open") {
        self.text = text
        self.state = state
    }

    public var isOpen: Bool { state == "open" }
}

/// An entry in Eva's journal, written when it was quiet: what happened, what she makes of it.
public struct JournalEntry: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    /// `dream` (she went over what was said) or `thought` (nothing new; she just thought).
    public var kind: String
    public var title: String
    public var text: String
    public var ideas: [JournalIdea]
    /// How many new things she kept in memory while writing it.
    public var learned: Int
    public var createdAt: Date
}

/// What Eva is doing right now, as she reports it.
public struct EvaStatus: Codable, Sendable, Equatable {
    /// `idle`, `answering`, `working` (a to-do or an event) or `dreaming`.
    public var doing: String
    /// The chat, to-do or event it is about.
    public var title: String
    public var memories: Int
    public var journal: Int
    public var lastDreamAt: Date?
    /// Things the user said that she hasn't gone over yet.
    public var undreamt: Int
    public var awakeSeconds: Int

    /// The same but for the clock: how long she has been awake changes every second.
    public func sameState(as other: EvaStatus) -> Bool {
        var copy = other
        copy.awakeSeconds = awakeSeconds
        return self == copy
    }

    public init(doing: String = "idle", title: String = "", memories: Int = 0, journal: Int = 0, lastDreamAt: Date? = nil, undreamt: Int = 0, awakeSeconds: Int = 0) {
        self.doing = doing
        self.title = title
        self.memories = memories
        self.journal = journal
        self.lastDreamAt = lastDreamAt
        self.undreamt = undreamt
        self.awakeSeconds = awakeSeconds
    }
}
