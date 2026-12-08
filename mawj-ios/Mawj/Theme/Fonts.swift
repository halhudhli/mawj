import SwiftUI

/// Mawj's type: Thmanyah serif display for titles, Cairo for running text, the swash for the logo,
/// Katibeh for hand-written touches. All shipped in the app (listed in Info.plist → UIAppFonts).
enum MawjFont {
    static let display = "thmanyahserifdisplay-Regular"
    static let displayBold = "thmanyahserifdisplay-Bold"
    static let cairo = "Cairo-Regular"
    /// The running-text font («الخطوط» in the settings picks it).
    nonisolated(unsafe) static var text = UserDefaults.standard.string(forKey: "settings.bodyFont") ?? "Cairo-Regular"
    static let swash = "thmanyahserifdisplay-Swash-Black"
    static let textSwash = "thmanyahseriftext-Swash-Regular"
    static let hand = "Katibeh-Regular"

    static func title(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom(displayBold, size: size, relativeTo: style)
    }

    static func heading(_ size: CGFloat, relativeTo style: Font.TextStyle = .headline) -> Font {
        .custom(display, size: size, relativeTo: style)
    }

    static func body(_ size: CGFloat = 15, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(text, size: size, relativeTo: style)
    }

    static func logo(_ size: CGFloat) -> Font {
        .custom(swash, size: size, relativeTo: .largeTitle)
    }
}
