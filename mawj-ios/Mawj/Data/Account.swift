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
    static var geminiKey: String { value("MawjGeminiKey") }
    static var introDbURL: String {
        var u = value("MawjIntroDbURL")
        while u.hasSuffix("/") { u.removeLast() }
        return u
    }
    static var traktId: String { value("MawjTraktId") }
    static var traktSecret: String { value("MawjTraktSecret") }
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
    private(set) var profiles: [NuvioProfile] = []
    /// The profile in use (1 = the main one).
    private(set) var profileIndex: Int = 1
    /// Set when the account has several profiles and none has been picked on this device yet.
    var needsProfilePick = false

    @ObservationIgnored private let d = UserDefaults.standard
    @ObservationIgnored private weak var store: Store?

    var configured: Bool { !Config.supaURL.isEmpty && !Config.supaKey.isEmpty }
    var signedIn: Bool { email != nil && Keychain.get("refresh") != nil }

    init() {
        email = d.string(forKey: "account.email")
        profileIndex = max(1, d.integer(forKey: "account.profile"))
        if let data = d.data(forKey: "account.profiles"), let list = try? JSONDecoder().decode([NuvioProfile].self, from: data) {
            profiles = list
        }
    }

    var activeProfile: NuvioProfile? { profiles.first { $0.index == profileIndex } }

    /// The profile whose addons are used (a profile can share the main profile's addons).
    private var addonProfile: Int { (activeProfile?.usesPrimaryAddons ?? false) ? 1 : profileIndex }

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
        d.removeObject(forKey: "account.profile")
        d.removeObject(forKey: "account.profiles")
        email = nil
        profiles = []
        profileIndex = 1
    }

    func syncNow() async {
        guard signedIn, let store, store.feature(.syncAccount), !syncing else { return }
        syncing = true
        defer { syncing = false }
        await pullProfiles()
        await pullAddons()
        await pullProgress()
        await pullLibrary()
        await pullCollections()
        lastSync = Date()
    }

    // MARK: collections («المجموعات»), the same blob the tablet keeps

    @ObservationIgnored private var collectionsFromServer = false
    @ObservationIgnored private var collectionsPush: Task<Void, Never>?

    func pullCollections() async {
        guard let token = await token(), let store else { return }
        let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_pull_collections", headers: auth(token),
                                           body: ["p_profile_id": profileIndex])
        guard (200..<300).contains(code), let rows = body as? [JSON], let blob = rows.first,
              let raw = blob["collections_json"], !(raw is NSNull),
              let data = try? JSONSerialization.data(withJSONObject: raw),
              let list = try? JSONDecoder().decode([MawjCollection].self, from: data) else { return }
        if list == store.collections { return }
        collectionsFromServer = true
        store.collections = list
        collectionsFromServer = false
    }

    /// Sends the collections half a second after the last change here.
    func pushCollectionsSoon() {
        guard !collectionsFromServer, signedIn, store?.feature(.syncAccount) == true else { return }
        collectionsPush?.cancel()
        collectionsPush = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            await self?.pushCollections()
        }
    }

    private func pushCollections() async {
        guard let token = await token(), let store,
              let data = try? JSONEncoder().encode(store.collections),
              let json = try? JSONSerialization.jsonObject(with: data) else { return }
        _ = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_push_collections", headers: auth(token),
                            body: ["p_profile_id": profileIndex, "p_collections_json": json, "p_origin_client_id": clientId] as [String: Any])
    }

    // MARK: profiles

    func pullProfiles() async {
        guard let token = await token() else { return }
        let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_pull_profiles", headers: auth(token), body: [String: Any]())
        guard (200..<300).contains(code), let rows = body as? [JSON] else { return }
        let list = rows.compactMap(NuvioProfile.init(json:)).sorted { $0.index < $1.index }
        profiles = list
        if let data = try? JSONEncoder().encode(list) { d.set(data, forKey: "account.profiles") }
        if list.count > 1 && d.object(forKey: "account.profile") == nil { needsProfilePick = true }
        if !list.contains(where: { $0.index == profileIndex }) { profileIndex = list.first?.index ?? 1 }
    }

    /// Switches profile; a locked profile needs its PIN (checked by the server). Returns a message on failure.
    func selectProfile(_ p: NuvioProfile, pin: String? = nil) async -> String? {
        if p.pinEnabled {
            guard let pin, !pin.isEmpty else { return "يلزم الرمز السري لهذا الملف." }
            guard let token = await token() else { return "تعذّر الاتصال." }
            let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/rpc/verify_profile_pin", headers: auth(token),
                                               body: ["p_profile_id": p.index, "p_pin": pin] as [String: Any])
            let o = (body as? JSON) ?? (body as? [JSON])?.first
            guard (200..<300).contains(code), (o?["unlocked"] as? Bool) == true else {
                if let wait = o?.int("retry_after_seconds"), wait > 0 { return "محاولات كثيرة. يُعاد المحاولة بعد \(wait) ثانية." }
                return "الرمز السري غير صحيح."
            }
        }
        profileIndex = p.index
        d.set(p.index, forKey: "account.profile")
        needsProfilePick = false
        store?.progress = []
        await pullAddons()
        await pullProgress()
        await pullLibrary()
        return nil
    }

    /// «ماذا نشاهد معاً؟»: the library («قائمتي») of any profile of the account.
    func library(profile: Int) async -> [MetaPreview] {
        guard let token = await token() else { return [] }
        let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_pull_library", headers: auth(token),
                                           body: ["p_profile_id": profile, "p_limit": 500, "p_offset": 0])
        guard (200..<300).contains(code), let rows = body as? [JSON] else { return [] }
        return rows.compactMap { r in
            guard let id = r.str("content_id"), let type = r.str("content_type") else { return nil }
            return MetaPreview(id: id, type: type, name: r.str("name") ?? "", poster: r.str("poster"), background: r.str("background"),
                               year: r.str("release_info"), genres: r.strList("genres") ?? [])
        }
    }

    // MARK: QR sign-in (approved from another device)

    struct QrLogin: Equatable { let code: String; let url: String; let nonce: String; let interval: Int }

    func startQr() async -> QrLogin? {
        guard configured else { return nil }
        let nonce = (0..<24).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/rpc/start_tv_login_session", headers: ["apikey": Config.supaKey],
                                           body: ["p_device_nonce": nonce, "p_redirect_base_url": "https://nuvio.tv/tv-login", "p_device_name": "موج للآيفون"])
        guard (200..<300).contains(code), let o = (body as? [JSON])?.first ?? body as? JSON,
              let c = o.str("code"), let u = o.str("web_url") else { return nil }
        return QrLogin(code: c, url: u, nonce: nonce, interval: o.int("poll_interval_seconds") ?? 3)
    }

    /// "pending", "approved" (then signed in), "expired", or nil on a network error.
    func pollQr(_ q: QrLogin) async -> String? {
        let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/rpc/poll_tv_login_session", headers: ["apikey": Config.supaKey],
                                           body: ["p_code": q.code, "p_device_nonce": q.nonce])
        guard (200..<300).contains(code), let o = (body as? [JSON])?.first ?? body as? JSON, let status = o.str("status") else { return nil }
        if status != "approved" { return ["expired", "used", "cancelled"].contains(status) ? "expired" : "pending" }
        let (xc, xb) = await Http.send("\(Config.supaURL)/functions/v1/tv-logins-exchange", headers: ["apikey": Config.supaKey, "Authorization": "Bearer \(Config.supaKey)"],
                                       body: ["code": q.code, "device_nonce": q.nonce])
        guard (200..<300).contains(xc), let t = xb as? JSON, saveTokens(t) else { return nil }
        await syncNow()
        return "approved"
    }

    // MARK: library («قائمتي») with the account

    func pullLibrary() async {
        guard let token = await token(), let store else { return }
        var all: [MetaPreview] = []
        var offset = 0
        while offset < 2000 {
            let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_pull_library", headers: auth(token),
                                               body: ["p_profile_id": profileIndex, "p_limit": 200, "p_offset": offset])
            guard (200..<300).contains(code), let rows = body as? [JSON] else { return }
            all += rows.compactMap { r in
                guard let id = r.str("content_id"), let type = r.str("content_type") else { return nil }
                return MetaPreview(id: id, type: type, name: r.str("name") ?? "", poster: r.str("poster"), background: r.str("background"),
                                   logo: r.str("logo"), year: r.str("release_info"), rating: r.str("imdb_rating"),
                                   description: r.str("description"), genres: r.strList("genres") ?? [])
            }
            if rows.count < 200 { break }
            offset += 200
        }
        store.replaceLibrary(all)
    }

    func pushLibrary(add m: MetaPreview) {
        guard signedIn else { return }
        let client = clientId, profile = profileIndex
        Task {
            guard let token = await token() else { return }
            var item: [String: Any] = ["content_id": m.id, "content_type": m.type, "name": m.name, "poster_shape": "POSTER",
                                       "genres": m.genres, "added_at": Date().millis]
            if let v = m.poster { item["poster"] = v }
            if let v = m.background { item["background"] = v }
            if let v = m.logo { item["logo"] = v }
            if let v = m.description { item["description"] = v }
            if let v = m.year { item["release_info"] = v }
            if let v = m.rating.flatMap(Double.init) { item["imdb_rating"] = v }
            let body: [String: Any] = ["p_profile_id": profile, "p_items": [item], "p_origin_client_id": client]
            _ = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_push_library_items", headers: auth(token), body: body)
        }
    }

    func pushLibrary(remove m: MetaPreview) {
        guard signedIn else { return }
        let client = clientId, profile = profileIndex
        Task {
            guard let token = await token() else { return }
            let body: [String: Any] = ["p_profile_id": profile, "p_keys": [["content_id": m.id, "content_type": m.type]], "p_origin_client_id": client]
            _ = await Http.send("\(Config.supaURL)/rest/v1/rpc/sync_delete_library_items", headers: auth(token), body: body)
        }
    }

    // MARK: account data

    /// The account's addons (main profile), in its order. Replaces the local list when found.
    func pullAddons() async {
        guard let token = await token(), let store else { return }
        let (code, body) = await Http.send("\(Config.supaURL)/rest/v1/addons?select=url,sort_order&profile_id=eq.\(addonProfile)&order=sort_order.asc",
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
                                           headers: auth(token), body: ["p_profile_id": profileIndex, "p_limit": 80])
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
            guard let meta = await Addons.meta(type: type, id: id, urls: store.activeAddonUrls) else { continue }
            let videoId = row.str("video_id") ?? id
            let title = meta.videos.first { $0.id == videoId }?.title
            store.saveProgress(Progress(meta: meta.preview, videoId: videoId, season: row.int("season") ?? 0,
                                        episode: row.int("episode") ?? 0, episodeTitle: title,
                                        positionMs: row.int64("position"), durationMs: row.int64("duration"), updatedAt: at))
        }
    }

    /// Sends one position to the account, in the background (on pause and on leaving the player).
    func pushProgress(_ p: Progress) {
        guard signedIn, store?.feature(.syncAccount) ?? false, !(store?.privateMode ?? false) else { return }
        let client = clientId, profile = profileIndex
        Task {
            guard let token = await token() else { return }
            let key = p.season > 0 ? "\(p.meta.id)_s\(p.season)e\(p.episode)" : p.meta.id
            var entry: [String: Any] = [
                "content_id": p.meta.id, "content_type": p.meta.type, "video_id": p.videoId,
                "position": p.positionMs, "duration": p.durationMs, "last_watched": p.updatedAt, "progress_key": key,
            ]
            if p.season > 0 { entry["season"] = p.season; entry["episode"] = p.episode }
            let body: [String: Any] = ["p_profile_id": profile, "p_entries": [entry], "p_origin_client_id": client]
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


/// A profile of the Nuvio account.
struct NuvioProfile: Codable, Identifiable, Hashable {
    var id: Int { index }
    let index: Int
    let name: String
    let color: String
    let avatarUrl: String?
    let pinEnabled: Bool
    let usesPrimaryAddons: Bool

    init?(json o: JSON) {
        guard let i = o.int("profile_index") else { return nil }
        index = i
        name = o.str("name") ?? "ملف \(i)"
        color = o.str("avatar_color_hex") ?? "#1E88E5"
        avatarUrl = o.str("avatar_url")
        pinEnabled = (o["pin_enabled"] as? Bool) ?? false
        usesPrimaryAddons = (o["uses_primary_addons"] as? Bool) ?? false
    }
}
