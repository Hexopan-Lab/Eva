import Foundation
import GRDB

/// Where Eva is with a to-do. She takes each one when it's due (right away when it has no
/// time): she does it with her tools, or, when only the user can do it, reminds them.
public enum EvaTaskState: String, Codable, Sendable, DatabaseValueConvertible {
    /// Eva will take it when it's due.
    case waiting
    case working
    /// Eva did it; `result` says how.
    case done
    /// Only the user can do it; Eva reminded them.
    case forYou
    case failed
}

/// A to-do. Called `TodoItem` so it never reads like Swift's `Task`.
public struct TodoItem: Codable, Sendable, Identifiable, Hashable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "todo"

    public var id: String
    public var title: String
    public var notes: String
    /// When it's due: a time when `hasTime`, otherwise midnight of the day.
    public var due: Date?
    public var hasTime: Bool
    public var done: Bool
    public var doneAt: Date?
    public var createdAt: Date
    public var evaState: EvaTaskState
    /// What Eva did, or the reminder she gave.
    public var result: String

    public init(
        id: String = EvaID.short(), title: String, notes: String = "", due: Date? = nil, hasTime: Bool = false,
        done: Bool = false, doneAt: Date? = nil, createdAt: Date = Date(), evaState: EvaTaskState = .waiting, result: String = ""
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.due = due
        self.hasTime = hasTime
        self.done = done
        self.doneAt = doneAt
        self.createdAt = createdAt
        self.evaState = evaState
        self.result = result
    }


    public func isOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let due, !done else { return false }
        return hasTime ? due < now : due < calendar.startOfDay(for: now)
    }
}

public struct CalendarEvent: Codable, Sendable, Identifiable, Hashable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "event"

    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var allDay: Bool
    public var location: String
    public var notes: String
    /// Like a to-do, Eva takes an event when it starts: she does it, or reminds the user.
    public var evaState: EvaTaskState
    public var result: String

    public init(
        id: String = EvaID.short(), title: String, start: Date, end: Date? = nil, allDay: Bool = false, location: String = "",
        notes: String = "", evaState: EvaTaskState = .waiting, result: String = ""
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end ?? start.addingTimeInterval(allDay ? 86_400 : 3600)
        self.allDay = allDay
        self.location = location
        self.notes = notes
        self.evaState = evaState
        self.result = result
    }

}

public struct Note: Codable, Sendable, Identifiable, Hashable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "note"

    public var id: String
    public var title: String
    public var body: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: String = EvaID.short(), title: String, body: String = "", createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// The title, or the first line of the body for an untitled note.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return body.split(whereSeparator: \.isNewline).first.map(String.init) ?? "New note"
    }
}

extension AssistantDatabase {
    static func registerOrganizerMigration(_ migrator: inout DatabaseMigrator) {
        migrator.registerMigration("v2-organizer") { db in
            try db.create(table: "todo") { t in
                t.primaryKey("id", .text)
                t.column("title", .text).notNull()
                t.column("notes", .text).notNull().defaults(to: "")
                t.column("due", .datetime)
                t.column("hasTime", .boolean).notNull().defaults(to: false)
                t.column("done", .boolean).notNull().defaults(to: false)
                t.column("doneAt", .datetime)
                t.column("createdAt", .datetime).notNull()
                t.column("evaState", .text).notNull().defaults(to: EvaTaskState.waiting.rawValue)
                t.column("result", .text).notNull().defaults(to: "")
            }
            try db.create(table: "event") { t in
                t.primaryKey("id", .text)
                t.column("title", .text).notNull()
                t.column("start", .datetime).notNull()
                t.column("end", .datetime).notNull()
                t.column("allDay", .boolean).notNull().defaults(to: false)
                t.column("location", .text).notNull().defaults(to: "")
                t.column("notes", .text).notNull().defaults(to: "")
            }
            try db.create(index: "event_start", on: "event", columns: ["start"])
            try db.create(table: "note") { t in
                t.primaryKey("id", .text)
                t.column("title", .text).notNull().defaults(to: "")
                t.column("body", .text).notNull().defaults(to: "")
                t.column("createdAt", .datetime).notNull()
                t.column("updatedAt", .datetime).notNull()
            }
            try db.alter(table: "message") { t in
                t.add(column: "activity", .jsonText).notNull().defaults(to: "[]")
            }
        }
        migrator.registerMigration("v3-event-actions") { db in
            try db.alter(table: "event") { t in
                t.add(column: "evaState", .text).notNull().defaults(to: EvaTaskState.waiting.rawValue)
                t.add(column: "result", .text).notNull().defaults(to: "")
            }
            // Events that already ended before Eva could act on them stay as they were.
            try db.execute(sql: "UPDATE event SET evaState = ? WHERE \"end\" < ?", arguments: [EvaTaskState.done.rawValue, Date()])
        }
    }

    // MARK: To-dos

    /// Open to-dos first (due soonest, then newest), then those done in the last week.
    public func todos() throws -> [TodoItem] {
        try pool.read { db in
            let open = try TodoItem.filter(Column("done") == false)
                .order(Column("due").ascNullsLast, Column("createdAt").desc)
                .fetchAll(db)
            let done = try TodoItem.filter(Column("done") == true && Column("doneAt") >= Date().addingTimeInterval(-7 * 86_400))
                .order(Column("doneAt").desc)
                .fetchAll(db)
            return open + done
        }
    }

    /// Every to-do, done or not, for bringing them over to Eva's computer.
    public func allTodos() throws -> [TodoItem] {
        try pool.read { db in try TodoItem.fetchAll(db) }
    }

    public func todo(id: String) throws -> TodoItem? {
        try pool.read { db in try TodoItem.fetchOne(db, key: id) }
    }

    public func save(_ todo: TodoItem) throws {
        try pool.write { db in try todo.save(db) }
    }

    public func deleteTodo(id: String) throws {
        _ = try pool.write { db in try TodoItem.deleteOne(db, key: id) }
    }

    // MARK: Calendar

    /// Events that overlap the range, earliest first.
    public func events(from start: Date, to end: Date) throws -> [CalendarEvent] {
        try pool.read { db in
            try CalendarEvent.filter(Column("start") < end && Column("end") > start)
                .order(Column("start"))
                .fetchAll(db)
        }
    }

    public func event(id: String) throws -> CalendarEvent? {
        try pool.read { db in try CalendarEvent.fetchOne(db, key: id) }
    }

    public func save(_ event: CalendarEvent) throws {
        try pool.write { db in try event.save(db) }
    }

    public func deleteEvent(id: String) throws {
        _ = try pool.write { db in try CalendarEvent.deleteOne(db, key: id) }
    }

    // MARK: Notes

    /// Most recently edited first; with a query, only notes whose title or text contain it.
    public func notes(matching query: String = "") throws -> [Note] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return try pool.read { db in
            var request = Note.order(Column("updatedAt").desc)
            if !trimmed.isEmpty {
                let pattern = "%\(trimmed)%"
                request = request.filter(Column("title").like(pattern) || Column("body").like(pattern))
            }
            return try request.fetchAll(db)
        }
    }

    public func note(id: String) throws -> Note? {
        try pool.read { db in try Note.fetchOne(db, key: id) }
    }

    public func save(_ note: Note) throws {
        try pool.write { db in try note.save(db) }
    }

    public func deleteNote(id: String) throws {
        _ = try pool.write { db in try Note.deleteOne(db, key: id) }
    }
}
