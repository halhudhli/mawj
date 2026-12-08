import Foundation
import Observation

/// Trakt: linked with a device code, then what is watched is scrobbled (start, pause, stop).
@MainActor
@Observable
final class Trakt {
    static let shared = Trakt()
    private(set) var linked = Keychain.get("trakt.refresh") != nil
    private(set) var user: String? = UserDefaults.standard.string(forKey: "trakt.user")

    struct DeviceCode: Equatable { let device: String; let user: String; let url: String; let interval: Int; let expires: Date }

    var available: Bool { !Config.traktId.isEmpty && !Config.traktSecret.isEmpty }

    private func headers(_ token: String? = nil) -> [String: String] {
        var h = ["trakt-api-version": "2", "trakt-api-key": Config.traktId]
        if let token { h["Authorization"] = "Bearer \(token)" }
        return h
    }

    func start() async -> DeviceCode? {
        let (code, body) = await Http.send("https://api.trakt.tv/oauth/device/code", headers: headers(), body: ["client_id": Config.traktId])
        guard (200..<300).contains(code), let o = body as? JSON, let d = o.str("device_code"), let u = o.str("user_code") else { return nil }
        return DeviceCode(device: d, user: u, url: o.str("verification_url") ?? "https://trakt.tv/activate",
                          interval: o.int("interval") ?? 5, expires: Date().addingTimeInterval(Double(o.int("expires_in") ?? 600)))
    }

    /// true when linked, false when still waiting, nil when the code ran out or was refused.
    func poll(_ d: DeviceCode) async -> Bool? {
        if Date() > d.expires { return nil }
        let (code, body) = await Http.send("https://api.trakt.tv/oauth/device/token", headers: headers(),
                                           body: ["code": d.device, "client_id": Config.traktId, "client_secret": Config.traktSecret])
        if code == 400 || code == 429 { return false }
        guard code == 200, let o = body as? JSON, save(o) else { return nil }
        await loadUser()
        return true
    }

    func unlink() {
        Keychain.set(nil, for: "trakt.access"); Keychain.set(nil, for: "trakt.refresh")
        UserDefaults.standard.removeObject(forKey: "trakt.user")
        UserDefaults.standard.removeObject(forKey: "trakt.expires")
        linked = false; user = nil
    }

    private func save(_ o: JSON) -> Bool {
        guard let a = o.str("access_token"), let r = o.str("refresh_token") else { return false }
        Keychain.set(a, for: "trakt.access"); Keychain.set(r, for: "trakt.refresh")
        let exp = Double(o.str("expires_in") ?? "") ?? 7_776_000
        UserDefaults.standard.set(Date().addingTimeInterval(exp - 3600).timeIntervalSince1970, forKey: "trakt.expires")
        linked = true
        return true
    }

    private func token() async -> String? {
        guard let a = Keychain.get("trakt.access") else { return nil }
        if Date().timeIntervalSince1970 < UserDefaults.standard.double(forKey: "trakt.expires") { return a }
        guard let r = Keychain.get("trakt.refresh") else { return nil }
        let (code, body) = await Http.send("https://api.trakt.tv/oauth/token", headers: headers(),
                                           body: ["refresh_token": r, "client_id": Config.traktId, "client_secret": Config.traktSecret,
                                                  "redirect_uri": "urn:ietf:wg:oauth:2.0:oob", "grant_type": "refresh_token"])
        guard code == 200, let o = body as? JSON, save(o) else { return nil }
        return Keychain.get("trakt.access")
    }

    private func loadUser() async {
        guard let t = await token() else { return }
        let (code, body) = await Http.send("https://api.trakt.tv/users/settings", method: "GET", headers: headers(t))
        if code == 200, let name = (body as? JSON)?.obj("user")?.str("username") {
            user = name
            UserDefaults.standard.set(name, forKey: "trakt.user")
        }
    }

    /// action: start, pause or stop; progress in percent.
    func scrobble(_ action: String, meta: MetaPreview, episode: Episode?, progress: Double) {
        guard linked, meta.id.hasPrefix("tt") else { return }
        Task {
            guard let t = await token() else { return }
            var body: [String: Any] = ["progress": min(100, max(0, progress))]
            if let ep = episode, ep.season > 0 {
                body["show"] = ["ids": ["imdb": meta.id]]
                body["episode"] = ["season": ep.season, "number": ep.number]
            } else {
                body["movie"] = ["ids": ["imdb": meta.id]]
            }
            _ = await Http.send("https://api.trakt.tv/scrobble/\(action)", headers: headers(t), body: body)
        }
    }
}

/// Real-Debrid: turns a torrent from an addon into a direct link when it is ready on the service.
enum RealDebrid {
    static var key: String? { Keychain.get("rd.key").flatMap { $0.isEmpty ? nil : $0 } }
    static var configured: Bool { key != nil }
    private static let base = "https://api.real-debrid.com/rest/1.0"

    static func setKey(_ k: String?) { Keychain.set(k?.trimmingCharacters(in: .whitespacesAndNewlines), for: "rd.key") }

    /// Checks the key; returns the account name or nil.
    static func check() async -> String? {
        guard let key else { return nil }
        let (code, body) = await Http.send("\(base)/user", method: "GET", headers: ["Authorization": "Bearer \(key)"])
        return code == 200 ? (body as? JSON)?.str("username") : nil
    }

    enum Failure: Error { case noKey, notReady, failed }

    /// The direct link for a magnet (and the file inside it), if the service already has it.
    static func resolve(magnet: String, fileIdx: Int?) async -> Result<String, Failure> {
        guard let key else { return .failure(.noKey) }
        let auth = ["Authorization": "Bearer \(key)"]
        let (c1, b1) = await Http.sendForm("\(base)/torrents/addMagnet", headers: auth, form: ["magnet": magnet])
        guard (200..<300).contains(c1), let id = (b1 as? JSON)?.str("id") else { return .failure(.failed) }
        let files = fileIdx.map { String($0 + 1) } ?? "all"
        _ = await Http.sendForm("\(base)/torrents/selectFiles/\(id)", headers: auth, form: ["files": files])
        for _ in 0..<8 {
            let (c2, b2) = await Http.send("\(base)/torrents/info/\(id)", method: "GET", headers: auth)
            guard c2 == 200, let info = b2 as? JSON else { return .failure(.failed) }
            if info.str("status") == "downloaded", let link = info.strList("links")?.first {
                let (c3, b3) = await Http.sendForm("\(base)/unrestrict/link", headers: auth, form: ["link": link])
                if (200..<300).contains(c3), let url = (b3 as? JSON)?.str("download") { return .success(url) }
                return .failure(.failed)
            }
            if ["magnet_error", "error", "virus", "dead"].contains(info.str("status") ?? "") { return .failure(.failed) }
            try? await Task.sleep(for: .milliseconds(900))
        }
        _ = await Http.send("\(base)/torrents/delete/\(id)", method: "DELETE", headers: auth)
        return .failure(.notReady)
    }
}

extension Http {
    /// A form-encoded POST (Real-Debrid).
    static func sendForm(_ url: String, headers: [String: String] = [:], form: [String: String]) async -> (Int, Any?) {
        guard let u = URL(string: url) else { return (0, nil) }
        var req = URLRequest(url: u)
        req.httpMethod = "POST"
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = form.map { "\($0.key)=\(enc($0.value))" }.joined(separator: "&").data(using: .utf8)
        guard let result = try? await session.data(for: req) else { return (0, nil) }
        let (data, resp) = result
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return (code, data.isEmpty ? nil : try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
    }
}

/// TorBox: like Real-Debrid, turns a torrent into a direct link when the service already has it.
enum TorBox {
    static var key: String? { Keychain.get("tb.key").flatMap { $0.isEmpty ? nil : $0 } }
    static var configured: Bool { key != nil }
    private static let base = "https://api.torbox.app/v1/api"

    static func setKey(_ k: String?) { Keychain.set(k?.trimmingCharacters(in: .whitespacesAndNewlines), for: "tb.key") }

    /// Checks the key; returns the plan number (0 = free) or nil when the key is refused.
    static func check() async -> Int? {
        guard let key else { return nil }
        let (code, body) = await Http.send("\(base)/user/me", method: "GET", headers: ["Authorization": "Bearer \(key)"])
        guard code == 200, let o = body as? JSON, o["success"] as? Bool == true else { return nil }
        return o.obj("data")?.int("plan") ?? 0
    }

    static func hash(of magnet: String) -> String? {
        guard let r = magnet.range(of: "btih:") else { return nil }
        return String(magnet[r.upperBound...].prefix { $0.isLetter || $0.isNumber }).lowercased()
    }

    static func resolve(magnet: String, fileIdx: Int?) async -> Result<String, RealDebrid.Failure> {
        guard let key else { return .failure(.noKey) }
        let auth = ["Authorization": "Bearer \(key)"]
        if let h = hash(of: magnet) {
            let (cc, cb) = await Http.send("\(base)/torrents/checkcached?hash=\(h)&format=list", method: "GET", headers: auth)
            let cached = cc == 200 && !(((cb as? JSON)?["data"] as? [Any]) ?? []).isEmpty
            if !cached { return .failure(.notReady) }
        }
        let (c1, b1) = await Http.sendMultipart("\(base)/torrents/createtorrent", headers: auth, fields: ["magnet": magnet])
        guard (200..<300).contains(c1), let id = (b1 as? JSON)?.obj("data")?.int("torrent_id") else { return .failure(.failed) }
        for _ in 0..<8 {
            let (c2, b2) = await Http.send("\(base)/torrents/mylist?id=\(id)&bypass_cache=true", method: "GET", headers: auth)
            guard c2 == 200, let info = (b2 as? JSON)?.obj("data") else { return .failure(.failed) }
            let files = info.arr("files")
            if info["download_finished"] as? Bool == true || info["download_present"] as? Bool == true, !files.isEmpty {
                let videos = files.filter { f in ["mkv", "mp4", "avi", "m4v", "mov", "ts"].contains(((f.str("name") ?? "") as NSString).pathExtension.lowercased()) }
                let chosen = fileIdx.flatMap { $0 < files.count ? files[$0] : nil }
                    ?? videos.max { $0.int64("size") < $1.int64("size") } ?? files[0]
                guard let fid = chosen.int("id") else { return .failure(.failed) }
                let (c3, b3) = await Http.send("\(base)/torrents/requestdl?token=\(key)&torrent_id=\(id)&file_id=\(fid)", method: "GET")
                if c3 == 200, let url = (b3 as? JSON)?.str("data") { return .success(url) }
                return .failure(.failed)
            }
            try? await Task.sleep(for: .milliseconds(900))
        }
        return .failure(.notReady)
    }
}

extension Http {
    /// A multipart/form-data POST (TorBox).
    static func sendMultipart(_ url: String, headers: [String: String] = [:], fields: [String: String]) async -> (Int, Any?) {
        guard let u = URL(string: url) else { return (0, nil) }
        let boundary = "mawj-\(UUID().uuidString)"
        var req = URLRequest(url: u)
        req.httpMethod = "POST"
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = ""
        for (k, v) in fields { body += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n" }
        body += "--\(boundary)--\r\n"
        req.httpBody = body.data(using: .utf8)
        guard let result = try? await session.data(for: req) else { return (0, nil) }
        let (data, resp) = result
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return (code, data.isEmpty ? nil : try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
    }
}

/// The debrid service in use: Real-Debrid first, TorBox otherwise.
enum Debrid {
    static var configured: Bool { RealDebrid.configured || TorBox.configured }
    static var label: String { RealDebrid.configured ? "RD" : "TB" }
    static var name: String { RealDebrid.configured ? "Real-Debrid" : "TorBox" }

    static func resolve(magnet: String, fileIdx: Int?) async -> Result<String, RealDebrid.Failure> {
        if RealDebrid.configured {
            let r = await RealDebrid.resolve(magnet: magnet, fileIdx: fileIdx)
            if case .success = r { return r }
            if TorBox.configured, case .failure(.notReady) = r { return await TorBox.resolve(magnet: magnet, fileIdx: fileIdx) }
            return r
        }
        return await TorBox.resolve(magnet: magnet, fileIdx: fileIdx)
    }
}
