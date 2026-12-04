import SwiftUI

/// The app's color theme. Raw values "dark" and "light" are kept so the choice
/// saved by earlier versions still loads.
enum Appearance: String, CaseIterable, Identifiable {
    case dusk, dawn
    case dark, light, midnight, ember, sand
    case forest, ocean, plum, graphite, nebula, crimson, rose, lavender, mint, arctic
    case retro98, phosphor, amber, dos, home64, digitalRain, teletext, platinum, pinstripe, vaporwave
    case outrun, pocket, solar, eInk, fjord, neonNight, espresso, liquidGlass, darkGlass, prismGlass
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dusk: "Dusk"
        case .dawn: "Dawn"
        case .dark: "Obsidian"
        case .light: "Crystal"
        case .midnight: "Midnight"
        case .ember: "Ember"
        case .sand: "Sand"
        case .forest: "Forest"
        case .ocean: "Ocean"
        case .plum: "Plum"
        case .graphite: "Graphite"
        case .nebula: "Nebula"
        case .crimson: "Crimson"
        case .rose: "Rose"
        case .lavender: "Lavender"
        case .mint: "Mint"
        case .arctic: "Arctic"
        case .retro98: "Retro 98"
        case .phosphor: "Phosphor"
        case .amber: "Amber CRT"
        case .dos: "DOS"
        case .home64: "Home 64"
        case .digitalRain: "Digital Rain"
        case .teletext: "Teletext"
        case .platinum: "Platinum"
        case .pinstripe: "Pinstripe"
        case .vaporwave: "Vaporwave"
        case .outrun: "Outrun"
        case .pocket: "Pocket LCD"
        case .solar: "Solar"
        case .eInk: "E-Ink"
        case .fjord: "Fjord"
        case .neonNight: "Neon Night"
        case .espresso: "Espresso"
        case .liquidGlass: "Liquid Glass"
        case .darkGlass: "Dark Glass"
        case .prismGlass: "Prism Glass"
        }
    }

    var colorScheme: ColorScheme {
        switch self {
        case .dusk, .dark, .midnight, .ember, .forest, .ocean, .plum, .graphite, .nebula, .crimson: .dark
        case .phosphor, .amber, .dos, .home64, .digitalRain, .teletext, .vaporwave, .outrun, .solar, .fjord, .neonNight, .espresso, .darkGlass, .prismGlass: .dark
        case .dawn, .light, .sand, .rose, .lavender, .mint, .arctic: .light
        case .retro98, .platinum, .pinstripe, .pocket, .eInk, .liquidGlass: .light
        }
    }
}

/// What Eva is doing right now, shown by her face, her aura and the status line.
enum EvaMood: Equatable {
    /// No brain chosen yet, or the model isn't loaded.
    case asleep
    case idle
    /// Loading a model into memory.
    case waking
    /// Reading the question; nothing written yet.
    case thinking
    /// Writing an answer.
    case speaking
    /// Hearing the user speak.
    case listening
    /// Going over the day while it's quiet: eyes closed, a slow glow.
    case dreaming
    case error

    var label: String {
        switch self {
        case .asleep: "Resting"
        case .idle: "Ready"
        case .waking: "Waking up"
        case .thinking: "Thinking"
        case .speaking: "Answering"
        case .listening: "Listening"
        case .dreaming: "Dreaming"
        case .error: "Needs attention"
        }
    }

    var isBusy: Bool {
        switch self {
        case .waking, .thinking, .speaking, .listening: true
        default: false
        }
    }

    func color(_ palette: Palette) -> Color {
        switch self {
        case .asleep: palette.textTertiary
        case .idle: palette.success
        case .waking: palette.warning
        case .thinking, .speaking: palette.cyan
        case .listening, .dreaming: palette.attention
        case .error: palette.danger
        }
    }
}
