import EvaCore
import EvaRuntime
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case you, mind, notch, appearance, computer, privacy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .you: "You"
        case .mind: "Mind & voice"
        case .notch: "Notch"
        case .appearance: "Appearance"
        case .computer: "Computer & developer"
        case .privacy: "Privacy & data"
        }
    }

    var symbol: String {
        switch self {
        case .you: "person.crop.circle"
        case .mind: "sparkles"
        case .notch: "macbook"
        case .appearance: "paintpalette"
        case .computer: "terminal"
        case .privacy: "lock.shield"
        }
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    /// `EVA_DEV_SETTINGS=<pane>` opens another pane first, for testing.
    @Local private var pane: SettingsPane = SettingsPane(rawValue: ProcessInfo.processInfo.environment["EVA_DEV_SETTINGS"] ?? "") ?? .you
    @Local private var confirmErase = false
    @Local private var confirmComputerReset = false
    @Local private var confirmComputerRemove = false
    @Local private var computerBytes: Int64 = 0

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Settings")
                    .font(EvaFont.headline)
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 10)
                    .padding(.top, 22)
                    .padding(.bottom, 14)
                ForEach(SettingsPane.allCases) { item in
                    Button { pane = item } label: {
                        HStack(spacing: 9) {
                            Image(systemName: item.symbol).font(.system(size: 12.5, weight: .medium)).frame(width: 18)
                            Text(item.title).font(EvaFont.ui(13, pane == item ? .semibold : .regular))
                            Spacer()
                        }
                        .foregroundStyle(pane == item ? palette.text : palette.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(pane == item ? palette.text.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .padding(10)
            }
            .frame(width: 214)
            .padding(.horizontal, 8)
            .background(palette.sidebar)
            Rectangle().fill(palette.border).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    switch pane {
                    case .you: you
                    case .mind: mind
                    case .notch: notch
                    case .appearance: appearance
                    case .computer: computer
                    case .privacy: privacy
                    }
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(palette.background)
    }

    @ViewBuilder
    private var you: some View {
        @Bindable var model = model
        section("Your name", note: "Eva greets you by name.") {
            input("Your name", text: $model.userName)
        }
        section("About you", note: "Anything Eva should always keep in mind: your role, your company, how you like things written. Stays on this Mac.") {
            TextEditor(text: $model.aboutUser)
                .font(EvaFont.ui(13.5))
                .foregroundStyle(palette.text)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 130)
                .background(palette.recessed, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.border))
                .overlay(alignment: .topLeading) {
                    if model.aboutUser.isEmpty {
                        Text("I'm a product manager at a fintech startup. Keep emails short and friendly.")
                            .font(EvaFont.ui(13.5))
                            .foregroundStyle(palette.textTertiary)
                            .padding(13)
                            .allowsHitTesting(false)
                    }
                }
        }
        section("How Eva talks") {
            HStack(spacing: 10) {
                ForEach(Tone.allCases) { tone in
                    Button { model.tone = tone } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tone.title).font(EvaFont.ui(13.5, .semibold)).foregroundStyle(palette.text)
                            Text(tone.explanation).font(EvaFont.ui(11.5)).foregroundStyle(palette.textTertiary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading)
                        .card(radius: 12, fill: model.tone == tone ? palette.cyan.opacity(0.1) : palette.surface, stroke: model.tone == tone ? palette.cyan.opacity(0.5) : nil)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var mind: some View {
        @Bindable var model = model
        @Bindable var voice = model.voice
        section("Memory and journal", note: "Eva keeps what matters about you between conversations. When nobody has said anything for ten minutes she goes over what was said: she keeps what is worth remembering, writes a few lines in her journal and thinks of what she could do for you. It uses the model on this Mac; you'll see her eyes close.") {
            VStack(alignment: .leading, spacing: 12) {
                switchRow("Let Eva go over the day when it's quiet", $model.dreamsEnabled)
                HStack(spacing: 8) {
                    Text("\(model.status.memories) thing\(model.status.memories == 1 ? "" : "s") remembered · \(model.status.journal) journal entr\(model.status.journal == 1 ? "y" : "ies")")
                        .font(EvaFont.caption).foregroundStyle(palette.textSecondary)
                    Spacer()
                    Button("Open her mind") { model.route = .mind; dismiss() }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(14)
            .card(radius: 12)
        }
        section("Voice", note: "Tap Eva's face at home, the Talk button, or the microphone in the message field, and speak. Your voice is turned into text by this Mac itself; if the Mac can't do that for your language, Eva doesn't listen rather than send audio anywhere. The first time, macOS asks for the microphone and speech recognition.") {
            VStack(alignment: .leading, spacing: 12) {
                switchRow("Read every answer aloud", $voice.speaksAnswers)
                Text("In a spoken conversation Eva always answers aloud. For a more natural voice, download a Premium or Enhanced voice in System Settings → Accessibility → Spoken Content.")
                    .font(EvaFont.caption)
                    .foregroundStyle(palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .card(radius: 12)
        }
    }

    @ViewBuilder
    private var notch: some View {
        @Bindable var model = model
        section("Notch") {
            VStack(alignment: .leading, spacing: 12) {
                switchRow("Show Eva in the notch", $model.showNotch)
                Text("Eva waits in the notch (or at the top of the screen). Click her, or press ⌘⇧9 from any app, to ask something without leaving what you're doing.")
                    .font(EvaFont.caption)
                    .foregroundStyle(palette.textTertiary)
            }
            .padding(14)
            .card(radius: 12)
        }
    }

    @ViewBuilder
    private var appearance: some View {
        @Bindable var model = model
        section("Theme") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 12) {
                ForEach(Appearance.allCases) { theme in
                    ThemeSwatch(theme: theme, selected: model.appearance == theme) {
                        model.appearance = theme
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var computer: some View {
        @Bindable var model = model
        section("Eva's computer", note: "Eva lives in her own Debian Linux VM: her brain, her memory and her files. It reaches the model on this Mac, never your files or your home network. Commands she runs for you have no admin powers.") {
            VStack(alignment: .leading, spacing: 12) {
                switchRow("Let Eva run commands in her computer", $model.computerEnabled)
                switchRow("Let Eva take to-dos and events when they're due", $model.evaDoesTasks)
                HStack(spacing: 8) {
                    StatusDot(color: model.agentReady ? palette.success : model.computer.status.isBusy ? palette.warning : palette.textTertiary, pulsing: model.computer.status.isBusy)
                    Text(model.agentReady ? "Eva is running" : model.computer.status.label).font(EvaFont.caption).foregroundStyle(palette.textSecondary)
                    Spacer()
                    Text("\(Format.bytes(computerBytes)) on this Mac").font(EvaFont.caption).foregroundStyle(palette.textTertiary)
                }
            }
            .padding(14)
            .card(radius: 12)
        }
        section("Size", note: "How much of this Mac her computer may use while it runs. A change applies the next time it starts.") {
            @Bindable var computer = model.computer
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Processors").font(EvaFont.bodySmall).foregroundStyle(palette.text)
                    Spacer()
                    Picker("Processors", selection: $computer.cpus) {
                        ForEach([1, 2, 4, 6, 8].filter { $0 <= ProcessInfo.processInfo.activeProcessorCount }, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 240)
                }
                HStack {
                    Text("Memory").font(EvaFont.bodySmall).foregroundStyle(palette.text)
                    Spacer()
                    Picker("Memory", selection: $computer.memoryGB) {
                        ForEach([1, 2, 4, 8, 16].filter { $0 * 4 <= model.mac.memoryGB }, id: \.self) { Text("\($0) GB").tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 240)
                }
                if model.computer.status == .running {
                    Button("Restart now to apply") { Task { await model.restartEva() } }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(14)
            .card(radius: 12)
        }
        section("Manage", note: "Reset gives Eva a fresh computer: what she saved or installed there is erased, her memory (chats, to-dos, calendar, notes) is kept. Remove deletes her computer and her memory, and sets her up again from scratch.") {
            HStack(spacing: 10) {
                Button("Reset computer…") { confirmComputerReset = true }
                    .buttonStyle(SecondaryButtonStyle())
                Button("Remove computer…", role: .destructive) { confirmComputerRemove = true }
                    .buttonStyle(SecondaryButtonStyle(tint: palette.danger))
            }
        }
        .confirmationDialog("Reset Eva's computer?", isPresented: $confirmComputerReset) {
            Button("Erase and reset", role: .destructive) { Task { await model.resetEva() } }
        } message: {
            Text("What Eva saved or installed in her computer is erased. Her memory is kept.")
        }
        .confirmationDialog("Remove Eva's computer and her memory?", isPresented: $confirmComputerRemove) {
            Button("Remove \(Format.bytes(computerBytes)) and start over", role: .destructive) {
                Task {
                    await model.removeEva()
                    refreshComputerBytes()
                }
            }
        } message: {
            Text("Her chats, to-dos, calendar, notes and files are deleted for good.")
        }
        .onAppear { refreshComputerBytes() }
        section("Developer mode", note: "For people comfortable with a terminal: a Computer page with a root shell into Eva's computer and what she prints there, and the full details of each tool she uses in chat.") {
            VStack(alignment: .leading, spacing: 12) {
                switchRow("Developer mode", $model.developerMode)
                if model.developerMode {
                    HStack(spacing: 10) {
                        Button { model.route = .computer; dismiss() } label: { Label("Open Computer", systemImage: "terminal") }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Command line").font(EvaFont.ui(12.5, .semibold)).foregroundStyle(palette.text)
                        Text("With Eva quit, `evactl` drives the same computer from Terminal: `evactl run '<command>'`, `evactl probe` (checks the isolation).")
                            .font(EvaFont.caption).foregroundStyle(palette.textTertiary)
                        HStack {
                            Text(Self.cliPath).font(EvaFont.mono(11.5, .regular)).foregroundStyle(palette.text).textSelection(.enabled).lineLimit(1)
                            Button("Copy") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(Self.cliPath, forType: .string)
                            }
                            .buttonStyle(ChipButtonStyle())
                        }
                    }
                }
            }
            .padding(14)
            .card(radius: 12)
        }
    }

    private func refreshComputerBytes() {
        Task.detached(priority: .utility) {
            let bytes = EvaRuntime.totalBytes
            await MainActor.run { computerBytes = bytes }
        }
    }

    private static var cliPath: String {
        Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/evactl").path
    }

    @ViewBuilder
    private var privacy: some View {
        section("Where your words go") {
            VStack(alignment: .leading, spacing: 10) {
                fact("lock.fill", palette.success, "Thinks on this Mac", "Eva's model runs on this Mac. Your messages and files never go to a cloud AI provider.")
                fact("internaldrive.fill", palette.textSecondary, "Memory", "Chats, to-dos, calendar, notes, what she remembers about you and her journal live inside Eva's computer, on a disk of their own on this Mac.")
                fact("waveform", palette.textSecondary, "Voice", "Speech is recognized by this Mac itself. No audio is sent anywhere.")
            }
            .padding(14)
            .card(radius: 12)
        }
        section("Internet", note: "Off, Eva's computer has no network card at all: nothing in it can send anything anywhere. On, she can search the web and read pages you ask about; what she searches for then goes to the search engine and the sites she opens. Your Mac, your files and your home network stay out of reach either way.") {
            @Bindable var computer = model.computer
            VStack(alignment: .leading, spacing: 12) {
                switchRow("Let Eva go online to look things up", $computer.internet)
                if model.computer.status == .running, model.computer.internet != model.computer.runningWithInternet {
                    HStack(spacing: 10) {
                        Text(model.computer.internet ? "Her computer restarts with a network card." : "Her computer restarts without a network card.")
                            .font(EvaFont.caption).foregroundStyle(palette.textSecondary)
                        Spacer()
                        Button("Restart Eva to apply") { Task { await model.restartEva() } }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                } else {
                    Label(model.isOnline ? "Online: Eva can search and read the web." : "Offline: nothing leaves this Mac.", systemImage: model.isOnline ? "globe" : "lock.fill")
                        .font(EvaFont.caption)
                        .foregroundStyle(model.isOnline ? palette.warning : palette.success)
                }
            }
            .padding(14)
            .card(radius: 12)
        }
        section("Your data") {
            HStack(spacing: 10) {
                Button { NSWorkspace.shared.open(EvaPaths.root) } label: { Label("Show in Finder", systemImage: "folder") }
                    .buttonStyle(SecondaryButtonStyle())
                Button(role: .destructive) { confirmErase = true } label: { Label("Delete all conversations", systemImage: "trash") }
                    .buttonStyle(SecondaryButtonStyle(tint: palette.danger))
            }
        }
        .confirmationDialog("Delete all conversations?", isPresented: $confirmErase) {
            Button("Delete all", role: .destructive) { model.deleteAllConversations() }
        } message: {
            Text("This can't be undone.")
        }
        section("About") {
            VStack(alignment: .leading, spacing: 8) {
                info("Eva", (Bundle.main.object(forInfoDictionaryKey: "EvaVersionLabel") ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")) as? String ?? "dev")
                info("Local engine", "llama.cpp (built in)")
                info("This Mac", model.mac.summary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 12)
        }
    }

    private func section<Content: View>(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(EvaFont.title).foregroundStyle(palette.text)
                if let note { Text(note).font(EvaFont.caption).foregroundStyle(palette.textTertiary).fixedSize(horizontal: false, vertical: true) }
            }
            content()
        }
    }

    private func input(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(EvaFont.ui(13.5))
            .foregroundStyle(palette.text)
            .padding(10)
            .background(palette.recessed, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.border))
            .frame(maxWidth: 360)
    }

    private func switchRow(_ title: String, _ value: Binding<Bool>) -> some View {
        HStack {
            Text(title).font(EvaFont.bodySmall).foregroundStyle(palette.text)
            Spacer()
            Toggle(title, isOn: value).toggleStyle(.switch).labelsHidden().controlSize(.small)
        }
    }

    private func fact(_ symbol: String, _ color: Color, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(EvaFont.ui(13, .semibold)).foregroundStyle(palette.text)
                Text(text).font(EvaFont.ui(12)).foregroundStyle(palette.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func info(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).font(EvaFont.ui(12.5)).foregroundStyle(palette.textSecondary).frame(width: 100, alignment: .leading)
            Text(value).font(EvaFont.mono(12, .medium)).foregroundStyle(palette.text)
        }
    }
}

/// A small preview of a theme: its background, a message card and its accent.
struct ThemeSwatch: View {
    @Environment(\.palette) private var palette
    let theme: Appearance
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let colors = theme.palette
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack(alignment: .topLeading) {
                    colors.background
                    HStack(spacing: 0) {
                        colors.sidebar.frame(width: 22)
                        Rectangle().fill(colors.border).frame(width: 1)
                        VStack(alignment: .leading, spacing: 5) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(colors.surface)
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(colors.border))
                                .overlay(alignment: .topLeading) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Capsule().fill(colors.text).frame(width: 34, height: 3)
                                        Capsule().fill(colors.textTertiary).frame(width: 24, height: 3)
                                    }
                                    .padding(5)
                                }
                                .frame(height: 24)
                            HStack(spacing: 4) {
                                Circle().fill(colors.cyan).frame(width: 7, height: 7)
                                Spacer()
                                Capsule().fill(colors.accent).frame(width: 18, height: 7)
                            }
                        }
                        .padding(7)
                    }
                }
                .frame(width: 104, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(selected ? palette.text : palette.border, lineWidth: selected ? 2 : 1)
                )
                Text(theme.title)
                    .font(EvaFont.ui(12, selected ? .semibold : .regular))
                    .foregroundStyle(selected ? palette.text : palette.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(theme.title) theme")
    }
}
