import AsyncHTTPClient
import EvaCore
import Foundation
import NIOCore
import NIOFoundationCompat
import NIOHTTP1
import NIOPosix

/// What answers, described for Eva inside her computer: how to talk to it and its limits.
public struct BrainInfo: Codable, Sendable, Equatable {
    public var name: String
    public var model: String
    /// `openai` or `anthropic`.
    public var dialect: String
    /// The path on this bridge the API sits under, e.g. `/local/v1` or `/anthropic`.
    public var base: String
    public var maxTokens: Int
    public var limitOutput: Bool
    public var temperature: Double?
    public var includeUsage: Bool
    public var usesTools: Bool
    /// How much conversation to send, in characters.
    public var historyCharacters: Int

    public init(name: String, model: String, dialect: String, base: String, maxTokens: Int, limitOutput: Bool, temperature: Double?, includeUsage: Bool, usesTools: Bool, historyCharacters: Int) {
        self.name = name
        self.model = model
        self.dialect = dialect
        self.base = base
        self.maxTokens = maxTokens
        self.limitOutput = limitOutput
        self.temperature = temperature
        self.includeUsage = includeUsage
        self.usesTools = usesTools
        self.historyCharacters = historyCharacters
    }
}

/// Where the bridge sends a route's calls, and the key it adds.
public struct BrokerUpstream: Sendable {
    public var url: URL
    public var key: String?
    /// Anthropic takes its key in `x-api-key`; everyone else as a Bearer token.
    public var anthropic: Bool

    public init(url: URL, key: String?, anthropic: Bool = false) {
        self.url = url
        self.key = key
        self.anthropic = anthropic
    }
}

public struct BrokerError: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public protocol ModelBrokerDelegate: Sendable {
    /// The brain for `value` (a `Brain.storageValue`), or the user's default when nil.
    func brokerBrain(_ value: String?) async throws -> BrainInfo
    /// `local/<model id>` (the model server on this Mac, with that model loaded) or a
    /// provider's raw value.
    func brokerUpstream(_ route: String) async throws -> BrokerUpstream
}

/// The model bridge: the only thing Eva's computer can reach on the Mac. It is a Unix socket
/// relayed into the VM. `GET /brain` says what answers; everything else is
/// `/<route>/<api path>`, sent on to the model server on this Mac or to the provider with the
/// user's real key added. The key never enters Eva's computer.
public actor ModelBroker {
    private typealias Connection = NIOAsyncChannel<HTTPServerRequestPart, HTTPServerResponsePart>

    private var server: NIOAsyncChannel<Connection, Never>?
    private var task: Task<Void, Never>?
    private let delegate: any ModelBrokerDelegate

    /// One HTTP client for the life of the app (it must never be deinitialized unshut).
    static let client: HTTPClient = {
        var configuration = HTTPClient.Configuration()
        configuration.timeout = .init(connect: .seconds(30), read: nil)
        configuration.decompression = .disabled
        return HTTPClient(eventLoopGroup: MultiThreadedEventLoopGroup.singleton, configuration: configuration)
    }()

    public init(delegate: any ModelBrokerDelegate) {
        self.delegate = delegate
    }

    public func start() async throws {
        guard server == nil else { return }
        let path = EvaPaths.modelSocket.path
        try EvaPaths.ensureDirectory(EvaPaths.modelSocket.deletingLastPathComponent())
        chmod(EvaPaths.modelSocket.deletingLastPathComponent().path, 0o700)
        let server = try await ServerBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .serverChannelOption(.backlog, value: 64)
            .bind(unixDomainSocketPath: path, cleanupExistingSocketFile: true) { channel in
                channel.eventLoop.makeCompletedFuture {
                    try channel.pipeline.syncOperations.configureHTTPServerPipeline(withErrorHandling: true)
                    return try Connection(wrappingChannelSynchronously: channel)
                }
            }
        chmod(path, 0o600)
        self.server = server
        let delegate = delegate
        task = Task {
            _ = try? await withThrowingDiscardingTaskGroup { group in
                try await server.executeThenClose { connections in
                    for try await connection in connections {
                        group.addTask { await Self.serve(connection, delegate) }
                    }
                }
            }
        }
    }

    public func stop() async {
        task?.cancel()
        try? await server?.channel.close()
        server = nil
        try? FileManager.default.removeItem(at: EvaPaths.modelSocket)
    }

    // MARK: Serving

    /// `/anthropic/v1/messages` → ("anthropic", "/v1/messages"). Nil for a path that tries to
    /// leave the route's base address (`/ollama/../api/pull`).
    static func route(_ uri: String) -> (route: String, path: String)? {
        let parts = uri.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2 else { return nil }
        let route = String(parts[0])
        let path = "/" + parts[1]
        guard route == "local" || ProviderKind(rawValue: route) != nil, isContained(path) else { return nil }
        // Ollama's address is its whole server: only its model API.
        if route == ProviderKind.ollama.rawValue, !path.hasPrefix("/v1/") { return nil }
        return (route, path)
    }

    /// No `.` or `..` segments, backslashes or encoded dots and slashes.
    static func isContained(_ path: String) -> Bool {
        let lower = path.lowercased()
        if lower.contains("\\") || lower.contains("%2e") || lower.contains("%2f") || lower.contains("%5c") { return false }
        let pathOnly = lower.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        return !pathOnly.split(separator: "/", omittingEmptySubsequences: false).contains { $0 == "." || $0 == ".." }
    }

    private static let maxRequestBody = 64 * 1024 * 1024
    private static let hopByHop: Set<String> = [
        "connection", "keep-alive", "proxy-authenticate", "proxy-authorization", "te", "trailer", "transfer-encoding", "upgrade",
    ]

    private static func serve(_ connection: Connection, _ delegate: any ModelBrokerDelegate) async {
        try? await connection.executeThenClose { inbound, outbound in
            var head: HTTPRequestHead?
            var body = ByteBuffer()
            for try await part in inbound {
                switch part {
                case .head(let requestHead):
                    head = requestHead
                    body.clear()
                case .body(var chunk):
                    guard body.readableBytes + chunk.readableBytes <= maxRequestBody else {
                        try await respond(outbound, .payloadTooLarge, ["error": ["message": "Request too large"]])
                        return
                    }
                    body.writeBuffer(&chunk)
                case .end:
                    guard let requestHead = head else { continue }
                    head = nil
                    let keepGoing = try await handle(requestHead, body, outbound, delegate)
                    if !keepGoing || !requestHead.isKeepAlive { return }
                }
            }
        }
    }

    /// Returns false when the connection should be closed.
    private static func handle(
        _ head: HTTPRequestHead,
        _ body: ByteBuffer,
        _ outbound: NIOAsyncChannelOutboundWriter<HTTPServerResponsePart>,
        _ delegate: any ModelBrokerDelegate
    ) async throws -> Bool {
        if head.uri == "/brain" || head.uri.hasPrefix("/brain?") {
            let value = URLComponents(string: head.uri)?.queryItems?.first { $0.name == "value" }?.value
            do {
                let info = try await delegate.brokerBrain(value)
                try await respond(outbound, .ok, info)
            } catch {
                try await respond(outbound, .serviceUnavailable, ["error": ["message": error.localizedDescription]])
            }
            return true
        }
        guard var (route, path) = route(head.uri) else {
            try await respond(outbound, .notFound, ["error": ["message": "Unknown route \(head.uri)"]])
            return true
        }
        // `/local/<model id>/v1/…`: which of the downloaded models to load.
        if route == "local" {
            let parts = path.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2 else {
                try await respond(outbound, .notFound, ["error": ["message": "No model in \(head.uri)"]])
                return true
            }
            route = "local/\(parts[0])"
            path = "/" + parts[1]
        }
        let upstream: BrokerUpstream
        do {
            upstream = try await delegate.brokerUpstream(route)
        } catch {
            try await respond(outbound, .serviceUnavailable, ["error": ["message": error.localizedDescription]])
            return true
        }
        var base = upstream.url.absoluteString
        while base.hasSuffix("/") { base.removeLast() }
        var request = HTTPClientRequest(url: base + path)
        request.method = head.method
        let dropped = hopByHop.union(["host", "content-length", "x-api-key", "authorization", "accept-encoding"])
        for (name, value) in head.headers where !dropped.contains(name.lowercased()) {
            request.headers.add(name: name, value: value)
        }
        if let key = upstream.key {
            if upstream.anthropic {
                request.headers.replaceOrAdd(name: "x-api-key", value: key)
            } else {
                request.headers.replaceOrAdd(name: "authorization", value: "Bearer \(key)")
            }
        }
        if upstream.anthropic, request.headers["anthropic-version"].isEmpty {
            request.headers.add(name: "anthropic-version", value: "2023-06-01")
        }
        request.headers.replaceOrAdd(name: "accept-encoding", value: "identity")
        if body.readableBytes > 0 { request.body = .bytes(body) }

        let response: HTTPClientResponse
        do {
            response = try await client.execute(request, timeout: .seconds(1800))
        } catch {
            try await respond(outbound, .badGateway, ["error": ["message": "Could not reach the model: \(error.localizedDescription)"]])
            return true
        }
        var headers = HTTPHeaders()
        for (name, value) in response.headers where !hopByHop.contains(name.lowercased()) && name.lowercased() != "content-length" {
            headers.add(name: name, value: value)
        }
        try await outbound.write(.head(HTTPResponseHead(version: .http1_1, status: response.status, headers: headers)))
        do {
            for try await chunk in response.body {
                try await outbound.write(.body(.byteBuffer(chunk)))
            }
            try await outbound.write(.end(nil))
        } catch {
            return false
        }
        return true
    }

    private static func respond<Body: Encodable>(
        _ outbound: NIOAsyncChannelOutboundWriter<HTTPServerResponsePart>,
        _ status: HTTPResponseStatus,
        _ value: Body
    ) async throws {
        let data = (try? JSONEncoder().encode(value)) ?? Data()
        var headers = HTTPHeaders()
        headers.add(name: "content-type", value: "application/json")
        headers.add(name: "content-length", value: String(data.count))
        try await outbound.write(.head(HTTPResponseHead(version: .http1_1, status: status, headers: headers)))
        try await outbound.write(.body(.byteBuffer(ByteBuffer(data: data))))
        try await outbound.write(.end(nil))
    }
}
