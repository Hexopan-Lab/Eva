import Containerization
import ContainerizationEXT4
import ContainerizationExtras
import ContainerizationOCI
import ContainerizationOS
import EvaCore
import Foundation
import Logging
import SystemPackage

public struct RuntimeProgress: Sendable {
    public var message: String
    /// A raw log line from the setup script rather than a status message.
    public var isLog: Bool

    public init(_ message: String, isLog: Bool = false) {
        self.message = message
        self.isLog = isLog
    }
}

/// Owns Apple's Containerization machinery for the whole app: the Linux kernel, the VM init
/// filesystem, the image store and the base computer. Nothing here is a background service —
/// it all lives and dies with Eva's process.
public actor EvaRuntime {
    public static let initfsReference = "ghcr.io/apple/containerization/vminit:0.48.0"
    public static let baseImageReference = "docker.io/library/debian:trixie-slim"
    public static let baseVersion = "eva-computer-1"
    /// Capacity of the computer's disk. Sparse: only used space takes room on the Mac.
    public static let diskCapacity: UInt64 = 64.gib()

    public let assets: RuntimeAssets
    private var imageStore: ImageStore?
    private var manager: ContainerManager?
    private var baseImage: Containerization.Image?
    private let log = Logger(label: "eva.runtime")

    public init(assets: RuntimeAssets) {
        self.assets = assets
    }

    public static var baseDisk: URL {
        EvaPaths.baseImageDir.appendingPathComponent("\(baseVersion).ext4")
    }

    /// The base computer has been built: booting is quick from here on.
    public static var isBuilt: Bool {
        FileManager.default.fileExists(atPath: baseDisk.path)
    }

    /// Makes sure the kernel, init image and base computer exist. When bundled with `runtime.aar`,
    /// first run unpacks the pre-built Linux VM locally without any internet downloads.
    public func prepare(progress: @escaping @Sendable (RuntimeProgress) -> Void = { _ in }) async throws {
        try EvaPaths.ensureDirectory(EvaPaths.runtime)
        removeStaleContainers()

        let initPath = EvaPaths.runtime.appendingPathComponent("initfs.ext4")
        let statePath = EvaPaths.runtime.appendingPathComponent("state.json")
        if (!Self.isBuilt || !FileManager.default.fileExists(atPath: initPath.path) || !FileManager.default.fileExists(atPath: statePath.path)),
           let archive = RuntimeAssets.bundledRuntimeArchive {
            progress(RuntimeProgress("Unpacking built-in Linux computer…"))
            try Self.unpackBundledRuntime(from: archive, to: EvaPaths.runtime)
            imageStore = nil
            manager = nil
            baseImage = nil
        }

        if manager == nil {
            progress(RuntimeProgress("Initializing sandbox engine…"))
            let store = try ImageStore(path: EvaPaths.runtime)
            imageStore = store
            if FileManager.default.fileExists(atPath: initPath.path) {
                let initfs = Mount.block(format: "ext4", source: initPath.path, destination: "/", options: ["ro"])
                manager = try ContainerManager(
                    kernel: Kernel(path: assets.kernel, platform: .linuxArm),
                    initfs: initfs,
                    imageStore: store,
                    logger: log
                )
            } else {
                if (try? await store.get(reference: Self.initfsReference, pull: false)) == nil {
                    progress(RuntimeProgress("Downloading sandbox runtime…"))
                    _ = try await store.pull(reference: Self.initfsReference, platform: .current, progress: Self.pullProgress("Downloading sandbox runtime", progress))
                }
                _ = try await store.getInitImage(reference: Self.initfsReference)
                manager = try await ContainerManager(
                    kernel: Kernel(path: assets.kernel, platform: .linuxArm),
                    initfsReference: Self.initfsReference,
                    imageStore: store,
                    logger: log
                )
            }
        }
        if baseImage == nil {
            if let existing = try? await imageStore!.get(reference: Self.baseImageReference, pull: false) {
                baseImage = existing
            } else {
                progress(RuntimeProgress("Downloading Debian Linux (arm64)…"))
                baseImage = try await imageStore!.pull(reference: Self.baseImageReference, platform: .current, progress: Self.pullProgress("Downloading Debian Linux", progress))
            }
        }
        if !Self.isBuilt {
            try await buildBaseDisk(progress: progress)
        }
        progress(RuntimeProgress("Booting Eva's computer…"))
    }

    private static func unpackBundledRuntime(from archive: URL, to destination: URL) throws {
        try? FileManager.default.removeItem(at: destination)
        try EvaPaths.ensureDirectory(destination)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/aa")
        process.arguments = ["extract", "-enable-holes", "-i", archive.path, "-d", destination.path]
        process.standardInput = FileHandle.nullDevice
        let err = Pipe()
        process.standardError = err
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let output = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw RuntimeError.commandFailed(code: process.terminationStatus, output: "Failed to unpack bundled Linux runtime: \(output)")
        }
    }

    private static func pullProgress(_ label: String, _ report: @escaping @Sendable (RuntimeProgress) -> Void) -> ProgressHandler {
        let tracker = PullTracker()
        return { events in
            if let text = await tracker.update(label: label, events: events) {
                report(RuntimeProgress(text))
            }
        }
    }

    func containerManager() throws -> (ContainerManager, Containerization.Image) {
        guard let manager, let baseImage else { throw RuntimeError.notPrepared }
        return (manager, baseImage)
    }

    // MARK: Base computer

    private func buildBaseDisk(progress: @escaping @Sendable (RuntimeProgress) -> Void) async throws {
        guard var manager, let baseImage else { throw RuntimeError.notPrepared }
        progress(RuntimeProgress("Setting up Eva's computer (one time, a couple of minutes)…"))

        let id = "eva-base-build"
        try? manager.delete(id)
        let root = EvaPaths.runtime.appendingPathComponent("containers/\(id)", isDirectory: true)
        try EvaPaths.ensureDirectory(root)
        // A journaled filesystem, so the computer survives being switched off abruptly
        // (Eva crashing, a forced quit, a power cut) without damage.
        let unpacker = EXT4Unpacker(capacityInBytes: Self.diskCapacity, journal: EXT4.JournalConfig(size: 128.mib(), defaultMode: .ordered))
        let unpacked = try await unpacker.unpack(baseImage, for: .current, at: root.appendingPathComponent("rootfs.ext4"))
        let rootfs = Mount.block(format: "ext4", source: unpacked.source, destination: "/", runtimeOptions: ["vzDiskImageSynchronizationMode=fsync"])
        var network = try VmnetNetwork()
        let interface = try network.createInterface(id, mtu: 1400)
        let dns = network.ipv4Gateway.description
        defer { try? network.releaseInterface(id) }

        let container = try await manager.create(
            id,
            image: baseImage,
            rootfs: rootfs,
            networking: false,
            vm: VMResources(cpus: 4, memoryInBytes: 4096.mib())
        ) { config in
            config.cpus = 4
            config.memoryInBytes = 4096.mib()
            config.hostname = "eva-base"
            if let interface { config.interfaces = [interface] }
            config.dns = DNS(nameservers: [dns])
            config.process.arguments = ["/bin/sleep", "infinity"]
            config.process.workingDirectory = "/"
            config.process.capabilities = .allCapabilities
            config.useInit = true
        }

        let output = LineWriter(keepLast: 60) { line in progress(RuntimeProgress(line, isLog: true)) }
        do {
            try await container.create()
            try await container.start()
            try await container.copyIn(from: assets.baseSetup, to: URL(fileURLWithPath: "/tmp/base-setup.sh"), mode: 0o755)
            let setup = try await container.exec("base-setup") { process in
                process.arguments = ["/bin/sh", "/tmp/base-setup.sh"]
                process.environmentVariables = [
                    "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
                    "HOME=/root",
                    "DEBIAN_FRONTEND=noninteractive",
                ]
                process.workingDirectory = "/"
                process.capabilities = .allCapabilities
                process.stdout = output
                process.stderr = output
            }
            try await setup.start()
            let status = try await setup.wait()
            try? await setup.delete()
            guard status.exitCode == 0 else {
                throw RuntimeError.baseSetupFailed(code: status.exitCode, tail: output.tail)
            }
            try await container.stop()
        } catch {
            try? await container.stop()
            try? manager.delete(id)
            throw error
        }

        let built = EvaPaths.runtime.appendingPathComponent("containers/\(id)/rootfs.ext4")
        try EvaPaths.ensureDirectory(EvaPaths.baseImageDir)
        let partial = Self.baseDisk.appendingPathExtension("partial")
        try? FileManager.default.removeItem(at: partial)
        try FileManager.default.moveItem(at: built, to: partial)
        try FileManager.default.moveItem(at: partial, to: Self.baseDisk)
        try? manager.delete(id)
        self.manager = manager
        // Older bases of this computer are no longer needed; Eva's computer keeps its own disk.
        // Bases from the earlier, bot-based Eva (eva-base-*) are left alone.
        if let old = try? FileManager.default.contentsOfDirectory(at: EvaPaths.baseImageDir, includingPropertiesForKeys: nil) {
            // Compare names: the same file can be spelled /tmp/… or /private/tmp/….
            for file in old where file.lastPathComponent.hasPrefix("eva-computer-") && file.pathExtension == "ext4" && file.lastPathComponent != Self.baseDisk.lastPathComponent {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    // MARK: Disks

    /// Eva's computer disk, cloned from the base computer the first time.
    func ensureDisk() throws -> URL {
        let disk = EvaPaths.computerDisk
        if FileManager.default.fileExists(atPath: disk.path) { return disk }
        guard Self.isBuilt else { throw RuntimeError.notPrepared }
        try EvaPaths.ensureDirectory(EvaPaths.computer)
        try cloneFile(from: Self.baseDisk, to: disk)
        return disk
    }

    /// A fresh copy-on-write copy of the base computer for one boot (instant, takes no space).
    /// It is attached read-only, so it is pristine whatever happened on the computer's own disk.
    func trustedBase() throws -> URL {
        guard Self.isBuilt else { throw RuntimeError.notPrepared }
        try EvaPaths.ensureDirectory(EvaPaths.computer)
        try cloneFile(from: Self.baseDisk, to: EvaPaths.computerTrustedBase)
        return EvaPaths.computerTrustedBase
    }

    /// Erases Eva's computer: the next start makes a fresh one from the base. Her memory, on
    /// its own disk, is kept. Must be stopped.
    public static func resetComputer() {
        try? FileManager.default.removeItem(at: EvaPaths.computerDisk)
    }

    /// The disk for Eva's memory, made empty the first time. Sparse: it takes only what she stores.
    func ensureDataDisk() throws -> URL {
        let disk = EvaPaths.computerData
        if FileManager.default.fileExists(atPath: disk.path) { return disk }
        try EvaPaths.ensureDirectory(EvaPaths.computer)
        let formatter = try EXT4.Formatter(FilePath(disk.path), minDiskSize: 16.gib(), journal: EXT4.JournalConfig(size: 32.mib(), defaultMode: .ordered))
        try formatter.close()
        return disk
    }

    /// Throws away the base computer so the next `prepare` builds it again.
    public static func resetBase() {
        try? FileManager.default.removeItem(at: baseDisk)
    }

    public static var diskUsageBytes: Int64 {
        allocatedBytes(EvaPaths.computerDisk)
    }

    /// Everything the computer takes on the Mac: its disk, the base it's cloned from, and
    /// the downloaded Linux images.
    public static var totalBytes: Int64 {
        diskUsageBytes + folderBytes(EvaPaths.runtime)
    }

    /// Deletes the computer, its base and the downloaded Linux images. Using it again sets
    /// it up from scratch. Must be stopped.
    public static func removeEverything() {
        try? FileManager.default.removeItem(at: EvaPaths.computer)
        try? FileManager.default.removeItem(at: EvaPaths.runtime)
    }

    private static func allocatedBytes(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
    }

    private static func folderBytes(_ url: URL) -> Int64 {
        guard let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in files { total += allocatedBytes(file) }
        return total
    }

    /// Containers live only while Eva runs; anything left from a crash is debris.
    private func removeStaleContainers() {
        let containers = EvaPaths.runtime.appendingPathComponent("containers", isDirectory: true)
        guard let entries = try? FileManager.default.contentsOfDirectory(at: containers, includingPropertiesForKeys: nil) else { return }
        for entry in entries where entry.lastPathComponent.hasPrefix("eva-") {
            try? FileManager.default.removeItem(at: entry)
        }
    }
}

private actor PullTracker {
    private var downloaded: Int64 = 0
    private var total: Int64 = 0
    private var lastUpdate = Date.distantPast

    func update(label: String, events: [ProgressEvent]) -> String? {
        for event in events {
            switch event {
            case .addSize(let bytes): downloaded += bytes
            case .addTotalSize(let bytes): total += bytes
            default: break
            }
        }
        let now = Date()
        guard now.timeIntervalSince(lastUpdate) >= 0.25 else { return nil }
        lastUpdate = now
        let mb = Double(downloaded) / 1_048_576
        if total > 0 {
            let totalMB = Double(total) / 1_048_576
            return String(format: "%@… %.1f / %.1f MB", label, min(mb, totalMB), totalMB)
        }
        return String(format: "%@… %.1f MB", label, mb)
    }
}
