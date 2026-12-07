import SwiftUI

/// The seven Mawj worlds (themes). Each one carries its colours; the scene behind the pages is drawn
/// by `MawjWorldScene`, and «بحر موج» can also play the filmed sea.
enum MawjWorld: String, CaseIterable, Identifiable, Codable {
    case sea, dawn, dunes, aurora, reef, galaxy, sadu

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sea: "بحر موج"
        case .dawn: "الفجر"
        case .dunes: "كثبان"
        case .aurora: "الشفق"
        case .reef: "المرجان"
        case .galaxy: "المجرة"
        case .sadu: "السدو"
        }
    }

    var blurb: String {
        switch self {
        case .sea: "ليل البحر تحت القمر، وموج يتحرك بهدوء."
        case .dawn: "رمل عاجي وبحر فضي وذهب أعمق للقراءة نهاراً."
        case .dunes: "ليل الصحراء، هلال وكثبان نحاسية."
        case .aurora: "ليل الشمال، أشرطة خضراء وبنفسجية فوق الجبال."
        case .reef: "تحت الماء، أشعة نور وفقاعات ومرجان وردي."
        case .galaxy: "سماء الليل، سديم بنفسجي يدور ببطء ونجوم تلمع."
        case .sadu: "نقش السدو، عنابي وأسود وذهبي."
        }
    }

    var palette: MawjPalette {
        switch self {
        case .sea: MawjPalette(accent: 0xD6B36A, accentDeep: 0xA9843F, accentLight: 0xF1DDA6, onAccent: 0x070D14,
                               background: 0x070D14, elevated: 0x0D1620, card: 0x121C26, moon: 0xF1DDA6, moonDark: 0x26323F, light: false)
        case .dawn: MawjPalette(accent: 0x9A7429, accentDeep: 0x7A5A1C, accentLight: 0xC9A050, onAccent: 0xFFFAF0,
                                background: 0xF3E9D8, elevated: 0xFBF5EA, card: 0xFFFAF1, moon: 0x9A7429, moonDark: 0xD9C9AE, light: true)
        case .dunes: MawjPalette(accent: 0xE0A060, accentDeep: 0xB07440, accentLight: 0xF2D39A, onAccent: 0x1C100A,
                                 background: 0x170F12, elevated: 0x221619, card: 0x2C1C1E, moon: 0xF2D39A, moonDark: 0x4A2F24, light: false)
        case .aurora: MawjPalette(accent: 0x4CF0B8, accentDeep: 0x2BB88A, accentLight: 0xA8F7DC, onAccent: 0x02150F,
                                  background: 0x03121A, elevated: 0x081C24, card: 0x0C252D, moon: 0xA8F7DC, moonDark: 0x16323A, light: false)
        case .reef: MawjPalette(accent: 0xFF8A73, accentDeep: 0xD9644F, accentLight: 0xFFC2B4, onAccent: 0x2A0C06,
                                background: 0x062C37, elevated: 0x0A3644, card: 0x0F4150, moon: 0xFFC2B4, moonDark: 0x0F4250, light: false)
        case .galaxy: MawjPalette(accent: 0xC08CFF, accentDeep: 0x8E5CE0, accentLight: 0xE9DCFF, onAccent: 0x12072A,
                                  background: 0x07051A, elevated: 0x100C28, card: 0x171236, moon: 0xE9DCFF, moonDark: 0x231A46, light: false)
        case .sadu: MawjPalette(accent: 0xE3B04B, accentDeep: 0xB8862E, accentLight: 0xF1E6D0, onAccent: 0x1C0A0D,
                                background: 0x1C0A0D, elevated: 0x261014, card: 0x311519, moon: 0xF1E6D0, moonDark: 0x4A1C22, light: false)
        }
    }

    /// Only the sea has a filmed video for now; the others join as their videos arrive.
    var videoName: String? { self == .sea ? "sea" : nil }
    var stillName: String? { self == .sea ? "mawj_world_sea_still" : nil }
}

struct MawjPalette {
    let accent: Color
    let accentDeep: Color
    let accentLight: Color
    let onAccent: Color
    let background: Color
    let elevated: Color
    let card: Color
    let moon: Color
    let moonDark: Color
    let light: Bool

    init(accent: UInt32, accentDeep: UInt32, accentLight: UInt32, onAccent: UInt32,
         background: UInt32, elevated: UInt32, card: UInt32, moon: UInt32, moonDark: UInt32, light: Bool) {
        self.accent = Color(hex: accent)
        self.accentDeep = Color(hex: accentDeep)
        self.accentLight = Color(hex: accentLight)
        self.onAccent = Color(hex: onAccent)
        self.background = Color(hex: background)
        self.elevated = Color(hex: elevated)
        self.card = Color(hex: card)
        self.moon = Color(hex: moon)
        self.moonDark = Color(hex: moonDark)
        self.light = light
    }

    /// Main text and the softer second line.
    var ink: Color { light ? Color(hex: 0x13202B) : Color(hex: 0xF4F1EA) }
    var muted: Color { light ? Color(hex: 0x5B6670) : Color(hex: 0xA2ABB5) }
    var line: Color { light ? Color.black.opacity(0.08) : Color.white.opacity(0.09) }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// The world in use, picked by time of day when «الثيم حسب الوقت» is on (the dawn by day).
@MainActor
func currentWorld(_ store: Store, now: Date = Date()) -> MawjWorld {
    guard store.feature(.themeByTime) else { return store.world }
    let hour = Calendar.current.component(.hour, from: now)
    let day = (6..<17).contains(hour)
    if day { return .dawn }
    return store.world == .dawn ? .sea : store.world
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = MawjWorld.sea.palette
}

extension EnvironmentValues {
    var mawj: MawjPalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}
