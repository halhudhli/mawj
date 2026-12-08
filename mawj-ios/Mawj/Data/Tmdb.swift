import Foundation

/// What TMDB adds to a title page: cast with pictures, the trailer, similar titles, the TMDB score.
struct TmdbExtras: Hashable {
    var tmdbId: Int
    var mediaType: String // "movie" or "tv"
    var score: Double?
    var votes: Int?
    var runtime: Int?
    var tagline: String?
    var cast: [TmdbPerson]
    var crew: [TmdbPerson]
    var trailerKey: String?
    var similar: [TmdbTitle]
    var studios: [String]
    var networks: [String]
    var certification: String?
}

struct TmdbPerson: Identifiable, Hashable {
    let id: Int
    let name: String
    let role: String
    let photo: String?
}

/// A TMDB title (similar / recommended). Opening it resolves its IMDb id first.
struct TmdbTitle: Identifiable, Hashable {
    let id: Int
    let mediaType: String
    let name: String
    let poster: String?
    let backdrop: String?
    let year: String?
    let score: Double?
}

enum Tmdb {
    static var available: Bool { !Config.tmdbKey.isEmpty }
    private static let base = "https://api.themoviedb.org/3"
    static func image(_ path: String?, size: String = "w342") -> String? {
        guard let path, !path.isEmpty else { return nil }
        return "https://image.tmdb.org/t/p/\(size)\(path)"
    }

    private static func url(_ path: String, _ query: String = "") -> String {
        let key = Config.tmdbKey
        let auth = key.count > 40 ? "" : "api_key=\(key)&"
        return "\(base)\(path)?\(auth)language=ar-SA&\(query)"
    }

    private static func get(_ path: String, _ query: String = "", ttl: TimeInterval = 3600) async -> JSON? {
        let key = Config.tmdbKey
        if key.count > 40 {
            // A v4 read token goes in the header.
            let (code, body) = await Http.send(url(path, query), method: "GET", headers: ["Authorization": "Bearer \(key)"])
            return (200..<300).contains(code) ? body as? JSON : nil
        }
        return await Http.getJSON(url(path, query), ttl: ttl)
    }

    /// The TMDB id and kind for an IMDb id ("tt…").
    static func find(imdb: String) async -> (Int, String)? {
        guard available, imdb.hasPrefix("tt") else { return nil }
        guard let o = await get("/find/\(imdb)", "external_source=imdb_id", ttl: 86400) else { return nil }
        if let m = o.arr("movie_results").first, let id = m.int("id") { return (id, "movie") }
        if let t = o.arr("tv_results").first, let id = t.int("id") { return (id, "tv") }
        return nil
    }

    static func extras(imdb: String, type: String) async -> TmdbExtras? {
        guard let found = await find(imdb: imdb) else { return nil }
        let (id, kind) = found
        let append = kind == "movie" ? "credits,videos,recommendations,release_dates" : "aggregate_credits,credits,videos,recommendations,content_ratings"
        guard let o = await get("/\(kind)/\(id)", "append_to_response=\(append)&include_video_language=ar,en,null") else { return nil }
        let credits = o.obj("aggregate_credits") ?? o.obj("credits")
        let cast: [TmdbPerson] = (credits?.arr("cast") ?? []).prefix(20).compactMap { c in
            guard let pid = c.int("id"), let name = c.str("name") else { return nil }
            let role = c.str("character") ?? c.arr("roles").first?.str("character") ?? ""
            return TmdbPerson(id: pid, name: name, role: role, photo: image(c.str("profile_path"), size: "w185"))
        }
        let crew: [TmdbPerson] = (o.obj("credits")?.arr("crew") ?? []).filter { ["Director", "Writer", "Screenplay", "Creator"].contains($0.str("job") ?? "") }
            .prefix(6).compactMap { c in
                guard let pid = c.int("id"), let name = c.str("name") else { return nil }
                let job = c.str("job") ?? ""
                let role = job == "Director" ? "إخراج" : (job == "Creator" ? "ابتكار" : "كتابة")
                return TmdbPerson(id: pid, name: name, role: role, photo: image(c.str("profile_path"), size: "w185"))
            }
        let creators: [TmdbPerson] = o.arr("created_by").compactMap { c in
            guard let pid = c.int("id"), let name = c.str("name") else { return nil }
            return TmdbPerson(id: pid, name: name, role: "ابتكار", photo: image(c.str("profile_path"), size: "w185"))
        }
        let videos = o.obj("videos")?.arr("results") ?? []
        let trailer = videos.first { $0.str("site") == "YouTube" && $0.str("type") == "Trailer" } ?? videos.first { $0.str("site") == "YouTube" }
        let similar: [TmdbTitle] = (o.obj("recommendations")?.arr("results") ?? []).prefix(16).compactMap { r in
            guard let rid = r.int("id") else { return nil }
            return TmdbTitle(id: rid, mediaType: r.str("media_type") ?? kind, name: r.str("title") ?? r.str("name") ?? "",
                             poster: image(r.str("poster_path")), backdrop: image(r.str("backdrop_path"), size: "w780"),
                             year: (r.str("release_date") ?? r.str("first_air_date")).map { String($0.prefix(4)) },
                             score: Double(r.str("vote_average") ?? ""))
        }
        var cert: String?
        if kind == "movie" {
            let us = o.obj("release_dates")?.arr("results").first { $0.str("iso_3166_1") == "US" }
            cert = us?.arr("release_dates").compactMap { $0.str("certification") }.first { !$0.isEmpty }
        } else {
            cert = o.obj("content_ratings")?.arr("results").first { $0.str("iso_3166_1") == "US" }?.str("rating")
        }
        return TmdbExtras(
            tmdbId: id, mediaType: kind,
            score: Double(o.str("vote_average") ?? ""), votes: o.int("vote_count"),
            runtime: o.int("runtime") ?? o.strList("episode_run_time")?.first.flatMap { Int($0) },
            tagline: o.str("tagline"),
            cast: cast, crew: creators + crew, trailerKey: trailer?.str("key"), similar: similar,
            studios: o.arr("production_companies").compactMap { $0.str("name") }.prefix(3).map { $0 },
            networks: o.arr("networks").compactMap { $0.str("name") },
            certification: cert)
    }

    /// The IMDb id of a TMDB title, to open it through the addons.
    static func imdbId(_ t: TmdbTitle) async -> String? {
        let kind = t.mediaType == "tv" ? "tv" : "movie"
        return await get("/\(kind)/\(t.id)/external_ids", ttl: 86400)?.str("imdb_id")
    }

    /// Titles recommended after one that was watched («لأنه تمت مشاهدة…»).
    static func recommendations(imdb: String) async -> [TmdbTitle] {
        guard let found = await find(imdb: imdb) else { return [] }
        let (id, kind) = found
        guard let o = await get("/\(kind)/\(id)/recommendations") else { return [] }
        return o.arr("results").prefix(16).compactMap { r in
            guard let rid = r.int("id") else { return nil }
            return TmdbTitle(id: rid, mediaType: kind, name: r.str("title") ?? r.str("name") ?? "",
                             poster: image(r.str("poster_path")), backdrop: image(r.str("backdrop_path"), size: "w780"),
                             year: (r.str("release_date") ?? r.str("first_air_date")).map { String($0.prefix(4)) },
                             score: Double(r.str("vote_average") ?? ""))
        }
    }

    /// Trending this week (for «الأعلى الآن» when an addon has no ranked list).
    static func trending(_ kind: String) async -> [TmdbTitle] {
        guard available, let o = await get("/trending/\(kind)/week") else { return [] }
        return o.arr("results").prefix(10).compactMap { r in
            guard let rid = r.int("id") else { return nil }
            return TmdbTitle(id: rid, mediaType: kind, name: r.str("title") ?? r.str("name") ?? "",
                             poster: image(r.str("poster_path")), backdrop: image(r.str("backdrop_path"), size: "w780"),
                             year: (r.str("release_date") ?? r.str("first_air_date")).map { String($0.prefix(4)) },
                             score: Double(r.str("vote_average") ?? ""))
        }
    }
}
