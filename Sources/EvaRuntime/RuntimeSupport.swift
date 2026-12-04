import Containerization
import EvaCore
import Foundation
import Synchronization

public enum RuntimeError: LocalizedError {
    case missingAsset(String)
    case notPrepared
    case baseSetupFailed(code: Int32, tail: String)
    case notRunning
    case commandFailed(code: Int32, output: String)
    case timeout(String)

    public var errorDescription: String? {
        switch self {
        case .missingAsset(let name): "Eva is missing a file for her computer: \(name). Reinstall Eva."
        case .notPrepared: "Eva's computer isn't set up yet."
        case .baseSetupFailed(let code, let tail): "Setting up Eva's computer failed (exit \(code)).\n\(tail)"
        case .notRunning: "Eva's computer is not running."
        case .commandFailed(let code, let output): "Command failed (exit \(code)): \(output)"
        case .timeout(let what): "Timed out: \(what)"
        }
    }
}

/// The Linux kernel and guest scripts Eva ships.
public struct RuntimeAssets: Sendable {
    public let kernel: URL
    /// Network rules, run on every boot from a read-only copy of the base computer.
    public let firewall: URL
    public let baseSetup: URL
    /// Eva's brain: the agent that runs inside the computer.
    public let agent: URL

    public init(kernel: URL, firewall: URL, baseSetup: URL, agent: URL) {
        self.kernel = kernel
        self.firewall = firewall
        self.baseSetup = baseSetup
        self.agent = agent
    }

    /// Looks in `$EVA_ASSETS`, then the app bundle, then the repo checkout (for `swift run`).
    public static func locate() throws -> RuntimeAssets {
        var directories: [URL] = []
        if let override = ProcessInfo.processInfo.environment["EVA_ASSETS"], !override.isEmpty {
            directories.append(URL(fileURLWithPath: override))
        }
        if let resources = Bundle.main.resourceURL {
            directories.append(resources.appendingPathComponent("Guest"))
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        directories.append(cwd.appendingPathComponent(".cache/runtime"))
        directories.append(cwd.appendingPathComponent("Resources/Guest"))

        func find(_ name: String) throws -> URL {
            for directory in directories {
                let url = directory.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
            throw RuntimeError.missingAsset(name)
        }

        return RuntimeAssets(
            kernel: try find("vmlinux"),
            firewall: try find("eva-firewall"),
            baseSetup: try find("base-setup.sh"),
            agent: try find("eva-agent")
        )
    }

    /// Pre-built Linux VM runtime archive (`initfs.ext4` + `base/eva-computer-1.ext4` + OCI metadata)
    /// bundled inside `Eva.app` so first launch requires zero network downloads.
    public static var bundledRuntimeArchive: URL? {
        var candidates: [URL] = []
        if let override = ProcessInfo.processInfo.environment["EVA_ASSETS"], !override.isEmpty {
            candidates.append(URL(fileURLWithPath: override).appendingPathComponent("runtime.aar"))
        }
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent("Guest/runtime.aar"))
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        candidates.append(cwd.appendingPathComponent(".cache/runtime.aar"))
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }
}

/// Collects process output line by line and keeps the last lines for error messages.
public final class LineWriter: Writer, @unchecked Sendable {
    private let onLine: @Sendable (String) -> Void
    private let state = Mutex<(partial: Data, tail: [String])>((Data(), []))
    private let keep: Int

    public init(keepLast keep: Int = 40, onLine: @escaping @Sendable (String) -> Void = { _ in }) {
        self.keep = keep
        self.onLine = onLine
    }

    public func write(_ data: Data) throws {
        let lines: [String] = state.withLock { state in
            state.partial.append(data)
            var complete: [String] = []
            while let newline = state.partial.firstIndex(of: 0x0A) {
                let lineData = state.partial[state.partial.startIndex..<newline]
                state.partial.removeSubrange(state.partial.startIndex...newline)
                let line = String(decoding: lineData, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
                complete.append(line)
            }
            state.tail.append(contentsOf: complete)
            if state.tail.count > keep { state.tail.removeFirst(state.tail.count - keep) }
            return complete
        }
        lines.forEach(onLine)
    }

    public func close() throws {
        let rest: String? = state.withLock { state in
            guard !state.partial.isEmpty else { return nil }
            let line = String(decoding: state.partial, as: UTF8.self)
            state.partial.removeAll()
            state.tail.append(line)
            return line
        }
        if let rest { onLine(rest) }
    }

    public var tail: String { state.withLock { $0.tail.joined(separator: "\n") } }
}

/// Captures all output of a short command.
public final class CaptureWriter: Writer, @unchecked Sendable {
    private let buffer = Mutex<Data>(Data())
    private let limit: Int

    public init(limit: Int = 4 * 1024 * 1024) { self.limit = limit }

    public func write(_ data: Data) throws {
        buffer.withLock { buffer in
            guard buffer.count < limit else { return }
            buffer.append(data.prefix(limit - buffer.count))
        }
    }

    public func close() throws {}

    public var string: String { buffer.withLock { String(decoding: $0, as: UTF8.self) } }
}

public struct CommandResult: Sendable {
    public var exitCode: Int32
    public var output: String
    public var succeeded: Bool { exitCode == 0 }

    public init(exitCode: Int32, output: String) {
        self.exitCode = exitCode
        self.output = output
    }
}

func withTimeout<T: Sendable>(_ seconds: Double, _ what: String, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw RuntimeError.timeout(what)
        }
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}

/// Copy-on-write clone (APFS), falling back to a full copy on other file systems.
func cloneFile(from source: URL, to destination: URL) throws {
    try? FileManager.default.removeItem(at: destination)
    if clonefile(source.path, destination.path, 0) != 0 {
        try FileManager.default.copyItem(at: source, to: destination)
    }
}
