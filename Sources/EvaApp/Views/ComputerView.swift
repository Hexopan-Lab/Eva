import AppKit
import EvaCore
import EvaRuntime
import SwiftTerm
import SwiftUI

/// Developer mode: Eva's computer, a terminal into it, and what Eva printed there.
struct ComputerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.openWindow) private var openWindow
    @Local private var confirmReset = false
    @Local private var output = ""

    var body: some View {
        let computer = model.computer
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Eva's computer", subtitle: "Debian Linux in its own VM, where Eva lives. It reaches the internet and the model on this Mac, never your files or your home network.")
                HStack(spacing: 14) {
                    StatusDot(color: color(computer.status), pulsing: computer.status.isBusy)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.agentReady ? "Eva is running" : computer.status.label).font(EvaFont.ui(14, .semibold)).foregroundStyle(palette.text)
                        Text("\(Format.bytes(EvaRuntime.diskUsageBytes)) on disk · \(computer.cpus) processors · \(computer.memoryGB) GB memory · her commands run as the user eva, with no admin powers")
                            .font(EvaFont.ui(12)).foregroundStyle(palette.textTertiary)
                    }
                    Spacer()
                    if computer.status == .running {
                        Button { openWindow(id: "terminal") } label: { Label("Open Terminal", systemImage: "terminal") }
                            .buttonStyle(PrimaryButtonStyle())
                            .keyboardShortcut("t", modifiers: [.command, .option])
                        Button("Restart") { Task { await model.restartEva() } }.buttonStyle(SecondaryButtonStyle())
                    } else if !computer.status.isBusy, computer.computer != nil {
                        Button { Task { await model.startEva() } } label: { Label("Start", systemImage: "play.fill") }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(16)
                .card(radius: 14, fill: palette.surface.opacity(0.8))

                if !computer.setupLog.isEmpty, computer.status.isBusy {
                    logBox(computer.setupLog.suffix(40).joined(separator: "\n"))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Caption(text: "What Eva printed (commands she ran, errors)")
                    logBox(output.isEmpty ? "Nothing yet." : output)
                        .textSelection(.enabled)
                }

                HStack {
                    Spacer()
                    Button("Reset computer…", role: .destructive) { confirmReset = true }
                        .buttonStyle(SecondaryButtonStyle(tint: palette.danger))
                }
            }
            .padding(.horizontal, 36)
            .padding(.top, 48)
            .padding(.bottom, 40)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(ChatBackdrop())
        .confirmationDialog("Reset Eva's computer?", isPresented: $confirmReset) {
            Button("Erase and reset", role: .destructive) { Task { await model.resetEva() } }
        } message: {
            Text("What Eva saved or installed in her computer is erased. Her memory (chats, to-dos, calendar and notes) is kept.")
        }
        .task {
            // Refreshes while the page is open.
            while !Task.isCancelled {
                output = await computer.computer?.agentOutput ?? ""
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func logBox(_ text: String) -> some View {
        Text(text)
            .font(EvaFont.mono(10.5, .regular))
            .foregroundStyle(palette.terminalDim)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(palette.terminal, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func color(_ status: ComputerService.Status) -> SwiftUI.Color {
        switch status {
        case .running: palette.success
        case .settingUp, .starting: palette.warning
        case .failed, .unavailable: palette.danger
        case .stopped, .notSetUp: palette.textTertiary
        }
    }
}

/// A root shell in Eva's computer, for developer mode.
struct TerminalWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    /// Bumped by "New Shell" to start a fresh shell in the same window.
    @Local private var generation = 0

    var body: some View {
        Group {
            if model.computer.status == .running, let computer = model.computer.computer {
                ShellTerminal(computer: computer, palette: palette)
                    .id(generation)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "terminal").font(.system(size: 28)).foregroundStyle(palette.textTertiary)
                    Text("Eva's computer is \(model.computer.status.label.lowercased()).")
                        .font(EvaFont.bodySmall).foregroundStyle(palette.textSecondary)
                    Button("Start it") { Task { await model.startEva() } }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.terminal)
            }
        }
        .frame(minWidth: 520, minHeight: 300)
        .navigationTitle("Eva's computer — Terminal")
        .toolbar {
            Button { generation += 1 } label: { Label("New Shell", systemImage: "arrow.clockwise") }
                .help("Close this shell and open a fresh one")
        }
    }
}

/// SwiftTerm's terminal view, wired to a shell inside Eva's computer.
private struct ShellTerminal: NSViewRepresentable {
    let computer: EvaComputer
    let palette: Palette

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> TerminalView {
        let view = TerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 480))
        view.terminalDelegate = context.coordinator
        view.nativeBackgroundColor = NSColor(palette.terminal)
        view.nativeForegroundColor = NSColor(palette.terminalText)
        view.caretColor = NSColor(palette.terminalText)
        view.font = NSFont(name: "JetBrains Mono", size: 12.5) ?? .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        context.coordinator.connect(view, computer: computer)
        return view
    }

    func updateNSView(_ view: TerminalView, context: Context) {}

    static func dismantleNSView(_ view: TerminalView, coordinator: Coordinator) {
        coordinator.disconnect()
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency TerminalViewDelegate {
        private var shell: ComputerShell?
        private var task: Task<Void, Never>?

        func connect(_ view: TerminalView, computer: EvaComputer) {
            let terminal = view.getTerminal()
            let columns = terminal.cols, rows = terminal.rows
            task = Task { [weak self, weak view] in
                do {
                    let sink = OutputSink(view)
                    let shell = try await computer.openShell(columns: columns, rows: rows) { data in
                        // The main queue keeps chunks in order (separate Tasks would not).
                        DispatchQueue.main.async { MainActor.assumeIsolated { sink.feed(data) } }
                    }
                    guard let self, !Task.isCancelled else {
                        await shell.close()
                        return
                    }
                    self.shell = shell
                    view?.feed(text: "\u{1B}[2mRoot shell in Eva's computer. Her files are in /home/eva/files; `su - eva` acts as Eva.\u{1B}[0m\r\n")
                    let code = await shell.wait()
                    guard !Task.isCancelled else { return }
                    self.shell = nil
                    view?.feed(text: "\r\n\u{1B}[2m[shell ended (exit \(code)), press New Shell to open another]\u{1B}[0m\r\n")
                } catch {
                    view?.feed(text: "\u{1B}[31mCould not open a shell: \(error.localizedDescription)\u{1B}[0m\r\n")
                }
            }
        }

        func disconnect() {
            task?.cancel()
            if let shell { Task { await shell.close() } }
            shell = nil
        }

        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            shell?.send(Data(data))
        }

        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            guard let shell else { return }
            Task { try? await shell.resize(columns: newCols, rows: newRows) }
        }

        func setTerminalTitle(source: TerminalView, title: String) {}
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func scrolled(source: TerminalView, position: Double) {}
        func clipboardCopy(source: TerminalView, content: Data) {
            guard let text = String(data: content, encoding: .utf8) else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    }
}

/// Hands the shell's output, which arrives on any thread, to the terminal view on the main thread.
private final class OutputSink: @unchecked Sendable {
    private weak var view: TerminalView?

    init(_ view: TerminalView?) { self.view = view }

    @MainActor func feed(_ data: Data) {
        view?.feed(byteArray: [UInt8](data)[...])
    }
}
