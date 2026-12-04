import EvaCore
import SwiftUI

/// The first launch, and any time Eva's computer is being built: she introduces herself,
/// learns the user's name, and moves in while they watch.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Local private var step = Step.welcome
    @Local private var awake = false
    @FocusState private var nameFocused: Bool

    enum Step: Int {
        case welcome, movingIn
    }

    var body: some View {
        ZStack {
            SkyBackdrop()
            ScrollView {
                VStack(spacing: 0) {
                    Group {
                        switch step {
                        case .welcome: welcome
                        case .movingIn: movingIn
                        }
                    }
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                    .id(step)
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 36)
                .padding(.vertical, 40)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: step)
        .onChange(of: step) { Task { await model.startEva() } }
        .task {
            if model.onboarded { step = .movingIn }
            Task { await model.startEva() }
            try? await Task.sleep(for: .seconds(1.0))
            awake = true
        }
    }

    // MARK: Steps

    private var welcome: some View {
        @Bindable var model = model
        return VStack(spacing: 22) {
            EvaPresence(mood: awake ? .idle : .waking, size: 230)
            VStack(spacing: 12) {
                Text("Hi. I'm Eva.")
                    .font(EvaFont.voice(42, .semibold))
                    .foregroundStyle(palette.text)
                Text("I'm going to live here, on your Mac. I'll remember what you tell me, keep your to-dos, calendar and notes, and think about your day when it's quiet. Nothing you say to me leaves this computer.")
                    .font(EvaFont.ui(15.5))
                    .foregroundStyle(palette.textSecondary)
                    .lineSpacing(4)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
            }
            VStack(spacing: 9) {
                Text("What should I call you?")
                    .font(EvaFont.ui(13, .medium))
                    .foregroundStyle(palette.textTertiary)
                TextField("Your name", text: $model.userName)
                    .textFieldStyle(.plain)
                    .font(EvaFont.voice(20, .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(palette.text)
                    .focused($nameFocused)
                    .padding(.vertical, 13)
                    .frame(width: 300)
                    .panel(radius: 18, tint: nameFocused ? palette.cyan : nil)
                    .onSubmit { step = .movingIn }
            }
            .padding(.top, 6)
            Button("Nice to meet you") { step = .movingIn }
                .buttonStyle(GlowButtonStyle(large: true))
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)
        }
        .onAppear { nameFocused = true }
    }

    private var movingIn: some View {
        VStack(spacing: 22) {
            EvaPresence(mood: model.agentReady ? .idle : .waking, size: 150)
            VStack(spacing: 9) {
                Text(title)
                    .font(EvaFont.voice(32, .semibold))
                    .foregroundStyle(palette.text)
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .font(EvaFont.ui(14.5))
                    .foregroundStyle(palette.textSecondary)
                    .lineSpacing(3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
            }

            progressCard

            VStack(spacing: 10) {
                ForEach(Promise.all) { item in
                    HStack(alignment: .top, spacing: 13) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(palette.cyan)
                            .frame(width: 34, height: 34)
                            .background(palette.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).font(EvaFont.ui(13.5, .semibold)).foregroundStyle(palette.text)
                            Text(item.detail).font(EvaFont.ui(12.5)).foregroundStyle(palette.textSecondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(18)
            .panel()

            Button(model.agentReady ? "Come in" : "Almost there…") { finish() }
                .buttonStyle(GlowButtonStyle(large: true))
                .disabled(!model.agentReady)
                .keyboardShortcut(.defaultAction)
        }
    }

    private var progressCard: some View {
        let stage = currentStage
        let fraction = stageFraction(stage)
        let lastLog = model.computer.setupLog.last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        return VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                if model.agentReady {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.success).font(.system(size: 16))
                    Text("I've moved in. My computer and my memory are ready.")
                        .font(EvaFont.ui(13.5, .semibold))
                        .foregroundStyle(palette.text)
                } else if let problem = model.agentProblem {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.danger).font(.system(size: 16))
                    Text(problem)
                        .font(EvaFont.ui(13, .medium))
                        .foregroundStyle(palette.text)
                        .lineLimit(3)
                    Spacer()
                    Button("Try again") { Task { await model.startEva() } }
                        .buttonStyle(SoftButtonStyle())
                } else {
                    StatusDot(color: palette.warning, pulsing: true)
                    Text(model.computer.status.isBusy ? model.computer.status.label : "Waking up in my computer…")
                        .font(EvaFont.ui(13.5, .semibold))
                        .foregroundStyle(palette.text)
                    Spacer()
                    Text("\(Int(fraction * 100))%")
                        .font(EvaFont.mono(12, .medium))
                        .foregroundStyle(palette.cyan)
                }
            }
            ProgressView(value: fraction)
                .tint(model.agentReady ? palette.success : palette.cyan)
            HStack(spacing: 16) {
                stageStep("My brain", done: true, active: false)
                stageStep("My computer", done: stage > 1, active: stage == 1)
                stageStep("Unpacking", done: stage > 2, active: stage == 2)
                stageStep("Waking up", done: model.agentReady, active: stage >= 3 && !model.agentReady)
            }
            if !model.agentReady, model.developerMode, let lastLog {
                Text(lastLog)
                    .font(EvaFont.mono(11, .regular))
                    .foregroundStyle(palette.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(18)
        .panel()
    }

    private func stageStep(_ label: String, done: Bool, active: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: done ? "checkmark.circle.fill" : active ? "record.circle" : "circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(done ? palette.success : active ? palette.cyan : palette.textTertiary)
            Text(label)
                .font(EvaFont.ui(11.5, active || done ? .medium : .regular))
                .foregroundStyle(done || active ? palette.text : palette.textTertiary)
        }
    }

    private var currentStage: Int {
        if model.agentReady { return 4 }
        let label = model.computer.status.label.lowercased()
        let logs = model.computer.setupLog.joined(separator: "\n").lowercased()
        if label.contains("booting") || label.contains("starting") || label.contains("running") || logs.contains("eva's computer is ready") || logs.contains("cleaning up") {
            return 3
        }
        if label.contains("setting up") || label.contains("unpacking") || logs.contains("installing") || logs.contains("unpacking") || logs.contains("creating the user") {
            return 2
        }
        return 1
    }

    private func stageFraction(_ stage: Int) -> Double {
        if model.agentReady { return 1.0 }
        let label = model.computer.status.label.lowercased()
        let logs = model.computer.setupLog
        switch stage {
        case 1: return label.contains("debian") ? 0.28 : 0.14
        case 2: return label.contains("unpacking") ? 0.58 : min(0.85, 0.42 + Double(min(logs.count, 80)) * 0.0055)
        case 3: return 0.94
        default: return 1.0
        }
    }

    private var title: String {
        let name = model.userName.trimmingCharacters(in: .whitespaces)
        if model.agentReady { return name.isEmpty ? "I'm home." : "I'm home, \(name)." }
        return name.isEmpty ? "Give me a moment to move in." : "Give me a moment to move in, \(name)."
    }

    private var subtitle: String {
        if model.agentReady { return "Everything I am now lives on this Mac: my brain, my memory and my own small computer." }
        return "I'm setting up my own small computer inside your Mac. This happens once and takes a minute or two."
    }

    private func finish() {
        guard model.agentReady else { return }
        model.onboarded = true
    }
}

/// What Eva promises on the way in.
private struct Promise: Identifiable {
    let id = UUID()
    let symbol: String
    let title: String
    let detail: String

    static let all: [Promise] = [
        Promise(symbol: "lock.shield", title: "What you tell me stays here",
                detail: "I think with a model that runs on this Mac, and my computer has no network unless you switch it on. No account, no cloud."),
        Promise(symbol: "sparkles", title: "I remember, and I think things over",
                detail: "I keep what matters about you between conversations. When it's quiet I go over the day, write in my journal and think of what I could do next."),
        Promise(symbol: "waveform", title: "You can just talk to me",
                detail: "Tap my face or the Talk button and speak. Your voice is recognized on this Mac, and I can answer out loud."),
        Promise(symbol: "checklist", title: "I take things off your hands",
                detail: "Give me to-dos and events. When they're due I do what I can myself, and remind you of what only you can do."),
    ]
}
