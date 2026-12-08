import CoreText
import Foundation
import Observation
import SwiftUI

/// The tablet's settings pages that are not switches: playback, «متابعة المشاهدة», the home page,
/// the poster cards, the opening screen and the fonts. Kept in UserDefaults (and in the backup).
@MainActor
@Observable
final class AppSettings {
    struct FontFailure: Error { let message: String }
    static let shared = AppSettings()
    @ObservationIgnored private let d = UserDefaults.standard

    // MARK: playback
    /// "" (Mawj's player), or an installed player: vlc, infuse, outplayer, nplayer.
    var externalPlayer: String = UserDefaults.standard.string(forKey: "settings.externalPlayer") ?? "" { didSet { d.set(externalPlayer, forKey: "settings.externalPlayer") } }

    // MARK: continue watching
    /// "wide" or "poster".
    var continueStyle: String = UserDefaults.standard.string(forKey: "settings.continueStyle") ?? "wide" { didSet { d.set(continueStyle, forKey: "settings.continueStyle") } }

    // MARK: home
    var showHero: Bool = (UserDefaults.standard.object(forKey: "settings.showHero") as? Bool) ?? true { didSet { d.set(showHero, forKey: "settings.showHero") } }
    /// "fullBleed" (Mawj's default) or "card".
    var heroStyle: String = UserDefaults.standard.string(forKey: "settings.heroStyle") ?? "fullBleed" { didSet { d.set(heroStyle, forKey: "settings.heroStyle") } }
    var hiddenRows: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "settings.hiddenRows") ?? []) { didSet { d.set(Array(hiddenRows), forKey: "settings.hiddenRows") } }
    var rowOrder: [String] = UserDefaults.standard.stringArray(forKey: "settings.rowOrder") ?? [] { didSet { d.set(rowOrder, forKey: "settings.rowOrder") } }
    var rowNames: [String: String] = (UserDefaults.standard.dictionary(forKey: "settings.rowNames") as? [String: String]) ?? [:] { didSet { d.set(rowNames, forKey: "settings.rowNames") } }

    // MARK: posters
    /// compact, dense, standard, balanced, comfort, large.
    var posterWidth: String = UserDefaults.standard.string(forKey: "settings.posterWidth") ?? "standard" { didSet { d.set(posterWidth, forKey: "settings.posterWidth") } }
    /// sharp, subtle, classic, rounded, pill.
    var posterRadius: String = UserDefaults.standard.string(forKey: "settings.posterRadius") ?? "rounded" { didSet { d.set(posterRadius, forKey: "settings.posterRadius") } }
    var posterHideLabels: Bool = UserDefaults.standard.bool(forKey: "settings.posterHideLabels") { didSet { d.set(posterHideLabels, forKey: "settings.posterHideLabels") } }

    var posterScale: CGFloat {
        switch posterWidth {
        case "compact": 0.82
        case "dense": 0.9
        case "balanced": 1.08
        case "comfort": 1.16
        case "large": 1.28
        default: 1
        }
    }

    var posterCorner: CGFloat {
        switch posterRadius {
        case "sharp": 2
        case "subtle": 8
        case "classic": 12
        case "pill": 28
        default: 16
        }
    }

    // MARK: opening screen
    var splash: Bool = (UserDefaults.standard.object(forKey: "settings.splash") as? Bool) ?? true { didSet { d.set(splash, forKey: "settings.splash") } }
    var splashSeconds: Double = (UserDefaults.standard.object(forKey: "settings.splashSeconds") as? Double) ?? 2.5 { didSet { d.set(splashSeconds, forKey: "settings.splashSeconds") } }

    // MARK: fonts
    /// The running-text font: a bundled one or one added from Files (its PostScript name).
    var bodyFont: String = UserDefaults.standard.string(forKey: "settings.bodyFont") ?? MawjFont.cairo { didSet { d.set(bodyFont, forKey: "settings.bodyFont"); MawjFont.text = bodyFont } }
    var addedFonts: [String] = UserDefaults.standard.stringArray(forKey: "settings.addedFonts") ?? [] { didSet { d.set(addedFonts, forKey: "settings.addedFonts") } }

    nonisolated static let backupKeys = ["settings.externalPlayer", "settings.continueStyle", "settings.showHero", "settings.heroStyle", "settings.hiddenRows",
                             "settings.rowOrder", "settings.rowNames", "settings.posterWidth", "settings.posterRadius", "settings.posterHideLabels",
                             "settings.splash", "settings.splashSeconds", "settings.bodyFont"]

    private init() {
        MawjFont.text = bodyFont
        registerAddedFonts()
    }

    /// The home rows in the chosen order, without the hidden ones, with their chosen names.
    func arrange(_ rows: [CatalogDef]) -> [CatalogDef] {
        sortByOrder(rows)
            .filter { !hiddenRows.contains($0.key) }
            .map { d in var c = d; c.customTitle = rowNames[d.key]; return c }
    }

    /// Rows in the saved order; rows not placed yet keep their own order after them.
    func sortByOrder(_ rows: [CatalogDef]) -> [CatalogDef] {
        var rank: [String: Int] = [:]
        for (i, k) in rowOrder.enumerated() { rank[k] = i }
        let indexed: [(Int, CatalogDef)] = rows.enumerated().map { (i, d) in (rank[d.key] ?? (10_000 + i), d) }
        return indexed.sorted { $0.0 < $1.0 }.map { $0.1 }
    }

    func title(_ def: CatalogDef) -> String { rowNames[def.key].flatMap { $0.isEmpty ? nil : $0 } ?? def.title }

    // MARK: added fonts (Files → Mawj → Fonts)

    static var fontsFolder: URL {
        let f = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Fonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }

    private func registerAddedFonts() {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.fontsFolder, includingPropertiesForKeys: nil)) ?? []
        for f in files { CTFontManagerRegisterFontsForURL(f as CFURL, .process, nil) }
    }

    /// Copies a ttf/otf picked from Files and registers it. Returns its name, or a message.
    func addFont(_ url: URL) -> Result<String, FontFailure> {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard ["ttf", "otf"].contains(url.pathExtension.lowercased()) else { return .failure(FontFailure(message: "هذا الملف ليس خطاً (ttf أو otf).")) }
        guard let data = try? Data(contentsOf: url), let provider = CGDataProvider(data: data as CFData), let font = CGFont(provider),
              let name = font.postScriptName as String? else { return .failure(FontFailure(message: "تعذّرت إضافة الخط، تُرجى المحاولة مرة أخرى.")) }
        let dest = Self.fontsFolder.appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.removeItem(at: dest)
        guard (try? data.write(to: dest)) != nil else { return .failure(FontFailure(message: "تعذّرت إضافة الخط، تُرجى المحاولة مرة أخرى.")) }
        CTFontManagerRegisterFontsForURL(dest as CFURL, .process, nil)
        if !addedFonts.contains(name) { addedFonts.append(name) }
        return .success(name)
    }

    func removeFont(_ name: String) {
        addedFonts.removeAll { $0 == name }
        if bodyFont == name { bodyFont = MawjFont.cairo }
    }
}

/// Opening an installed player with a stream («مشغّل خارجي»).
enum ExternalPlayer {
    static let all: [(key: String, name: String)] = [("vlc", "VLC"), ("infuse", "Infuse"), ("outplayer", "Outplayer"), ("nplayer", "nPlayer")]

    static func url(_ key: String, stream: String) -> URL? {
        let enc = Http.enc(stream)
        switch key {
        case "vlc": return URL(string: "vlc-x-callback://x-callback-url/stream?url=\(enc)")
        case "infuse": return URL(string: "infuse://x-callback-url/play?url=\(enc)")
        case "outplayer": return URL(string: "outplayer://\(stream)")
        case "nplayer": return URL(string: "nplayer-\(stream)")
        default: return nil
        }
    }
}
