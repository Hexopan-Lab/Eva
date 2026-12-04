import Foundation

/// Where Eva keeps its data on the Mac: conversations, downloaded models and keys, all in one folder.
public enum EvaPaths {
    /// `~/Library/Application Support/Eva`, or `$EVA_HOME` when set (used by tests).
    public static let root: URL = {
        if let override = ProcessInfo.processInfo.environment["EVA_HOME"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Eva", isDirectory: true)
    }()

    /// Conversations. A new file: the database of the earlier, bot-based Eva is left alone.
    public static var database: URL { root.appendingPathComponent("assistant.sqlite") }

    /// Models downloaded for the brain on this Mac, one GGUF file each.
    public static var models: URL { root.appendingPathComponent("models", isDirectory: true) }

    public static func model(_ file: String) -> URL {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("models/\(file)"),
            FileManager.default.fileExists(atPath: bundled.path)
        {
            return bundled
        }
        let cached = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".cache/models/\(file)")
        if FileManager.default.fileExists(atPath: cached.path) {
            return cached
        }
        return models.appendingPathComponent(file)
    }

    /// A download in progress; renamed to the model's file once it is complete and verified.
    public static func partialModel(_ file: String) -> URL { models.appendingPathComponent(file + ".part") }

    /// What the local model server printed, for when a model fails to load.
    public static var engineLog: URL { root.appendingPathComponent("engine.log") }

    /// Containerization's image store, init filesystem and per-VM scratch space.
    public static var runtime: URL { root.appendingPathComponent("runtime", isDirectory: true) }

    /// The prepared Linux disk Eva's computer is cloned from.
    public static var baseImageDir: URL { runtime.appendingPathComponent("base", isDirectory: true) }

    /// Eva's computer: its disk, the read-only copy of the base used on each boot, its console log.
    public static var computer: URL { root.appendingPathComponent("computer", isDirectory: true) }
    public static var computerDisk: URL { computer.appendingPathComponent("disk.ext4") }
    public static var computerTrustedBase: URL { computer.appendingPathComponent("base.ext4") }
    public static var computerLog: URL { computer.appendingPathComponent("vm.log") }
    /// Eva's memory (chats, to-dos, calendar, notes) on a disk of its own, so resetting her
    /// computer keeps it.
    public static var computerData: URL { computer.appendingPathComponent("data.ext4") }
    /// The last notification Eva's computer sent that the Mac has shown. Goes with her memory.
    public static var computerNotified: URL { computer.appendingPathComponent("notified") }
    /// Written once the Mac's earlier chats and to-dos were given to Eva's computer.
    public static var movedToComputer: URL { root.appendingPathComponent("moved-to-eva") }

    /// The two sockets between the Mac and Eva's computer. Unix sockets need short paths
    /// (macOS caps them at 104 bytes), so a data folder that's too deep uses `/tmp/eva-<uid>`.
    public static var modelSocket: URL { socketDir.appendingPathComponent("m.sock") }
    public static var agentSocket: URL { socketDir.appendingPathComponent("a.sock") }

    static var socketDir: URL {
        let preferred = root.appendingPathComponent("s", isDirectory: true)
        if preferred.path.utf8.count + 8 < 100 { return preferred }
        return URL(fileURLWithPath: "/tmp/eva-\(getuid())", isDirectory: true)
    }

    public static func ensureDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
}

/// Fixed paths inside Eva's computer. `Resources/Guest/base-setup.sh` uses the same values.
public enum GuestLayout {
    public static let user = "eva"
    public static let uid: UInt32 = 1000
    public static let home = "/home/eva"
    /// Where Eva keeps what she makes, and where her commands start.
    public static let files = "/home/eva/files"
    /// A pristine, read-only copy of the base computer, attached fresh on every boot.
    /// The firewall runs from here, so nothing changed on the computer's own disk can touch it.
    public static let trustedRoot = "/run/eva/base"
    /// Statically linked, so it runs without any library from the computer's own disk.
    public static let trustedBusybox = "/run/eva/base/usr/bin/busybox"
    /// Eva's brain, copied in on every boot so it always matches the app.
    public static let agentScript = "/usr/local/lib/eva/eva-agent"
    /// Her memory: the data disk, readable only by root (her brain), not by her commands.
    public static let dataDir = "/var/lib/eva"
    /// The model server on the Mac, relayed in.
    public static let modelSocket = "/run/eva/model.sock"
    /// Eva's own API, relayed out to the app.
    public static let agentSocket = "/run/eva/agent.sock"
}
