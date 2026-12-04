import SwiftUI

/// The title of a page, with a line on how Eva helps with it.
struct PageHeader: View {
    @Environment(\.palette) private var palette
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(EvaFont.voice(32, .semibold)).foregroundStyle(palette.text)
            Text(subtitle).font(EvaFont.ui(14)).foregroundStyle(palette.textSecondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct EmptyHint: View {
    @Environment(\.palette) private var palette
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(palette.cyan)
                .frame(width: 54, height: 54)
                .background(palette.cyan.opacity(0.1), in: Circle())
            Text(text).font(EvaFont.ui(13.5)).foregroundStyle(palette.textTertiary).multilineTextAlignment(.center).frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }
}

/// A raised panel: the building block of every page. Softer and rounder than `card`.
struct PanelBackground: ViewModifier {
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 20
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(palette.surface.opacity(scheme == .dark ? 0.72 : 0.9), in: shape)
            .background((tint ?? .clear).opacity(0.07), in: shape)
            .overlay(shape.strokeBorder((tint ?? palette.text).opacity(tint == nil ? (scheme == .dark ? 0.075 : 0.08) : 0.22), lineWidth: 1))
            .shadow(color: .black.opacity(scheme == .dark ? 0.22 : 0.06), radius: 18, y: 8)
    }
}

extension View {
    func panel(radius: CGFloat = 20, tint: Color? = nil) -> some View {
        modifier(PanelBackground(radius: radius, tint: tint))
    }
}

/// A small rounded label with an icon: where the words go, what Eva is doing.
struct Pill: View {
    @Environment(\.palette) private var palette
    let text: String
    var symbol: String?
    var tint: Color?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint ?? palette.textSecondary)
            }
            Text(text).font(EvaFont.ui(11.5, .medium)).foregroundStyle(palette.textSecondary).lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background((tint ?? palette.text).opacity(0.07), in: Capsule())
        .overlay(Capsule().strokeBorder((tint ?? palette.text).opacity(0.12)))
    }
}

/// Says whether anything can leave the Mac right now.
struct PrivacyPill: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        if model.isOnline {
            Pill(text: "On this Mac · can look things up online", symbol: "globe", tint: palette.warning)
                .help("Eva thinks on this Mac. Her computer can reach the internet to search and read pages. Turn it off in Settings → Privacy.")
        } else {
            Pill(text: "Private · nothing leaves this Mac", symbol: "lock.fill", tint: palette.success)
                .help("Eva thinks on this Mac and her computer has no network. Nothing you say or share goes anywhere.")
        }
    }
}

struct SearchField: View {
    @Environment(\.palette) private var palette
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.textTertiary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(EvaFont.ui(13))
                .foregroundStyle(palette.text)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.textTertiary)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(palette.recessed, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(palette.border))
    }
}

/// A row that lights up under the pointer.
struct RowHighlight: ViewModifier {
    @Environment(\.palette) private var palette
    var selected = false
    var radius: CGFloat = 11
    @Local private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(selected ? palette.cyan.opacity(0.13) : hovering ? palette.text.opacity(0.05) : .clear, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

extension View {
    func rowHighlight(selected: Bool = false, radius: CGFloat = 11) -> some View {
        modifier(RowHighlight(selected: selected, radius: radius))
    }
}

/// The main action of a page or a card: a full pill in the accent color.
struct GlowButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    var large = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EvaFont.ui(large ? 15 : 13, .semibold))
            .foregroundStyle(palette.onAccent)
            .padding(.horizontal, large ? 26 : 15)
            .padding(.vertical, large ? 12 : 7.5)
            .background(palette.accent.opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.35), in: Capsule())
            .shadow(color: palette.accent.opacity(isEnabled ? 0.22 : 0), radius: large ? 16 : 8, y: 3)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// A quiet action next to the main one.
struct SoftButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EvaFont.ui(12.5, .medium))
            .foregroundStyle(tint ?? palette.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .background((tint ?? palette.text).opacity(configuration.isPressed ? 0.16 : 0.08), in: Capsule())
    }
}

/// How loud the microphone is, as a few bars.
struct LevelBars: View {
    @Environment(\.palette) private var palette
    var level: Double
    var color: Color?

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<5, id: \.self) { index in
                let shape = [0.45, 0.8, 1.0, 0.7, 0.4][index]
                Capsule()
                    .fill(color ?? palette.attention)
                    .frame(width: 3, height: 4 + 16 * min(1, level * shape + 0.06))
            }
        }
        .frame(height: 22)
        .animation(.easeOut(duration: 0.12), value: level)
    }
}

/// "3 minutes ago", "yesterday": when something happened, the way a person would say it.
enum Ago {
    static func text(_ date: Date) -> String {
        let seconds = Date().timeIntervalSince(date)
        if seconds < 90 { return "just now" }
        return date.formatted(.relative(presentation: .named))
    }
}
