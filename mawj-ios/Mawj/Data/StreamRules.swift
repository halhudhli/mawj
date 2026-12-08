import Foundation
import Observation
import SwiftUI

/// «المصدر الذكي»: rules that rank the sources, and play the best one at once (as on the tablet).
struct SmartRules: Codable, Equatable {
    var enabled = false
    /// 0 any, 720, 1080, 2160.
    var minQuality = 1080
    /// 0 no limit (GB).
    var maxSizeGb = 0
    var preferWords = ""
    var avoidWords = "CAM, TS, HDCAM, TELESYNC"
    var preferArabicSubs = true
}

/// One badge from a badge pack: a pattern over the source's text and a picture (or a coloured tag).
struct StreamBadge: Codable, Hashable {
    var name: String
    var pattern: String
    var imageURL: String
    var enabled: Bool
    var tagColor: String
    var tagStyle: String
    var borderColor: String
}

struct BadgePack: Codable, Hashable, Identifiable {
    var id: String { url }
    let url: String
    var badges: [StreamBadge]
    var active: Bool
}

@MainActor
@Observable
final class StreamRules {
    static let shared = StreamRules()
    @ObservationIgnored private let d = UserDefaults.standard

    var smart: SmartRules = UserDefaults.standard.data(forKey: "streams.smart").flatMap { try? JSONDecoder().decode(SmartRules.self, from: $0) } ?? SmartRules() {
        didSet { if let data = try? JSONEncoder().encode(smart) { d.set(data, forKey: "streams.smart") } }
    }
    var packs: [BadgePack] = UserDefaults.standard.data(forKey: "streams.badges").flatMap { try? JSONDecoder().decode([BadgePack].self, from: $0) } ?? [] {
        didSet { if let data = try? JSONEncoder().encode(packs) { d.set(data, forKey: "streams.badges") }; compiled = nil }
    }
    var showSizeBadge: Bool = (UserDefaults.standard.object(forKey: "streams.sizeBadge") as? Bool) ?? true { didSet { d.set(showSizeBadge, forKey: "streams.sizeBadge") } }
    @ObservationIgnored private var compiled: [(StreamBadge, NSRegularExpression)]?

    nonisolated static let backupKeys = ["streams.smart", "streams.badges", "streams.sizeBadge"]

    // MARK: smart source

    private static func words(_ s: String) -> [String] {
        s.split { $0 == "," || $0 == "،" }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// The same list, best first; a source breaking a hard rule goes to the end.
    func rank(_ list: [Stream]) -> [Stream] {
        let r = smart
        guard r.enabled, list.count > 1 else { return list }
        let avoid = Self.words(r.avoidWords)
        let prefer = Self.words(r.preferWords)
        let arabic = try? NSRegularExpression(pattern: "arabic|\\bara\\b|عربي|multi.?sub", options: .caseInsensitive)
        func score(_ s: Stream, _ i: Int) -> Double {
            let t = "\(s.name) \(s.title) \(s.file ?? "")"
            var v = 0.0
            if avoid.contains(where: { t.localizedCaseInsensitiveContains($0) }) { v -= 10_000 }
            if r.minQuality > 0 && s.quality > 0 && s.quality < r.minQuality { v -= 3_000 }
            if r.maxSizeGb > 0 && s.sizeBytes > Int64(r.maxSizeGb) * 1_073_741_824 { v -= 2_000 }
            v += Double(s.quality) / 10
            if prefer.contains(where: { t.localizedCaseInsensitiveContains($0) }) { v += 400 }
            if r.preferArabicSubs, let arabic, arabic.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil { v += 250 }
            return v - Double(i) * 0.01
        }
        return list.enumerated().map { ($0.element, score($0.element, $0.offset)) }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    // MARK: badge packs

    /// Imports a badge pack (the tablet's JSON: filters with name, pattern, imageURL, colours).
    func importPack(_ raw: String) async -> String? {
        var url = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return "يُكتب رابط الحزمة." }
        if !url.hasPrefix("http") { url = "https://" + url }
        guard packs.count < 5 || packs.contains(where: { $0.url == url }) else { return "الحد خمس حزم." }
        guard let o = await Http.getJSON(url, ttl: 0, timeout: 20) else { return "تعذّر قراءة الحزمة." }
        let badges: [StreamBadge] = o.arr("filters").compactMap { f in
            guard let name = f.str("name")?.trimmingCharacters(in: .whitespaces), !name.isEmpty,
                  let pattern = f.str("pattern")?.trimmingCharacters(in: .whitespaces), !pattern.isEmpty else { return nil }
            return StreamBadge(name: name, pattern: pattern, imageURL: f.str("imageURL") ?? "", enabled: (f["isEnabled"] as? Bool) ?? true,
                               tagColor: f.str("tagColor") ?? "", tagStyle: f.str("tagStyle") ?? "", borderColor: f.str("borderColor") ?? "")
        }
        guard !badges.isEmpty else { return "لا توجد شارات صالحة في الحزمة." }
        var next = packs.filter { $0.url != url }.map { var p = $0; p.active = false; return p }
        next.append(BadgePack(url: url, badges: badges, active: true))
        packs = next
        return nil
    }

    func activate(_ url: String) { packs = packs.map { var p = $0; p.active = p.url == url; return p } }
    func remove(_ url: String) {
        packs.removeAll { $0.url == url }
        if !packs.isEmpty && !packs.contains(where: \.active) { packs[0].active = true }
    }

    func badges(for s: Stream) -> [StreamBadge] {
        if compiled == nil {
            compiled = (packs.first(where: \.active)?.badges ?? []).filter(\.enabled).compactMap { b in
                (try? NSRegularExpression(pattern: b.pattern)).map { (b, $0) }
            }
        }
        guard let compiled, !compiled.isEmpty else { return [] }
        let text = [s.file, s.name, s.title, s.addonName].compactMap { $0 }.joined(separator: " ")
        let range = NSRange(text.startIndex..., in: text)
        var seen = Set<String>()
        var out: [StreamBadge] = []
        for (b, re) in compiled where re.firstMatch(in: text, range: range) != nil {
            let key = (b.imageURL.isEmpty ? b.name : b.imageURL).lowercased()
            if seen.insert(key).inserted { out.append(b) }
        }
        return out
    }
}

extension Color {
    /// #RRGGBB or #AARRGGBB (the badge packs' colours).
    init?(badgeHex: String) {
        var s = badgeHex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard let v = UInt64(s, radix: 16), s.count == 6 || s.count == 8 else { return nil }
        let a = s.count == 8 ? Double((v >> 24) & 0xFF) / 255 : 1
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: a)
    }
}

/// «أقسام صفحة العمل»: which parts of a title's page show (as the tablet's meta-screen settings).
@MainActor
@Observable
final class TitleSections {
    static let shared = TitleSections()
    static let all: [(key: String, title: String, detail: String)] = [
        ("overview", "القصة", "نبذة العمل"),
        ("actions", "أدوات العمل", "الملاحظات والعبارات المحفوظة وأفكار موج"),
        ("companion", "رفيق موج", "الأسئلة والمعلومات عن العمل"),
        ("cast", "طاقم العمل", "الممثلون والإخراج والكتابة"),
        ("episodes", "الحلقات", "المواسم وحلقاتها"),
        ("collection", "السلسلة", "أجزاء الفيلم بترتيب المشاهدة"),
        ("media", "الوسائط", "الصور والشعارات والفيديوهات وشارات الأنمي"),
        ("similar", "أعمال مشابهة", "اقتراحات من TMDB"),
        ("production", "الإنتاج", "شركات الإنتاج والشبكات"),
    ]
    var hidden: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "settings.titleHidden") ?? []) {
        didSet { UserDefaults.standard.set(Array(hidden), forKey: "settings.titleHidden") }
    }
    func shows(_ key: String) -> Bool { !hidden.contains(key) }
}
