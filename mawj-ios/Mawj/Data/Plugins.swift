import Foundation
import Observation

/// «الإضافات البرمجية» (the tablet's plugins): repositories of JavaScript scrapers. Each repository is a
/// manifest.json listing scrapers; their code is kept on the device and run in JavaScriptCore.
struct PluginRepo: Codable, Identifiable, Hashable {
    var id: String { url }
    let url: String
    var name: String
    var version: String?
    var count: Int
    var updated: Date
    var error: String?
}

struct PluginScraperInfo: Codable, Identifiable, Hashable {
    let id: String
    let repo: String
    var name: String
    var version: String
    var types: [String]
    var enabled: Bool
    var logo: String?
    var detail: String?
    var languages: [String]
}

@MainActor
@Observable
final class Plugins {
    static let shared = Plugins()

    private(set) var repos: [PluginRepo] = []
    private(set) var scrapers: [PluginScraperInfo] = []
    private(set) var refreshing: Set<String> = []
    @ObservationIgnored private let d = UserDefaults.standard

    private init() {
        repos = d.data(forKey: "plugins.repos").flatMap { try? JSONDecoder().decode([PluginRepo].self, from: $0) } ?? []
        scrapers = d.data(forKey: "plugins.scrapers").flatMap { try? JSONDecoder().decode([PluginScraperInfo].self, from: $0) } ?? []
    }

    private func save() {
        if let a = try? JSONEncoder().encode(repos) { d.set(a, forKey: "plugins.repos") }
        if let b = try? JSONEncoder().encode(scrapers) { d.set(b, forKey: "plugins.scrapers") }
    }

    private static var folder: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("plugins", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private static func file(_ scraperId: String) -> URL {
        var h: UInt64 = 1469598103934665603
        for b in scraperId.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return folder.appendingPathComponent("\(h).js")
    }

    static func code(_ scraperId: String) -> String? { try? String(contentsOf: file(scraperId), encoding: .utf8) }

    // MARK: repositories

    /// Adds a repository by its manifest link; the message says why it could not be added.
    func add(_ raw: String) async -> String? {
        var url = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return "يُكتب رابط المستودع." }
        if !url.hasPrefix("http") { url = "https://" + url }
        if !url.contains("manifest.json") { while url.hasSuffix("/") { url.removeLast() }; url += "/manifest.json" }
        guard !repos.contains(where: { $0.url == url }) else { return "المستودع مضاف من قبل." }
        repos.append(PluginRepo(url: url, name: url, version: nil, count: 0, updated: .distantPast))
        save()
        await refresh(url)
        if let r = repos.first(where: { $0.url == url }), let e = r.error, r.count == 0 {
            remove(url)
            return e
        }
        return nil
    }

    func remove(_ url: String) {
        for s in scrapers where s.repo == url { try? FileManager.default.removeItem(at: Self.file(s.id)) }
        scrapers.removeAll { $0.repo == url }
        repos.removeAll { $0.url == url }
        save()
    }

    func setEnabled(_ id: String, _ on: Bool) {
        guard let i = scrapers.firstIndex(where: { $0.id == id }) else { return }
        scrapers[i].enabled = on
        save()
    }

    /// Every six hours (as on the tablet), or by hand.
    func refreshIfDue() async {
        for r in repos where Date().timeIntervalSince(r.updated) > 6 * 3600 { await refresh(r.url) }
    }

    func refresh(_ url: String) async {
        guard !refreshing.contains(url) else { return }
        refreshing.insert(url)
        defer { refreshing.remove(url) }
        guard let i = repos.firstIndex(where: { $0.url == url }) else { return }
        guard let m = await Http.getJSON(url, ttl: 0, timeout: 25) else {
            repos[i].error = "تعذّر قراءة المستودع."
            save()
            return
        }
        let base = String(url.split(separator: "?").first ?? "").replacingOccurrences(of: "/manifest.json", with: "")
        let previous = Dictionary(uniqueKeysWithValues: scrapers.filter { $0.repo == url }.map { ($0.id, $0) })
        var found: [PluginScraperInfo] = []
        for s in m.arr("scrapers") {
            guard let sid = s.str("id"), let filename = s.str("filename") else { continue }
            if let platforms = s.strList("supportedPlatforms"), !platforms.isEmpty, !platforms.contains(where: { ["ios", "mobile", "all"].contains($0.lowercased()) }) { continue }
            if let off = s.strList("disabledPlatforms"), off.contains(where: { $0.lowercased() == "ios" }) { continue }
            let codeUrl = filename.hasPrefix("http") ? filename : base + "/" + String(filename.drop { $0 == "/" })
            guard let code = await Self.text(codeUrl) else { continue }
            let id = url.lowercased() + ":" + sid
            try? code.write(to: Self.file(id), atomically: true, encoding: .utf8)
            let manifestOn = (s["enabled"] as? Bool) ?? true
            found.append(PluginScraperInfo(id: id, repo: url, name: s.str("name") ?? sid, version: s.str("version") ?? "",
                                           types: s.strList("supportedTypes") ?? ["movie", "tv"],
                                           enabled: manifestOn && (previous[id]?.enabled ?? true), logo: s.str("logo"),
                                           detail: s.str("description"), languages: s.strList("contentLanguage") ?? []))
        }
        scrapers.removeAll { $0.repo == url }
        scrapers.append(contentsOf: found)
        if let j = repos.firstIndex(where: { $0.url == url }) {
            repos[j].name = m.str("name") ?? url
            repos[j].version = m.str("version")
            repos[j].count = found.count
            repos[j].updated = Date()
            repos[j].error = found.isEmpty ? "لا توجد أدوات تعمل على iOS في هذا المستودع." : nil
        }
        save()
    }

    private static func text(_ url: String) async -> String? {
        guard let u = URL(string: url), let r = try? await URLSession.shared.data(from: u),
              let http = r.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        return String(data: r.0, encoding: .utf8)
    }

    // MARK: streams

    /// Every enabled scraper for this title, four at a time; each result becomes a source in the list.
    func streams(meta: MetaPreview, episode: Episode?, each: @escaping @MainActor (String, [Stream]) -> Void) async {
        let kind = meta.isSeries ? "tv" : "movie"
        let active = scrapers.filter { s in s.enabled && s.types.contains { $0.lowercased() == kind || ($0.lowercased() == "series" && kind == "tv") } }
        guard !active.isEmpty, let tmdb = await Self.tmdbId(meta) else { return }
        let key = Config.tmdbKey
        let jobs: [(name: String, id: String, code: String, settings: String)] = active.compactMap { s in
            guard let code = Self.code(s.id) else { return nil }
            return (s.name, s.id, code, UserDefaults.standard.string(forKey: "plugin.settings:\(s.id)") ?? "{}")
        }
        let season = episode?.season
        let number = episode?.number
        // Four at a time, as on the tablet.
        for start in stride(from: 0, to: jobs.count, by: 4) {
            let batch = jobs[start..<min(start + 4, jobs.count)]
            await withTaskGroup(of: (String, [Stream]).self) { group in
                for j in batch {
                    group.addTask {
                        let raw = await PluginRuntime.streams(code: j.code, scraperId: j.id, settings: j.settings, tmdbKey: key, tmdbId: String(tmdb),
                                                              mediaType: kind, season: season, episode: number)
                        return (j.name, raw.compactMap { Plugins.stream(j.name, $0) })
                    }
                }
                for await (name, list) in group where !list.isEmpty { await each(name, list) }
            }
        }
    }

    private static func tmdbId(_ m: MetaPreview) async -> Int? {
        if m.id.hasPrefix("tmdb:") { return Int(m.id.split(separator: ":").last ?? "") }
        return await Tmdb.find(imdb: m.id)?.0
    }

    /// A plugin result in the addon shape, read by the same rules as addon sources.
    nonisolated static func stream(_ scraper: String, _ o: JSON) -> Stream? {
        var url = o.str("url")
        if url == nil, let inner = o.obj("url") { url = inner.str("url") }
        guard let url, !url.isEmpty else { return nil }
        let title = o.str("title") ?? o.str("name") ?? ""
        let lines = [title, o.str("quality"), o.str("size"), o.str("language"), o.str("provider")].compactMap { $0 }.filter { !$0.isEmpty }
        var shaped: JSON = ["url": url, "name": [scraper, o.str("quality")].compactMap { $0 }.joined(separator: " "), "title": lines.joined(separator: "\n")]
        if let h = o.obj("headers") { shaped["behaviorHints"] = ["proxyHeaders": ["request": h]] as JSON }
        return Addons.stream(scraper, shaped)
    }
}
