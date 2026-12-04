import SwiftUI

/// The part of the day at Eva's home. Her sky follows the Mac's clock.
enum DayPart: Equatable {
    case night, dawn, morning, afternoon, evening

    init(date: Date = Date(), calendar: Calendar = .current) {
        switch calendar.component(.hour, from: date) {
        case 5..<8: self = .dawn
        case 8..<12: self = .morning
        case 12..<17: self = .afternoon
        case 17..<21: self = .evening
        default: self = .night
        }
    }

    var greeting: String {
        switch self {
        case .dawn, .morning: "Good morning"
        case .afternoon: "Good afternoon"
        case .evening: "Good evening"
        case .night: "Hello"
        }
    }

    /// The light in the sky: one color near the horizon of the window, one higher up.
    var light: (low: Color, high: Color) {
        switch self {
        case .night: (Color(hex: 0x5B4FCF), Color(hex: 0x241E5C))
        case .dawn: (Color(hex: 0xFFB38A), Color(hex: 0xC77DBA))
        case .morning: (Color(hex: 0xFFD59E), Color(hex: 0x7FB6F2))
        case .afternoon: (Color(hex: 0x8CC4F5), Color(hex: 0x7C8BF0))
        case .evening: (Color(hex: 0xFF9E7A), Color(hex: 0x9B6BE0))
        }
    }

    var hasStars: Bool { self == .night || self == .evening }
}

/// The backdrop of Eva's home: the theme's own background with the light of the hour over
/// it, and stars when it's dark out. Drawn once; nothing here animates.
struct SkyBackdrop: View {
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    var part = DayPart()

    var body: some View {
        let light = part.light
        let strength = scheme == .dark ? 0.30 : 0.26
        ZStack {
            palette.background
            GeometryReader { proxy in
                let reach = max(proxy.size.width, proxy.size.height)
                ZStack {
                    RadialGradient(colors: [light.high.opacity(strength), .clear], center: UnitPoint(x: 0.22, y: -0.08), startRadius: 0, endRadius: reach * 0.75)
                    RadialGradient(colors: [light.low.opacity(strength * 0.85), .clear], center: UnitPoint(x: 0.86, y: 0.02), startRadius: 0, endRadius: reach * 0.6)
                    RadialGradient(colors: [palette.cyan.opacity(scheme == .dark ? 0.10 : 0.07), .clear], center: UnitPoint(x: 0.5, y: 0.34), startRadius: 0, endRadius: reach * 0.38)
                }
            }
            if part.hasStars, scheme == .dark {
                Starfield()
                    .mask(LinearGradient(colors: [.white, .white.opacity(0.5), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.62)))
            }
        }
        .ignoresSafeArea()
    }
}

/// A few dozen fixed stars, the same every time: a quiet sky, not a screensaver.
private struct Starfield: View {
    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x5EED_E7A
            func next() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 33) / Double(1 << 31)
            }
            for _ in 0..<90 {
                let x = next() * size.width
                let y = next() * size.height * 0.7
                let radius = 0.4 + next() * 1.1
                let glow = 0.25 + next() * 0.6
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(glow)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// The backdrop of every other page: the theme's background with a breath of its own light.
struct ChatBackdrop: View {
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            palette.background
            LinearGradient(colors: [palette.cyan.opacity(0.055), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45))
        }
        .ignoresSafeArea()
    }
}
