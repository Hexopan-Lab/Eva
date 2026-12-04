import AppKit
import SwiftUI

/// Where the user writes or speaks to Eva. On the home screen it is larger.
struct Composer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Bindable var session: ChatSession
    var prominent = false
    /// The notch's composer: no file picker (it would open under the island).
    var compact = false
    @FocusState private var focused: Bool

    var body: some View {
        let voice = model.voice
        VStack(alignment: .leading, spacing: 8) {
            if let problem = session.problem ?? voice.problem {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle")
                    Text(problem).fixedSize(horizontal: false, vertical: true)
                }
                .font(EvaFont.caption)
                .foregroundStyle(palette.warning)
                .padding(.horizontal, 6)
            }
            VStack(alignment: .leading, spacing: 10) {
                if !session.attachments.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(session.attachments.enumerated()), id: \.offset) { index, file in
                                AttachmentChip(name: file.name, truncated: file.truncated) {
                                    session.attachments.remove(at: index)
                                }
                            }
                        }
                    }
                }
                TextField(voice.isListening ? "Listening…" : "Ask me anything, or tell me something to remember", text: $session.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(EvaFont.ui(prominent ? 16 : 14.5))
                    .foregroundStyle(palette.text)
                    .lineLimit(prominent ? 2...10 : 1...10)
                    .focused($focused)
                    .onKeyPress(.return, phases: .down) { press in
                        if press.modifiers.contains(.shift) || press.modifiers.contains(.option) {
                            session.draft += "\n"
                            return .handled
                        }
                        send()
                        return .handled
                    }
                HStack(spacing: 6) {
                    if !compact {
                        Button { pickFiles() } label: { Image(systemName: "paperclip") }
                            .buttonStyle(IconButtonStyle())
                            .help("Share a file for Eva to read: PDF, Word, text…")
                    }
                    Button {
                        if voice.isListening { voice.stopListening(send: true) } else { voice.listen() }
                    } label: {
                        HStack(spacing: 6) {
                            if voice.isListening {
                                LevelBars(level: voice.level)
                                Text("Tap to send").font(EvaFont.ui(11.5, .medium)).foregroundStyle(palette.attention)
                            } else {
                                Image(systemName: "mic").font(.system(size: 13, weight: .medium)).foregroundStyle(palette.textSecondary)
                            }
                        }
                        .padding(.horizontal, voice.isListening ? 10 : 0)
                        .frame(minWidth: 28, minHeight: 28)
                        .background(voice.isListening ? palette.attention.opacity(0.14) : .clear, in: Capsule())
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(voice.isListening ? "Stop listening and send" : "Speak instead of typing. Recognized on this Mac.")
                    Spacer()
                    if prominent {
                        Label(model.isOnline ? "Thinks on this Mac" : "Stays on this Mac", systemImage: "lock.fill")
                            .font(EvaFont.ui(11))
                            .foregroundStyle(palette.textTertiary)
                            .lineLimit(1)
                            .padding(.trailing, 6)
                    }
                    if session.isResponding {
                        Button { session.stop() } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(palette.onAccent)
                                .frame(width: 34, height: 34)
                                .background(palette.accent, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Stop (⌘.)")
                    } else {
                        Button(action: send) {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(palette.onAccent)
                                .frame(width: 34, height: 34)
                                .background(palette.accent.opacity(canSend ? 1 : 0.28), in: Circle())
                                .shadow(color: palette.accent.opacity(canSend ? 0.3 : 0), radius: 8, y: 2)
                        }
                        .buttonStyle(.plain)
                        .disabled(!canSend)
                        .help("Send (↩)")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 9)
            .panel(radius: 26, tint: voice.isListening ? palette.attention : focused ? palette.cyan : nil)
        }
        .padding(.horizontal, compact ? 14 : 24)
        .padding(.top, prominent ? 0 : 6)
        .padding(.bottom, compact ? 12 : prominent ? 0 : 18)
        .frame(maxWidth: prominent ? .infinity : 840)
        .frame(maxWidth: .infinity)
        .onAppear { focused = true }
    }

    private var canSend: Bool {
        !session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !session.attachments.isEmpty
    }

    private func send() {
        guard canSend else { return }
        if model.voice.isListening { model.voice.stopListening() }
        session.send()
        // From her home, the conversation continues on its own page.
        if model.route == .home, session.isResponding { model.route = .chat }
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "Choose files for Eva to read. They stay on your Mac."
        panel.prompt = "Share"
        if panel.runModal() == .OK {
            session.addFiles(panel.urls)
        }
    }
}

struct AttachmentChip: View {
    @Environment(\.palette) private var palette
    let name: String
    var truncated = false
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "doc.text").font(.system(size: 11)).foregroundStyle(palette.cyan)
            Text(name).lineLimit(1)
            if truncated {
                Text("first part").foregroundStyle(palette.textTertiary)
                    .help("This file is long, so Eva read only its first part.")
            }
            if let onRemove {
                Button(action: onRemove) { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                    .buttonStyle(.plain)
            }
        }
        .font(EvaFont.ui(12))
        .foregroundStyle(palette.text)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(palette.surfaceHigh, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.border))
    }
}
