import EvaCore
import EvaRuntime
import Foundation
import Observation

/// Eva's own Linux computer, as the app sees it: whether it exists yet and whether it runs.
/// Eva lives in it, so it runs whenever the app is open, and shuts down when Eva quits.
@MainActor
@Observable
final class ComputerService {
    enum Status: Equatable {
        /// This copy of Eva has no kernel or guest files.
        case unavailable(String)
        /// The base computer hasn't been built yet.
        case notSetUp
        case settingUp(String)
        case stopped
        case starting(String)
        case running
        case failed(String)

        var label: String {
            switch self {
            case .unavailable: "Unavailable"
            case .notSetUp: "Not set up"
            case .settingUp(let step), .starting(let step): step
            case .stopped: "Sleeping"
            case .running: "Running"
            case .failed(let message): message
            }
        }

        var isBusy: Bool {
            switch self {
            case .settingUp, .starting: true
            default: false
            }
        }
    }

    private(set) var status: Status
    /// The computer's size; a change applies on its next start.
    var cpus: Int {
        didSet { UserDefaults.standard.set(cpus, forKey: "computerCPUs") }
    }
    var memoryGB: Int {
        didSet { UserDefaults.standard.set(memoryGB, forKey: "computerMemoryGB") }
    }
    /// Eva's computer has a network card and may reach the internet. Off by default: nothing
    /// in it can send anything anywhere. A change applies on its next start.
    var internet: Bool {
        didSet { UserDefaults.standard.set(internet, forKey: "computerInternet") }
    }
    /// What the running computer was started with.
    private(set) var runningWithInternet = false
    /// The setup script's last lines, for developer mode.
    private(set) var setupLog: [String] = []

    @ObservationIgnored private(set) var computer: EvaComputer?

    init() {
        cpus = UserDefaults.standard.object(forKey: "computerCPUs") as? Int ?? 2
        memoryGB = UserDefaults.standard.object(forKey: "computerMemoryGB") as? Int ?? 2
        internet = UserDefaults.standard.bool(forKey: "computerInternet")
        if let assets = try? RuntimeAssets.locate() {
            computer = EvaComputer(runtime: EvaRuntime(assets: assets))
            status = EvaRuntime.isBuilt ? .stopped : .notSetUp
        } else {
            computer = nil
            status = .unavailable("This copy of Eva doesn't include her computer.")
        }
    }

    func ensureRunning() async throws {
        guard let computer else { throw RuntimeError.notPrepared }
        if status == .running { return }
        let building = !EvaRuntime.isBuilt
        status = building ? .settingUp("Setting up Eva's computer…") : .starting("Starting…")
        do {
            let online = internet
            try await computer.ensureRunning(cpus: cpus, memoryMB: memoryGB * 1024, internet: online) { [weak self] update in
                Task { @MainActor in self?.progress(update, building: building) }
            }
            runningWithInternet = online
            status = .running
        } catch {
            status = .failed(error.localizedDescription)
            throw error
        }
    }

    private func progress(_ update: RuntimeProgress, building: Bool) {
        if update.isLog {
            setupLog.append(update.message)
            if setupLog.count > 200 { setupLog.removeFirst(setupLog.count - 200) }
        } else if status != .running {
            status = building ? .settingUp(update.message) : .starting(update.message)
        }
    }

    func stop() async {
        guard let computer else { return }
        await computer.stop()
        if status == .running || status.isBusy { status = .stopped }
    }

    func restart() async {
        await stop()
        try? await ensureRunning()
    }

    /// A fresh computer from the base: what Eva saved or installed in it is erased; her memory,
    /// on its own disk, is kept.
    func reset() async {
        await stop()
        EvaRuntime.resetComputer()
        status = EvaRuntime.isBuilt ? .stopped : .notSetUp
    }

    /// Deletes the computer and everything it downloaded, to free the space. Eva sets it up
    /// again if it's switched back on.
    func remove() async {
        await stop()
        EvaRuntime.removeEverything()
        setupLog.removeAll()
        // A fresh runtime: the old one remembers images that are gone now.
        if let assets = try? RuntimeAssets.locate() {
            computer = EvaComputer(runtime: EvaRuntime(assets: assets))
            status = .notSetUp
        }
    }
}
