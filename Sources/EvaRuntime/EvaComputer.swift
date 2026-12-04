import Containerization
import ContainerizationExtras
import ContainerizationOCI
import ContainerizationOS
import EvaCore
import Foundation
import SystemPackage

/// Eva's own Linux computer: a lightweight VM with its own kernel, disk and network. Eva
/// herself (her brain and her memory) lives in it. No Mac folder is shared into it; its only
/// links to the Mac are two sockets: the model server relayed in, and Eva's own API relayed
/// out to the app. Its firewall lets it reach the internet and blocks the Mac, the home
/// network and IPv6.
public actor EvaComputer {
    public enum State: Sendable, Equatable {
        case stopped
        case starting(String)
        case running
        case failed(String)
    }

    public nonisolated let states: AsyncStream<State>
    private nonisolated let continuation: AsyncStream<State>.Continuation

    private let runtime: EvaRuntime
    private var manager: ContainerManager?
    private var container: LinuxContainer?
    private var network: VmnetNetwork?
    private var starting: Task<Void, Error>?
    private var agent: LinuxProcess?
    private var agentLog: LineWriter?
    private var agentRestarts: [Date] = []
    private var stopping = false
    public private(set) var state: State = .stopped

    static let containerId = "eva-computer"

    public init(runtime: EvaRuntime) {
        self.runtime = runtime
        (states, continuation) = AsyncStream.makeStream(of: State.self, bufferingPolicy: .bufferingNewest(20))
    }

    deinit { continuation.finish() }

    /// Root inside the computer, minus every power that reaches beyond it: no firewall or
    /// routing changes (NET_ADMIN), no raw packets (NET_RAW), no mounts (SYS_ADMIN), no kernel
    /// modules, raw devices, tracing or clock changes. Only the developer terminal gets it;
    /// Eva's own commands run as the user `eva` with no powers at all.
    static let rootPowers = LinuxCapabilities(capabilities: [
        .chown, .dacOverride, .fowner, .fsetid, .kill, .setgid, .setuid, .setpcap, .setfcap,
        .netBindService, .sysChroot, .auditWrite, .sysNice, .sysResource, .ipcLock,
    ])

    // MARK: Lifecycle

    /// Boots the computer if it isn't running, preparing the sandbox (and on first use
    /// building the base computer) first. Concurrent callers share one boot.
    ///
    /// Without `internet` the computer gets no network card at all: nothing in it can reach
    /// anything but the two sockets to the app.
    public func ensureRunning(cpus: Int = 2, memoryMB: Int = 2048, internet: Bool = true, progress: @escaping @Sendable (RuntimeProgress) -> Void = { _ in }) async throws {
        if container != nil, state == .running { return }
        if let starting { return try await starting.value }
        let task = Task { try await self.boot(cpus: max(1, cpus), memory: UInt64(max(512, memoryMB)).mib(), internet: internet, progress: progress) }
        starting = task
        defer { starting = nil }
        try await task.value
    }

    private func boot(cpus: Int, memory: UInt64, internet: Bool, progress: @escaping @Sendable (RuntimeProgress) -> Void) async throws {
        set(.starting(EvaRuntime.isBuilt ? "Starting Eva's computer…" : "Setting up Eva's computer…"))
        do {
            try await runtime.prepare { update in
                progress(update)
                if !update.isLog { self.continuation.yield(.starting(update.message)) }
            }
            set(.starting("Starting Eva's computer…"))
            let disk = try await runtime.ensureDisk()
            let dataDisk = try await runtime.ensureDataDisk()
            let trustedBase = try await runtime.trustedBase()
            try EvaPaths.ensureDirectory(EvaPaths.modelSocket.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: EvaPaths.agentSocket)
            stopping = false
            var (manager, image) = try await runtime.containerManager()
            let id = Self.containerId
            try? manager.delete(id)
            // Containerization keeps per-VM scratch files here; it must exist before create().
            try EvaPaths.ensureDirectory(EvaPaths.runtime.appendingPathComponent("containers/\(id)", isDirectory: true))

            var interface: (any Interface)?
            var dns = ""
            if internet {
                var network = try VmnetNetwork()
                interface = try network.createInterface(id, mtu: 1400)
                dns = network.ipv4Gateway.description
                self.network = network
            }

            let container = try await manager.create(
                id,
                image: image,
                rootfs: .block(format: "ext4", source: disk.path, destination: "/", runtimeOptions: ["vzDiskImageSynchronizationMode=fsync"]),
                networking: false,
                vm: VMResources(cpus: cpus, memoryInBytes: memory + VMResources.guestMemoryOverhead)
            ) { config in
                config.cpus = cpus
                config.memoryInBytes = memory
                config.hostname = "eva"
                if let interface {
                    config.interfaces = [interface]
                    config.dns = DNS(nameservers: [dns])
                }
                // The only links to the Mac: the model server in, Eva's own API out.
                config.sockets = [
                    UnixSocketConfiguration(
                        source: EvaPaths.modelSocket,
                        destination: URL(fileURLWithPath: GuestLayout.modelSocket),
                        permissions: FilePermissions(rawValue: 0o600),
                        direction: .into
                    ),
                    UnixSocketConfiguration(
                        source: URL(fileURLWithPath: GuestLayout.agentSocket),
                        destination: EvaPaths.agentSocket,
                        permissions: FilePermissions(rawValue: 0o600),
                        direction: .outOf
                    ),
                ]
                // Her memory, on its own disk.
                config.mounts.append(.block(
                    format: "ext4",
                    source: dataDisk.path,
                    destination: GuestLayout.dataDir,
                    options: [],
                    runtimeOptions: ["vzDiskImageSynchronizationMode=fsync"]
                ))
                // A pristine copy of the base computer, read-only, for the firewall step.
                config.mounts.append(.block(
                    format: "ext4",
                    source: trustedBase.path,
                    destination: GuestLayout.trustedRoot,
                    options: ["ro", "noload"]
                ))
                var hosts = Hosts.default
                hosts.entries.append(Hosts.Entry(ipAddress: "127.0.1.1", hostnames: ["eva"]))
                config.hosts = hosts
                // The idle first process comes from the read-only copy too, with no powers.
                config.process.arguments = [GuestLayout.trustedBusybox, "sleep", "infinity"]
                config.process.workingDirectory = "/"
                config.process.capabilities = LinuxCapabilities()
                config.process.noNewPrivileges = true
                config.useInit = true
                config.bootLog = BootLog.file(path: EvaPaths.computerLog, append: false)
            }
            self.manager = manager
            self.container = container
            try await container.create()
            try await container.start()
            // First, before any program from the computer's own disk runs.
            try await applyFirewall(in: container, dns: dns, internet: internet)
            try await startAgent(in: container)
            set(.running)
        } catch {
            await teardown()
            set(.failed(error.localizedDescription))
            throw error
        }
    }

    /// Shuts the computer down. Safe to call in any state.
    public func stop() async {
        stopping = true
        if let agent {
            try? await agent.kill(.term)
            _ = try? await withTimeout(5, "Eva saving her memory") { try await agent.wait() }
        }
        starting?.cancel()
        await teardown()
        set(.stopped)
    }

    private func teardown() async {
        if let container {
            _ = try? await withTimeout(15, "stopping the computer") { try await container.stop() }
        }
        try? manager?.delete(Self.containerId)
        try? network?.releaseInterface(Self.containerId)
        try? FileManager.default.removeItem(at: EvaPaths.computerTrustedBase)
        try? FileManager.default.removeItem(at: EvaPaths.agentSocket)
        container = nil
        network = nil
        agent = nil
    }

    private func set(_ newState: State) {
        state = newState
        continuation.yield(newState)
    }

    /// Sets the network rules with programs from the read-only base copy only, so nothing
    /// on the computer's own disk can replace them. The one step with network powers.
    private func applyFirewall(in container: LinuxContainer, dns: String, internet: Bool) async throws {
        let script = try String(contentsOf: runtime.assets.firewall, encoding: .utf8)
        let output = CaptureWriter()
        let process = try await container.exec("eva-firewall") { process in
            process.arguments = [GuestLayout.trustedBusybox, "chroot", GuestLayout.trustedRoot, "/bin/sh", "-c", script]
            process.environmentVariables = ["PATH=/usr/sbin:/usr/bin:/sbin:/bin", "EVA_INTERNET=\(internet ? 1 : 0)", "EVA_DNS=\(dns)"]
            process.workingDirectory = "/"
            process.capabilities = .allCapabilities
            process.stdout = output
            process.stderr = output
        }
        try await process.start()
        let status = try await withTimeout(60, "firewall") { try await process.wait() }
        try? await process.delete()
        guard status.exitCode == 0 else {
            throw RuntimeError.commandFailed(code: status.exitCode, output: "Eva's computer could not set up its firewall, so it was not started. \(output.string.suffix(300))")
        }
    }

    // MARK: Eva

    /// Starts Eva's brain, as root inside the computer but without network, mount or kernel
    /// powers. The commands she runs for the user drop to the user `eva`, so they can't touch
    /// her memory. If she stops on her own she's started again, at most five times in ten minutes.
    private func startAgent(in container: LinuxContainer) async throws {
        _ = try? await rootCommand(["/bin/sh", "-c", "mkdir -p /usr/local/lib/eva \(GuestLayout.dataDir) /run/eva && chmod 700 \(GuestLayout.dataDir) && rm -f \(GuestLayout.agentSocket)"], in: container)
        try await container.copyIn(from: runtime.assets.agent, to: URL(fileURLWithPath: GuestLayout.agentScript), mode: 0o755)
        let log = LineWriter(keepLast: 200)
        agentLog = log
        let process = try await container.exec("eva-agent-\(EvaID.short())") { process in
            process.arguments = ["/usr/bin/python3", "-u", GuestLayout.agentScript]
            process.environmentVariables = [
                "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
                "HOME=/root",
                "LANG=C.UTF-8",
                "EVA_DATA=\(GuestLayout.dataDir)",
                "EVA_MODEL_SOCKET=\(GuestLayout.modelSocket)",
                "EVA_AGENT_SOCKET=\(GuestLayout.agentSocket)",
                "EVA_USER=\(GuestLayout.user)",
                "EVA_FILES=\(GuestLayout.files)",
            ]
            process.workingDirectory = "/"
            process.capabilities = Self.rootPowers
            process.stdout = log
            process.stderr = log
        }
        try await process.start()
        agent = process
        Task { [weak self] in
            let status = try? await process.wait()
            await self?.agentEnded(process, code: status?.exitCode ?? -1)
        }
    }

    private func agentEnded(_ process: LinuxProcess, code: Int32) async {
        guard agent === process, !stopping, let container else { return }
        agent = nil
        let now = Date()
        agentRestarts = agentRestarts.filter { now.timeIntervalSince($0) < 600 } + [now]
        guard agentRestarts.count <= 5 else {
            set(.failed("Eva stopped (exit \(code)) and kept stopping. \(agentLog?.tail.suffix(300) ?? "")"))
            return
        }
        try? await Task.sleep(for: .seconds(1))
        try? await startAgent(in: container)
    }

    /// What Eva's brain printed last, for developer mode and error messages.
    public var agentOutput: String { agentLog?.tail ?? "" }

    private func rootCommand(_ arguments: [String], in container: LinuxContainer) async throws -> CommandResult {
        let output = CaptureWriter()
        let process = try await container.exec("eva-setup-\(EvaID.short())") { process in
            process.arguments = arguments
            process.environmentVariables = ["PATH=/usr/sbin:/usr/bin:/sbin:/bin"]
            process.workingDirectory = "/"
            process.capabilities = Self.rootPowers
            process.stdout = output
            process.stderr = output
        }
        try await process.start()
        let status = try await withTimeout(30, "setting up Eva") { try await process.wait() }
        try? await process.delete()
        return CommandResult(exitCode: status.exitCode, output: output.string)
    }

    // MARK: Work

    /// Runs a shell command as the user `eva`, with no powers, in `~/files`.
    public func run(_ command: String, timeout: Double = 120) async throws -> CommandResult {
        guard let container else { throw RuntimeError.notRunning }
        let output = CaptureWriter(limit: 256 * 1024)
        let process = try await container.exec("eva-cmd-\(EvaID.short())") { process in
            process.arguments = ["/bin/bash", "-lc", command]
            process.environmentVariables = Self.userEnvironment
            process.workingDirectory = GuestLayout.files
            process.user = User(uid: GuestLayout.uid, gid: GuestLayout.uid, username: GuestLayout.user)
            process.capabilities = LinuxCapabilities()
            process.noNewPrivileges = true
            process.stdout = output
            process.stderr = output
        }
        try await process.start()
        do {
            let status = try await withTimeout(timeout, "the command") { try await process.wait() }
            try? await process.delete()
            return CommandResult(exitCode: status.exitCode, output: output.string)
        } catch {
            try? await process.kill(.kill)
            try? await process.delete()
            return CommandResult(exitCode: 124, output: output.string + "\n[stopped after \(Int(timeout)) seconds]")
        }
    }

    /// Writes a file as the user `eva`. Relative paths are inside `~/files`.
    public func write(_ text: String, to path: String) async throws -> String {
        guard let container else { throw RuntimeError.notRunning }
        let input = ShellInput()
        let output = CaptureWriter()
        let process = try await container.exec("eva-write-\(EvaID.short())") { process in
            process.arguments = ["/bin/sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && cat > \"$1\" && realpath \"$1\"", "sh", path]
            process.environmentVariables = Self.userEnvironment
            process.workingDirectory = GuestLayout.files
            process.user = User(uid: GuestLayout.uid, gid: GuestLayout.uid, username: GuestLayout.user)
            process.capabilities = LinuxCapabilities()
            process.noNewPrivileges = true
            process.stdin = input
            process.stdout = output
            process.stderr = output
        }
        try await process.start()
        input.send(Data(text.utf8))
        input.finish()
        let status = try await withTimeout(30, "writing the file") { try await process.wait() }
        try? await process.delete()
        guard status.exitCode == 0 else { throw RuntimeError.commandFailed(code: status.exitCode, output: output.string) }
        return output.string.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Copies a file out of the computer onto the Mac, when the user asks to save it.
    public func copyOut(guestPath: String, to destination: URL) async throws {
        guard let container else { throw RuntimeError.notRunning }
        try await container.copyOut(from: URL(fileURLWithPath: guestPath), to: destination)
    }

    /// An interactive root shell for developer mode, with the same limits as the computer's
    /// own root: no firewall, mount or kernel changes. `output` receives everything it prints.
    public func openShell(columns: Int, rows: Int, output: @escaping @Sendable (Data) -> Void) async throws -> ComputerShell {
        guard let container else { throw RuntimeError.notRunning }
        let input = ShellInput()
        let process = try await container.exec("eva-shell-\(EvaID.short())") { process in
            process.arguments = ["/bin/bash", "-l"]
            process.environmentVariables = [
                "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
                "HOME=/root",
                "LANG=C.UTF-8",
                "TERM=xterm-256color",
                "COLORTERM=truecolor",
            ]
            process.workingDirectory = GuestLayout.files
            process.capabilities = Self.rootPowers
            process.terminal = true
            process.stdin = input
            process.stdout = CallbackWriter(output)
        }
        try await process.start()
        let shell = ComputerShell(process: process, input: input)
        try? await shell.resize(columns: columns, rows: rows)
        return shell
    }

    public func statistics() async throws -> ContainerStatistics {
        guard let container else { throw RuntimeError.notRunning }
        return try await container.statistics()
    }

    private static let userEnvironment = [
        "PATH=\(GuestLayout.home)/.local/bin:/usr/local/bin:/usr/bin:/bin",
        "HOME=\(GuestLayout.home)",
        "USER=\(GuestLayout.user)",
        "LANG=C.UTF-8",
        "PIP_BREAK_SYSTEM_PACKAGES=1",
        "NO_COLOR=1",
        "TERM=dumb",
    ]
}

/// A shell running inside Eva's computer. Close it when its window closes.
public final class ComputerShell: Sendable {
    private let process: LinuxProcess
    private let input: ShellInput

    init(process: LinuxProcess, input: ShellInput) {
        self.process = process
        self.input = input
    }

    /// Keystrokes and pasted text.
    public func send(_ data: Data) {
        input.send(data)
    }

    public func resize(columns: Int, rows: Int) async throws {
        guard columns > 0, rows > 0 else { return }
        try await process.resize(to: Terminal.Size(width: UInt16(min(columns, 1000)), height: UInt16(min(rows, 1000))))
    }

    /// Waits until the shell exits and returns its exit code.
    public func wait() async -> Int32 {
        let status = try? await process.wait()
        try? await process.delete()
        input.finish()
        return status?.exitCode ?? -1
    }

    /// Ends the shell and everything still running in it.
    public func close() async {
        input.finish()
        try? await process.kill(.kill)
    }
}

/// Feeds a process's standard input.
final class ShellInput: ReaderStream, Sendable {
    private let data: AsyncStream<Data>
    private let continuation: AsyncStream<Data>.Continuation

    init() {
        (data, continuation) = AsyncStream.makeStream(of: Data.self)
    }

    func send(_ bytes: Data) { continuation.yield(bytes) }
    func finish() { continuation.finish() }
    func stream() -> AsyncStream<Data> { data }
}

/// Passes a process's output straight on, as it arrives.
final class CallbackWriter: Writer, Sendable {
    private let onData: @Sendable (Data) -> Void
    init(_ onData: @escaping @Sendable (Data) -> Void) { self.onData = onData }
    func write(_ data: Data) throws { onData(data) }
    func close() throws {}
}
