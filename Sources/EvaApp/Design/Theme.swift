import AppKit
import CoreText
import SwiftUI

/// Colors from the Stitch "Liquid Obsidian" (dark) and "Liquid Crystal" (light) designs.
struct Palette {
    var background: Color
    var sidebar: Color
    var surface: Color
    var surfaceHigh: Color
    var recessed: Color
    var border: Color
    var borderStrong: Color
    var text: Color
    var textSecondary: Color
    var textTertiary: Color
    var accent: Color
    var onAccent: Color
    var terminal: Color
    var terminalText: Color
    var terminalDim: Color
    var success: Color
    var warning: Color
    var danger: Color
    var attention: Color
    var cyan: Color

    /// Eva's home at night: ink violet, candle-warm accent, soft violet light.
    static let dusk = Palette(
        background: Color(hex: 0x100F16),
        sidebar: Color(hex: 0x0B0A10),
        surface: Color(hex: 0x191822),
        surfaceHigh: Color(hex: 0x23212F),
        recessed: Color.black.opacity(0.28),
        border: Color.white.opacity(0.07),
        borderStrong: Color.white.opacity(0.15),
        text: Color(hex: 0xF3F0F8),
        textSecondary: Color(hex: 0xAEA8BE),
        textTertiary: Color(hex: 0x736D85),
        accent: Color(hex: 0xF6CFA6),
        onAccent: Color(hex: 0x21160D),
        terminal: Color(hex: 0x08070C),
        terminalText: Color(hex: 0xE9E6F0),
        terminalDim: Color(hex: 0x8F899F),
        success: Color(hex: 0x7FD9A8),
        warning: Color(hex: 0xF4C46C),
        danger: Color(hex: 0xF27C80),
        attention: Color(hex: 0xFF9DC6),
        cyan: Color(hex: 0xB7A1FF)
    )

    /// Eva's home by day: warm paper, ink text, the same violet light.
    static let dawn = Palette(
        background: Color(hex: 0xFBF8F3),
        sidebar: Color(hex: 0xF3EEE6),
        surface: .white,
        surfaceHigh: Color(hex: 0xF4EFE8),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.07),
        borderStrong: Color.black.opacity(0.15),
        text: Color(hex: 0x211C28),
        textSecondary: Color(hex: 0x645D72),
        textTertiary: Color(hex: 0x9B94A8),
        accent: Color(hex: 0x2B2536),
        onAccent: .white,
        terminal: Color(hex: 0x17141D),
        terminalText: Color(hex: 0xF1EEF6),
        terminalDim: Color(hex: 0x9D97AB),
        success: Color(hex: 0x1F9D63),
        warning: Color(hex: 0xB7791F),
        danger: Color(hex: 0xC8343A),
        attention: Color(hex: 0xD2457F),
        cyan: Color(hex: 0x6A4FD6)
    )

    static let dark = Palette(
        background: Color(hex: 0x0A0A0B),
        sidebar: Color(hex: 0x0D0D0F),
        surface: Color(hex: 0x141416),
        surfaceHigh: Color(hex: 0x1B1B1F),
        recessed: Color.black.opacity(0.32),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xEDEDEF),
        textSecondary: Color(hex: 0xA1A1AA),
        textTertiary: Color(hex: 0x6E6E76),
        accent: .white,
        onAccent: Color(hex: 0x05080C),
        terminal: Color(hex: 0x050506),
        terminalText: Color(hex: 0xE4E4E7),
        terminalDim: Color(hex: 0x8A8A93),
        success: Color(hex: 0x10B981),
        warning: Color(hex: 0xF59E0B),
        danger: Color(hex: 0xEF4444),
        attention: Color(hex: 0x8B5CF6),
        cyan: Color(hex: 0x00E5FF)
    )

    static let light = Palette(
        background: Color(hex: 0xFAFAFA),
        sidebar: Color(hex: 0xF5F5F6),
        surface: .white,
        surfaceHigh: Color(hex: 0xF3F4F6),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.08),
        borderStrong: Color.black.opacity(0.16),
        text: Color(hex: 0x111827),
        textSecondary: Color(hex: 0x6B7280),
        textTertiary: Color(hex: 0x9CA3AF),
        accent: Color(hex: 0x0A0A0A),
        onAccent: .white,
        terminal: Color(hex: 0x0B0B0C),
        terminalText: Color(hex: 0xF4F4F5),
        terminalDim: Color(hex: 0x9A9AA3),
        success: Color(hex: 0x059669),
        warning: Color(hex: 0xD97706),
        danger: Color(hex: 0xDC2626),
        attention: Color(hex: 0x7C3AED),
        cyan: Color(hex: 0x0891B2)
    )

    /// Deep navy with a soft blue accent.
    static let midnight = Palette(
        background: Color(hex: 0x0B1020),
        sidebar: Color(hex: 0x0E1428),
        surface: Color(hex: 0x141B33),
        surfaceHigh: Color(hex: 0x1B2340),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xE6EAF5),
        textSecondary: Color(hex: 0x9AA4C0),
        textTertiary: Color(hex: 0x66708C),
        accent: Color(hex: 0x7AA2FF),
        onAccent: Color(hex: 0x0B1020),
        terminal: Color(hex: 0x070B16),
        terminalText: Color(hex: 0xE4E8F2),
        terminalDim: Color(hex: 0x8790AA),
        success: Color(hex: 0x34D399),
        warning: Color(hex: 0xFBBF24),
        danger: Color(hex: 0xF87171),
        attention: Color(hex: 0xA78BFA),
        cyan: Color(hex: 0x60A5FA)
    )

    /// Warm charcoal with an amber accent.
    static let ember = Palette(
        background: Color(hex: 0x14100D),
        sidebar: Color(hex: 0x18130F),
        surface: Color(hex: 0x201914),
        surfaceHigh: Color(hex: 0x2A211A),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xF3EAE0),
        textSecondary: Color(hex: 0xBFAE9C),
        textTertiary: Color(hex: 0x857565),
        accent: Color(hex: 0xF59E0B),
        onAccent: Color(hex: 0x1A1208),
        terminal: Color(hex: 0x0D0A08),
        terminalText: Color(hex: 0xF0E6DA),
        terminalDim: Color(hex: 0x9A8A78),
        success: Color(hex: 0x84CC16),
        warning: Color(hex: 0xF59E0B),
        danger: Color(hex: 0xEF4444),
        attention: Color(hex: 0xF472B6),
        cyan: Color(hex: 0xFB923C)
    )

    /// Warm paper with a terracotta accent.
    static let sand = Palette(
        background: Color(hex: 0xFAF7F2),
        sidebar: Color(hex: 0xF3EEE6),
        surface: Color(hex: 0xFFFDF9),
        surfaceHigh: Color(hex: 0xF1EBE1),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.08),
        borderStrong: Color.black.opacity(0.16),
        text: Color(hex: 0x2B2118),
        textSecondary: Color(hex: 0x6E5F50),
        textTertiary: Color(hex: 0xA39484),
        accent: Color(hex: 0xC2410C),
        onAccent: .white,
        terminal: Color(hex: 0x1C1712),
        terminalText: Color(hex: 0xF3EDE4),
        terminalDim: Color(hex: 0xA0958A),
        success: Color(hex: 0x15803D),
        warning: Color(hex: 0xB45309),
        danger: Color(hex: 0xB91C1C),
        attention: Color(hex: 0x9333EA),
        cyan: Color(hex: 0xC2410C)
    )
    /// Deep pine with a leaf-green accent.
    static let forest = Palette(
        background: Color(hex: 0x0C1410),
        sidebar: Color(hex: 0x0F1813),
        surface: Color(hex: 0x15201A),
        surfaceHigh: Color(hex: 0x1C2A22),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xE6F0EA),
        textSecondary: Color(hex: 0x9DB3A6),
        textTertiary: Color(hex: 0x657A6E),
        accent: Color(hex: 0x4ADE80),
        onAccent: Color(hex: 0x06130B),
        terminal: Color(hex: 0x070D0A),
        terminalText: Color(hex: 0xE3EFE7),
        terminalDim: Color(hex: 0x86998D),
        success: Color(hex: 0x4ADE80),
        warning: Color(hex: 0xFBBF24),
        danger: Color(hex: 0xF87171),
        attention: Color(hex: 0xC084FC),
        cyan: Color(hex: 0x2DD4BF)
    )
    /// Dark sea teal with an aqua accent.
    static let ocean = Palette(
        background: Color(hex: 0x071419),
        sidebar: Color(hex: 0x091A20),
        surface: Color(hex: 0x0F222A),
        surfaceHigh: Color(hex: 0x152D37),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xE2F1F6),
        textSecondary: Color(hex: 0x92B3BF),
        textTertiary: Color(hex: 0x5D7C88),
        accent: Color(hex: 0x22D3EE),
        onAccent: Color(hex: 0x04161B),
        terminal: Color(hex: 0x050E12),
        terminalText: Color(hex: 0xE0EEF3),
        terminalDim: Color(hex: 0x84A2AD),
        success: Color(hex: 0x34D399),
        warning: Color(hex: 0xFBBF24),
        danger: Color(hex: 0xF87171),
        attention: Color(hex: 0xA78BFA),
        cyan: Color(hex: 0x38BDF8)
    )
    /// Dark aubergine with a magenta accent.
    static let plum = Palette(
        background: Color(hex: 0x150C17),
        sidebar: Color(hex: 0x1A0F1D),
        surface: Color(hex: 0x221527),
        surfaceHigh: Color(hex: 0x2C1C33),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xF3E8F5),
        textSecondary: Color(hex: 0xBBA2C2),
        textTertiary: Color(hex: 0x80688A),
        accent: Color(hex: 0xD946EF),
        onAccent: Color(hex: 0x18061C),
        terminal: Color(hex: 0x0E0710),
        terminalText: Color(hex: 0xF0E4F2),
        terminalDim: Color(hex: 0x9C88A2),
        success: Color(hex: 0x4ADE80),
        warning: Color(hex: 0xFBBF24),
        danger: Color(hex: 0xFB7185),
        attention: Color(hex: 0xF0ABFC),
        cyan: Color(hex: 0xC084FC)
    )
    /// Neutral soft gray with a system-blue accent.
    static let graphite = Palette(
        background: Color(hex: 0x1C1C1E),
        sidebar: Color(hex: 0x202022),
        surface: Color(hex: 0x2A2A2D),
        surfaceHigh: Color(hex: 0x333336),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xF2F2F3),
        textSecondary: Color(hex: 0xA8A8AD),
        textTertiary: Color(hex: 0x76767C),
        accent: Color(hex: 0x0A84FF),
        onAccent: .white,
        terminal: Color(hex: 0x141415),
        terminalText: Color(hex: 0xEDEDEF),
        terminalDim: Color(hex: 0x8E8E93),
        success: Color(hex: 0x30D158),
        warning: Color(hex: 0xFFD60A),
        danger: Color(hex: 0xFF453A),
        attention: Color(hex: 0xBF5AF2),
        cyan: Color(hex: 0x64D2FF)
    )
    /// Space indigo with a violet accent.
    static let nebula = Palette(
        background: Color(hex: 0x0D0B1E),
        sidebar: Color(hex: 0x110E26),
        surface: Color(hex: 0x171333),
        surfaceHigh: Color(hex: 0x201A42),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xECE9FB),
        textSecondary: Color(hex: 0xA9A3D1),
        textTertiary: Color(hex: 0x6F6898),
        accent: Color(hex: 0x8B5CF6),
        onAccent: .white,
        terminal: Color(hex: 0x080715),
        terminalText: Color(hex: 0xE9E6FA),
        terminalDim: Color(hex: 0x8C86B3),
        success: Color(hex: 0x34D399),
        warning: Color(hex: 0xFBBF24),
        danger: Color(hex: 0xF87171),
        attention: Color(hex: 0xF472B6),
        cyan: Color(hex: 0x22D3EE)
    )
    /// Near-black red with a ruby accent.
    static let crimson = Palette(
        background: Color(hex: 0x140A0C),
        sidebar: Color(hex: 0x190D10),
        surface: Color(hex: 0x221216),
        surfaceHigh: Color(hex: 0x2D181D),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xF6E9EB),
        textSecondary: Color(hex: 0xC3A2A8),
        textTertiary: Color(hex: 0x87656B),
        accent: Color(hex: 0xF43F5E),
        onAccent: .white,
        terminal: Color(hex: 0x0D0608),
        terminalText: Color(hex: 0xF3E6E8),
        terminalDim: Color(hex: 0xA58A8F),
        success: Color(hex: 0x4ADE80),
        warning: Color(hex: 0xFBBF24),
        danger: Color(hex: 0xF87171),
        attention: Color(hex: 0xC084FC),
        cyan: Color(hex: 0xFB7185)
    )
    /// Blush paper with a raspberry accent.
    static let rose = Palette(
        background: Color(hex: 0xFFF7F8),
        sidebar: Color(hex: 0xFCEEF1),
        surface: .white,
        surfaceHigh: Color(hex: 0xFBE7EC),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.08),
        borderStrong: Color.black.opacity(0.16),
        text: Color(hex: 0x3B1820),
        textSecondary: Color(hex: 0x8A5A66),
        textTertiary: Color(hex: 0xB8939C),
        accent: Color(hex: 0xE11D48),
        onAccent: .white,
        terminal: Color(hex: 0x1F1014),
        terminalText: Color(hex: 0xF8ECEF),
        terminalDim: Color(hex: 0xA88F95),
        success: Color(hex: 0x15803D),
        warning: Color(hex: 0xB45309),
        danger: Color(hex: 0xB91C1C),
        attention: Color(hex: 0x9333EA),
        cyan: Color(hex: 0xDB2777)
    )
    /// Pale lilac with a violet accent.
    static let lavender = Palette(
        background: Color(hex: 0xF8F6FD),
        sidebar: Color(hex: 0xF0ECFA),
        surface: .white,
        surfaceHigh: Color(hex: 0xEDE8F8),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.08),
        borderStrong: Color.black.opacity(0.16),
        text: Color(hex: 0x231B3B),
        textSecondary: Color(hex: 0x6A6189),
        textTertiary: Color(hex: 0xA49DBF),
        accent: Color(hex: 0x7C3AED),
        onAccent: .white,
        terminal: Color(hex: 0x17132A),
        terminalText: Color(hex: 0xF0EDF9),
        terminalDim: Color(hex: 0x9A93B5),
        success: Color(hex: 0x15803D),
        warning: Color(hex: 0xB45309),
        danger: Color(hex: 0xDC2626),
        attention: Color(hex: 0xC026D3),
        cyan: Color(hex: 0x6D28D9)
    )
    /// Fresh pale green with an emerald accent.
    static let mint = Palette(
        background: Color(hex: 0xF4FBF8),
        sidebar: Color(hex: 0xEAF6F0),
        surface: .white,
        surfaceHigh: Color(hex: 0xE3F2EA),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.08),
        borderStrong: Color.black.opacity(0.16),
        text: Color(hex: 0x10291F),
        textSecondary: Color(hex: 0x55776A),
        textTertiary: Color(hex: 0x93ADA3),
        accent: Color(hex: 0x059669),
        onAccent: .white,
        terminal: Color(hex: 0x0C1A14),
        terminalText: Color(hex: 0xE8F4EE),
        terminalDim: Color(hex: 0x88A397),
        success: Color(hex: 0x047857),
        warning: Color(hex: 0xB45309),
        danger: Color(hex: 0xDC2626),
        attention: Color(hex: 0x7C3AED),
        cyan: Color(hex: 0x0D9488)
    )
    /// Cool ice white with a cobalt accent.
    static let arctic = Palette(
        background: Color(hex: 0xF5F8FC),
        sidebar: Color(hex: 0xEBF1F8),
        surface: .white,
        surfaceHigh: Color(hex: 0xE6EDF6),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.08),
        borderStrong: Color.black.opacity(0.16),
        text: Color(hex: 0x0F1E33),
        textSecondary: Color(hex: 0x55667F),
        textTertiary: Color(hex: 0x94A3B8),
        accent: Color(hex: 0x2563EB),
        onAccent: .white,
        terminal: Color(hex: 0x0B1424),
        terminalText: Color(hex: 0xE7EDF6),
        terminalDim: Color(hex: 0x8796AD),
        success: Color(hex: 0x15803D),
        warning: Color(hex: 0xB45309),
        danger: Color(hex: 0xDC2626),
        attention: Color(hex: 0x7C3AED),
        cyan: Color(hex: 0x0284C7)
    )

    /// Late-90s desktop: silver panels, a teal sidebar and navy highlights.
    static let retro98 = Palette(
        background: Color(hex: 0xC0C0C0),
        sidebar: Color(hex: 0x008080),
        surface: .white,
        surfaceHigh: Color(hex: 0xD4D0C8),
        recessed: Color.black.opacity(0.06),
        border: Color.black.opacity(0.35),
        borderStrong: Color.black.opacity(0.6),
        text: Color(hex: 0x000000),
        textSecondary: Color(hex: 0x404040),
        textTertiary: Color(hex: 0x6B6B6B),
        accent: Color(hex: 0x000080),
        onAccent: .white,
        terminal: Color(hex: 0x000000),
        terminalText: Color(hex: 0xC0C0C0),
        terminalDim: Color(hex: 0x808080),
        success: Color(hex: 0x008000),
        warning: Color(hex: 0x808000),
        danger: Color(hex: 0xC00000),
        attention: Color(hex: 0x800080),
        cyan: Color(hex: 0x0000A8)
    )

    /// Green phosphor terminal.
    static let phosphor = Palette(
        background: Color(hex: 0x050A05),
        sidebar: Color(hex: 0x071007),
        surface: Color(hex: 0x0B160B),
        surfaceHigh: Color(hex: 0x102010),
        recessed: Color.black.opacity(0.3),
        border: Color(hex: 0x33FF33, opacity: 0.12),
        borderStrong: Color(hex: 0x33FF33, opacity: 0.25),
        text: Color(hex: 0x5CFF5C),
        textSecondary: Color(hex: 0x2FBF3A),
        textTertiary: Color(hex: 0x1D7A26),
        accent: Color(hex: 0x33FF66),
        onAccent: Color(hex: 0x021004),
        terminal: Color(hex: 0x020602),
        terminalText: Color(hex: 0x5CFF5C),
        terminalDim: Color(hex: 0x1F8F2A),
        success: Color(hex: 0x33FF66),
        warning: Color(hex: 0xCCFF33),
        danger: Color(hex: 0xFF5555),
        attention: Color(hex: 0x99FF99),
        cyan: Color(hex: 0x66FFCC)
    )

    /// Amber monochrome monitor.
    static let amber = Palette(
        background: Color(hex: 0x0D0800),
        sidebar: Color(hex: 0x120B00),
        surface: Color(hex: 0x1A1000),
        surfaceHigh: Color(hex: 0x241700),
        recessed: Color.black.opacity(0.3),
        border: Color(hex: 0xFFB000, opacity: 0.12),
        borderStrong: Color(hex: 0xFFB000, opacity: 0.25),
        text: Color(hex: 0xFFB000),
        textSecondary: Color(hex: 0xC78A00),
        textTertiary: Color(hex: 0x7F5800),
        accent: Color(hex: 0xFFB000),
        onAccent: Color(hex: 0x140C00),
        terminal: Color(hex: 0x080500),
        terminalText: Color(hex: 0xFFB000),
        terminalDim: Color(hex: 0x9A6B00),
        success: Color(hex: 0xFFD24D),
        warning: Color(hex: 0xFF8C00),
        danger: Color(hex: 0xFF4D2E),
        attention: Color(hex: 0xFFCC66),
        cyan: Color(hex: 0xFFC94D)
    )

    /// Text-mode blue with bright ANSI colors.
    static let dos = Palette(
        background: Color(hex: 0x0000AA),
        sidebar: Color(hex: 0x000088),
        surface: Color(hex: 0x0A0AC0),
        surfaceHigh: Color(hex: 0x1C1CD0),
        recessed: Color.black.opacity(0.25),
        border: Color.white.opacity(0.25),
        borderStrong: Color.white.opacity(0.5),
        text: .white,
        textSecondary: Color(hex: 0xC8C8C8),
        textTertiary: Color(hex: 0x8F8FDF),
        accent: Color(hex: 0xFFFF55),
        onAccent: Color(hex: 0x0000AA),
        terminal: Color(hex: 0x000000),
        terminalText: Color(hex: 0xAAAAAA),
        terminalDim: Color(hex: 0x555555),
        success: Color(hex: 0x55FF55),
        warning: Color(hex: 0xFFFF55),
        danger: Color(hex: 0xFF5555),
        attention: Color(hex: 0xFF55FF),
        cyan: Color(hex: 0x55FFFF)
    )

    /// 8-bit home computer violet and light blue.
    static let home64 = Palette(
        background: Color(hex: 0x352879),
        sidebar: Color(hex: 0x2E2268),
        surface: Color(hex: 0x40318D),
        surfaceHigh: Color(hex: 0x4C3DA0),
        recessed: Color.black.opacity(0.2),
        border: Color(hex: 0x7869C4, opacity: 0.35),
        borderStrong: Color(hex: 0x7869C4, opacity: 0.6),
        text: Color(hex: 0xC5BDF5),
        textSecondary: Color(hex: 0x9D90E0),
        textTertiary: Color(hex: 0x9184DA),
        accent: Color(hex: 0xA8A0F0),
        onAccent: Color(hex: 0x352879),
        terminal: Color(hex: 0x2A1F63),
        terminalText: Color(hex: 0xC5BDF5),
        terminalDim: Color(hex: 0x7869C4),
        success: Color(hex: 0x9AD284),
        warning: Color(hex: 0xEDF171),
        danger: Color(hex: 0xE07C70),
        attention: Color(hex: 0xC090E8),
        cyan: Color(hex: 0x6ABFC6)
    )

    /// Falling-code green on pure black.
    static let digitalRain = Palette(
        background: Color(hex: 0x000300),
        sidebar: Color(hex: 0x000500),
        surface: Color(hex: 0x041004),
        surfaceHigh: Color(hex: 0x081A08),
        recessed: Color.black.opacity(0.3),
        border: Color(hex: 0x00FF41, opacity: 0.1),
        borderStrong: Color(hex: 0x00FF41, opacity: 0.22),
        text: Color(hex: 0xC8FFD4),
        textSecondary: Color(hex: 0x00D936),
        textTertiary: Color(hex: 0x007A1F),
        accent: Color(hex: 0x00FF41),
        onAccent: Color(hex: 0x001A07),
        terminal: Color(hex: 0x000000),
        terminalText: Color(hex: 0x00FF41),
        terminalDim: Color(hex: 0x00802A),
        success: Color(hex: 0x00FF41),
        warning: Color(hex: 0xD4FF00),
        danger: Color(hex: 0xFF3B3B),
        attention: Color(hex: 0x7DFFAF),
        cyan: Color(hex: 0x00FF9C)
    )

    /// Broadcast teletext: black with primary colors.
    static let teletext = Palette(
        background: Color(hex: 0x000000),
        sidebar: Color(hex: 0x050505),
        surface: Color(hex: 0x0A0A0A),
        surfaceHigh: Color(hex: 0x141414),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.15),
        borderStrong: Color.white.opacity(0.3),
        text: .white,
        textSecondary: Color(hex: 0x00FFFF),
        textTertiary: Color(hex: 0x7F7FFF),
        accent: Color(hex: 0xFFFF00),
        onAccent: Color(hex: 0x000000),
        terminal: Color(hex: 0x000000),
        terminalText: .white,
        terminalDim: Color(hex: 0x808080),
        success: Color(hex: 0x00FF00),
        warning: Color(hex: 0xFFFF00),
        danger: Color(hex: 0xFF0000),
        attention: Color(hex: 0xFF00FF),
        cyan: Color(hex: 0x00FFFF)
    )

    /// Late-90s platinum gray with lavender highlights.
    static let platinum = Palette(
        background: Color(hex: 0xDDDDDD),
        sidebar: Color(hex: 0xCCCCCC),
        surface: Color(hex: 0xEEEEEE),
        surfaceHigh: Color(hex: 0xE3E3E3),
        recessed: Color.black.opacity(0.06),
        border: Color.black.opacity(0.2),
        borderStrong: Color.black.opacity(0.4),
        text: Color(hex: 0x000000),
        textSecondary: Color(hex: 0x444444),
        textTertiary: Color(hex: 0x777777),
        accent: Color(hex: 0x5A5ACF),
        onAccent: .white,
        terminal: Color(hex: 0x111111),
        terminalText: Color(hex: 0xEEEEEE),
        terminalDim: Color(hex: 0x888888),
        success: Color(hex: 0x2E8B2E),
        warning: Color(hex: 0xB8860B),
        danger: Color(hex: 0xC62828),
        attention: Color(hex: 0x7B3FA0),
        cyan: Color(hex: 0x3366CC)
    )

    /// Early-2000s gel blue on bright white.
    static let pinstripe = Palette(
        background: Color(hex: 0xF2F4F7),
        sidebar: Color(hex: 0xE4E9F0),
        surface: .white,
        surfaceHigh: Color(hex: 0xE8EEF6),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.1),
        borderStrong: Color.black.opacity(0.2),
        text: Color(hex: 0x1A1A1A),
        textSecondary: Color(hex: 0x5B6573),
        textTertiary: Color(hex: 0x98A2B0),
        accent: Color(hex: 0x2E7CF6),
        onAccent: .white,
        terminal: Color(hex: 0x101418),
        terminalText: Color(hex: 0xEDEFF2),
        terminalDim: Color(hex: 0x8A939E),
        success: Color(hex: 0x28A745),
        warning: Color(hex: 0xE69500),
        danger: Color(hex: 0xE0342A),
        attention: Color(hex: 0x8E44AD),
        cyan: Color(hex: 0x1E90FF)
    )

    /// Purple dusk with hot pink and cyan.
    static let vaporwave = Palette(
        background: Color(hex: 0x1A0B2E),
        sidebar: Color(hex: 0x1F0E36),
        surface: Color(hex: 0x2A1548),
        surfaceHigh: Color(hex: 0x341B58),
        recessed: Color.black.opacity(0.3),
        border: Color(hex: 0xFF71CE, opacity: 0.15),
        borderStrong: Color(hex: 0xFF71CE, opacity: 0.3),
        text: Color(hex: 0xF5E6FF),
        textSecondary: Color(hex: 0xC9A8E8),
        textTertiary: Color(hex: 0x8A6BB0),
        accent: Color(hex: 0xFF71CE),
        onAccent: Color(hex: 0x1A0B2E),
        terminal: Color(hex: 0x12071F),
        terminalText: Color(hex: 0x01CDFE),
        terminalDim: Color(hex: 0x8A6BB0),
        success: Color(hex: 0x05FFA1),
        warning: Color(hex: 0xFFFB96),
        danger: Color(hex: 0xFF5E7E),
        attention: Color(hex: 0xB967FF),
        cyan: Color(hex: 0x01CDFE)
    )

    /// Night drive: indigo with sunset orange.
    static let outrun = Palette(
        background: Color(hex: 0x0F0A1E),
        sidebar: Color(hex: 0x130C26),
        surface: Color(hex: 0x1C1233),
        surfaceHigh: Color(hex: 0x261842),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xFCEBFF),
        textSecondary: Color(hex: 0xD0A6E0),
        textTertiary: Color(hex: 0x8E6AA8),
        accent: Color(hex: 0xFF6C11),
        onAccent: Color(hex: 0x1A0A00),
        terminal: Color(hex: 0x0A0614),
        terminalText: Color(hex: 0xFFD319),
        terminalDim: Color(hex: 0x8E6AA8),
        success: Color(hex: 0x2DE2E6),
        warning: Color(hex: 0xFFD319),
        danger: Color(hex: 0xFF3864),
        attention: Color(hex: 0xF706CF),
        cyan: Color(hex: 0x2DE2E6)
    )

    /// Handheld green LCD in four shades.
    static let pocket = Palette(
        background: Color(hex: 0x9BBC0F),
        sidebar: Color(hex: 0x8BAC0F),
        surface: Color(hex: 0xB4CC3A),
        surfaceHigh: Color(hex: 0xA5C421),
        recessed: Color(hex: 0x0F380F, opacity: 0.08),
        border: Color(hex: 0x0F380F, opacity: 0.25),
        borderStrong: Color(hex: 0x0F380F, opacity: 0.5),
        text: Color(hex: 0x0F380F),
        textSecondary: Color(hex: 0x306230),
        textTertiary: Color(hex: 0x4F7A28),
        accent: Color(hex: 0x0F380F),
        onAccent: Color(hex: 0x9BBC0F),
        terminal: Color(hex: 0x0F380F),
        terminalText: Color(hex: 0x9BBC0F),
        terminalDim: Color(hex: 0x8BAC0F),
        success: Color(hex: 0x306230),
        warning: Color(hex: 0x6B5A00),
        danger: Color(hex: 0x8B1E1E),
        attention: Color(hex: 0x3F2B6B),
        cyan: Color(hex: 0x306230)
    )

    /// Low-contrast teal for long sessions.
    static let solar = Palette(
        background: Color(hex: 0x002B36),
        sidebar: Color(hex: 0x00313D),
        surface: Color(hex: 0x073642),
        surfaceHigh: Color(hex: 0x0B404E),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xEEE8D5),
        textSecondary: Color(hex: 0x93A1A1),
        textTertiary: Color(hex: 0x657B83),
        accent: Color(hex: 0xB58900),
        onAccent: Color(hex: 0x002B36),
        terminal: Color(hex: 0x00212B),
        terminalText: Color(hex: 0xEEE8D5),
        terminalDim: Color(hex: 0x657B83),
        success: Color(hex: 0x859900),
        warning: Color(hex: 0xCB4B16),
        danger: Color(hex: 0xDC322F),
        attention: Color(hex: 0x6C71C4),
        cyan: Color(hex: 0x2AA198)
    )

    /// Paper-white reader: ink on paper.
    static let eInk = Palette(
        background: Color(hex: 0xF4F4F0),
        sidebar: Color(hex: 0xEBEBE6),
        surface: Color(hex: 0xFBFBF8),
        surfaceHigh: Color(hex: 0xE6E6E0),
        recessed: Color.black.opacity(0.04),
        border: Color.black.opacity(0.12),
        borderStrong: Color.black.opacity(0.25),
        text: Color(hex: 0x111111),
        textSecondary: Color(hex: 0x555555),
        textTertiary: Color(hex: 0x8C8C8C),
        accent: Color(hex: 0x111111),
        onAccent: .white,
        terminal: Color(hex: 0x1A1A1A),
        terminalText: Color(hex: 0xF0F0EC),
        terminalDim: Color(hex: 0x8C8C8C),
        success: Color(hex: 0x2F6B2F),
        warning: Color(hex: 0x7A5A00),
        danger: Color(hex: 0x9B1C1C),
        attention: Color(hex: 0x4B3B7A),
        cyan: Color(hex: 0x333333)
    )

    /// Arctic slate with frost blue.
    static let fjord = Palette(
        background: Color(hex: 0x2E3440),
        sidebar: Color(hex: 0x2B303B),
        surface: Color(hex: 0x3B4252),
        surfaceHigh: Color(hex: 0x434C5E),
        recessed: Color.black.opacity(0.2),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xECEFF4),
        textSecondary: Color(hex: 0xB8C0CF),
        textTertiary: Color(hex: 0x7B8599),
        accent: Color(hex: 0x88C0D0),
        onAccent: Color(hex: 0x2E3440),
        terminal: Color(hex: 0x242933),
        terminalText: Color(hex: 0xE5E9F0),
        terminalDim: Color(hex: 0x7B8599),
        success: Color(hex: 0xA3BE8C),
        warning: Color(hex: 0xEBCB8B),
        danger: Color(hex: 0xBF616A),
        attention: Color(hex: 0xB48EAD),
        cyan: Color(hex: 0x8FBCBB)
    )

    /// City night navy with soft neon.
    static let neonNight = Palette(
        background: Color(hex: 0x1A1B26),
        sidebar: Color(hex: 0x16161E),
        surface: Color(hex: 0x24283B),
        surfaceHigh: Color(hex: 0x292E42),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xC0CAF5),
        textSecondary: Color(hex: 0x9AA5CE),
        textTertiary: Color(hex: 0x565F89),
        accent: Color(hex: 0x7AA2F7),
        onAccent: Color(hex: 0x1A1B26),
        terminal: Color(hex: 0x13141C),
        terminalText: Color(hex: 0xC0CAF5),
        terminalDim: Color(hex: 0x565F89),
        success: Color(hex: 0x9ECE6A),
        warning: Color(hex: 0xE0AF68),
        danger: Color(hex: 0xF7768E),
        attention: Color(hex: 0xBB9AF7),
        cyan: Color(hex: 0x7DCFFF)
    )

    /// Dark roast brown with a crema accent.
    static let espresso = Palette(
        background: Color(hex: 0x1B1411),
        sidebar: Color(hex: 0x201814),
        surface: Color(hex: 0x2A201B),
        surfaceHigh: Color(hex: 0x352922),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.16),
        text: Color(hex: 0xF2E6DA),
        textSecondary: Color(hex: 0xC2AA94),
        textTertiary: Color(hex: 0x86705E),
        accent: Color(hex: 0xD4A373),
        onAccent: Color(hex: 0x1B1411),
        terminal: Color(hex: 0x120D0B),
        terminalText: Color(hex: 0xF2E6DA),
        terminalDim: Color(hex: 0x86705E),
        success: Color(hex: 0x8FBF6A),
        warning: Color(hex: 0xE5B45A),
        danger: Color(hex: 0xE06C5A),
        attention: Color(hex: 0xC48FB8),
        cyan: Color(hex: 0xE0B48A)
    )

    /// Frosted translucent panels over a cool haze.
    static let liquidGlass = Palette(
        background: Color(hex: 0xE9EEF6),
        sidebar: Color(hex: 0xE1E8F2),
        surface: Color(hex: 0xFFFFFF, opacity: 0.72),
        surfaceHigh: Color(hex: 0xFFFFFF, opacity: 0.9),
        recessed: Color.black.opacity(0.04),
        border: Color.white.opacity(0.75),
        borderStrong: Color.black.opacity(0.12),
        text: Color(hex: 0x0B1220),
        textSecondary: Color(hex: 0x4A5568),
        textTertiary: Color(hex: 0x8A94A6),
        accent: Color(hex: 0x0A84FF),
        onAccent: .white,
        terminal: Color(hex: 0x0E1320),
        terminalText: Color(hex: 0xE8EEF8),
        terminalDim: Color(hex: 0x8A94A6),
        success: Color(hex: 0x30B65A),
        warning: Color(hex: 0xF0A020),
        danger: Color(hex: 0xF0443A),
        attention: Color(hex: 0xA05AF0),
        cyan: Color(hex: 0x0AB4FF)
    )

    /// Smoked glass panels on deep night.
    static let darkGlass = Palette(
        background: Color(hex: 0x0A0D14),
        sidebar: Color(hex: 0x0E121B),
        surface: Color.white.opacity(0.06),
        surfaceHigh: Color.white.opacity(0.1),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.12),
        borderStrong: Color.white.opacity(0.22),
        text: Color(hex: 0xF2F5FA),
        textSecondary: Color(hex: 0xA6AFC0),
        textTertiary: Color(hex: 0x6B7488),
        accent: Color(hex: 0x64B5FF),
        onAccent: Color(hex: 0x061224),
        terminal: Color(hex: 0x07090E),
        terminalText: Color(hex: 0xE8EDF5),
        terminalDim: Color(hex: 0x6B7488),
        success: Color(hex: 0x4ADE80),
        warning: Color(hex: 0xFBBF24),
        danger: Color(hex: 0xFF6B6B),
        attention: Color(hex: 0xC4A0FF),
        cyan: Color(hex: 0x7DD3FC)
    )

    /// Lilac-tinted glass with prismatic accents.
    static let prismGlass = Palette(
        background: Color(hex: 0x100C24),
        sidebar: Color(hex: 0x140F2C),
        surface: Color(hex: 0xB7A6FF, opacity: 0.08),
        surfaceHigh: Color(hex: 0xB7A6FF, opacity: 0.14),
        recessed: Color.black.opacity(0.3),
        border: Color.white.opacity(0.14),
        borderStrong: Color.white.opacity(0.26),
        text: Color(hex: 0xF5F2FF),
        textSecondary: Color(hex: 0xB9B0E0),
        textTertiary: Color(hex: 0x7A70A8),
        accent: Color(hex: 0xC4B5FD),
        onAccent: Color(hex: 0x140F2C),
        terminal: Color(hex: 0x0A0818),
        terminalText: Color(hex: 0xEDE9FE),
        terminalDim: Color(hex: 0x7A70A8),
        success: Color(hex: 0x6EE7B7),
        warning: Color(hex: 0xFCD34D),
        danger: Color(hex: 0xFDA4AF),
        attention: Color(hex: 0xF0ABFC),
        cyan: Color(hex: 0x67E8F9)
    )
}

extension Appearance {
    var palette: Palette {
        switch self {
        case .dusk: .dusk
        case .dawn: .dawn
        case .dark: .dark
        case .light: .light
        case .midnight: .midnight
        case .ember: .ember
        case .sand: .sand
        case .forest: .forest
        case .ocean: .ocean
        case .plum: .plum
        case .graphite: .graphite
        case .nebula: .nebula
        case .crimson: .crimson
        case .rose: .rose
        case .lavender: .lavender
        case .mint: .mint
        case .arctic: .arctic
        case .retro98: .retro98
        case .phosphor: .phosphor
        case .amber: .amber
        case .dos: .dos
        case .home64: .home64
        case .digitalRain: .digitalRain
        case .teletext: .teletext
        case .platinum: .platinum
        case .pinstripe: .pinstripe
        case .vaporwave: .vaporwave
        case .outrun: .outrun
        case .pocket: .pocket
        case .solar: .solar
        case .eInk: .eInk
        case .fjord: .fjord
        case .neonNight: .neonNight
        case .espresso: .espresso
        case .liquidGlass: .liquidGlass
        case .darkGlass: .darkGlass
        case .prismGlass: .prismGlass
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette.dark
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

/// Puts the palette of the theme chosen in Settings in the environment.
struct ThemedRoot<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder var content: Content

    var body: some View {
        content.environment(\.palette, model.appearance.palette)
    }
}

// MARK: - Type

enum EvaFont {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        FontRegistry.hasInter ? .custom("Inter", size: size).weight(weight) : .system(size: size, weight: weight)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        FontRegistry.hasMono ? .custom("JetBrains Mono", size: size).weight(weight) : .system(size: size, weight: weight, design: .monospaced)
    }

    /// Eva's own voice: greetings, her journal, what she says about herself.
    static func voice(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static let display = ui(28, .bold)
    static let headline = ui(18, .semibold)
    static let title = ui(15, .semibold)
    static let body = ui(14)
    static let bodySmall = ui(13)
    static let caption = ui(11)
    static let label = mono(11)
    static let labelSmall = mono(10)
}

enum FontRegistry {
    nonisolated(unsafe) private(set) static var hasInter = false
    nonisolated(unsafe) private(set) static var hasMono = false

    /// Registers Inter and JetBrains Mono from the app bundle for this process.
    static func registerBundledFonts() {
        let directories = [
            Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".cache/fonts"),
        ].compactMap { $0 }
        for directory in directories {
            guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { continue }
            for file in files where ["ttf", "otf"].contains(file.pathExtension.lowercased()) {
                CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
            }
        }
        hasInter = NSFont(name: "Inter", size: 12) != nil
        hasMono = NSFont(name: "JetBrains Mono", size: 12) != nil
    }
}

// MARK: - Building blocks

struct CardBackground: ViewModifier {
    @Environment(\.palette) private var palette
    var radius: CGFloat = 14
    var fill: Color?
    var stroke: Color?

    func body(content: Content) -> some View {
        content
            .background(fill ?? palette.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(stroke ?? palette.border, lineWidth: 1)
            )
    }
}

extension View {
    func card(radius: CGFloat = 14, fill: Color? = nil, stroke: Color? = nil) -> some View {
        modifier(CardBackground(radius: radius, fill: fill, stroke: stroke))
    }
}

/// Small monospaced tag, e.g. a role badge or "Task #8904".
struct Tag: View {
    @Environment(\.palette) private var palette
    let text: String
    var filled = false

    var body: some View {
        Text(text)
            .font(EvaFont.labelSmall)
            .lineLimit(1)
            .foregroundStyle(filled ? palette.onAccent : palette.textSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(filled ? palette.accent : palette.recessed, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(filled ? .clear : palette.border))
    }
}

/// A small status dot. Its busy pulse is a Core Animation layer animation, like the face's,
/// so it runs in the window server: a SwiftUI `repeatForever` animation would redraw and
/// re-lay out the whole window every frame for as long as Eva is busy.
struct StatusDot: NSViewRepresentable {
    let color: Color
    var pulsing = false

    func makeNSView(context: Context) -> StatusDotView {
        StatusDotView()
    }

    func updateNSView(_ view: StatusDotView, context: Context) {
        view.apply(color: NSColor(color), pulsing: pulsing)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: StatusDotView, context: Context) -> CGSize? {
        CGSize(width: 7, height: 7)
    }
}

final class StatusDotView: NSView {
    private let ring = CALayer()
    private let dot = CALayer()
    private var pulsing = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        ring.isHidden = true
        layer?.addSublayer(ring)
        layer?.addSublayer(dot)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sublayer in [ring, dot] {
            sublayer.frame = bounds
            sublayer.cornerRadius = bounds.width / 2
        }
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Layer animations are dropped when a view leaves its window; restart the pulse.
        if window != nil, pulsing { startPulse() }
    }

    func apply(color: NSColor, pulsing: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dot.backgroundColor = color.cgColor
        ring.backgroundColor = color.withAlphaComponent(0.35).cgColor
        CATransaction.commit()
        guard pulsing != self.pulsing else { return }
        self.pulsing = pulsing
        if pulsing {
            startPulse()
        } else {
            ring.removeAnimation(forKey: "pulse")
            ring.isHidden = true
        }
    }

    private func startPulse() {
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1
        scale.toValue = 2.4
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 1.6
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.repeatCount = .infinity
        group.isRemovedOnCompletion = false
        ring.isHidden = false
        ring.add(group, forKey: "pulse")
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EvaFont.ui(13, .semibold))
            .foregroundStyle(palette.onAccent)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(palette.accent.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EvaFont.ui(13, .medium))
            .foregroundStyle(tint ?? palette.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background((tint ?? palette.text).opacity(configuration.isPressed ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder((tint ?? palette.text).opacity(0.12)))
    }
}

struct ChipButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EvaFont.mono(12))
            .foregroundStyle(palette.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(palette.text.opacity(configuration.isPressed ? 0.1 : 0.03), in: Capsule())
            .overlay(Capsule().strokeBorder(palette.border))
    }
}

struct IconButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(palette.textSecondary)
            .frame(width: 28, height: 28)
            .background(palette.text.opacity(configuration.isPressed ? 0.12 : 0.0001), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// Section caption like "GENERATED ARTIFACTS".
struct Caption: View {
    @Environment(\.palette) private var palette
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(EvaFont.mono(10, .medium))
            .tracking(1.2)
            .foregroundStyle(palette.textTertiary)
    }
}
