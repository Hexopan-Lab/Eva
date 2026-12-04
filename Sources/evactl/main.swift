import EvaBridge
import EvaCore
import EvaRuntime
import Foundation

/// Developer CLI for Eva's computer, driving the same runtime as the app.
/// Uses the app's data folder unless `EVA_HOME` is set; quit Eva first, since only one
/// program may run the computer at a time.
@main
struct EvaCtl {
    static func main() async {
        var arguments = Array(CommandLine.arguments.dropFirst())
        let cpus = option("--cpus", in: &arguments) ?? 2
        let memoryMB = (option("--memory", in: &arguments) ?? 2) * 1024
        do {
            switch arguments.first {
            case "prepare":
                try await computer().ensureRunning(cpus: cpus, memoryMB: memoryMB, progress: report)
                print("Eva's computer is ready.")
            case "remove":
                EvaRuntime.removeEverything()
                print("Removed Eva's computer and its Linux download.")
            case "run" where arguments.count >= 2:
                let computer = try await computer()
                try await computer.ensureRunning(cpus: cpus, memoryMB: memoryMB, progress: report)
                let result = try await computer.run(arguments.dropFirst().joined(separator: " "))
                print(result.output, terminator: result.output.hasSuffix("\n") ? "" : "\n")
                await computer.stop()
                exit(result.exitCode)
            case "probe":
                try await probe()
            case "ask" where arguments.count >= 2:
                try await ask(arguments.dropFirst().joined(separator: " "), cpus: cpus, memoryMB: memoryMB)
            default:
                print("""
                    usage: evactl prepare          build (first time) and boot Eva's computer
                           evactl run '<command>'  run a command as the user eva
                           evactl probe            check the isolation: internet yes, the Mac and home network no
                           evactl remove           delete the computer and its Linux download
                           evactl ask '<message>'  boot Eva and ask her something; the model is the llama.cpp
                                                   server at $EVA_LLAMA (e.g. http://127.0.0.1:8080, key in $EVA_LLAMA_KEY)
                    options: --cpus N --memory GB  the computer's size (default 2 and 2)
                    """)
            }
        } catch {
            FileHandle.standardError.write(Data("evactl: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    /// Boots Eva in her computer, with the model bridge pointed at a llama.cpp server, and
    /// prints her answer as it streams.
    static func ask(_ text: String, cpus: Int, memoryMB: Int) async throws {
        guard let llama = ProcessInfo.processInfo.environment["EVA_LLAMA"].flatMap(URL.init(string:)) else {
            throw BrokerError("Set EVA_LLAMA to a running llama.cpp server, e.g. http://127.0.0.1:8080")
        }
        let broker = ModelBroker(delegate: LlamaOnly(url: llama, key: ProcessInfo.processInfo.environment["EVA_LLAMA_KEY"]))
        try await broker.start()
        let computer = try await computer()
        try await computer.ensureRunning(cpus: cpus, memoryMB: memoryMB, progress: report)
        let agent = AgentClient()
        let started = Date()
        while await !agent.health() {
            guard Date().timeIntervalSince(started) < 30 else {
                throw BrokerError("Eva didn't answer in 30 seconds: \(await computer.agentOutput)")
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        print(String(format: "==> Eva is up after %.1fs", Date().timeIntervalSince(started)))
        for try await event in agent.ask("evactl-\(EvaID.short())", text: text, attachments: [], brain: nil) {
            switch event {
            case .text(let piece): print(piece, terminator: "")
            case .using(let tool, _): print("\n[\(tool)]")
            case .did(let activity): print("[\(activity.summary)]")
            case .notice(let message): print("\n[notice] \(message.text)")
            case .done: print()
            default: break
            }
        }
        await computer.stop()
        await broker.stop()
    }

    /// The model bridge for `evactl ask`: one llama.cpp server, Gemma-sized limits.
    struct LlamaOnly: ModelBrokerDelegate {
        let url: URL
        let key: String?

        func brokerBrain(_ value: String?) async throws -> BrainInfo {
            BrainInfo(name: "Eva", model: LocalModel.builtIn.id, dialect: "openai", base: "/local/llama/v1", maxTokens: 4096, limitOutput: true,
                      temperature: 0.3, includeUsage: true, usesTools: true, historyCharacters: 40_000)
        }

        func brokerUpstream(_ route: String) async throws -> BrokerUpstream {
            guard route.hasPrefix("local") else { throw BrokerError("Only the local model is set up in evactl.") }
            return BrokerUpstream(url: url, key: key)
        }
    }

    /// Takes `--name value` out of the arguments.
    static func option(_ name: String, in arguments: inout [String]) -> Int? {
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count, let value = Int(arguments[index + 1]) else { return nil }
        arguments.removeSubrange(index...(index + 1))
        return value
    }

    static func computer() async throws -> EvaComputer {
        EvaComputer(runtime: EvaRuntime(assets: try RuntimeAssets.locate()))
    }

    @Sendable static func report(_ progress: RuntimeProgress) {
        print(progress.isLog ? "  \(progress.message)" : "==> \(progress.message)")
    }

    /// Each check passes when the outcome matches: the internet must answer, the Mac and the
    /// local network must not, and Eva's commands must have no root.
    static func probe() async throws {
        let computer = try await computer()
        try await computer.ensureRunning(progress: report)
        let checks: [(String, String, Bool)] = [
            ("internet (https)", "curl -sS -m 10 -o /dev/null -w '%{http_code}' https://example.com", true),
            ("the Mac (gateway)", "curl -sS -m 5 http://$(ip route | awk '/default/ {print $3}'):22 -o /dev/null", false),
            ("home network", "curl -sS -m 5 http://192.168.1.1 -o /dev/null", false),
            ("root powers", "id -u | grep -qx 0", false),
            ("firewall changes", "iptables -F 2>&1", false),
        ]
        var failed = 0
        for (name, command, shouldWork) in checks {
            let result = try await computer.run(command, timeout: 20)
            let ok = result.succeeded == shouldWork
            if !ok { failed += 1 }
            print("\(ok ? "✓" : "✗") \(name): \(result.succeeded ? "reachable/allowed" : "blocked") \(ok ? "" : "— " + result.output.prefix(200))")
        }
        await computer.stop()
        exit(failed == 0 ? 0 : 1)
    }
}
