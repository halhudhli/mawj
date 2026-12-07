import Foundation
import Observation
import Security

enum Config {
    private static func value(_ key: String) -> String {
        let v = (Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return v.hasPrefix("$(") ? "" : v
    }

    static var supaURL: String {
        var u = value("MawjSupaURL")
        while u.hasSuffix("/") { u.removeLast() }
        return u
    }

    static var supaKey: String { value("MawjSupaKey") }
    static var tmdbKey: String { value("MawjTmdbKey") }
}

/// Small Keychain store for the account tokens.
enum Keychain {
    private static let service = "com.mawj.swift.account"

    static func set(_ value: String?, for key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        guard let value, let data = value.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// The Nuvio account: email and password sign-in. After signing in, the account's addons replace
/// the local list, and «متابعة المشاهدة» is pulled from it and pushed back to it.
@MainActor
@Observable
final class Account {
    private(set) var email: String?
    private(set) var syncing = false
    private(set) var lastSync: Date?

    @ObservationIgnored private let d = UserDefaults.standard
    @ObservationIgnored private weak var store: Store?

    var configured: Bool { !Config.supaURL.isEmpty && !Config.supaKey.isEmpty }
    var signedIn: Bool { email != nil && Keychain.get("refresh") != nil }

    init() {
        email = d.string(forKey: "account.email")
    }

    func attach(_ store: Store) { self.store = store }

    /// This device's sync id (the server ignores its own echoes by it).
    private var clientId: String {
        if let id = d.string(forKey: "account.client") { return id }
        let abc = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        let id = "mawj-ios-" + String((0..<24).map { _ in abc.randomElement()! })
        d.set(id, forKey: "account.client")
        return id
    }

    // MARK: sign in

    /// Returns nil on success, or a message to show.
    func signIn(email: String, password: String) async -> String? {
        guard configured else { return "خدمة الحساب غير مهيأة في هذه النسخة." }
        let (code, body) = await Http.send("\(Config.supaURL)/auth/v1/token?grant_type=password",
                                           headers: ["apikey": Config.supaKey],
                                           body: ["email": email.trimmingCharacters(in: .whitespaces), "password": password])
        if code == 0 { return "تعذّر الاتصال. يُرجى التحقق من الشبكة." }
        guard (200..<300).contains(code), let o = body as? JSON, saveTokens(o) else { return "البريد الإلكتروني أو كلمة المرور غير صحيحة." }
        await syncNow()
        return nil
    }

    func signOut() {
        Keychain.set(nil, for: "access")
        Keychain.set(nil, for: "refresh")
        d.removeObject(forKey: "account.expires")
        d.removeObject(forKey: "account.email")
        email = nil
    }

    func syncNow() async {
        guard signedIn, let store, store.feature(.syncAccount), !syncing else { return }
        syncing = true
        defer { syncing = false }
        await pullAddons()
        await pullProgress()
        lastSync = Date()
    }

    // MARK: account data

    /// The account's addons (main profile), in its order. Replaces the local list when found.
    func pullAddons() async {
        guard let token = await token(), let store else { return }
        let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/addons?select=url,sort_order&profile_id=eq.1&order=sort_order.asc",
                                           method: "GET", headers: ["apikey": Config.supaKey, "Authorization": "Bearer \(token)"])
        guard (200..<300).contains(code), let rows = body as? [JSON] else { return }
        var seen = Set<String>()
        let urls = rows.compactMap { $0.str("url") }.compactMap(Store.normalizeManifestUrl).filter { seen.insert($0).inserted }
        if !urls.isEmpty { store.replaceAddons(urls) }
    }

    /// Brings the account's unfinished titles into «متابعة المشاهدة» (newest first).
    func pullProgress() async {
        guard let token = await token(), let store else { return }
        let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_pull_watch_progress",
                                           headers: auth(token), body: ["p_profile_id": 1, "p_limit": 80])
        guard (200..<300).contains(code), let rows = body as? [JSON] else { return }
        var latest: [String: JSON] = [:]
        for r in rows {
            let dur = r.int64("duration"), pos = r.int64("position")
            guard dur > 0, pos > 30_000, Double(pos) < Double(dur) * 0.92, let id = r.str("content_id") else { continue }
            if let have = latest[id], have.int64("last_watched") >= r.int64("last_watched") { continue }
            latest[id] = r
        }
        let ordered = latest.values.sorted { $0.int64("last_watched") > $1.int64("last_watched") }.prefix(15)
        for row in ordered.reversed() {
            guard let id = row.str("content_id"), let type = row.str("content_type") else { continue }
            let at = row.int64("last_watched")
            if let mine = store.progress(for: id), mine.updatedAt >= at { continue }
            guard let meta = await Addons.meta(type: type, id: id, urls: store.addonUrls) else { continue }
            let videoId = row.str("video_id") ?? id
            let title = meta.videos.first { $0.id == videoId }?.title
            store.saveProgress(Progress(meta: meta.preview, videoId: videoId, season: row.int("season") ?? 0,
                                        episode: row.int("episode") ?? 0, episodeTitle: title,
                                        positionMs: row.int64("position"), durationMs: row.int64("duration"), updatedAt: at))
        }
    }

    /// Sends one position to the account, in the background (on pause and on leaving the player).
    func pushProgress(_ p: Progress) {
        guard signedIn, store?.feature(.syncAccount) ?? false else { return }
        let client = clientId
        Task {
            guard let token = await token() else { return }
            let key = p.season > 0 ? "\(p.meta.id)_s\(p.season)e\(p.episode)" : p.meta.id
            var entry: [String: Any] = [
                "content_id": p.meta.id, "content_type": p.meta.type, "video_id": p.videoId,
                "position": p.positionMs, "duration": p.durationMs, "last_watched": p.updatedAt, "progress_key": key,
            ]
            if p.season > 0 { entry["season"] = p.season; entry["episode"] = p.episode }
            let body: [String: Any] = ["p_profile_id": 1, "p_entries": [entry], "p_origin_client_id": client]
            _ = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_push_watch_progress", headers: auth(token), body: body)
        }
    }

    private func auth(_ token: String) -> [String: String] {
        ["apikey": Config.supaKey, "Authorization": "Bearer \(token)"]
    }

    // MARK: tokens

    private func saveTokens(_ o: JSON) -> Bool {
        guard let access = o.str("access_token"), let refresh = o.str("refresh_token") else { return false }
        let expiresIn = Double(o.str("expires_in") ?? "") ?? 3600
        let mail = o.obj("user")?.str("email") ?? email ?? "حساب نوفيو"
        Keychain.set(access, for: "access")
        Keychain.set(refresh, for: "refresh")
        d.set(Date().addingTimeInterval(expiresIn - 60).timeIntervalSince1970, forKey: "account.expires")
        d.set(mail, forKey: "account.email")
        email = mail
        return true
    }

    /// A valid access token, refreshed when it has run out.
    private func token() async -> String? {
        guard let access = Keychain.get("access") else { return nil }
        if Date().timeIntervalSince1970 < d.double(forKey: "account.expires") { return access }
        guard let refresh = Keychain.get("refresh") else { return nil }
        let (code, body) = await Http.send("\(Config.supaURL)/auth/v1/token?grant_type=refresh_token",
                                           headers: ["apikey": Config.supaKey], body: ["refresh_token": refresh])
        guard (200..<300).contains(code), let o = body as? JSON, saveTokens(o) else { return nil }
        return Keychain.get("access")
    }
}
