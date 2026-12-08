import Foundation

/// One installed addon, read from its manifest.
struct Addon: Identifiable, Hashable {
    let manifestUrl: String
    let id: String
    let name: String
    let logo: String?
    let resources: [AddonResource]
    let types: [String]
    let idPrefixes: [String]
    var catalogs: [CatalogDef]

    var base: String {
        var b = manifestUrl
        if b.hasSuffix("/manifest.json") { b.removeLast("/manifest.json".count) }
        while b.hasSuffix("/") { b.removeLast() }
        return b
    }

    /// Whether this addon answers `resource` for this type and id.
    func serves(_ resource: String, type: String, id: String) -> Bool {
        guard let r = resources.first(where: { $0.name == resource }) else { return false }
        let ts = r.types ?? types
        let prefixes = r.idPrefixes ?? idPrefixes
        if !ts.isEmpty && !ts.contains(type) { return false }
        return prefixes.isEmpty || prefixes.contains { id.hasPrefix($0) }
    }
}

struct AddonResource: Hashable {
    let name: String
    let types: [String]?
    let idPrefixes: [String]?
}

struct CatalogDef: Identifiable, Hashable {
    let addonUrl: String
    let addonBase: String
    let addonName: String
    let type: String
    let id: String
    let name: String
    /// Needs an extra (search, genre...) to answer, so it isn't a home row.
    let needsExtra: Bool
    let searchable: Bool
    /// A name given in «الرئيسية» settings.
    var customTitle: String? = nil

    var key: String { "\(addonUrl)|\(type)|\(id)" }

    var title: String {
        if let customTitle, !customTitle.isEmpty { return customTitle }
        let typeName = type == "movie" ? "أفلام" : (type == "series" ? "مسلسلات" : type)
        return name.isEmpty ? typeName : "\(name) · \(typeName)"
    }
}

/// A title in a row or a result.
struct MetaPreview: Identifiable, Hashable, Codable {
    let id: String
    let type: String
    let name: String
    var poster: String?
    var background: String?
    var logo: String?
    var year: String?
    var rating: String?
    var description: String?
    var genres: [String] = []

    var isSeries: Bool { type == "series" || type == "anime" || type == "tv" }
}

struct Meta: Hashable {
    var preview: MetaPreview
    var runtime: String?
    var cast: [String]
    var directors: [String]
    var videos: [Episode]

    var seasons: [Int] {
        Array(Set(videos.map(\.season))).sorted { a, b in
            if a == 0 { return false }
            if b == 0 { return true }
            return a < b
        }
    }
}

struct Episode: Identifiable, Hashable, Codable {
    let id: String
    let season: Int
    let number: Int
    let title: String
    var thumbnail: String?
    var overview: String?
    var released: String?

    var code: String { season > 0 ? "م\(season) · ح\(number)" : "ح\(number)" }
}

struct Stream: Identifiable, Hashable, Codable {
    var id: String { url + "|" + addonName + "|" + name }
    let addonName: String
    let url: String
    let name: String
    let title: String
    var headers: [String: String] = [:]
    var quality: Int = 0
    var hdr: Bool = false
    var dolbyVision: Bool = false
    var sizeLabel: String? = nil
    var sizeBytes: Int64 = 0
    var bingeGroup: String? = nil
    var source: String? = nil
    var codec: String? = nil
    var tenBit: Bool = false
    var hdrLabel: String? = nil
    var audio: String? = nil
    var cached: Bool = false
    var seeders: Int? = nil
    var file: String? = nil
    var fileIdx: Int? = nil

    /// A torrent from the addon (needs a debrid service to play).
    var isTorrent: Bool { url.hasPrefix("magnet:") }

    /// «WEB-DL · HEVC · 10-bit», or the first line the addon sent.
    var releaseLine: String {
        let parts = [source, codec, tenBit ? "10-bit" : nil].compactMap { $0 }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        let first = title.split(separator: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? name
    }

    var qualityLabel: String? {
        switch quality {
        case 2160: "4K"
        case 1440: "1440p"
        case 1080: "1080p"
        case 720: "720p"
        case 480: "480p"
        default: nil
        }
    }
}

struct Subtitle: Hashable, Codable {
    let url: String
    let lang: String
    let label: String
}

/// What the player needs to play one thing and remember where it stopped.
struct PlayRequest: Identifiable, Hashable {
    let id = UUID()
    let meta: MetaPreview
    let videoId: String
    let episode: Episode?
    let stream: Stream
    let startMs: Int64
    /// The next episode, for «الحلقة التالية».
    var next: Episode? = nil
}

/// A saved position for «متابعة المشاهدة».
struct Progress: Identifiable, Hashable, Codable {
    var id: String { meta.id }
    let meta: MetaPreview
    let videoId: String
    let season: Int
    let episode: Int
    let episodeTitle: String?
    let positionMs: Int64
    let durationMs: Int64
    let updatedAt: Int64

    var fraction: Double { durationMs > 0 ? min(1, max(0, Double(positionMs) / Double(durationMs))) : 0 }

    var remainingLabel: String {
        let left = max(0, durationMs - positionMs) / 60_000
        if left >= 60 { return "متبقٍّ \(left / 60) س \(left % 60) د" }
        return "متبقٍّ \(left) د"
    }
}

extension Date {
    var millis: Int64 { Int64(timeIntervalSince1970 * 1000) }
}
