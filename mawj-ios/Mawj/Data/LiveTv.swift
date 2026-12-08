import Compression
import Foundation
import Observation

// «البث المباشر» (as on the tablet): channels from M3U playlists (a link or a file) and Xtream
// accounts, favourites, the last channel watched, and the programme guide (XMLTV, gzip too).

struct LiveChannel: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let url: String
    var logo: String?
    var group: String?
    var playlist: String?
    var headers: [String: String] = [:]
    var epgId: String?
}

struct LivePlaylist: Identifiable, Hashable, Codable {
    var id: String = UUID().uuidString
    var name: String
    /// "url" or "file" (a copy kept in the app's files).
    var type: String
    var source: String
    var enabled: Bool = true
}

struct LiveProgram: Hashable {
    let title: String
    let start: Date
    let end: Date
    let desc: String?
    func progress(_ now: Date) -> Double { max(0, min(1, now.timeIntervalSince(start) / max(1, end.timeIntervalSince(start)))) }
}

struct XtreamAccount: Codable, Hashable {
    var server: String = ""
    var username: String = ""
    var password: String = ""
    var enabled: Bool = true
    var configured: Bool { !server.isEmpty && !username.isEmpty && !password.isEmpty }
    var base: String {
        var b = server.trimmingCharacters(in: .whitespaces)
        if !b.hasPrefix("http") { b = "http://" + b }
        while b.hasSuffix("/") { b.removeLast() }
        return b
    }
}

@MainActor
@Observable
final class LiveTv {
    static let shared = LiveTv()
    @ObservationIgnored private let d = UserDefaults.standard

    var playlists: [LivePlaylist] = [] { didSet { save(playlists, "live.playlists") } }
    var favorites: Set<String> = [] { didSet { d.set(Array(favorites), forKey: "live.favorites") } }
    var epgUrls: [String] = [] { didSet { d.set(epgUrls, forKey: "live.epg") } }
    var epgAuto: Bool = (UserDefaults.standard.object(forKey: "live.epgAuto") as? Bool) ?? true { didSet { d.set(epgAuto, forKey: "live.epgAuto") } }
    var lastWatched: String? = UserDefaults.standard.string(forKey: "live.last") { didSet { d.set(lastWatched, forKey: "live.last") } }
    /// The Xtream sign-in lives in the Keychain (it holds a password).
    var xtream: XtreamAccount = (Keychain.get("live.xtream")?.data(using: .utf8)).flatMap { try? JSONDecoder().decode(XtreamAccount.self, from: $0) } ?? XtreamAccount() {
        didSet { Keychain.set((try? JSONEncoder().encode(xtream)).flatMap { String(data: $0, encoding: .utf8) }, for: "live.xtream") }
    }

    private(set) var channels: [LiveChannel] = []
    private(set) var loading = false
    private(set) var error: String?
    private(set) var guide: [String: [LiveProgram]] = [:]
    private(set) var guideLoading = false
    @ObservationIgnored private var detectedEpg: [String] = []

    var hasSource: Bool { !playlists.isEmpty || xtream.configured }

    private init() {
        playlists = d.data(forKey: "live.playlists").flatMap { try? JSONDecoder().decode([LivePlaylist].self, from: $0) } ?? []
        favorites = Set(d.stringArray(forKey: "live.favorites") ?? [])
        epgUrls = d.stringArray(forKey: "live.epg") ?? []
    }

    private func save<T: Encodable>(_ v: T, _ key: String) {
        if let data = try? JSONEncoder().encode(v) { d.set(data, forKey: key) }
    }

    static var folder: URL {
        let f = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("LiveTV", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }

    // MARK: sources

    func addPlaylist(name: String, url: String) {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty else { return }
        playlists.append(LivePlaylist(name: name.isEmpty ? (URL(string: u)?.host ?? "قائمة") : name, type: "url", source: u))
    }

    /// Keeps a copy of a playlist file picked from Files.
    func addPlaylistFile(_ url: URL) -> Bool {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return false }
        let p = LivePlaylist(name: url.deletingPathExtension().lastPathComponent, type: "file", source: "")
        let dest = Self.folder.appendingPathComponent("\(p.id).m3u")
        guard (try? data.write(to: dest)) != nil else { return false }
        var saved = p
        saved.source = dest.lastPathComponent
        playlists.append(saved)
        return true
    }

    func removePlaylist(_ id: String) {
        if let p = playlists.first(where: { $0.id == id }), p.type == "file" {
            try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(p.source))
        }
        playlists.removeAll { $0.id == id }
    }

    // MARK: loading

    func reload() async {
        guard !loading else { return }
        loading = true
        error = nil
        defer { loading = false }
        var all: [LiveChannel] = []
        detectedEpg = []
        for p in playlists where p.enabled {
            let text: String?
            if p.type == "file" {
                text = (try? Data(contentsOf: Self.folder.appendingPathComponent(p.source))).flatMap(Self.decode)
            } else {
                text = await Self.fetchText(p.source)
            }
            guard let text else { error = "تعذّر تحميل القائمة «\(p.name)»."; continue }
            let (list, epg) = Self.parseM3U(text, playlist: p)
            all += list
            detectedEpg += epg
        }
        if xtream.configured && xtream.enabled {
            let list = await Self.xtreamChannels(xtream)
            if list.isEmpty { error = "تعذّر الاتصال بحساب Xtream." }
            all += list
            detectedEpg.append("\(xtream.base)/xmltv.php?username=\(Http.enc(xtream.username))&password=\(Http.enc(xtream.password))")
        }
        var seen = Set<String>()
        channels = all.filter { seen.insert($0.id).inserted }
        Task { await loadGuide() }
    }

    static func decode(_ data: Data) -> String? {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
    }

    static func fetchText(_ url: String, headers: [String: String] = [:]) async -> String? {
        guard let data = await fetchData(url, headers: headers) else { return nil }
        return decode(data)
    }

    static func fetchData(_ url: String, headers: [String: String] = [:]) async -> Data? {
        guard let u = URL(string: url) else { return nil }
        var req = URLRequest(url: u)
        req.timeoutInterval = 40
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        guard let result = try? await Http.session.data(for: req),
              let code = (result.1 as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) else { return nil }
        let data = result.0
        return Gzip.isGzip(data) ? Gzip.inflate(data) : data
    }

    /// #EXTM3U with #EXTINF lines (tvg-id, tvg-logo, group-title) and #EXTVLCOPT headers.
    static func parseM3U(_ text: String, playlist: LivePlaylist) -> ([LiveChannel], [String]) {
        var out: [LiveChannel] = []
        var epg: [String] = []
        var attrs: [String: String] = [:]
        var name: String?
        var headers: [String: String] = [:]
        var group: String?
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#EXTM3U") {
                for k in ["url-tvg", "x-tvg-url"] {
                    if let v = attribute(k, in: line) { epg += v.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) } }
                }
            } else if line.hasPrefix("#EXTINF") {
                attrs = [:]
                for k in ["tvg-id", "tvg-logo", "group-title", "tvg-name"] { attrs[k] = attribute(k, in: line) }
                name = line.range(of: ",", options: .backwards).map { String(line[$0.upperBound...]).trimmingCharacters(in: .whitespaces) }
                headers = [:]
            } else if line.hasPrefix("#EXTGRP:") {
                group = String(line.dropFirst(8))
            } else if line.hasPrefix("#EXTVLCOPT:") {
                let opt = line.dropFirst(11)
                if opt.hasPrefix("http-user-agent=") { headers["User-Agent"] = String(opt.dropFirst(16)) }
                if opt.hasPrefix("http-referrer=") { headers["Referer"] = String(opt.dropFirst(14)) }
            } else if !line.hasPrefix("#") {
                var url = line
                // «url|User-Agent=…&Referer=…»
                if let bar = url.firstIndex(of: "|") {
                    for pair in url[url.index(after: bar)...].split(separator: "&") {
                        let kv = pair.split(separator: "=", maxSplits: 1)
                        if kv.count == 2 { headers[String(kv[0])] = String(kv[1]).removingPercentEncoding ?? String(kv[1]) }
                    }
                    url = String(url[..<bar])
                }
                let title = (name?.isEmpty == false ? name : attrs["tvg-name"]) ?? url
                out.append(LiveChannel(id: "\(playlist.id):\(attrs["tvg-id"] ?? "")|\(url)", name: title, url: url, logo: attrs["tvg-logo"],
                                       group: attrs["group-title"] ?? group, playlist: playlist.name, headers: headers, epgId: attrs["tvg-id"]))
                name = nil
                attrs = [:]
                headers = [:]
            }
        }
        return (out, epg)
    }

    private static func attribute(_ key: String, in line: String) -> String? {
        guard let r = line.range(of: "\(key)=\"") else { return nil }
        let rest = line[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        let v = String(rest[..<end]).trimmingCharacters(in: .whitespaces)
        return v.isEmpty ? nil : v
    }

    static func xtreamChannels(_ x: XtreamAccount) async -> [LiveChannel] {
        let auth = "username=\(Http.enc(x.username))&password=\(Http.enc(x.password))"
        let (_, cats) = await Http.send("\(x.base)/player_api.php?\(auth)&action=get_live_categories", method: "GET")
        var names: [String: String] = [:]
        for c in (cats as? [JSON]) ?? [] { if let id = c.str("category_id") { names[id] = c.str("category_name") } }
        let (_, streams) = await Http.send("\(x.base)/player_api.php?\(auth)&action=get_live_streams", method: "GET")
        return ((streams as? [JSON]) ?? []).compactMap { s in
            guard let sid = s.str("stream_id") else { return nil }
            return LiveChannel(id: "xtream:\(sid)", name: s.str("name") ?? sid,
                               url: "\(x.base)/live/\(Http.enc(x.username))/\(Http.enc(x.password))/\(sid).m3u8",
                               logo: s.str("stream_icon"), group: s.str("category_id").flatMap { names[$0] }, playlist: "Xtream",
                               epgId: s.str("epg_channel_id"))
        }
    }

    // MARK: guide

    func loadGuide() async {
        let urls = epgUrls + (epgAuto ? detectedEpg : [])
        guard !urls.isEmpty, !guideLoading else { return }
        guideLoading = true
        defer { guideLoading = false }
        let wanted = Set(channels.compactMap { $0.epgId?.lowercased() } + channels.map { $0.name.lowercased() })
        var merged: [String: [LiveProgram]] = [:]
        for u in Array(Set(urls)) {
            guard let data = await Self.fetchData(u) else { continue }
            let parsed = await Task.detached(priority: .utility) { XmltvParser.parse(data, wanted: wanted) }.value
            for (k, v) in parsed { merged[k, default: []] += v }
        }
        for k in merged.keys { merged[k]?.sort { $0.start < $1.start } }
        guide = merged
    }

    func programs(_ ch: LiveChannel) -> [LiveProgram] {
        guide[(ch.epgId ?? "").lowercased()] ?? guide[ch.name.lowercased()] ?? []
    }

    func now(_ ch: LiveChannel, at date: Date = Date()) -> (LiveProgram?, LiveProgram?) {
        let list = programs(ch)
        guard let i = list.firstIndex(where: { $0.start <= date && date < $0.end }) else { return (nil, list.first { $0.start > date }) }
        return (list[i], i + 1 < list.count ? list[i + 1] : nil)
    }
}

/// XMLTV: <programme start="20250101120000 +0300" stop="…" channel="id"><title>…</title><desc>…</desc>.
/// Only the coming day (and the last two hours) is kept, for the channels that exist.
final class XmltvParser: NSObject, XMLParserDelegate {
    private var out: [String: [LiveProgram]] = [:]
    private let wanted: Set<String>
    private let from = Date().addingTimeInterval(-2 * 3600)
    private let to = Date().addingTimeInterval(26 * 3600)
    private var channel: String?
    private var start: Date?
    private var end: Date?
    private var title = ""
    private var desc = ""
    private var element = ""
    private var names: [String: String] = [:] // channel id → display name
    private var currentChannelId: String?
    private static let f: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMddHHmmss Z"
        return f
    }()

    init(wanted: Set<String>) { self.wanted = wanted }

    static func parse(_ data: Data, wanted: Set<String>) -> [String: [LiveProgram]] {
        let p = XmltvParser(wanted: wanted)
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.out
    }

    private static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        let t = s.trimmingCharacters(in: .whitespaces)
        return f.date(from: t) ?? f.date(from: String(t.prefix(14)) + " +0000")
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
        element = name
        if name == "channel" { currentChannelId = a["id"] }
        if name == "programme" {
            channel = a["channel"]
            start = Self.date(a["start"])
            end = Self.date(a["stop"])
            title = ""
            desc = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if channel != nil {
            if element == "title" { title += string } else if element == "desc" { desc += string }
        } else if element == "display-name", let id = currentChannelId, names[id] == nil {
            names[id] = string.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "channel" { currentChannelId = nil }
        guard name == "programme", let ch = channel, let s = start, let e = end else { element = ""; return }
        defer { channel = nil; element = "" }
        guard e > from, s < to else { return }
        let key = ch.lowercased()
        let display = names[ch]?.lowercased()
        guard wanted.contains(key) || (display.map(wanted.contains) ?? false) else { return }
        let prog = LiveProgram(title: title.trimmingCharacters(in: .whitespacesAndNewlines), start: s, end: e,
                               desc: desc.isEmpty ? nil : desc.trimmingCharacters(in: .whitespacesAndNewlines))
        out[key, default: []].append(prog)
        if let display, display != key { out[display, default: []].append(prog) }
    }
}

/// Gzip files (XMLTV guides are often .xml.gz): the header is skipped and the deflate body inflated.
enum Gzip {
    static func isGzip(_ d: Data) -> Bool { d.count > 18 && d[d.startIndex] == 0x1f && d[d.startIndex + 1] == 0x8b }

    static func inflate(_ data: Data) -> Data? {
        let d = [UInt8](data)
        guard d.count > 18, d[2] == 8 else { return nil }
        let flags = d[3]
        var i = 10
        if flags & 4 != 0 { i += 2 + Int(d[i]) + Int(d[i + 1]) << 8 }
        if flags & 8 != 0 { while i < d.count && d[i] != 0 { i += 1 }; i += 1 }
        if flags & 16 != 0 { while i < d.count && d[i] != 0 { i += 1 }; i += 1 }
        if flags & 2 != 0 { i += 2 }
        guard i < d.count - 8 else { return nil }
        let body = Array(d[i..<(d.count - 8)])
        let size = Int(d[d.count - 4]) | Int(d[d.count - 3]) << 8 | Int(d[d.count - 2]) << 16 | Int(d[d.count - 1]) << 24
        var capacity = max(size, body.count * 4, 1 << 16)
        for _ in 0..<4 {
            var out = [UInt8](repeating: 0, count: capacity)
            let n = compression_decode_buffer(&out, capacity, body, body.count, nil, COMPRESSION_ZLIB)
            if n > 0 && n < capacity { return Data(out[0..<n]) }
            capacity *= 4
        }
        return nil
    }
}
