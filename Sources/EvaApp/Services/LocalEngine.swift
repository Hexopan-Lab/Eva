import EvaCore
import Foundation
import Observation

/// Runs the models on this Mac: llama.cpp's `llama-server`, shipped inside Eva.app.
///
/// It listens only on 127.0.0.1, on a free port, behind a key made fresh for each launch, so no
/// other app on the Mac can use it. One model is loaded at a time; it is unloaded after a while
/// without questions, and the server stops when Eva quits.
@MainActor
@Observable
final class LocalEngine {
    enum State: Equatable {
        case stopped
        case loading(String)
        case ready(String)
        case failed(String)
    }

    private(set) var state: State = .stopped

    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var port = 0
    @ObservationIgnored private var loadedModel: String?
    @ObservationIgnored private var starting: Task<URL, Error>?
    @ObservationIgnored private var lastUsed = Date()
    @ObservationIgnored private let key = EvaID.secret(prefix: "local")
    /// Free the memory after this long without a question.
    @ObservationIgnored private let idleLimit: TimeInterval = 20 * 60

    init() {
        Self.stopLeftoverServer()
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                if self.process != nil, Date().timeIntervalSince(self.lastUsed) > self.idleLimit, self.starting == nil {
                    self.stop()
                }
            }
        }
    }

    /// `llama-server` in Eva.app, or in `.cache/llama` while developing with `swift run`.
    static var serverBinary: URL? {
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent("llama/llama-server"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".cache/llama/llama-server"),
        ].compactMap { $0 }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    var isAvailable: Bool { Self.serverBinary != nil }

    /// The server's OpenAI-compatible address and key with `model` loaded, starting it (or
    /// switching models) first when needed.
    func endpoint(for model: LocalModel, contextTokens: Int) async throws -> (base: URL, key: String) {
        lastUsed = Date()
        if loadedModel == model.id, process?.isRunning == true, starting == nil {
            return (Self.base(port), key)
        }
        if let starting, loadedModel == model.id {
            return (try await starting.value, key)
        }
        stop()
        let task = Task { try await self.launch(model, contextTokens: contextTokens) }
        starting = task
        loadedModel = model.id
        defer { if loadedModel == model.id { starting = nil } }
        do {
            return (try await task.value, key)
        } catch {
            if loadedModel == model.id { stop() }
            state = .failed(error.localizedDescription)
            throw error
        }
    }

    func stop() {
        starting?.cancel()
        starting = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
        loadedModel = nil
        state = .stopped
        try? FileManager.default.removeItem(at: Self.pidFile)
    }

    private func launch(_ model: LocalModel, contextTokens: Int) async throws -> URL {
        guard let binary = Self.serverBinary else {
            throw EngineError("Eva's built-in model engine is missing. Reinstall Eva.")
        }
        let file = EvaPaths.model(model.file)
        guard FileManager.default.fileExists(atPath: file.path) else {
            throw EngineError("Eva's built-in model file is missing. Reinstall Eva.")
        }
        state = .loading("Eva")
        port = Self.freePort()
        let process = Process()
        process.executableURL = binary
        process.arguments = [
            "--model", file.path,
            "--alias", model.id,
            "--host", "127.0.0.1",
            "--port", String(port),
            "--api-key", key,
            "--ctx-size", String(contextTokens),
            "--parallel", "1",
            "--n-gpu-layers", "999",
            "--jinja",
            "--no-webui",
        ] + (model.thinkingBudget == 0
            ? ["--reasoning", "off"]
            : ["--reasoning-budget", String(model.thinkingBudget), "--reasoning-budget-message", "Now write the answer."])
        try? EvaPaths.ensureDirectory(EvaPaths.root)
        FileManager.default.createFile(atPath: EvaPaths.engineLog.path, contents: nil)
        let log = try FileHandle(forWritingTo: EvaPaths.engineLog)
        process.standardOutput = log
        process.standardError = log
        try process.run()
        self.process = process
        try? String(process.processIdentifier).write(to: Self.pidFile, atomically: true, encoding: .utf8)

        let health = Self.base(port).deletingLastPathComponent().appendingPathComponent("health")
        let started = Date()
        // A large model can take a minute to read from disk the first time.
        while Date().timeIntervalSince(started) < 300 {
            try Task.checkCancellation()
            guard process.isRunning else {
                throw EngineError("Eva's model engine could not start. \(Self.logTail())")
            }
            var request = URLRequest(url: health)
            request.timeoutInterval = 2
            if let (_, response) = try? await URLSession.shared.data(for: request),
                (response as? HTTPURLResponse)?.statusCode == 200
            {
                state = .ready("Eva")
                return Self.base(port)
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw EngineError("Eva's model engine took too long to load.")
    }

    private static func base(_ port: Int) -> URL {
        URL(string: "http://127.0.0.1:\(port)/v1")!
    }

    /// The last lines the server printed, for a failure message.
    private static func logTail() -> String {
        guard let text = try? String(contentsOf: EvaPaths.engineLog, encoding: .utf8) else { return "" }
        let lines = text.split(whereSeparator: \.isNewline).suffix(3).joined(separator: " ")
        return lines.isEmpty ? "" : "(\(lines.prefix(300)))"
    }

    /// A port nothing listens on: the system picks one for a socket bound to port 0.
    private static func freePort() -> Int {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { generic in
                bind(fd, generic, length) == 0 && getsockname(fd, generic, &length) == 0
            }
        }
        return bound ? Int(UInt16(bigEndian: address.sin_port)) : 47_800
    }

    private static var pidFile: URL { EvaPaths.root.appendingPathComponent("engine.pid") }

    /// A server left running by an Eva that crashed would hold gigabytes of memory.
    private static func stopLeftoverServer() {
        guard let text = try? String(contentsOf: pidFile, encoding: .utf8), let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        var buffer = [CChar](repeating: 0, count: 4096)
        if proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0, String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self).hasSuffix("/llama-server") {
            kill(pid, SIGTERM)
        }
        try? FileManager.default.removeItem(at: pidFile)
    }
}

struct EngineError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
