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
