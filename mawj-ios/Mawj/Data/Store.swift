import Foundation
import Observation
import SwiftUI

/// Every Mawj addition can be switched off (Settings → ميزات موج).
enum Feature: String, CaseIterable, Identifiable {
    case mawjWorlds, worldVideo, worldStill, themeByTime, animatedIcons, glass
    case haptics, rememberSource, bestSource, autoNext, resumePrompt, hardwareDecode
    case arabicSubtitlesFirst, crashReader, continueWatching, syncAccount
    case skipIntro, stallGuard, topTen, becauseWatched, tmdbExtras, trakt
    case studioPages, searchSuggestions, userLists, themeStudio, remote

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mawjWorlds: "عوالم موج"
        case .worldVideo: "خلفية فيديو"
        case .worldStill: "خلفية ثابتة"
        case .themeByTime: "الثيم حسب الوقت"
        case .animatedIcons: "أيقونات متحركة"
        case .glass: "الزجاج السائل"
        case .haptics: "اهتزاز خفيف عند اللمس"
        case .rememberSource: "تذكّر المصدر لكل عمل"
        case .bestSource: "اختيار أفضل مصدر تلقائياً"
        case .autoNext: "تشغيل الحلقة التالية"
        case .resumePrompt: "سؤال الاستكمال"
        case .hardwareDecode: "فك الترميز بالعتاد"
        case .arabicSubtitlesFirst: "الترجمة العربية أولاً"
        case .crashReader: "قارئ الأعطال"
        case .continueWatching: "متابعة المشاهدة"
        case .syncAccount: "مزامنة الحساب"
        case .skipIntro: "تخطّي المقدمة والختام"
        case .stallGuard: "منع تعليق الفيديو"
        case .topTen: "أفضل ١٠ بالأرقام"
        case .becauseWatched: "لأنه تمت مشاهدة…"
        case .tmdbExtras: "تفاصيل TMDB"
        case .trakt: "تسجيل المشاهدة في Trakt"
        case .studioPages: "صفحات الشبكات والاستوديوهات"
        case .searchSuggestions: "اقتراحات البحث"
        case .userLists: "القوائم الخاصة"
        case .themeStudio: "استوديو الألوان"
        case .remote: "التحكم عن بعد"
        }
    }

    var detail: String {
        switch self {
        case .mawjWorlds: "مشهد العالم المختار مرسوم خلف الصفحات."
        case .worldVideo: "يُعرض فيديو العالم خلف الصفحات حين يتوفر (البحر حالياً)."
        case .worldStill: "يتوقف المشهد المرسوم عن الحركة لتوفير البطارية."
        case .themeByTime: "يتحول إلى «الفجر» نهاراً ويعود إلى العالم المختار ليلاً."
        case .animatedIcons: "تتحرك الأيقونات مرة واحدة عند اللمس."
        case .glass: "أزرار وألواح زجاجية شفافة."
        case .haptics: "نقرة خفيفة عند الأزرار المهمة."
        case .rememberSource: "يُعاد تشغيل آخر مصدر اختير للعمل عند المتابعة."
        case .bestSource: "يُقترح أفضل مصدر في أعلى القائمة."
        case .autoNext: "تبدأ الحلقة التالية من المصدر نفسه بعد انتهاء الحلقة."
        case .resumePrompt: "يُسأل عن الاستكمال أو البدء من جديد."
        case .hardwareDecode: "أخف على البطارية؛ يُطفأ إذا ظهرت مشكلة في عرض فيديو."
        case .arabicSubtitlesFirst: "تُختار الترجمة العربية تلقائياً حين تتوفر."
        case .crashReader: "تُحفظ تقارير الأعطال لقراءتها لاحقاً من «متقدم»."
        case .continueWatching: "صف «متابعة المشاهدة» في الرئيسية."
        case .syncAccount: "يُرسل التقدم إلى حساب نوفيو ويُستقبل منه."
        case .skipIntro: "زر لتخطّي المقدمة والملخص، والانتقال للحلقة التالية عند الختام."
        case .stallGuard: "إذا طال تحميل المصدر يُقترح مصدر آخر."
        case .topTen: "صف «الأعلى الآن» بأرقام كبيرة في الرئيسية."
        case .becauseWatched: "اقتراحات مبنية على آخر عمل شوهد."
        case .tmdbExtras: "صور الممثلين والتقييم والإعلان والأعمال المشابهة."
        case .trakt: "يُسجَّل ما يُشاهد في حساب Trakt عند ربطه."
        case .studioPages: "يفتح اسم الشبكة أو الاستوديو صفحة بأعماله."
        case .searchSuggestions: "تظهر أسماء مقترحة أثناء الكتابة في البحث."
        case .userLists: "قوائم بأسماء مختارة في المكتبة، يُضاف إليها من صفحة العمل."
        case .themeStudio: "لون مميز مختار يحل محل لون العالم."
        case .remote: "التحكم بموج على الشاشة أو التابلت، وإرسال المصدر إليها."
        }
    }

    var defaultOn: Bool {
        switch self {
        case .worldStill, .themeByTime: false
        default: true
        }
    }

    enum Section: String, CaseIterable { case look = "المظهر", playback = "التشغيل", other = "أخرى" }

    var section: Section {
        switch self {
        case .mawjWorlds, .worldVideo, .worldStill, .themeByTime, .animatedIcons, .glass, .haptics: .look
        case .rememberSource, .bestSource, .autoNext, .resumePrompt, .hardwareDecode, .arabicSubtitlesFirst, .skipIntro, .stallGuard: .playback
        case .themeStudio: .look
        case .crashReader, .continueWatching, .syncAccount, .topTen, .becauseWatched, .tmdbExtras, .trakt,
             .studioPages, .searchSuggestions, .userLists, .remote: .other
        }
    }
}

enum LayoutMode: String, CaseIterable, Identifiable {
    case auto, phone, pad
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "تلقائي"
        case .phone: "آيفون"
        case .pad: "آيباد"
        }
    }
}

/// Everything the app keeps on the device: addons, positions, settings. Small and local.
@MainActor
@Observable
final class Store {
    static let defaultAddons = [
        "https://v3-cinemeta.strem.io/manifest.json",
        "https://opensubtitles-v3.strem.io/manifest.json",
    ]

    @ObservationIgnored private let d = UserDefaults.standard

    var addonUrls: [String] { didSet { d.set(addonUrls, forKey: "addons") } }
    var progress: [Progress] = []
    var world: MawjWorld { didSet { d.set(world.rawValue, forKey: "world") } }
    var layout: LayoutMode { didSet { d.set(layout.rawValue, forKey: "layout") } }
    var preferredSubtitle: String { didSet { d.set(preferredSubtitle, forKey: "subLang") } }
    var preferredAudio: String { didSet { d.set(preferredAudio, forKey: "audioLang") } }
    var subtitleSize: Double { didSet { d.set(subtitleSize, forKey: "subSize") } }
    private var features: [String: Bool]
    private var watched: Set<String>
    /// «قائمتي»: titles saved for later, newest first.
    var library: [MetaPreview] = []

    /// Bumped when the addon list changes, so pages reload.
    var catalogVersion = 0

    /// «الوضع الخاص»: nothing is saved or sent while it is on.
    var privateMode: Bool = UserDefaults.standard.bool(forKey: "privateMode") { didSet { d.set(privateMode, forKey: "privateMode") } }
    /// «وضع الأطفال» with a daily limit in minutes.
    var kidsMode: Bool = UserDefaults.standard.bool(forKey: "kidsMode") { didSet { d.set(kidsMode, forKey: "kidsMode") } }
    var kidsLimit: Int = (UserDefaults.standard.object(forKey: "kidsLimit") as? Int) ?? 90 { didSet { d.set(kidsLimit, forKey: "kidsLimit") } }
    /// «استوديو الألوان»: an accent (0xRRGGBB) that replaces the world's; 0 keeps the world's own.
    var customAccent: Int = UserDefaults.standard.integer(forKey: "customAccent") { didSet { d.set(customAccent, forKey: "customAccent") } }
    /// «القوائم الخاصة».
    var lists: [UserList] = [] { didSet { if let data = try? JSONEncoder().encode(lists) { d.set(data, forKey: "userLists") } } }
    private(set) var watchedToday: Int = 0

    var watchedCount: Int { watched.count }

    /// Adds watch time (seconds) to today's count.
    func addWatchTime(_ seconds: Double) {
        let day = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        if d.double(forKey: "watchDay") != day { d.set(day, forKey: "watchDay"); d.set(0.0, forKey: "watchSeconds") }
        let total = d.double(forKey: "watchSeconds") + seconds
        d.set(total, forKey: "watchSeconds")
        let minutes = Int(total / 60)
        if minutes != watchedToday { watchedToday = minutes }
    }

    var kidsTimeUp: Bool { kidsMode && watchedToday >= kidsLimit }

    init() {
        addonUrls = (d.stringArray(forKey: "addons")).flatMap { $0.isEmpty ? nil : $0 } ?? Store.defaultAddons
        world = MawjWorld(rawValue: d.string(forKey: "world") ?? "") ?? .sea
        layout = LayoutMode(rawValue: d.string(forKey: "layout") ?? "") ?? .auto
        preferredSubtitle = d.string(forKey: "subLang") ?? "ar"
        preferredAudio = d.string(forKey: "audioLang") ?? ""
        subtitleSize = d.object(forKey: "subSize") as? Double ?? 1.0
        features = (d.dictionary(forKey: "features") as? [String: Bool]) ?? [:]
        watched = Set(d.stringArray(forKey: "watched") ?? [])
        if let data = d.data(forKey: "progress"), let list = try? JSONDecoder().decode([Progress].self, from: data) {
            progress = list
        }
        if let data = d.data(forKey: "library"), let list = try? JSONDecoder().decode([MetaPreview].self, from: data) {
            library = list
        }
        disabledAddons = Set(d.stringArray(forKey: "addonsOff") ?? [])
        if let data = d.data(forKey: "userLists"), let l = try? JSONDecoder().decode([UserList].self, from: data) { lists = l }
    }

    // MARK: user lists

    @discardableResult
    func createList(_ name: String) -> UserList? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return nil }
        let l = UserList(id: UUID().uuidString, name: n, items: [])
        lists.append(l)
        return l
    }

    func renameList(_ id: String, _ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let i = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[i].name = n
    }

    func deleteList(_ id: String) { lists.removeAll { $0.id == id } }

    func list(_ id: String, contains metaId: String) -> Bool { lists.first { $0.id == id }?.items.contains { $0.id == metaId } ?? false }

    func toggle(_ m: MetaPreview, inList id: String) {
        guard let i = lists.firstIndex(where: { $0.id == id }) else { return }
        if lists[i].items.contains(where: { $0.id == m.id }) { lists[i].items.removeAll { $0.id == m.id } } else { lists[i].items.insert(m, at: 0) }
    }

    // MARK: backup

    /// The keys a backup carries (settings, library, lists, positions). Keys and sign-ins stay out.
    static let backupKeys = ["addons", "addonsOff", "features", "world", "layout", "subLang", "audioLang", "subSize",
                             "library", "progress", "watched", "recentSearches", "userLists", "customAccent", "kidsLimit"]

    /// Re-reads everything after a backup is restored.
    func reloadFromDefaults() {
        addonUrls = (d.stringArray(forKey: "addons")).flatMap { $0.isEmpty ? nil : $0 } ?? Store.defaultAddons
        world = MawjWorld(rawValue: d.string(forKey: "world") ?? "") ?? .sea
        layout = LayoutMode(rawValue: d.string(forKey: "layout") ?? "") ?? .auto
        preferredSubtitle = d.string(forKey: "subLang") ?? "ar"
        preferredAudio = d.string(forKey: "audioLang") ?? ""
        subtitleSize = d.object(forKey: "subSize") as? Double ?? 1.0
        features = (d.dictionary(forKey: "features") as? [String: Bool]) ?? [:]
        watched = Set(d.stringArray(forKey: "watched") ?? [])
        progress = d.data(forKey: "progress").flatMap { try? JSONDecoder().decode([Progress].self, from: $0) } ?? []
        library = d.data(forKey: "library").flatMap { try? JSONDecoder().decode([MetaPreview].self, from: $0) } ?? []
        disabledAddons = Set(d.stringArray(forKey: "addonsOff") ?? [])
        lists = d.data(forKey: "userLists").flatMap { try? JSONDecoder().decode([UserList].self, from: $0) } ?? []
        customAccent = d.integer(forKey: "customAccent")
        kidsLimit = (d.object(forKey: "kidsLimit") as? Int) ?? 90
        catalogVersion += 1
    }

    // MARK: library

    func inLibrary(_ id: String) -> Bool { library.contains { $0.id == id } }

    /// Told about each add (true) or removal (false), so the account copy follows.
    @ObservationIgnored var onLibraryChange: ((MetaPreview, Bool) -> Void)?

    func toggleLibrary(_ m: MetaPreview) {
        let adding = !inLibrary(m.id)
        if adding { library.insert(m, at: 0); lastLocalAdds.insert(m.id) } else { library.removeAll { $0.id == m.id }; lastLocalAdds.remove(m.id) }
        persistLibrary()
        onLibraryChange?(m, adding)
    }

    /// The account's list replaces the local one (titles added here but not yet sent are kept).
    func replaceLibrary(_ items: [MetaPreview]) {
        guard !items.isEmpty else { return }
        let ids = Set(items.map(\.id))
        library = items + library.filter { !ids.contains($0.id) && lastLocalAdds.contains($0.id) }
        persistLibrary()
    }

    @ObservationIgnored private var lastLocalAdds: Set<String> = []

    private func persistLibrary() {
        if let data = try? JSONEncoder().encode(library) { d.set(data, forKey: "library") }
    }

    // MARK: addons switched off (kept installed)

    var disabledAddons: Set<String> = [] { didSet { d.set(Array(disabledAddons), forKey: "addonsOff") } }

    /// The addons in use: installed and not switched off.
    var activeAddonUrls: [String] { addonUrls.filter { !disabledAddons.contains($0) } }

    func setAddon(_ url: String, enabled: Bool) {
        if enabled { disabledAddons.remove(url) } else { disabledAddons.insert(url) }
        catalogVersion += 1
    }

    // MARK: switches

    func feature(_ f: Feature) -> Bool { features[f.rawValue] ?? f.defaultOn }

    func setFeature(_ f: Feature, _ on: Bool) {
        features[f.rawValue] = on
        d.set(features, forKey: "features")
    }

    func binding(_ f: Feature) -> Binding<Bool> {
        Binding(get: { self.feature(f) }, set: { self.setFeature(f, $0) })
    }

    // MARK: addons

    @discardableResult
    func addAddon(_ raw: String) -> Bool {
        guard let clean = Store.normalizeManifestUrl(raw), !addonUrls.contains(clean) else { return false }
        addonUrls.append(clean)
        catalogVersion += 1
        return true
    }

    func replaceAddons(_ urls: [String]) {
        guard urls != addonUrls else { return }
        addonUrls = urls
        catalogVersion += 1
    }

    func removeAddon(_ url: String) {
        addonUrls.removeAll { $0 == url }
        catalogVersion += 1
    }

    func moveAddons(from: IndexSet, to: Int) {
        addonUrls.move(fromOffsets: from, toOffset: to)
        catalogVersion += 1
    }

    /// stremio:// links and a missing /manifest.json are accepted too.
    static func normalizeManifestUrl(_ raw: String) -> String? {
        var u = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if u.isEmpty { return nil }
        if u.hasPrefix("stremio://") { u = "https://" + u.dropFirst("stremio://".count) }
        if !u.hasPrefix("http") { u = "https://" + u }
        if !u.hasSuffix("/manifest.json") {
            while u.hasSuffix("/") { u.removeLast() }
            u += "/manifest.json"
        }
        return u
    }

    // MARK: remembered source

    func rememberSource(_ metaId: String, _ stream: Stream) {
        guard feature(.rememberSource), let data = try? JSONEncoder().encode(stream) else { return }
        d.set(data, forKey: "src:\(metaId)")
    }

    func rememberedSource(_ metaId: String) -> Stream? {
        guard feature(.rememberSource), let data = d.data(forKey: "src:\(metaId)") else { return nil }
        return try? JSONDecoder().decode(Stream.self, from: data)
    }

    // MARK: subtitle delay per title

    func subDelay(_ metaId: String) -> Double { d.double(forKey: "sd:\(metaId)") }
    func saveSubDelay(_ metaId: String, _ seconds: Double) { d.set(seconds, forKey: "sd:\(metaId)") }

    // MARK: progress

    func saveProgress(_ p: Progress) {
        if privateMode { return }
        progress.removeAll { $0.meta.id == p.meta.id }
        let done = p.durationMs > 0 && Double(p.positionMs) > Double(p.durationMs) * 0.92
        if done { markWatched(p.videoId) }
        if !done && p.positionMs > 30_000 { progress.insert(p, at: 0) }
        if progress.count > 40 { progress.removeLast(progress.count - 40) }
        persistProgress()
    }

    func removeProgress(_ metaId: String) {
        progress.removeAll { $0.meta.id == metaId }
        persistProgress()
    }

    private func persistProgress() {
        if let data = try? JSONEncoder().encode(progress) { d.set(data, forKey: "progress") }
    }

    func position(for videoId: String) -> Int64 { progress.first { $0.videoId == videoId }?.positionMs ?? 0 }
    func progress(for metaId: String) -> Progress? { progress.first { $0.meta.id == metaId } }
    func isWatched(_ videoId: String) -> Bool { watched.contains(videoId) }

    func markWatched(_ videoId: String) {
        guard watched.insert(videoId).inserted else { return }
        d.set(Array(watched.suffix(4000)), forKey: "watched")
    }

    func toggleWatched(_ videoId: String) {
        if watched.contains(videoId) { watched.remove(videoId) } else { watched.insert(videoId) }
        d.set(Array(watched), forKey: "watched")
    }
}

/// A list made by hand («القوائم الخاصة»).
struct UserList: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var items: [MetaPreview]
}
