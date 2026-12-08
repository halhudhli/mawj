import Foundation
import Observation
import UIKit

/// «خوادم الوسائط» (as on the tablet): Jellyfin and Emby servers. A title found on a server (by its
/// IMDb id) appears at the top of the sources list, and the server's libraries can be browsed.
struct MediaServer: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    /// "jellyfin" or "emby".
    var kind: String
    var name: String
    var address: String
    var userId: String
    var token: String

    var label: String { "\(name) · \(kind == "emby" ? "Emby" : "Jellyfin")" }
}

struct ServerLibrary: Identifiable, Hashable {
    let id: String
    let name: String
    let kind: String?
}

struct ServerItem: Identifiable, Hashable {
    let id: String
    let name: String
    let type: String
    let year: String?
    let poster: String?
    let imdb: String?
}

@MainActor
@Observable
final class MediaServers {
    static let shared = MediaServers()

    /// Kept in the Keychain (each holds a sign-in token).
    var servers: [MediaServer] = (Keychain.get("servers.media")?.data(using: .utf8)).flatMap { try? JSONDecoder().decode([MediaServer].self, from: $0) } ?? [] {
        didSet { Keychain.set((try? JSONEncoder().encode(servers)).flatMap { String(data: $0, encoding: .utf8) }, for: "servers.media") }
    }

    private static var deviceId: String {
        if let id = UserDefaults.standard.string(forKey: "servers.device") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "servers.device")
        return id
    }

    static func authHeader(_ token: String?) -> String {
        var v = "MediaBrowser Client=\"Mawj\", Device=\"\(UIDevice.current.model)\", DeviceId=\"\(deviceId)\", Version=\"1.0\""
        if let token { v += ", Token=\"\(token)\"" }
        return v
    }

    static func normalize(_ raw: String) -> String {
        var b = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !b.hasPrefix("http") { b = "http://" + b }
        while b.hasSuffix("/") { b.removeLast() }
        return b
    }

    /// Signs in with a user name and password. Returns nil on success, or a message.
    func signIn(address: String, user: String, password: String) async -> String? {
        let base = Self.normalize(address)
        let (code, info) = await Http.send("\(base)/System/Info/Public", method: "GET")
        guard (200..<300).contains(code), let i = info as? JSON else { return "تعذّر الوصول إلى الخادم. يُرجى التحقق من العنوان." }
        let product = (i.str("ProductName") ?? "").lowercased()
        let kind = product.contains("emby") ? "emby" : "jellyfin"
        let header = ["X-Emby-Authorization": Self.authHeader(nil), "Authorization": Self.authHeader(nil)]
        let (c2, body) = await Http.send("\(base)/Users/AuthenticateByName", headers: header, body: ["Username": user, "Pw": password])
        guard (200..<300).contains(c2), let o = body as? JSON, let token = o.str("AccessToken"), let uid = o.obj("User")?.str("Id") else {
            return "اسم المستخدم أو كلمة المرور غير صحيحة."
        }
        servers.removeAll { $0.address == base && $0.userId == uid }
        servers.append(MediaServer(kind: kind, name: i.str("ServerName") ?? (kind == "emby" ? "Emby" : "Jellyfin"), address: base, userId: uid, token: token))
        return nil
    }

    func remove(_ s: MediaServer) { servers.removeAll { $0.id == s.id } }

    private func get(_ s: MediaServer, _ path: String) async -> Any? {
        let (code, body) = await Http.send("\(s.address)\(path)", method: "GET",
                                           headers: ["X-Emby-Authorization": Self.authHeader(s.token), "X-Emby-Token": s.token])
        return (200..<300).contains(code) ? body : nil
    }

    func streamURL(_ s: MediaServer, itemId: String) -> String {
        "\(s.address)/Videos/\(itemId)/stream?static=true&api_key=\(s.token)"
    }

    func image(_ s: MediaServer, itemId: String) -> String { "\(s.address)/Items/\(itemId)/Images/Primary?maxWidth=400" }

    /// Direct streams for a title (and an episode) on every server that has it.
    func streams(imdb: String, episode: Episode?) async -> [Stream] {
        guard imdb.hasPrefix("tt") else { return [] }
        let base = String(imdb.split(separator: ":")[0])
        var out: [Stream] = []
        for s in servers {
            let q = "/Users/\(s.userId)/Items?Recursive=true&IncludeItemTypes=Movie,Series&AnyProviderIdEquals=imdb.\(base)&Fields=ProviderIds,MediaSources"
            guard let o = await get(s, q) as? JSON, let item = o.arr("Items").first, let id = item.str("Id") else { continue }
            var target = id
            if let ep = episode, item.str("Type") == "Series" {
                guard let eps = await get(s, "/Shows/\(id)/Episodes?UserId=\(s.userId)&Season=\(ep.season)&Fields=MediaSources") as? JSON,
                      let e = eps.arr("Items").first(where: { $0.int("IndexNumber") == ep.number }), let eid = e.str("Id") else { continue }
                target = eid
            }
            let src = (await get(s, "/Users/\(s.userId)/Items/\(target)") as? JSON)?.arr("MediaSources").first
            let size = src?.int64("Size") ?? 0
            let video = src?.arr("MediaStreams").first { $0.str("Type") == "Video" }
            let height = video?.int("Height") ?? 0
            let quality = height >= 2000 ? 2160 : height >= 1000 ? 1080 : height >= 700 ? 720 : height > 0 ? 480 : 0
            out.append(Stream(addonName: s.label, url: streamURL(s, itemId: target), name: s.name, title: src?.str("Name") ?? item.str("Name") ?? "",
                              quality: quality, sizeLabel: size > 0 ? Addons.formatSize(size) : nil, sizeBytes: size,
                              codec: video?.str("Codec")?.uppercased(), cached: true, file: src?.str("Path").map { ($0 as NSString).lastPathComponent }))
        }
        return out
    }

    func libraries(_ s: MediaServer) async -> [ServerLibrary] {
        guard let o = await get(s, "/Users/\(s.userId)/Views") as? JSON else { return [] }
        return o.arr("Items").compactMap { v in v.str("Id").map { ServerLibrary(id: $0, name: v.str("Name") ?? "", kind: v.str("CollectionType")) } }
    }

    func items(_ s: MediaServer, library: String, start: Int) async -> [ServerItem] {
        let q = "/Users/\(s.userId)/Items?ParentId=\(library)&Recursive=true&IncludeItemTypes=Movie,Series&SortBy=SortName&Fields=ProviderIds,ProductionYear&StartIndex=\(start)&Limit=60"
        guard let o = await get(s, q) as? JSON else { return [] }
        return o.arr("Items").compactMap { i in
            guard let id = i.str("Id") else { return nil }
            let ids = i.obj("ProviderIds")
            return ServerItem(id: id, name: i.str("Name") ?? "", type: i.str("Type") ?? "", year: i.str("ProductionYear"),
                              poster: image(s, itemId: id), imdb: ids?.str("Imdb") ?? ids?.str("IMDB"))
        }
    }
}
