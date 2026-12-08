import Foundation

/// The engine: talks the Stremio addon protocol (manifest, catalog, meta, stream, subtitles).
/// Answers are cached in memory, and every addon is asked in parallel.
enum Addons {
    private static let manifests = ManifestCache()

    // MARK: manifests

    static func installed(_ urls: [String]) async -> [Addon] {
        await withTaskGroup(of: (Int, Addon?).self) { group in
            for (i, url) in urls.enumerated() {
                group.addTask { (i, await manifest(url)) }
            }
            var out: [(Int, Addon)] = []
            for await (i, a) in group { if let a { out.append((i, a)) } }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    static func manifest(_ url: String) async -> Addon? {
        if let hit = await manifests.get(url) { return hit }
        guard let o = await Http.getJSON(url, ttl: 6 * 3600, timeout: 12) else { return nil }
        let addon = parseManifest(url, o)
        await manifests.put(url, addon)
        return addon
    }

    private static func parseManifest(_ url: String, _ o: JSON) -> Addon {
        let resources: [AddonResource] = ((o["resources"] as? [Any]) ?? []).compactMap { r in
            if let s = r as? String { return AddonResource(name: s, types: nil, idPrefixes: nil) }
            if let ro = r as? JSON, let name = ro.str("name") { return AddonResource(name: name, types: ro.strList("types"), idPrefixes: ro.strList("idPrefixes")) }
            return nil
        }
        var addon = Addon(manifestUrl: url, id: o.str("id") ?? url, name: o.str("name") ?? "إضافة", logo: o.str("logo"),
                          resources: resources, types: o.strList("types") ?? [], idPrefixes: o.strList("idPrefixes") ?? [], catalogs: [])
        addon.catalogs = o.arr("catalogs").compactMap { co in
            guard let type = co.str("type"), let id = co.str("id") else { return nil }
            let extras = co.arr("extra")
            let required = extras.filter { ($0["isRequired"] as? Bool) == true || $0.str("isRequired") == "true" }.compactMap { $0.str("name") }
                + (co.strList("extraRequired") ?? [])
            let searchable = extras.contains { $0.str("name") == "search" } || (co.strList("extraSupported") ?? []).contains("search")
            return CatalogDef(addonUrl: url, addonBase: addon.base, addonName: addon.name, type: type, id: id,
                              name: co.str("name") ?? "", needsExtra: !required.isEmpty, searchable: searchable)
        }
        return addon
    }

    // MARK: catalogs

    /// Every home row: catalogs that need no extra, in the addons' order.
    static func homeRows(_ urls: [String]) async -> [CatalogDef] {
        await installed(urls).flatMap { $0.catalogs.filter { !$0.needsExtra } }
    }

    static func catalog(_ def: CatalogDef, skip: Int = 0, genre: String? = nil) async -> [MetaPreview] {
        var extras: [String] = []
        if let genre, !genre.isEmpty { extras.append("genre=\(Http.enc(genre))") }
        if skip > 0 { extras.append("skip=\(skip)") }
        let extra = extras.isEmpty ? "" : "/" + extras.joined(separator: "&")
        guard let o = await Http.getJSON("\(def.addonBase)/catalog/\(def.type)/\(Http.enc(def.id))\(extra).json") else { return [] }
        return o.arr("metas").compactMap { preview($0, def.type) }
    }

    static func search(_ query: String, urls: [String]) async -> [MetaPreview] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        let defs = await installed(urls).flatMap { $0.catalogs.filter(\.searchable) }
        let lists = await withTaskGroup(of: (Int, [MetaPreview]).self) { group in
            for (i, def) in defs.enumerated() {
                group.addTask {
                    let o = await Http.getJSON("\(def.addonBase)/catalog/\(def.type)/\(Http.enc(def.id))/search=\(Http.enc(q)).json", ttl: 300, timeout: 12)
                    return (i, o?.arr("metas").compactMap { preview($0, def.type) } ?? [])
                }
            }
            var out: [(Int, [MetaPreview])] = []
            for await r in group { out.append(r) }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
        var seen = Set<String>()
        return lists.flatMap { $0 }.filter { seen.insert($0.id).inserted }
    }

    // MARK: meta

    static func meta(type: String, id: String, urls: [String]) async -> Meta? {
        let addons = await installed(urls).filter { $0.serves("meta", type: type, id: id) }
        for addon in addons {
            guard let o = await Http.getJSON("\(addon.base)/meta/\(type)/\(Http.enc(id)).json")?.obj("meta") else { continue }
            let videos: [Episode] = o.arr("videos").compactMap { vo in
                guard let vid = vo.str("id") else { return nil }
                return Episode(id: vid, season: vo.int("season") ?? 0, number: vo.int("episode") ?? vo.int("number") ?? 0,
                               title: vo.str("name") ?? vo.str("title") ?? "", thumbnail: vo.str("thumbnail"),
                               overview: vo.str("overview") ?? vo.str("description"), released: vo.str("released"))
            }.sorted { a, b in
                let sa = a.season == 0 ? 999 : a.season, sb = b.season == 0 ? 999 : b.season
                return sa != sb ? sa < sb : a.number < b.number
            }
            guard let p = preview(o, type) else { continue }
            return Meta(preview: p, runtime: o.str("runtime"), cast: o.strList("cast") ?? [],
                        directors: o.strList("director") ?? [], videos: videos)
        }
        return nil
    }

    // MARK: streams

    static func streamAddons(type: String, videoId: String, urls: [String]) async -> [Addon] {
        await installed(urls).filter { $0.serves("stream", type: type, id: videoId) }
    }

    /// One addon's streams; nil when it failed or took too long.
    static func streams(from a: Addon, type: String, videoId: String) async -> [Stream]? {
        guard let o = await Http.getJSON("\(a.base)/stream/\(type)/\(Http.enc(videoId)).json", ttl: 180, timeout: 25) else { return nil }
        return o.arr("streams").compactMap { stream(a.name, $0) }
    }

    static func subtitles(type: String, videoId: String, urls: [String]) async -> [Subtitle] {
        let addons = await installed(urls).filter { $0.serves("subtitles", type: type, id: videoId) }
        return await withTaskGroup(of: [Subtitle].self) { group in
            for a in addons {
                group.addTask {
                    let o = await Http.getJSON("\(a.base)/subtitles/\(type)/\(Http.enc(videoId)).json", timeout: 10)
                    return o?.arr("subtitles").compactMap { so in
                        guard let url = so.str("url") else { return nil }
                        let lang = so.str("lang") ?? ""
                        return Subtitle(url: url, lang: lang, label: languageName(lang))
                    } ?? []
                }
            }
            var out: [Subtitle] = []
            for await list in group { out += list }
            return out
        }
    }

    // MARK: parsing

    static func preview(_ o: JSON, _ fallbackType: String) -> MetaPreview? {
        guard let id = o.str("id") ?? o.str("imdb_id") else { return nil }
        return MetaPreview(id: id, type: o.str("type") ?? fallbackType, name: o.str("name") ?? "",
                           poster: o.str("poster"), background: o.str("background"), logo: o.str("logo"),
                           year: o.str("releaseInfo") ?? o.str("year"), rating: o.str("imdbRating"),
                           description: o.str("description"), genres: o.strList("genres") ?? o.strList("genre") ?? [])
    }

    private static func has(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func first(_ text: String, _ pattern: String, group: Int = 0) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: group), in: text) else { return nil }
        return String(text[r])
    }

    static func stream(_ addonName: String, _ o: JSON) -> Stream? {
        var link = o.str("url")
        if link == nil, let hash = o.str("infoHash") {
            // A torrent: kept as a magnet, played through Real-Debrid when it is set up.
            let trackers = (o.strList("sources") ?? []).filter { $0.hasPrefix("tracker:") }.prefix(6)
                .map { "&tr=" + Http.enc(String($0.dropFirst("tracker:".count))) }.joined()
            link = "magnet:?xt=urn:btih:\(hash)" + trackers
        }
        guard let url = link else { return nil }
        let name = o.str("name") ?? addonName
        let title = o.str("title") ?? o.str("description") ?? ""
        let hints = o.obj("behaviorHints")
        var headers: [String: String] = [:]
        if let req = hints?.obj("proxyHeaders")?.obj("request") {
            for (k, v) in req { if let s = v as? String { headers[k] = s } }
        }
        let filename = hints?.str("filename") ?? ""
        let text = "\(name) \(title) \(filename)".lowercased()
        let quality: Int
        if text.contains("2160") || text.contains("4k") || text.contains("uhd") { quality = 2160 }
        else if text.contains("1440") { quality = 1440 }
        else if text.contains("1080") { quality = 1080 }
        else if text.contains("720") { quality = 720 }
        else if text.contains("480") { quality = 480 }
        else { quality = 0 }
        let bytes = Int64(hints?.str("videoSize") ?? "") ?? parseSize(text)
        let raw = "\(name)\n\(title)"
        var audioKind: String?
        if text.contains("truehd") { audioKind = "TrueHD" }
        else if has(text, "dts[-. ]?(hd|x|ma)") { audioKind = "DTS-HD" }
        else if text.contains("dts") { audioKind = "DTS" }
        else if has(text, "ddp|dd\\+|e-?ac-?3|eac3") { audioKind = "DD+" }
        else if has(text, "\\bdd\\b|ac-?3|dolby digital") { audioKind = "DD" }
        else if text.contains("aac") { audioKind = "AAC" }
        else if text.contains("opus") { audioKind = "Opus" }
        let channels = first(text, "\\b([1-9])[. ]([01])\\b")?.replacingOccurrences(of: " ", with: ".")
        let audioMain = [audioKind, channels].compactMap { $0 }.joined(separator: " ")
        let audio = [audioMain.isEmpty ? nil : audioMain, text.contains("atmos") ? "Atmos" : nil].compactMap { $0 }.joined(separator: " · ")
        let dv = text.contains("dolby vision") || has(text, "\\bdv\\b|dovi")
        let hdrLabel: String?
        if dv && text.contains("hdr") { hdrLabel = "DV · HDR" }
        else if dv { hdrLabel = "DV" }
        else if text.contains("hdr10+") || text.contains("hdr10plus") { hdrLabel = "HDR10+" }
        else if text.contains("hdr10") { hdrLabel = "HDR10" }
        else if text.contains("hdr") { hdrLabel = "HDR" }
        else { hdrLabel = nil }
        let cached = raw.contains("⚡") || has(text, "\\[(rd|tb|ad|pm|dl|ed|oc|pp)\\+\\]") || text.contains("instant") || text.contains("cached")
        let seeders = first(raw.lowercased(), "(?:👤|seeders?:?|seeds?:?)\\s*(\\d+)", group: 1).flatMap { Int($0) }
        var source: String?
        if text.contains("remux") { source = "REMUX" }
        else if has(text, "blu-?ray|bdrip|brrip|\\bbd\\b") { source = "BluRay" }
        else if has(text, "web-?dl") { source = "WEB-DL" }
        else if text.contains("webrip") || text.contains("web-rip") { source = "WEBRip" }
        else if text.contains("hdtv") { source = "HDTV" }
        else if has(text, "hdcam|camrip|telesync|\\bcam\\b|\\bhdts\\b") { source = "CAM" }
        else if has(text, "\\bweb\\b") { source = "WEB" }
        var codec: String?
        if has(text, "hevc|x265|h\\.?265") { codec = "HEVC" }
        else if text.contains("av1") { codec = "AV1" }
        else if has(text, "x264|h\\.?264|\\bavc\\b") { codec = "H.264" }
        let file = filename.isEmpty ? raw.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }
            .first { $0.range(of: "\\.(mkv|mp4|avi|m4v|ts)$", options: [.regularExpression, .caseInsensitive]) != nil } : filename
        return Stream(addonName: addonName, url: url, name: name.replacingOccurrences(of: "\n", with: " "), title: title,
                      headers: headers, quality: quality, hdr: text.contains("hdr"), dolbyVision: dv,
                      sizeLabel: bytes > 0 ? formatSize(bytes) : nil, sizeBytes: bytes, bingeGroup: hints?.str("bingeGroup"),
                      source: source, codec: codec, tenBit: has(text, "10[- ]?bit"), hdrLabel: hdrLabel,
                      audio: audio.isEmpty ? nil : audio, cached: cached, seeders: seeders, file: file, fileIdx: o.int("fileIdx"))
    }

    private static func parseSize(_ text: String) -> Int64 {
        guard let re = try? NSRegularExpression(pattern: "(\\d+(?:[.,]\\d+)?)\\s*(gb|mb|gib|mib)"),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let nr = Range(m.range(at: 1), in: text), let ur = Range(m.range(at: 2), in: text),
              let n = Double(text[nr].replacingOccurrences(of: ",", with: ".")) else { return 0 }
        return Int64(n * (text[ur].hasPrefix("g") ? 1_073_741_824 : 1_048_576))
    }

    static func formatSize(_ bytes: Int64) -> String {
        bytes >= 1_073_741_824 ? String(format: "%.1f GB", Double(bytes) / 1_073_741_824) : "\(bytes / 1_048_576) MB"
    }

    static func languageName(_ code: String) -> String {
        switch String(code.lowercased().prefix(3)) {
        case "ara", "ar": "العربية"
        case "eng", "en": "الإنجليزية"
        case "fre", "fra", "fr": "الفرنسية"
        case "spa", "es": "الإسبانية"
        case "tur", "tr": "التركية"
        case "ger", "deu", "de": "الألمانية"
        case "ita", "it": "الإيطالية"
        case "por", "pt": "البرتغالية"
        case "per", "fas", "fa": "الفارسية"
        case "urd", "ur": "الأردية"
        case "hin", "hi": "الهندية"
        case "kor", "ko": "الكورية"
        case "jpn", "ja": "اليابانية"
        case "chi", "zho", "zh": "الصينية"
        case "rus", "ru": "الروسية"
        default: code.isEmpty ? "غير معروفة" : code
        }
    }
}

actor ManifestCache {
    private var map: [String: Addon] = [:]
    func get(_ url: String) -> Addon? { map[url] }
    func put(_ url: String, _ a: Addon) { map[url] = a }
}
