import AppKit
import SwiftUI

@main
struct EvaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        let model = delegate.model
        Window("Eva", id: "main") {
            ThemedRoot { MainView() }
                .environment(model)
                .preferredColorScheme(model.appearance.colorScheme)
                .background(DisableFullScreen())
                .task { await model.launch() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
        .defaultSize(width: 1240, height: 820)
        .windowResizability(.contentMinSize)
        .commands { EvaCommands(model: model) }

        // Developer mode: a root shell in Eva's computer.
        Window("Eva's computer — Terminal", id: "terminal") {
            ThemedRoot { TerminalWindow() }
                .environment(model)
                .preferredColorScheme(model.appearance.colorScheme)
        }
        .restorationBehavior(.disabled)
        .defaultSize(width: 860, height: 520)

        MenuBarExtra {
            MenuBarMenu().environment(model)
        } label: {
            MenuBarFace(active: model.brainReady, attention: model.mood.isBusy)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    private var notch: NotchController?
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard InstanceLock.acquire() else {
            // Another Eva already runs: bring it forward instead.
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "app.eva.mac")
            others.first { $0 != NSRunningApplication.current }?.activate()
            NSApp.terminate(nil)
            return
        }
        NSWindow.allowsAutomaticWindowTabbing = false
        WindowSnapshot.makeContent = { [model] in
            if ProcessInfo.processInfo.environment["EVA_DEV_OPEN"] == "settings" {
                return NSHostingView(rootView: ThemedRoot { SettingsView() }.environment(model).preferredColorScheme(model.appearance.colorScheme))
            }
            return NSHostingView(rootView: ThemedRoot { MainView() }.environment(model).preferredColorScheme(model.appearance.colorScheme))
        }
        WindowSnapshot.startIfRequested()
        let notch = NotchController(model: model)
        self.notch = notch
        if ProcessInfo.processInfo.environment["EVA_DEV_OPEN"] == "notch" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                notch.open()
            }
        }
        Task { await model.launch() }
        // A plain `kill` (or Ctrl-C in Terminal) quits like ⌘Q, so the model server stops too.
        for number in [SIGTERM, SIGINT] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { [weak self] in self?.model.quit() }
            source.resume()
            signalSources.append(source)
        }
    }

    /// Quitting shuts Eva's computer and the model server down first. If that takes longer
    /// than 15 seconds Eva quits anyway: both end with Eva's process.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !shuttingDown else { return .terminateNow }
        shuttingDown = true
        Task { @MainActor in
            await model.shutdown()
            finishTermination(sender)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(15))
            finishTermination(sender)
        }
        return .terminateLater
    }

    private var shuttingDown = false
    private var terminationReplied = false

    private func finishTermination(_ sender: NSApplication) {
        guard !terminationReplied else { return }
        terminationReplied = true
        sender.reply(toApplicationShouldTerminate: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

struct EvaCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Chat") { model.newChat() }
                .keyboardShortcut("n")
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { model.showSettings = true }
                .keyboardShortcut(",")
        }
        CommandMenu("Eva") {
            Button("Stop Answering") { model.session.stop() }
                .keyboardShortcut(".")
            Button("Talk with Eva") { model.toggleConversation() }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            Divider()
            Button("Home") { model.goHome() }
                .keyboardShortcut("0", modifiers: [.command, .option])
            Button("To-dos") { model.route = .tasks }
                .keyboardShortcut("1", modifiers: [.command, .option])
            Button("Calendar") { model.route = .calendar }
                .keyboardShortcut("2", modifiers: [.command, .option])
            Button("Notes") { model.route = .notes }
                .keyboardShortcut("3", modifiers: [.command, .option])
            Button("Eva's Mind") { model.route = .mind }
                .keyboardShortcut("4", modifiers: [.command, .option])
        }
        CommandGroup(replacing: .appTermination) {
            Button("Quit Eva") { model.quit() }
                .keyboardShortcut("q")
        }
    }
}

struct MenuBarMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text("Eva — \(model.brainStatus)")
        Divider()
        Button("New Chat") {
            model.newChat()
            openWindow(id: "main")
            NSApp.activate()
        }
        Button("Open Eva") {
            openWindow(id: "main")
            NSApp.activate()
        }
        Divider()
        Button("Quit Eva") { model.quit() }
            .keyboardShortcut("q")
    }
}

private struct DisableFullScreen: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        BlockerView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class BlockerView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        override func layout() {
            super.layout()
            apply()
        }

        private func apply() {
            guard let window else { return }
            window.collectionBehavior.remove([.fullScreenPrimary, .fullScreenAuxiliary])
            window.collectionBehavior.insert(.fullScreenNone)
            window.standardWindowButton(.zoomButton)?.isEnabled = false
        }
    }
}
