import SwiftUI

/// The window: a slim rail with Eva and the places in her home, and the page on a raised
/// stage beside it.
struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            RailView()
                .frame(width: 80)
            Group {
                switch model.route {
                case .home: HomeView()
                case .chat: ChatScreen(session: model.session)
                case .mind: MindView()
                case .tasks: TasksView()
                case .calendar: CalendarView()
                case .notes: NotesView()
                case .models: ModelsView()
                case .computer: ComputerView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(palette.border))
            .padding(.vertical, 8)
            .padding(.trailing, 8)
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(palette.sidebar)
        .frame(minWidth: 980, minHeight: 660)
        .overlay {
            if !model.onboarded || isSettingUpVM {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if model.onboarded, !isSettingUpVM, let problem = model.agentProblem {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.danger)
                    Text(problem)
                        .font(EvaFont.bodySmall)
                        .foregroundStyle(palette.text)
                        .lineLimit(4)
                    Button("Try again") { Task { await model.startEva() } }
                        .buttonStyle(SoftButtonStyle())
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .panel(radius: 16, tint: palette.danger)
                .padding(.top, 18)
                .frame(maxWidth: 640)
            }
        }
        .sheet(isPresented: $model.showSettings) {
            ThemedRoot { SettingsView() }
                .environment(model)
                .frame(width: 820, height: 640)
        }
        .animation(.easeInOut(duration: 0.35), value: model.onboarded)
    }

    private var isSettingUpVM: Bool {
        switch model.computer.status {
        case .notSetUp, .settingUp: true
        default: false
        }
    }
}

/// The rail: Eva herself on top (she is the way home), the places in her home, and at the
/// bottom the way to talk to her out loud and the settings.
struct RailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 4) {
            Button { model.goHome() } label: {
                EvaFace(mood: model.mood, size: 40)
                    .padding(6)
                    .background(model.route == .home ? palette.cyan.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(model.route == .home ? palette.cyan.opacity(0.35) : .clear))
            }
            .buttonStyle(.plain)
            .help("Eva's home — \(model.presenceLine)")
            .padding(.bottom, 10)

            RailItem(title: "Chat", symbol: "bubble.left.and.bubble.right", selected: model.route == .chat) { model.route = .chat }
            RailItem(title: "To-dos", symbol: "checklist", selected: model.route == .tasks) { model.route = .tasks }
            RailItem(title: "Calendar", symbol: "calendar", selected: model.route == .calendar) { model.route = .calendar }
            RailItem(title: "Notes", symbol: "note.text", selected: model.route == .notes) { model.route = .notes }
            RailItem(title: "Mind", symbol: "sparkles", selected: model.route == .mind, badge: model.status.doing == "dreaming") { model.route = .mind }
            if model.developerMode {
                RailItem(title: "Computer", symbol: "terminal", selected: model.route == .computer) { model.route = .computer }
            }
            Spacer(minLength: 8)
            TalkButton()
            RailItem(title: "Settings", symbol: "gearshape", selected: false) { model.showSettings = true }
                .help("Settings (⌘,)")
        }
        .padding(.top, 46)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
    }
}

private struct RailItem: View {
    @Environment(\.palette) private var palette
    let title: String
    let symbol: String
    let selected: Bool
    var badge = false
    let action: () -> Void
    @Local private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: selected ? .semibold : .regular))
                    .symbolVariant(selected ? .fill : .none)
                    .foregroundStyle(selected ? palette.cyan : hovering ? palette.text : palette.textSecondary)
                    .frame(width: 46, height: 32)
                    .background(selected ? palette.cyan.opacity(0.15) : hovering ? palette.text.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if badge { StatusDot(color: palette.attention, pulsing: true).offset(x: -4, y: 4) }
                    }
                Text(title)
                    .font(EvaFont.ui(10, selected ? .semibold : .medium))
                    .foregroundStyle(selected ? palette.text : palette.textTertiary)
            }
            .frame(width: 68)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Talk to Eva out loud: she listens, answers aloud and listens again, until you tap it off.
struct TalkButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        let voice = model.voice
        let active = voice.conversing || voice.isListening || voice.isSpeaking
        Button { model.toggleConversation() } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(active ? palette.attention : palette.text.opacity(0.07))
                    if voice.isListening {
                        LevelBars(level: voice.level, color: palette.onAccent).scaleEffect(0.7)
                    } else {
                        Image(systemName: voice.isSpeaking ? "speaker.wave.2.fill" : "waveform")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(active ? palette.onAccent : palette.text)
                    }
                }
                .frame(width: 40, height: 40)
                Text(active ? "Stop" : "Talk")
                    .font(EvaFont.ui(10, .medium))
                    .foregroundStyle(active ? palette.attention : palette.textTertiary)
            }
            .frame(width: 68)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(active ? "Stop talking with Eva" : "Talk with Eva out loud. Your voice is recognized on this Mac.")
        .padding(.bottom, 6)
    }
}
