import Foundation

// «المجموعات»: the tablet's collections and their folders, in Nuvio's own JSON shape (the same
// file imports and exports, and the account keeps them in sync). Each folder lists titles from one or
// more sources: an addon catalog, or TMDB (a collection, a studio, a network, a person, a list or a
// discover query).

struct MawjCollection: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var backdropImageUrl: String?
    var pinToTop: Bool?
    var viewMode: String?
    var showAllTab: Bool?
    var folders: [MawjFolder]

    init(id: String = UUID().uuidString, title: String, folders: [MawjFolder] = []) {
        self.id = id
        self.title = title
        self.folders = folders
        viewMode = "TABBED_GRID"
        showAllTab = true
        pinToTop = false
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        backdropImageUrl = try? c.decode(String.self, forKey: .backdropImageUrl)
        pinToTop = try? c.decode(Bool.self, forKey: .pinToTop)
        viewMode = try? c.decode(String.self, forKey: .viewMode)
        showAllTab = try? c.decode(Bool.self, forKey: .showAllTab)
        folders = (try? c.decode([MawjFolder].self, forKey: .folders)) ?? []
    }
}

struct MawjFolder: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var coverImageUrl: String?
    var coverEmoji: String?
    /// poster, landscape (wide) or square.
    var tileShape: String
    var hideTitle: Bool
    var sources: [CollectionSource]

    init(id: String = UUID().uuidString, title: String, emoji: String? = nil, cover: String? = nil, tileShape: String = "poster", sources: [CollectionSource] = []) {
        self.id = id
        self.title = title
        coverEmoji = emoji
        coverImageUrl = cover
        self.tileShape = tileShape
        hideTitle = false
        self.sources = sources
    }

    private enum CodingKeys: String, CodingKey { case id, title, coverImageUrl, coverEmoji, tileShape, hideTitle, sources, catalogSources }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        coverImageUrl = try? c.decode(String.self, forKey: .coverImageUrl)
        coverEmoji = try? c.decode(String.self, forKey: .coverEmoji)
        tileShape = (try? c.decode(String.self, forKey: .tileShape)) ?? "poster"
        hideTitle = (try? c.decode(Bool.self, forKey: .hideTitle)) ?? false
        var list = (try? c.decode([CollectionSource].self, forKey: .sources)) ?? []
        if list.isEmpty, let old = try? c.decode([OldCatalogSource].self, forKey: .catalogSources) {
            list = old.map { CollectionSource(provider: "addon", addonId: $0.addonId, type: $0.type, catalogId: $0.catalogId, genre: $0.genre) }
        }
        sources = list
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(coverImageUrl, forKey: .coverImageUrl)
        try c.encodeIfPresent(coverEmoji, forKey: .coverEmoji)
        try c.encode(tileShape, forKey: .tileShape)
        try c.encode(hideTitle, forKey: .hideTitle)
        try c.encode(sources, forKey: .sources)
    }

    private struct OldCatalogSource: Codable { let addonId: String; let type: String; let catalogId: String; let genre: String? }

    var label: String { [coverEmoji, title].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " ") }
}

/// One place a folder takes its titles from (Nuvio's CollectionSource).
struct CollectionSource: Codable, Hashable, Identifiable {
    var provider: String = "addon"
    var addonId: String?
    var type: String?
    var catalogId: String?
    var genre: String?
    /// LIST, COLLECTION, COMPANY, NETWORK, DISCOVER, PERSON, DIRECTOR.
    var tmdbSourceType: String?
    var title: String?
    var tmdbId: Int?
    var traktListId: Int?
    var mediaType: String?
    var sortBy: String?
    var sortHow: String?

    var id: String { "\(provider)|\(addonId ?? "")|\(type ?? "")|\(catalogId ?? "")|\(genre ?? "")|\(tmdbSourceType ?? "")|\(tmdbId ?? 0)|\(mediaType ?? "")|\(sortBy ?? "")" }
    var isTmdb: Bool { provider.lowercased() == "tmdb" }
    var isTrakt: Bool { provider.lowercased() == "trakt" }

    /// The tab name in a folder.
    var displayName: String {
        if let title, !title.isEmpty { return title }
        if isTmdb {
            switch (tmdbSourceType ?? "").uppercased() {
            case "COLLECTION": return "سلسلة"
            case "COMPANY": return "استوديو"
            case "NETWORK": return "شبكة"
            case "PERSON", "DIRECTOR": return "شخص"
            case "LIST": return "قائمة TMDB"
            default: return mediaType == "tv" ? "مسلسلات" : "أفلام"
            }
        }
        if isTrakt { return "قائمة Trakt" }
        return [catalogId, genre].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Reads a folder source into titles (addon catalog or TMDB), page by page.
enum CollectionResolver {
    /// Installed addons by their manifest id (an addon source names its addon by that id).
    static func catalogDef(for s: CollectionSource, addons: [Addon]) -> CatalogDef? {
        guard let addonId = s.addonId, let type = s.type, let catalogId = s.catalogId,
              let a = addons.first(where: { $0.id == addonId }) else { return nil }
        return a.catalogs.first { $0.type == type && $0.id == catalogId }
            ?? CatalogDef(addonUrl: a.manifestUrl, addonBase: a.base, addonName: a.name, type: type, id: catalogId,
                          name: s.title ?? catalogId, needsExtra: false, searchable: false)
    }

    static func titles(_ s: CollectionSource, addons: [Addon], page: Int, skip: Int) async -> [MetaPreview] {
        if s.isTrakt { return await TraktLists.titles(s, page: page) }
        if s.isTmdb {
            let list = await Tmdb.sourceTitles(kind: s.tmdbSourceType ?? "DISCOVER", id: s.tmdbId, mediaType: s.mediaType ?? "movie",
                                               genre: s.genre, sortBy: s.sortBy, page: page)
            return list.map { t in
                MetaPreview(id: "tmdb:\(t.mediaType == "tv" ? "tv" : "movie"):\(t.id)", type: t.mediaType == "tv" ? "series" : "movie",
                            name: t.name, poster: t.poster, background: t.backdrop, year: t.year, rating: t.score.map { String(format: "%.1f", $0) })
            }
        }
        guard let def = catalogDef(for: s, addons: addons) else { return [] }
        return await Addons.catalog(def, skip: skip, genre: s.genre)
    }

    /// A TMDB title placed in a folder opens through its IMDb id.
    static func tmdbTitle(_ m: MetaPreview) -> TmdbTitle? {
        let parts = m.id.split(separator: ":")
        guard parts.count == 3, parts[0] == "tmdb", let id = Int(parts[2]) else { return nil }
        return TmdbTitle(id: id, mediaType: String(parts[1]), name: m.name, poster: m.poster, backdrop: m.background, year: m.year, score: nil)
    }
}

extension Store {
    func saveCollections(_ list: [MawjCollection]) {
        collections = list
        onCollectionsChange?()
    }

    func exportCollectionsJSON() -> Data? {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        return try? e.encode(collections)
    }

    /// Imports a Nuvio collections file (replaces or adds). Returns the number of collections read.
    @discardableResult
    func importCollections(_ data: Data, replace: Bool) -> Int {
        guard let list = try? JSONDecoder().decode([MawjCollection].self, from: data), !list.isEmpty else { return 0 }
        if replace { saveCollections(list) } else {
            let ids = Set(collections.map(\.id))
            saveCollections(collections + list.filter { !ids.contains($0.id) })
        }
        return list.count
    }
}
