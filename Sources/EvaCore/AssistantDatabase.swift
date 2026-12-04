import Foundation
import GRDB

/// Eva's local SQLite database: conversations, to-dos, the calendar and notes.
public final class AssistantDatabase: Sendable {
    public let pool: DatabasePool

    public init(url: URL = EvaPaths.database) throws {
        try EvaPaths.ensureDirectory(url.deletingLastPathComponent())
        var config = Configuration()
        config.foreignKeysEnabled = true
        pool = try DatabasePool(path: url.path, configuration: config)
        try Self.migrator.migrate(pool)
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "conversation") { t in
                t.primaryKey("id", .text)
                t.column("title", .text).notNull().defaults(to: "")
                t.column("createdAt", .datetime).notNull()
                t.column("updatedAt", .datetime).notNull()
                t.column("pinned", .boolean).notNull().defaults(to: false)
            }
            try db.create(index: "conversation_updated", on: "conversation", columns: ["updatedAt"])
            try db.create(table: "message") { t in
                t.primaryKey("id", .text)
                t.column("conversationId", .text).notNull().references("conversation", onDelete: .cascade)
                t.column("role", .text).notNull()
                t.column("text", .text).notNull()
                t.column("reasoning", .text).notNull().defaults(to: "")
                t.column("attachments", .jsonText).notNull().defaults(to: "[]")
                t.column("model", .text)
                t.column("createdAt", .datetime).notNull()
                t.column("inputTokens", .integer)
                t.column("outputTokens", .integer)
                t.column("durationMs", .integer)
            }
            try db.create(index: "message_conversation_time", on: "message", columns: ["conversationId", "createdAt"])
        }
        registerOrganizerMigration(&migrator)
        return migrator
    }

    // MARK: Conversations

    /// Pinned first, then the most recently used.
    public func conversations() throws -> [Conversation] {
        try pool.read { db in
            try Conversation.order(Column("pinned").desc, Column("updatedAt").desc).fetchAll(db)
        }
    }

    public func save(_ conversation: Conversation) throws {
        try pool.write { db in try conversation.save(db) }
    }

    public func deleteConversation(id: String) throws {
        _ = try pool.write { db in try Conversation.deleteOne(db, key: id) }
    }

    public func deleteAllConversations() throws {
        _ = try pool.write { db in try Conversation.deleteAll(db) }
    }

    /// Conversation ids whose title or messages contain the text.
    public func search(_ text: String) throws -> Set<String> {
        let pattern = "%\(text)%"
        return try pool.read { db in
            let byTitle = try String.fetchAll(db, sql: "SELECT id FROM conversation WHERE title LIKE ?", arguments: [pattern])
            let byMessage = try String.fetchAll(db, sql: "SELECT DISTINCT conversationId FROM message WHERE text LIKE ?", arguments: [pattern])
            return Set(byTitle + byMessage)
        }
    }

    // MARK: Messages

    public func messages(conversationId: String) throws -> [Message] {
        try pool.read { db in
            try Message.filter(Column("conversationId") == conversationId).order(Column("createdAt")).fetchAll(db)
        }
    }

    public func save(_ message: Message) throws {
        try pool.write { db in try message.save(db) }
    }

    public func deleteMessage(id: String) throws {
        _ = try pool.write { db in try Message.deleteOne(db, key: id) }
    }
}
