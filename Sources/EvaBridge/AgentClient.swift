import AsyncHTTPClient
import EvaCore
import Foundation
import NIOCore
import NIOFoundationCompat
import NIOHTTP1

/// What happens while Eva answers, as she reports it from her computer.
public enum AgentEvent: Sendable {
    case conversation(Conversation)
    /// The user's message, as she saved it.
    case user(Message)
    case text(String)
    case reasoning(String)
    case usage(input: Int, output: Int)
    /// A tool is about to run; `label` says what in plain words.
    case using(tool: String, label: String)
    case did(ToolActivity)
    /// What she wrote this round was dropped (a claim made without a tool).
    case retracted
    /// Her finished answer, as saved; nil when she wrote nothing.
    case done(Message?)
    /// Something went wrong; the note is saved in the chat.
    case notice(Message)
}

/// A notification Eva wants shown on the Mac (a reminder, a to-do she finished).
public struct AgentNotification: Codable, Sendable, Identifiable {
    public var id: Int
    public var title: String
    public var body: String
}

/// What the app tells Eva about the user.
public struct AgentSettings: Codable, Sendable, Equatable {
    public var userName: String
    public var aboutUser: String
    public var tone: String
    public var timeZone: String
    public var utcOffset: Int
    public var doesTasks: Bool
    public var computerTools: Bool
    /// Eva may search the internet and read web pages. Off: nothing leaves the Mac.
    public var webAccess: Bool
    /// Eva goes over the day when it's quiet: keeps what matters, writes her journal.
    public var dreams: Bool

    public init(userName: String, aboutUser: String, tone: String, timeZone: String, utcOffset: Int, doesTasks: Bool, computerTools: Bool, webAccess: Bool = false, dreams: Bool = true) {
        self.userName = userName
        self.aboutUser = aboutUser
        self.tone = tone
        self.timeZone = timeZone
        self.utcOffset = utcOffset
        self.doesTasks = doesTasks
        self.computerTools = computerTools
        self.webAccess = webAccess
        self.dreams = dreams
    }
}

/// Everything the Mac kept before Eva moved into her computer.
public struct AgentImport: Codable, Sendable {
    public var conversations: [Conversation]
    public var messages: [Message]
    public var todos: [TodoItem]
    public var events: [CalendarEvent]
    public var notes: [Note]

    public init(conversations: [Conversation], messages: [Message], todos: [TodoItem], events: [CalendarEvent], notes: [Note]) {
        self.conversations = conversations
        self.messages = messages
        self.todos = todos
        self.events = events
        self.notes = notes
    }
}

/// Talks to Eva inside her computer, over the socket her computer relays out to the Mac.
public struct AgentClient: Sendable {
    public init() {}

    private static var client: HTTPClient { ModelBroker.client }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Self.format(date))
        }
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = parse(text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date: \(text)")
            }
            return date
        }
        return decoder
    }()

    /// `2026-11-13T15:08:33.091Z`, as Eva writes dates.
    static func format(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    static func parse(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    private func url(_ path: String) -> String {
        URL(httpURLWithSocketPath: EvaPaths.agentSocket.path, uri: path)?.absoluteString ?? "http+unix://invalid\(path)"
    }

    // MARK: Plain requests

    public func health() async -> Bool {
        var request = HTTPClientRequest(url: url("/health"))
        request.method = .GET
        guard let response = try? await Self.client.execute(request, timeout: .seconds(2)) else { return false }
        _ = try? await response.body.collect(upTo: 1 << 16)
        return response.status == .ok
    }

    private func send<Output: Decodable>(_ method: HTTPMethod, _ path: String, body: Data? = nil, timeout: TimeAmount = .seconds(30)) async throws -> Output {
        var request = HTTPClientRequest(url: url(path))
        request.method = method
        if let body {
            request.headers.add(name: "content-type", value: "application/json")
            request.body = .bytes(ByteBuffer(data: body))
        }
        let response = try await Self.client.execute(request, timeout: timeout)
        let data = Data(buffer: try await response.body.collect(upTo: 64 << 20))
        guard response.status == .ok else {
            let message = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "HTTP \(response.status.code)"
            throw BrokerError("Eva couldn't do that: \(message)")
        }
        return try Self.decoder.decode(Output.self, from: data)
    }

    private struct Ok: Decodable {}

    public func conversations(matching query: String = "") async throws -> [Conversation] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return try await send(.GET, query.isEmpty ? "/chats" : "/chats?q=\(encoded)")
    }

    public func messages(_ conversationId: String) async throws -> [Message] {
        try await send(.GET, "/chats/\(conversationId)/messages")
    }

    public func save(_ conversation: Conversation) async throws {
        let _: Conversation = try await send(.PUT, "/chats/\(conversation.id)", body: try Self.encoder.encode(conversation))
    }

    public func deleteConversation(_ id: String) async throws {
        let _: Ok = try await send(.DELETE, "/chats/\(id)")
    }

    public func deleteAllConversations() async throws {
        let _: Ok = try await send(.DELETE, "/chats")
    }

    public func stop(_ conversationId: String) async throws {
        let _: Ok = try await send(.POST, "/chats/\(conversationId)/stop")
    }

    public func todos() async throws -> [TodoItem] { try await send(.GET, "/todos") }

    public func save(_ todo: TodoItem) async throws {
        let _: TodoItem = try await send(.PUT, "/todos/\(todo.id)", body: try Self.encoder.encode(todo))
    }

    public func deleteTodo(_ id: String) async throws {
        let _: Ok = try await send(.DELETE, "/todos/\(id)")
    }

    public func events(from start: Date, to end: Date) async throws -> [CalendarEvent] {
        let from = Self.format(start).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let to = Self.format(end).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return try await send(.GET, "/events?from=\(from)&to=\(to)")
    }

    public func save(_ event: CalendarEvent) async throws {
        let _: CalendarEvent = try await send(.PUT, "/events/\(event.id)", body: try Self.encoder.encode(event))
    }

    public func deleteEvent(_ id: String) async throws {
        let _: Ok = try await send(.DELETE, "/events/\(id)")
    }

    public func notes(matching query: String = "") async throws -> [Note] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return try await send(.GET, query.isEmpty ? "/notes" : "/notes?q=\(encoded)")
    }

    public func note(_ id: String) async throws -> Note {
        try await send(.GET, "/notes/\(id)")
    }

    public func save(_ note: Note) async throws {
        let _: Note = try await send(.PUT, "/notes/\(note.id)", body: try Self.encoder.encode(note))
    }

    public func deleteNote(_ id: String) async throws {
        let _: Ok = try await send(.DELETE, "/notes/\(id)")
    }

    // MARK: Her mind

    public func status() async throws -> EvaStatus { try await send(.GET, "/status", timeout: .seconds(5)) }

    public func memories() async throws -> [Memory] { try await send(.GET, "/memories") }

    public func save(_ memory: Memory) async throws {
        let _: Memory = try await send(.PUT, "/memories/\(memory.id)", body: try Self.encoder.encode(memory))
    }

    public func deleteMemory(_ id: String) async throws {
        let _: Ok = try await send(.DELETE, "/memories/\(id)")
    }

    /// Everything she learned about the user and her journal. Chats, to-dos and notes stay.
    public func forgetEverything() async throws {
        let _: Ok = try await send(.DELETE, "/memories")
    }

    public func journal() async throws -> [JournalEntry] { try await send(.GET, "/journal") }

    public func save(_ entry: JournalEntry) async throws {
        let _: JournalEntry = try await send(.PUT, "/journal/\(entry.id)", body: try Self.encoder.encode(entry))
    }

    public func deleteJournalEntry(_ id: String) async throws {
        let _: Ok = try await send(.DELETE, "/journal/\(id)")
    }

    /// Asks Eva to go over things now; `status()` says when she's done.
    public func dream() async throws {
        let _: Ok = try await send(.POST, "/dream")
    }

    public func update(_ settings: AgentSettings) async throws {
        let _: [String: JSONValue] = try await send(.POST, "/settings", body: try Self.encoder.encode(settings))
    }

    public func bringIn(_ data: AgentImport) async throws {
        let _: [String: Int] = try await send(.POST, "/import", body: try Self.encoder.encode(data), timeout: .seconds(300))
    }

    /// Notifications newer than `after`; waits up to 25 seconds for one to arrive.
    public func notifications(after: Int) async throws -> [AgentNotification] {
        try await send(.GET, "/notifications?after=\(after)", timeout: .seconds(40))
    }

    // MARK: Answers

    private struct Ask: Encodable {
        var text: String
        var attachments: [Attachment]
        var brain: String?
    }

    /// Sends a message (or, with `retry`, asks for the last answer again) and streams Eva's answer.
    public func ask(_ conversationId: String, text: String, attachments: [Attachment], brain: String?, retry: Bool = false) -> AsyncThrowingStream<AgentEvent, Error> {
        let target = url("/chats/\(conversationId)/\(retry ? "retry" : "messages")")
        let body = (try? Self.encoder.encode(Ask(text: text, attachments: attachments, brain: brain))) ?? Data()
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = HTTPClientRequest(url: target)
                    request.method = .POST
                    request.headers.add(name: "content-type", value: "application/json")
                    request.body = .bytes(ByteBuffer(data: body))
                    let response = try await Self.client.execute(request, timeout: .seconds(3600))
                    guard response.status == .ok else { throw BrokerError("Eva couldn't answer (HTTP \(response.status.code)).") }
                    var buffer = Data()
                    for try await chunk in response.body {
                        buffer.append(contentsOf: chunk.readableBytesView)
                        while let end = buffer.firstRange(of: Data("\n\n".utf8)) {
                            let line = String(decoding: buffer[buffer.startIndex..<end.lowerBound], as: UTF8.self)
                            buffer.removeSubrange(buffer.startIndex..<end.upperBound)
                            if let event = Self.event(line) { continuation.yield(event) }
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private struct Envelope<Value: Decodable>: Decodable {
        var type: String
        var value: Value
    }

    private struct Kind: Decodable {
        var type: String
    }

    private struct Using: Decodable {
        var tool: String
        var label: String
    }

    private struct Did: Decodable {
        var activity: ToolActivity
    }

    /// One `data:` line of Eva's answer stream.
    static func event(_ line: String) -> AgentEvent? {
        guard line.hasPrefix("data: ") else { return nil }
        let data = Data(line.dropFirst(6).utf8)
        guard let kind = try? decoder.decode(Kind.self, from: data) else { return nil }
        func value<T: Decodable>(_ type: T.Type) -> T? { try? decoder.decode(Envelope<T>.self, from: data).value }
        switch kind.type {
        case "conversation": return value(Conversation.self).map(AgentEvent.conversation)
        case "user": return value(Message.self).map(AgentEvent.user)
        case "text": return value(String.self).map(AgentEvent.text)
        case "reasoning": return value(String.self).map(AgentEvent.reasoning)
        case "usage": return value([Int].self).flatMap { $0.count == 2 ? AgentEvent.usage(input: $0[0], output: $0[1]) : nil }
        case "using": return value(Using.self).map { AgentEvent.using(tool: $0.tool, label: $0.label) }
        case "did": return value(Did.self).map { AgentEvent.did($0.activity) }
        case "retracted": return .retracted
        case "done": return .done(value(Message.self))
        case "notice": return value(Message.self).map(AgentEvent.notice)
        default: return nil
        }
    }
}
