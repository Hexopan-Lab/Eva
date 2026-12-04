import EvaCore
import Foundation

/// Only one Eva may use the data folder at a time: two would boot the same bot computers
/// and write the same database. Held for as long as Eva runs; the system frees it on exit.
enum InstanceLock {
    nonisolated(unsafe) private static var descriptor: Int32 = -1

    /// True when this process holds (or has just taken) the lock.
    static func acquire() -> Bool {
        if descriptor >= 0 { return true }
        try? EvaPaths.ensureDirectory(EvaPaths.root)
        let fd = open(EvaPaths.root.appendingPathComponent(".eva.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return true }  // No lock file possible: don't stop Eva over it.
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            return false
        }
        descriptor = fd
        return true
    }
}
