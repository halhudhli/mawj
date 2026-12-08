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
    var studios: [TmdbCompany]
    var networks: [TmdbCompany]
    var certification: String?
    /// The film's collection (its parts), for «السلاسل».
    var collectionId: Int? = nil
    /// A film's release date (for «نبهني لما ينزل»).
    var releaseDate: Date? = nil
    /// Every age rating found for the US, the UK and Saudi Arabia (for the kids profile).
    var ratings: [String] = []
}

/// A studio (production company) or a TV network; its page lists its titles.
struct TmdbCompany: Identifiable, Hashable, Codable {
    let id: Int
    let name: String
    let logo: String?
    /// "network" or "company".
    let kind: String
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
        let gate: Set<String> = ["US", "GB", "SA"]
        let ratings: [String]
        if kind == "movie" {
            ratings = (o.obj("release_dates")?.arr("results") ?? []).filter { gate.contains($0.str("iso_3166_1") ?? "") }
                .flatMap { $0.arr("release_dates").compactMap { $0.str("certification") } }.filter { !$0.isEmpty }
        } else {
            ratings = (o.obj("content_ratings")?.arr("results") ?? []).filter { gate.contains($0.str("iso_3166_1") ?? "") }
                .compactMap { $0.str("rating") }.filter { !$0.isEmpty }
        }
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
            studios: o.arr("production_companies").prefix(4).compactMap { company($0, kind: "company") },
            networks: o.arr("networks").compactMap { company($0, kind: "network") },
            certification: cert,
            collectionId: o.obj("belongs_to_collection")?.int("id"),
            releaseDate: kind == "movie" ? airDate(o.str("release_date")) : nil,
            ratings: ratings)
    }

    /// «السلاسل»: a collection's parts in release order.
    static func collection(_ id: Int) async -> (name: String, parts: [TmdbTitle])? {
        guard available, let o = await get("/collection/\(id)", ttl: 86400) else { return nil }
        let parts = o.arr("parts").compactMap { title($0, kind: "movie") }.sorted { ($0.year ?? "9999") < ($1.year ?? "9999") }
        return (o.str("name") ?? "", parts)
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

    private static func company(_ o: JSON, kind: String) -> TmdbCompany? {
        guard let id = o.int("id"), let name = o.str("name") else { return nil }
        return TmdbCompany(id: id, name: name, logo: image(o.str("logo_path"), size: "w185"), kind: kind)
    }

    private static func title(_ r: JSON, kind: String) -> TmdbTitle? {
        guard let rid = r.int("id") else { return nil }
        return TmdbTitle(id: rid, mediaType: r.str("media_type") ?? kind, name: r.str("title") ?? r.str("name") ?? "",
                         poster: image(r.str("poster_path")), backdrop: image(r.str("backdrop_path"), size: "w780"),
                         year: (r.str("release_date") ?? r.str("first_air_date")).map { String($0.prefix(4)) },
                         score: Double(r.str("vote_average") ?? ""))
    }

    /// The titles of a network (series) or a studio (films and series), most popular first.
    static func discover(_ c: TmdbCompany, mediaType: String, page: Int) async -> [TmdbTitle] {
        guard available else { return [] }
        let filter = c.kind == "network" ? "with_networks=\(c.id)" : "with_companies=\(c.id)"
        guard let o = await get("/discover/\(mediaType)", "\(filter)&sort_by=popularity.desc&page=\(page)") else { return [] }
        return o.arr("results").compactMap { title($0, kind: mediaType) }
    }

    /// Names suggested while typing in the search box (films and series only).
    static func suggest(_ query: String) async -> [TmdbTitle] {
        guard available else { return [] }
        let q = Http.enc(query)
        guard let o = await get("/search/multi", "query=\(q)&include_adult=false", ttl: 600) else { return [] }
        return o.arr("results").filter { ["movie", "tv"].contains($0.str("media_type") ?? "") }.prefix(8).compactMap { title($0, kind: "movie") }
    }
}

// MARK: «أفكار موج»

/// The next episode of a series (for the countdown, the calendar and the alerts).
struct TmdbNextEpisode: Hashable {
    let season: Int
    let number: Int
    let name: String
    let airDate: Date
}

/// A streaming service that shows a title officially.
struct TmdbProvider: Identifiable, Hashable {
    let id: Int
    let name: String
    let logo: String?
    let kind: String // اشتراك · إيجار · شراء
}

/// One episode's TMDB score, for «خريطة تقييم الحلقات».
struct TmdbEpisodeScore: Hashable {
    let season: Int
    let number: Int
    let score: Double
    let name: String
}

extension Tmdb {
    static func airDate(_ s: String?) -> Date? {
        guard let s, s.count >= 10 else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10)))
    }

    static func nextEpisode(imdb: String) async -> TmdbNextEpisode? {
        guard let f = await find(imdb: imdb), f.1 == "tv" else { return nil }
        return await nextEpisode(tmdbId: f.0)
    }

    static func nextEpisode(tmdbId: Int) async -> TmdbNextEpisode? {
        guard let o = await get("/tv/\(tmdbId)", ttl: 3 * 3600), let n = o.obj("next_episode_to_air"),
              let date = airDate(n.str("air_date")) else { return nil }
        return TmdbNextEpisode(season: n.int("season_number") ?? 0, number: n.int("episode_number") ?? 0, name: n.str("name") ?? "", airDate: date)
    }

    /// Every episode's score, season by season (up to 15 seasons).
    static func episodeScores(tmdbId: Int) async -> [TmdbEpisodeScore] {
        guard let show = await get("/tv/\(tmdbId)", ttl: 86400) else { return [] }
        let seasons = show.arr("seasons").compactMap { $0.int("season_number") }.filter { $0 > 0 }.prefix(15)
        var out: [TmdbEpisodeScore] = []
        for s in seasons {
            guard let o = await get("/tv/\(tmdbId)/season/\(s)", ttl: 86400) else { continue }
            for e in o.arr("episodes") {
                guard let n = e.int("episode_number") else { continue }
                // Episodes not aired yet carry no score.
                if let d = airDate(e.str("air_date")), d > Date() { continue }
                out.append(TmdbEpisodeScore(season: s, number: n, score: Double(e.str("vote_average") ?? "") ?? 0, name: e.str("name") ?? ""))
            }
        }
        return out
    }

    /// The official services in Saudi Arabia (then the UAE).
    static func providers(tmdbId: Int, kind: String) async -> (list: [TmdbProvider], link: String?) {
        guard let o = await get("/\(kind)/\(tmdbId)/watch/providers", ttl: 86400), let r = o.obj("results") else { return ([], nil) }
        guard let region = r.obj("SA") ?? r.obj("AE") else { return ([], nil) }
        var seen = Set<Int>()
        var list: [TmdbProvider] = []
        for (key, label) in [("flatrate", "اشتراك"), ("free", "مجاني"), ("ads", "بإعلانات"), ("rent", "إيجار"), ("buy", "شراء")] {
            for p in region.arr(key) {
                guard let pid = p.int("provider_id"), seen.insert(pid).inserted else { continue }
                list.append(TmdbProvider(id: pid, name: p.str("provider_name") ?? "", logo: image(p.str("logo_path"), size: "w92"), kind: label))
            }
        }
        return (list, region.str("link"))
    }

    /// Backdrops and posters of a title.
    static func images(tmdbId: Int, kind: String) async -> (backdrops: [String], posters: [String]) {
        guard let o = await get("/\(kind)/\(tmdbId)/images", "include_image_language=ar,en,null", ttl: 86400) else { return ([], []) }
        let b = o.arr("backdrops").prefix(20).compactMap { image($0.str("file_path"), size: "original") }
        let p = o.arr("posters").prefix(20).compactMap { image($0.str("file_path"), size: "w780") }
        return (b, p)
    }

    /// «كم عندي وقت؟»: well-liked films that fit in the given minutes.
    static func films(upTo minutes: Int, page: Int = 1) async -> [TmdbTitle] {
        guard available else { return [] }
        let low = max(40, minutes - 45)
        guard let o = await get("/discover/movie", "with_runtime.lte=\(minutes)&with_runtime.gte=\(low)&vote_count.gte=300&sort_by=vote_average.desc&page=\(page)", ttl: 86400) else { return [] }
        return o.arr("results").compactMap { title($0, kind: "movie") }
    }
}

// MARK: «صفحة الممثل بتصميم موج»

struct TmdbPersonDetail: Hashable {
    let id: Int
    let name: String
    let photo: String?
    let bigPhoto: String?
    let department: String?
    let birthday: String?
    let place: String?
    let bio: String?
    let works: [TmdbTitle]
    let popularity: [Int: Double]
    let voice: Set<Int>
    let photos: [String]
}

extension Tmdb {
    /// A person with their films and series (cast and crew), for the person page.
    static func person(_ id: Int) async -> TmdbPersonDetail? {
        guard available, let o = await get("/person/\(id)", "append_to_response=combined_credits,images", ttl: 86400) else { return nil }
        var seen = Set<Int>()
        var works: [TmdbTitle] = []
        var pop: [Int: Double] = [:]
        var voice = Set<Int>()
        let credits = o.obj("combined_credits")
        let rows = (credits?.arr("cast") ?? []) + (credits?.arr("crew") ?? [])
        for r in rows {
            guard let kind = r.str("media_type"), ["movie", "tv"].contains(kind), let t = title(r, kind: kind) else { continue }
            if (r.str("character") ?? "").localizedCaseInsensitiveContains("voice") { voice.insert(t.id) }
            if seen.insert(t.id).inserted {
                works.append(t)
                pop[t.id] = Double(r.str("popularity") ?? "") ?? 0
            }
        }
        let photos = (o.obj("images")?.arr("profiles") ?? []).compactMap { image($0.str("file_path"), size: "w342") }
        return TmdbPersonDetail(
            id: id, name: o.str("name") ?? "", photo: image(o.str("profile_path"), size: "w342"),
            bigPhoto: image(o.str("profile_path"), size: "h632"), department: o.str("known_for_department"),
            birthday: o.str("birthday"), place: o.str("place_of_birth"), bio: o.str("biography"),
            works: works, popularity: pop, voice: voice, photos: photos)
    }
}

// MARK: - Collections («المجموعات» and their folders)

extension Tmdb {
    /// The titles a TMDB folder source lists: a collection's parts, a studio's, network's or person's
    /// titles, a TMDB list, or a discover query (genre, sort), page after page.
    static func sourceTitles(kind: String, id: Int?, mediaType: String, genre: String?, sortBy: String?, page: Int) async -> [TmdbTitle] {
        guard available else { return [] }
        let media = mediaType == "tv" || mediaType == "series" ? "tv" : "movie"
        let sort = (sortBy?.isEmpty == false && sortBy != "original") ? sortBy! : "popularity.desc"
        switch kind.lowercased() {
        case "collection":
            guard page == 1, let id else { return [] }
            return await collection(id)?.parts ?? []
        case "company":
            guard let id, let o = await get("/discover/\(media)", "with_companies=\(id)&sort_by=\(sort)&page=\(page)") else { return [] }
            return o.arr("results").compactMap { title($0, kind: media) }
        case "network":
            guard let id, let o = await get("/discover/tv", "with_networks=\(id)&sort_by=\(sort)&page=\(page)") else { return [] }
            return o.arr("results").compactMap { title($0, kind: "tv") }
        case "person", "director":
            guard page == 1, let id, let p = await person(id) else { return [] }
            let list = p.works.filter { $0.mediaType == media || mediaType.isEmpty }
            return list.sorted { (p.popularity[$0.id] ?? 0) > (p.popularity[$1.id] ?? 0) }
        case "list":
            guard let id, let o = await get("/list/\(id)", "page=\(page)") else { return [] }
            return o.arr("items").compactMap { r in title(r, kind: r.str("media_type") ?? media) }
        default: // discover
            var q = "sort_by=\(sort)&page=\(page)&include_adult=false"
            if let genre, !genre.isEmpty { q += "&with_genres=\(Http.enc(genre))" }
            if sort.hasPrefix("vote_average") { q += "&vote_count.gte=200" }
            guard let o = await get("/discover/\(media)", q) else { return [] }
            return o.arr("results").compactMap { title($0, kind: media) }
        }
    }

    /// Studios by name (for adding a studio source).
    static func searchCompanies(_ query: String) async -> [TmdbCompany] {
        guard available, !query.isEmpty, let o = await get("/search/company", "query=\(Http.enc(query))", ttl: 600) else { return [] }
        return o.arr("results").prefix(12).compactMap { company($0, kind: "company") }
    }

    /// People by name (for adding a person source, and «قارن ممثلين»).
    static func searchPeople(_ query: String) async -> [TmdbPerson] {
        guard available, !query.isEmpty, let o = await get("/search/person", "query=\(Http.enc(query))", ttl: 600) else { return [] }
        return o.arr("results").prefix(12).compactMap { r in
            guard let id = r.int("id"), let name = r.str("name") else { return nil }
            return TmdbPerson(id: id, name: name, role: r.str("known_for_department") ?? "", photo: image(r.str("profile_path"), size: "w185"))
        }
    }

    /// Film collections by name (for adding a collection source).
    static func searchCollections(_ query: String) async -> [TmdbTitle] {
        guard available, !query.isEmpty, let o = await get("/search/collection", "query=\(Http.enc(query))", ttl: 600) else { return [] }
        return o.arr("results").prefix(12).compactMap { r in
            guard let id = r.int("id") else { return nil }
            return TmdbTitle(id: id, mediaType: "collection", name: r.str("name") ?? "", poster: image(r.str("poster_path")),
                             backdrop: image(r.str("backdrop_path"), size: "w780"), year: nil, score: nil)
        }
    }

    /// The genres of films or series (id and Arabic name).
    static func genres(_ mediaType: String) async -> [(id: Int, name: String)] {
        let media = mediaType == "tv" || mediaType == "series" ? "tv" : "movie"
        guard available, let o = await get("/genre/\(media)/list", ttl: 86400) else { return [] }
        return o.arr("genres").compactMap { g in g.int("id").map { ($0, g.str("name") ?? "") } }
    }
}

extension Tmdb {
    /// A series' English name (for sites that list it by that name).
    static func englishName(imdb: String) async -> String? {
        guard let found = await find(imdb: imdb) else { return nil }
        guard let o = await get("/\(found.1)/\(found.0)/translations", ttl: 86400) else { return nil }
        let en = o.arr("translations").first { $0.str("iso_639_1") == "en" }?.obj("data")
        return en?.str("name") ?? en?.str("title")
    }
}

// MARK: - Actor extras

extension Tmdb {
    /// The cast of a title (top billed first).
    static func cast(_ t: TmdbTitle, limit: Int = 12) async -> [TmdbPerson] {
        let kind = t.mediaType == "tv" ? "tv" : "movie"
        let path = kind == "tv" ? "/tv/\(t.id)/aggregate_credits" : "/movie/\(t.id)/credits"
        guard available, let o = await get(path, ttl: 86400) else { return [] }
        return o.arr("cast").prefix(limit).compactMap { c in
            guard let id = c.int("id"), let name = c.str("name") else { return nil }
            let role = c.str("character") ?? c.arr("roles").first?.str("character") ?? ""
            return TmdbPerson(id: id, name: name, role: role, photo: image(c.str("profile_path"), size: "w185"))
        }
    }

    /// The countries a title was made in (ISO codes).
    static func countries(_ t: TmdbTitle) async -> [String] {
        let kind = t.mediaType == "tv" ? "tv" : "movie"
        guard available, let o = await get("/\(kind)/\(t.id)", ttl: 86400) else { return [] }
        if kind == "tv" { return o.strList("origin_country") ?? [] }
        return o.arr("production_countries").compactMap { $0.str("iso_3166_1") }
    }
}

extension Tmdb {
    /// «تبديل البوسترات»: a title's posters, Arabic first, then others (up to four).
    static func posters(imdb: String) async -> [String] {
        guard let found = await find(imdb: imdb) else { return [] }
        guard let o = await get("/\(found.1)/\(found.0)/images", "include_image_language=ar,en,null", ttl: 86400) else { return [] }
        let list = o.arr("posters")
        let ar = list.filter { $0.str("iso_639_1") == "ar" }
        let rest = list.filter { $0.str("iso_639_1") != "ar" }
        return (ar + rest).prefix(4).compactMap { image($0.str("file_path")) }
    }
}


// MARK: - Series status and followed people (batch 12)

struct TmdbShowStatus {
    let status: String
    let finale: TmdbNextEpisode?
}

struct TmdbUpcomingWork: Hashable {
    let key: String
    let name: String
    let date: Date?
}

extension Tmdb {
    /// A series' status («Returning Series», «Ended», «Canceled»…) and its next episode when it is the finale.
    static func showStatus(imdb: String) async -> TmdbShowStatus? {
        guard let f = await find(imdb: imdb), f.1 == "tv", let o = await get("/tv/\(f.0)", ttl: 6 * 3600) else { return nil }
        var finale: TmdbNextEpisode?
        if let n = o.obj("next_episode_to_air"), (n.str("episode_type") ?? "") == "finale", let date = airDate(n.str("air_date")) {
            finale = TmdbNextEpisode(season: n.int("season_number") ?? 0, number: n.int("episode_number") ?? 0, name: n.str("name") ?? "", airDate: date)
        }
        return TmdbShowStatus(status: o.str("status") ?? "", finale: finale)
    }

    /// A person's titles that are not out yet (or came out in the last month), newest first.
    static func upcomingWorks(person id: Int) async -> [TmdbUpcomingWork] {
        guard available, let o = await get("/person/\(id)/combined_credits", ttl: 12 * 3600) else { return [] }
        let rows = o.arr("cast") + o.arr("crew").filter { ($0.str("job") ?? "") == "Director" }
        let edge = Date().addingTimeInterval(-30 * 86400)
        var seen = Set<String>()
        var out: [TmdbUpcomingWork] = []
        for r in rows {
            guard let kind = r.str("media_type"), let rid = r.int("id") else { continue }
            let date = airDate(r.str("release_date") ?? r.str("first_air_date"))
            if let date, date < edge { continue }
            let key = "\(kind):\(rid)"
            guard seen.insert(key).inserted else { continue }
            out.append(TmdbUpcomingWork(key: key, name: r.str("title") ?? r.str("name") ?? "", date: date))
        }
        return out
    }
}

// MARK: - Media hub and comparing (batch 15)

struct TmdbVideo: Hashable, Identifiable {
    var id: String { key }
    let key: String
    let name: String
    let type: String
}

struct TmdbFacts: Hashable {
    let id: Int
    let kind: String
    let name: String
    let poster: String?
    let year: String?
    let score: Double?
    let votes: Int?
    let runtime: Int?
    let genres: [String]
    let budget: Int?
    let revenue: Int?
    let seasons: Int?
    let episodes: Int?
    let status: String?
    let country: String?
    let lead: [String]
}

extension Tmdb {
    /// Logos of a title (PNG with transparency), Arabic and English first.
    static func logos(tmdbId: Int, kind: String) async -> [String] {
        guard let o = await get("/\(kind)/\(tmdbId)/images", "include_image_language=ar,en,null", ttl: 86400) else { return [] }
        return o.arr("logos").prefix(12).compactMap { image($0.str("file_path"), size: "w500") }
    }

    /// Trailers, teasers, clips and featurettes on YouTube.
    static func videos(tmdbId: Int, kind: String) async -> [TmdbVideo] {
        guard let o = await get("/\(kind)/\(tmdbId)/videos", "include_video_language=ar,en,null", ttl: 86400) else { return [] }
        return o.arr("results").filter { $0.str("site") == "YouTube" }.prefix(20).compactMap { v in
            guard let k = v.str("key") else { return nil }
            return TmdbVideo(key: k, name: v.str("name") ?? "", type: v.str("type") ?? "")
        }
    }

    /// Side-by-side facts for «قارن بين عملين».
    static func facts(tmdbId: Int, kind: String) async -> TmdbFacts? {
        guard let o = await get("/\(kind)/\(tmdbId)", "append_to_response=credits", ttl: 86400) else { return nil }
        let budget = o.int("budget").flatMap { $0 > 0 ? $0 : nil }
        let revenue = o.int("revenue").flatMap { $0 > 0 ? $0 : nil }
        return TmdbFacts(id: tmdbId, kind: kind, name: o.str("title") ?? o.str("name") ?? "", poster: image(o.str("poster_path")),
                         year: (o.str("release_date") ?? o.str("first_air_date")).map { String($0.prefix(4)) },
                         score: Double(o.str("vote_average") ?? ""), votes: o.int("vote_count"),
                         runtime: o.int("runtime") ?? o.strList("episode_run_time")?.first.flatMap { Int($0) },
                         genres: o.arr("genres").compactMap { $0.str("name") }, budget: budget, revenue: revenue,
                         seasons: o.int("number_of_seasons"), episodes: o.int("number_of_episodes"), status: o.str("status"),
                         country: o.arr("production_countries").first?.str("name") ?? o.strList("origin_country")?.first,
                         lead: (o.obj("credits")?.arr("cast") ?? []).prefix(3).compactMap { $0.str("name") })
    }
}
