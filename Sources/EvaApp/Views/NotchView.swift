import AppKit
import EvaCore
import SwiftUI

/// The quick ask under the notch: Eva's latest answer and a composer. Nothing is drawn while
/// it is closed, and it shows only the last exchange, not the whole conversation.
struct QuickAskView: View {
    @Environment(AppModel.self) private var model
    let state: QuickAskState
    let notchWidth: CGFloat
    let onClose: () -> Void
    let onOpenEva: () -> Void

    var body: some View {
        if state.isOpen {
            QuickAskContent(state: state, notchWidth: notchWidth, onClose: onClose, onOpenEva: onOpenEva)
                .environment(\.palette, NotchController.palette(model))
                .environment(\.colorScheme, .dark)
        } else {
            Color.clear
        }
    }
}

private struct QuickAskContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.openWindow) private var openWindow
    let state: QuickAskState
    let notchWidth: CGFloat
    let onClose: () -> Void
    let onOpenEva: () -> Void

    var body: some View {
        let session = model.session!
        VStack(spacing: 0) {
            header
            Group {
                if let answer = session.streaming ?? session.messages.last(where: { $0.role != .user }), !session.messages.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if let question = session.messages.last(where: { $0.role == .user }) {
                                Text(question.text)
                                    .font(EvaFont.ui(12.5))
                                    .foregroundStyle(palette.textTertiary)
                                    .lineLimit(2)
                            }
                            if !answer.activity.isEmpty {
                                ActivityList(activity: answer.activity, detailed: false)
                            }
                            if answer.text.isEmpty, session.isResponding {
                                TypingIndicator(label: "Thinking…")
                            } else if answer.role == .notice {
                                Label(answer.text, systemImage: "exclamationmark.triangle.fill")
                                    .font(EvaFont.ui(13))
                                    .foregroundStyle(palette.warning)
                            } else {
                                MarkdownText(text: answer.text, size: 13.5)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .defaultScrollAnchor(.bottom)
                } else {
                    VStack(spacing: 8) {
                        EvaFace(mood: model.mood, size: 46)
                        Text("What can I do for you?")
                            .font(EvaFont.ui(14, .medium))
                            .foregroundStyle(palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            QuickComposer(session: session, focus: state.focusComposer)
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
        }
        .padding(.horizontal, NotchSilhouette.flare)
        .background(NotchSilhouette().fill(.black))
        .clipShape(NotchSilhouette())
    }

    /// Eva left of the camera, a new chat and "open in Eva" right of it.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                EvaFace(mood: model.mood, size: 20)
                Text("Eva")
                    .font(EvaFont.ui(11.5, .medium))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: notchWidth)
            HStack(spacing: 2) {
                Button { model.newChat() } label: { Image(systemName: "square.and.pencil") }
                    .help("New chat")
                Button {
                    onOpenEva()
                    openWindow(id: "main")
                    NSApp.activate()
                } label: { Image(systemName: "arrow.up.forward.app") }
                    .help("Open in Eva")
                Button(action: onClose) { Image(systemName: "xmark") }
                    .help("Close (Esc)")
            }
            .buttonStyle(IconButtonStyle())
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
    }
}

/// The notch grown downward: square to the top of the screen with small outward curves into
/// the menu bar, round at the bottom.
struct NotchSilhouette: Shape {
    static let flare: CGFloat = 10
    var bottom: CGFloat = 26

    func path(in rect: CGRect) -> Path {
        let flare = Self.flare
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + flare, y: rect.minY + flare), control: CGPoint(x: rect.minX + flare, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + flare, y: rect.maxY - bottom))
        path.addQuadCurve(to: CGPoint(x: rect.minX + flare + bottom, y: rect.maxY), control: CGPoint(x: rect.minX + flare, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - flare - bottom, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - flare, y: rect.maxY - bottom), control: CGPoint(x: rect.maxX - flare, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - flare, y: rect.minY + flare))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - flare, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// A one-line composer: Return sends, ⇧Return adds a line.
private struct QuickComposer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Bindable var session: ChatSession
    let focus: Int
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask Eva…", text: $session.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(EvaFont.ui(14))
                .foregroundStyle(palette.text)
                .lineLimit(1...4)
                .focused($focused)
                .onKeyPress(.return, phases: .down) { press in
                    if press.modifiers.contains(.shift) {
                        session.draft += "\n"
                        return .handled
                    }
                    session.send()
                    return .handled
                }
                .padding(.vertical, 6)
            if session.isResponding {
                Button { session.stop() } label: {
                    Image(systemName: "stop.fill").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.onAccent)
                        .frame(width: 28, height: 28)
                        .background(palette.accent, in: Circle())
                }
                .buttonStyle(.plain)
            } else {
                Button { session.send() } label: {
                    Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold))
                        .foregroundStyle(palette.onAccent)
                        .frame(width: 28, height: 28)
                        .background(palette.accent.opacity(session.draft.isEmpty ? 0.3 : 1), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onAppear { focused = true }
        .onChange(of: focus) { focused = true }
    }
}
