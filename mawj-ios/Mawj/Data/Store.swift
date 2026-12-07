import Foundation
import Observation
import SwiftUI

/// Every Mawj addition can be switched off (Settings → ميزات موج).
enum Feature: String, CaseIterable, Identifiable {
    case mawjWorlds, worldVideo, worldStill, themeByTime, animatedIcons, glass
    case haptics, rememberSource, bestSource, autoNext, resumePrompt, hardwareDecode
    case arabicSubtitlesFirst, crashReader, continueWatching, syncAccount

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
        case .rememberSource, .bestSource, .autoNext, .resumePrompt, .hardwareDecode, .arabicSubtitlesFirst: .playback
        case .crashReader, .continueWatching, .syncAccount: .other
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
    }

    // MARK: library

    func inLibrary(_ id: String) -> Bool { library.contains { $0.id == id } }

    func toggleLibrary(_ m: MetaPreview) {
        if inLibrary(m.id) { library.removeAll { $0.id == m.id } } else { library.insert(m, at: 0) }
        if let data = try? JSONEncoder().encode(library) { d.set(data, forKey: "library") }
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
