import Foundation
import Observation

/// «دليل الحلقات الحشو»: marks filler episodes of long anime (Conan, One Piece, Naruto…) and lets
/// autoplay pass over them («تخطّي الحشو تلقائياً»). Lists come from animefillerlist.com (absolute
/// episode numbers), kept for a week; episodes are matched by their position across the seasons.
@MainActor
@Observable
final class Filler {
    static let shared = Filler()
    enum Kind { case filler, mixed }

    private(set) var byVideo: [String: Kind] = [:]

    func kind(_ videoId: String) -> Kind? { byVideo[videoId] }

    private static let aliases: [String: String] = [
        "case closed": "detective-conan", "المحقق كونان": "detective-conan", "ون بيس": "one-piece", "ناروتو": "naruto",
        "ناروتو شيبودن": "naruto-shippuden", "naruto shippuden": "naruto-shippuden", "naruto: shippuden": "naruto-shippuden",
        "bleach: thousand-year blood war": "bleach", "boruto: naruto next generations": "boruto-naruto-next-generations",
        "دراغون بول": "dragon-ball", "هنتر x هنتر": "hunter-x-hunter-2011", "hunter x hunter": "hunter-x-hunter-2011",
        "fairy tail": "fairy-tail", "black clover": "black-clover",
    ]

    private static func slug(_ name: String) -> String {
        let lower = name.trimmingCharacters(in: .whitespaces).lowercased()
        if let a = aliases[lower] { return a }
        var out = ""
        for ch in lower { out.append(("a"..."z").contains(ch) || ("0"..."9").contains(ch) ? ch : "-") }
        while out.contains("--") { out = out.replacingOccurrences(of: "--", with: "-") }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    private static func ranges(_ text: String) -> Set<Int> {
        var out = Set<Int>()
        let clean = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for part in clean.split(whereSeparator: { $0 == "," || $0 == "\n" }) {
            let bits = part.split(separator: "-").map { $0.trimmingCharacters(in: .whitespaces) }
            if bits.count == 2, let a = Int(bits[0]), let b = Int(bits[1]), b >= a, b - a < 2000 { out.formUnion(a...b) }
            else if let n = Int(part.trimmingCharacters(in: .whitespaces)) { out.insert(n) }
        }
        return out
    }

    /// "F:1,2|M:3" from a show page.
    private static func parse(_ html: String) -> String? {
        var filler = Set<Int>(), mixed = Set<Int>()
        let block = try? NSRegularExpression(pattern: "<div class=\"(filler|mixed_canon/filler)\"[^>]*>.*?<span class=\"Episodes\">(.*?)</span>", options: [.dotMatchesLineSeparators])
        let ns = html as NSString
        for m in block?.matches(in: html, range: NSRange(location: 0, length: ns.length)) ?? [] {
            let set = ranges(ns.substring(with: m.range(at: 2)))
            if ns.substring(with: m.range(at: 1)) == "filler" { filler.formUnion(set) } else { mixed.formUnion(set) }
        }
        if filler.isEmpty && mixed.isEmpty {
            let row = try? NSRegularExpression(pattern: "<tr[^>]*class=\"([^\"]*)\"[^>]*>\\s*<td class=\"Number\">\\s*(\\d+)", options: [.dotMatchesLineSeparators])
            for m in row?.matches(in: html, range: NSRange(location: 0, length: ns.length)) ?? [] {
                let cls = ns.substring(with: m.range(at: 1))
                guard let n = Int(ns.substring(with: m.range(at: 2))) else { continue }
                if cls.contains("mixed") { mixed.insert(n) } else if cls.split(separator: " ").contains("filler") { filler.insert(n) }
            }
        }
        if filler.isEmpty && mixed.isEmpty { return nil }
        return "F:" + filler.sorted().map(String.init).joined(separator: ",") + "|M:" + mixed.sorted().map(String.init).joined(separator: ",")
    }

    private func list(for meta: Meta) async -> String? {
        let key = "filler:\(meta.preview.id)"
        let d = UserDefaults.standard
        if let cached = d.string(forKey: key), let at = Double(cached.split(separator: "\n").first ?? ""),
           Date().timeIntervalSince1970 - at < 7 * 86400 {
            let body = cached.split(separator: "\n", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
            return body.hasPrefix("F:") ? body : nil
        }
        var names = [meta.preview.name]
        if meta.preview.id.hasPrefix("tt"), let en = await Tmdb.englishName(imdb: String(meta.preview.id.split(separator: ":")[0])) { names.append(en) }
        var found: String?
        for n in Array(Set(names)) {
            let s = Self.slug(n)
            guard !s.isEmpty, let html = await LiveTv.fetchText("https://www.animefillerlist.com/shows/\(s)") else { continue }
            if let f = Self.parse(html) { found = f; break }
        }
        d.set("\(Date().timeIntervalSince1970)\n\(found ?? "none")", forKey: key)
        return found
    }

    private static func looksLikeAnime(_ m: Meta) -> Bool {
        let g = m.preview.genres.joined(separator: " ").lowercased()
        let id = m.preview.id
        return id.hasPrefix("kitsu:") || id.hasPrefix("mal:") || id.hasPrefix("anilist:") || g.contains("anime") || g.contains("animation")
            || g.contains("أنمي") || g.contains("رسوم")
    }

    /// Loads the list for a long anime series and marks its episodes.
    func load(_ meta: Meta) async {
        guard Self.looksLikeAnime(meta) else { return }
        let eps = meta.videos.filter { $0.season > 0 }.sorted { ($0.season, $0.number) < ($1.season, $1.number) }
        guard eps.count >= 24, let list = await list(for: meta) else { return }
        let fPart = list.dropFirst(2).split(separator: "|").first ?? ""
        let filler = Set(fPart.split(separator: ",").compactMap { Int($0) })
        let mixed = Set((list.components(separatedBy: "|M:").dropFirst().first ?? "").split(separator: ",").compactMap { Int($0) })
        let single = eps.allSatisfy { $0.season == eps.first?.season }
        for (i, e) in eps.enumerated() {
            let n = single ? e.number : i + 1
            if filler.contains(n) { byVideo[e.id] = .filler } else if mixed.contains(n) { byVideo[e.id] = .mixed }
        }
    }

    /// The next episode after `index` in `videos`, passing over filler when skipping is on.
    func next(after index: Int, in videos: [Episode], skip: Bool) -> Episode? {
        var i = index + 1
        while i < videos.count {
            let e = videos[i]
            if !(skip && byVideo[e.id] == .filler) { return e }
            i += 1
        }
        return nil
    }
}
