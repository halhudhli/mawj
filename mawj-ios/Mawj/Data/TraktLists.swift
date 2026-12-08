import Foundation

/// Public Trakt lists as folder sources (the tablet's TraktPublicListSourceResolver): no sign-in needed.
enum TraktLists {
    struct Found: Identifiable, Hashable {
        let id: Int
        let title: String
        let subtitle: String
    }

    private static func get(_ path: String) async -> Any? {
        guard !Config.traktId.isEmpty else { return nil }
        let (code, body) = await Http.send("https://api.trakt.tv/" + path, method: "GET",
                                           headers: ["trakt-api-version": "2", "trakt-api-key": Config.traktId, "Content-Type": "application/json"])
        return (200..<300).contains(code) ? body : nil
    }

    private static func found(_ l: JSON, likes: Int? = nil) -> Found? {
        guard let id = l.obj("ids")?.int("trakt") else { return nil }
        let owner = l.obj("user")?.str("username")
        let parts = [owner, l.int("item_count").map { "\($0) عمل" }, (likes ?? l.int("likes")).map { "\($0) إعجاب" }].compactMap { $0 }
        return Found(id: id, title: l.str("name") ?? "قائمة \(id)", subtitle: parts.joined(separator: " · "))
    }

    static func search(_ q: String) async -> [Found] {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, let arr = await get("search/list?query=\(Http.enc(t))&limit=20") as? [JSON] else { return [] }
        return arr.compactMap { $0.obj("list").flatMap { found($0) } }
    }

    static func popular() async -> [Found] {
        guard let arr = await get("lists/popular?limit=20") as? [JSON] else { return [] }
        return arr.compactMap { r in r.obj("list").flatMap { found($0, likes: r.int("like_count")) } }
    }

    /// A list id from a number, «?id=…» or a trakt.tv list link.
    static func parse(_ input: String) -> String? {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if Int(t) != nil { return t }
        for pattern in ["[?&]id=([^&#/]+)", "trakt\\.tv/lists/([^/?#]+)", "trakt\\.tv/users/[^/]+/lists/([^/?#]+)"] {
            if let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
               let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let r = Range(m.range(at: 1), in: t) { return String(t[r]) }
        }
        return t.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil ? t : nil
    }

    /// The list's numeric id and name.
    static func resolve(_ input: String) async -> Found? {
        guard let path = parse(input), let o = await get("lists/\(path)") as? JSON else { return nil }
        return found(o)
    }

    /// A page of the list's titles (films or series).
    static func titles(_ s: CollectionSource, page: Int) async -> [MetaPreview] {
        guard let id = s.traktListId, id > 0 else { return [] }
        let tv = (s.mediaType ?? "movie") == "tv"
        let sort = s.sortBy.map { "&sort_by=\($0)" } ?? ""
        let how = s.sortHow.map { "&sort_how=\($0)" } ?? ""
        guard let arr = await get("lists/\(id)/items/\(tv ? "show" : "movie")?extended=full,images&page=\(page)&limit=30\(sort)\(how)") as? [JSON] else { return [] }
        var seen = Set<String>()
        return arr.compactMap { r in
            guard let m = r.obj(tv ? "show" : "movie"), let imdb = m.obj("ids")?.str("imdb"), seen.insert(imdb).inserted else { return nil }
            let poster = (m.obj("images")?["poster"] as? [String])?.first.map { $0.hasPrefix("http") ? $0 : "https://" + $0 }
            let fanart = (m.obj("images")?["fanart"] as? [String])?.first.map { $0.hasPrefix("http") ? $0 : "https://" + $0 }
            return MetaPreview(id: imdb, type: tv ? "series" : "movie", name: m.str("title") ?? "", poster: poster, background: fanart,
                               year: m.int("year").map(String.init), rating: m.str("rating").flatMap(Double.init).map { String(format: "%.1f", $0) },
                               description: m.str("overview"))
        }
    }
}
