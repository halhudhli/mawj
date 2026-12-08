import Foundation

/// A part of an episode that can be skipped: the intro, a recap, or the credits.
struct SkipSegment: Identifiable, Hashable {
    var id: String { "\(kind)-\(Int(start))" }
    let kind: String // intro, recap, outro
    let start: Double
    let end: Double

    var title: String {
        switch kind {
        case "recap": "تخطّي الملخص"
        case "outro": "تخطّي الختام"
        default: "تخطّي المقدمة"
        }
    }
}

/// Skip times from IntroDB (the same service as the tablet).
enum SkipSegments {
    static func fetch(imdb: String, season: Int?, episode: Int?) async -> [SkipSegment] {
        let base = Config.introDbURL
        guard !base.isEmpty, imdb.hasPrefix("tt") else { return [] }
        let url: String
        if let season, let episode, season > 0 {
            url = "\(base)/segments?imdb_id=\(imdb)&season=\(season)&episode=\(episode)"
        } else {
            url = "\(base)/segments?imdb_id=\(imdb)&is_movie=true"
        }
        guard let o = await Http.getJSON(url, ttl: 86400, timeout: 8) else { return [] }
        var out: [SkipSegment] = []
        for (key, kind) in [("intro", "intro"), ("recap", "recap"), ("outro", "outro")] {
            guard let seg = o.obj(key) else { continue }
            let start = Double(seg.str("start_sec") ?? "") ?? (Double(seg.str("start_ms") ?? "").map { $0 / 1000 })
            let end = Double(seg.str("end_sec") ?? "") ?? (Double(seg.str("end_ms") ?? "").map { $0 / 1000 })
            if let start, let end, end > start, start >= 0 { out.append(SkipSegment(kind: kind, start: start, end: end)) }
        }
        return out
    }
}
