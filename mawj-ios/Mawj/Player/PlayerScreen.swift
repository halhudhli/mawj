import AVFoundation
import Combine
import SwiftUI
import UniformTypeIdentifiers
import UIKit

/// Drives one playback: the mpv controller, its polled state, progress saving and the next episode.
@MainActor
@Observable
final class PlayerModel: PlayerSystemControlHandler {
    let vc = MPVPlayerViewController()
    var request: PlayRequest
    var loading = true
    var playing = false
    var ended = false
    var position: Int64 = 0
    var duration: Int64 = 0
    var buffered: Int64 = 0
    var error = ""
    var speed: Float = 1
    var audioTracks: [TrackInfo] = []
    var subtitleTracks: [TrackInfo] = []
    var addonSubtitles: [Subtitle] = []
    var subDelay: Double = 0
    var zoomFill = false
    var nextCountdown: Int? = nil
    var scrubbing = false
    var chapters: [(title: String, time: Double)] = []
    var skips: [SkipSegment] = []
    var activeSkip: SkipSegment? = nil
    var stalled = false
    var subtitleFont = "auto"
    var kidsStop = false
    // «أفكار موج» in the player.
    var abA: Double? = nil
    var abB: Double? = nil
    var sleepAt: Date? = nil
    var sleepAtEnd = false
    var sleepStop = false
    var audioFx = 0
    var colors: [String: Int] = ["brightness": 0, "contrast": 0, "saturation": 0, "gamma": 0]
    var bookmarks: [Bookmark] = []
    var askRating = false
    /// «سابقًا في…»: playback waits while the recap card is open.
    var holdForRecap = false
    /// «ترجمة الترجمة للعربي»: progress while translating (nil when idle).
    var translating: Double? = nil
    @ObservationIgnored private var bookmarksFor = ""
    @ObservationIgnored private var loadingSince = Date()
    @ObservationIgnored private var scrobbling = false
    @ObservationIgnored private var dismissedSkips: Set<String> = []

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastSaved = Date.distantPast
    @ObservationIgnored private var started = false
    @ObservationIgnored private var autoSubPicked = false
    @ObservationIgnored private var memoryApplied = false
    @ObservationIgnored weak var store: Store?
    @ObservationIgnored weak var account: Account?
    @ObservationIgnored private var countdownTask: Task<Void, Never>?

    init(request: PlayRequest) {
        self.request = request
    }

    // MARK: lifecycle

    func start(store: Store, account: Account) {
        guard !started else { return }
        started = true
        self.store = store
        self.account = account
        vc.loadViewIfNeeded()
        vc.systemControlHandler = self
        if !store.feature(.hardwareDecode) {
            vc.setStringProperty("hwdec", "no")
        }
        // «توقيت الترجمة لكل عمل»: kept for the whole series (and the film) when the switch is on.
        subDelay = store.feature(.subtitleDelayPerTitle) ? store.subDelay(request.meta.id) : 0
        vc.setStringProperty("sub-codepage", store.feature(.subtitleEncodingFix) ? "auto" : "utf-8")
        subtitleFont = UserDefaults.standard.string(forKey: "subFont") ?? "auto"
        applySubtitleFont()
        applySubtitleLook()
        if store.feature(.soundPack) { applySavedAudioDelay() }
        load(request)
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        Task { await fetchAddonSubtitles() }
        Task { await fetchSkips() }
    }

    private func load(_ req: PlayRequest) {
        let startSec = Double(req.startMs) / 1000
        vc.setStringProperty("start", startSec > 5 ? String(format: "%.1f", startSec) : "none")
        vc.loadFile(req.stream.url, requestHeaders: req.stream.headers)
        vc.updateNowPlayingMetadata(title: req.meta.name, subtitle: req.episode.map { "\($0.code) · \($0.title)" },
                                    artworkUrl: req.meta.background ?? req.meta.poster)
        if let store, !store.preferredAudio.isEmpty {
            vc.applyAudioLanguagePreferences([store.preferredAudio])
        }
        autoSubPicked = false
        ended = false
        loading = true
        loadingSince = Date()
        chapters = []
        stalled = false
    }

    private var percent: Double { duration > 0 ? Double(position) / Double(duration) * 100 : 0 }

    private func scrobble(_ action: String) {
        guard store?.feature(.trakt) ?? false, !(store?.privateMode ?? false), !request.meta.id.hasPrefix("live:") && !request.meta.id.hasPrefix("theme:") else { return }
        Trakt.shared.scrobble(action, meta: request.meta, episode: request.episode, progress: percent)
    }

    func stop() {
        if scrobbling { scrobble("stop"); scrobbling = false }
        save(force: true)
        countdownTask?.cancel()
        timer?.invalidate()
        timer = nil
        vc.systemControlHandler = nil
        vc.clearNowPlayingInfo()
        vc.destroyPlayer()
    }

    private func tick() {
        vc.refreshPlaybackState()
        loading = vc.isPlayerLoading
        playing = vc.isPlayerPlaying
        if holdForRecap && playing { vc.pausePlayback(); playing = false }
        if !scrubbing { position = vc.positionMs }
        duration = vc.durationMs
        buffered = vc.bufferedMs
        error = vc.currentErrorMessage
        speed = vc.currentSpeed
        if audioTracks.count != vc.audioTracks.count || audioTracks.map(\.selected) != vc.audioTracks.map(\.selected) { audioTracks = vc.audioTracks }
        if subtitleTracks.count != vc.subtitleTracks.count || subtitleTracks.map(\.selected) != vc.subtitleTracks.map(\.selected) { subtitleTracks = vc.subtitleTracks }
        pickArabicIfNeeded()
        applySeriesMemory()
        if chapters.isEmpty && duration > 0 && !loading { chapters = vc.chapterList() }
        // «منع تعليق الفيديو»: a source that keeps loading gets an offer to pick another.
        if loading && error.isEmpty { if Date().timeIntervalSince(loadingSince) > 20 { stalled = true } } else { loadingSince = Date(); if stalled && !loading { stalled = false } }
        updateSkip()
        if bookmarksFor != request.videoId, let store { bookmarksFor = request.videoId; bookmarks = store.bookmarks(request.videoId); abA = nil; abB = nil }
        if let at = sleepAt, Date() >= at {
            sleepAt = nil
            if playing { vc.pausePlayback(); playing = false; save(force: true) }
            sleepStop = true
        }
        if playing && !loading, let store {
            store.addWatchTime(0.25)
            if store.kidsTimeUp { vc.pausePlayback(); playing = false; kidsStop = true }
        }
        if playing && !loading && duration > 0 && !scrobbling { scrobbling = true; scrobble("start") }
        if Date().timeIntervalSince(lastSaved) > 15 && playing { save() }
        if vc.isPlayerEnded && !ended {
            ended = true
            if scrobbling { scrobble("stop"); scrobbling = false }
            save(force: true)
            if sleepAtEnd { sleepAtEnd = false; sleepStop = true } else { startNextCountdown() }
            if let store, store.feature(.rateAfter), request.next == nil, store.ratings[request.meta.id] == nil { askRating = true }
        }
    }

    // MARK: progress

    func save(force: Bool = false) {
        // Live channels have no place to come back to.
        guard let store, duration > 0, position > 0, !request.meta.id.hasPrefix("live:") && !request.meta.id.hasPrefix("theme:") else { return }
        lastSaved = Date()
        let p = Progress(meta: request.meta, videoId: request.videoId, season: request.episode?.season ?? 0,
                         episode: request.episode?.number ?? 0, episodeTitle: request.episode?.title,
                         positionMs: ended ? duration : position, durationMs: duration, updatedAt: Date().millis)
        store.saveProgress(p)
        if force { account?.pushProgress(p) }
    }

    // Remote commands: save on pause, then let the controller act.
    nonisolated func handleSetPlaying(playing: Bool) -> Bool {
        if !playing { Task { @MainActor in self.save(force: true) } }
        return false
    }
    nonisolated func handleSeekTo(positionMs: Int64) -> Bool { false }
    nonisolated func handleSeekBy(offsetMs: Int64) -> Bool { false }

    // MARK: controls

    func togglePlay() {
        if playing { vc.pausePlayback(); save(force: true); if scrobbling { scrobble("pause"); scrobbling = false } } else { vc.playPlayback() }
        playing.toggle()
    }

    func seek(by seconds: Int) { vc.seekByMs(Int64(seconds) * 1000) }
    func seek(to ms: Int64) { vc.seekToMs(ms); position = ms }

    func setSpeed(_ s: Float) {
        vc.setSpeed(s); speed = s
        // «ذاكرة إعدادات كل مسلسل».
        if store?.feature(.seriesMemory) == true { UserDefaults.standard.set(Double(s), forKey: "speed:\(request.meta.id)") }
    }

    func toggleZoom() {
        zoomFill.toggle()
        vc.setResize(zoomFill ? 2 : 0)
    }

    func selectAudio(_ t: TrackInfo) {
        vc.selectAudio(t.id)
        if store?.feature(.seriesMemory) == true { UserDefaults.standard.set(t.lang, forKey: "audiolang:\(request.meta.id)") }
    }

    func selectSubtitle(_ t: TrackInfo?) {
        autoSubPicked = true
        vc.selectSubtitle(t?.id ?? -1)
        // «ذاكرة كل مسلسل»: the language picked here is tried first next time for this title.
        UserDefaults.standard.set(t?.lang ?? "off", forKey: "sublang:\(request.meta.id)")
    }

    func addSubtitleFile(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("sub-\(UUID().uuidString.prefix(6))-\(url.lastPathComponent)")
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: url, to: dest)
            autoSubPicked = true
            vc.addSubtitleUrl(dest.path)
        } catch {}
    }

    static let subtitleFonts: [(key: String, title: String, file: String?)] = [
        ("auto", "تلقائي", nil),
        ("cairo", "القاهرة", "luxo_cairo_regular.ttf"),
        ("thmanyah", "ثمانية", "luxo_thmanyah.otf"),
        ("katibeh", "كاتبة", "luxo_katibeh.ttf"),
    ]

    func setSubtitleFont(_ key: String) {
        subtitleFont = key
        UserDefaults.standard.set(key, forKey: "subFont")
        applySubtitleFont()
    }

    private func applySubtitleFont() {
        guard let f = Self.subtitleFonts.first(where: { $0.key == subtitleFont })?.file,
              let path = Bundle.main.path(forResource: (f as NSString).deletingPathExtension, ofType: (f as NSString).pathExtension) else {
            vc.setSubtitleFontPath("")
            return
        }
        vc.setSubtitleFontPath(path)
    }

    func seekChapter(_ time: Double) { seek(to: Int64(time * 1000)) }

    // MARK: skip intro / recap / credits (IntroDB)

    private func fetchSkips() async {
        guard store?.feature(.skipIntro) ?? false else { return }
        skips = await SkipSegments.fetch(imdb: request.meta.id, season: request.episode?.season, episode: request.episode?.number)
    }

    private func updateSkip() {
        let t = Double(position) / 1000
        let now = skips.first { t >= $0.start && t < $0.end - 1 && !dismissedSkips.contains($0.id) }
        if now?.id != activeSkip?.id { activeSkip = now }
    }

    func skip() {
        guard let s = activeSkip else { return }
        dismissedSkips.insert(s.id)
        activeSkip = nil
        if s.kind == "outro", request.next != nil, store?.feature(.autoNext) ?? false {
            Task { await playNext() }
        } else {
            seek(to: Int64(s.end * 1000))
        }
    }

    /// Translates the English (or other) addon subtitle to Arabic and shows it. Returns a message.
    func translateSubtitle() async -> String {
        guard translating == nil else { return "الترجمة جارية." }
        guard let src = SubTranslate.source(addonSubtitles) else { return "لا توجد ترجمة غير عربية لترجمتها." }
        translating = 0
        defer { translating = nil }
        switch await SubTranslate.translate(src, title: request.meta.name, progress: { [weak self] f in self?.translating = f }) {
        case .success(let file):
            autoSubPicked = true
            vc.addSubtitleUrl(file.path)
            return "أُضيفت الترجمة العربية."
        case .failure(let m):
            return m.message
        }
    }

    func addSubtitle(_ s: Subtitle) {
        autoSubPicked = true
        vc.addSubtitleUrl(s.url)
    }

    func changeDelay(_ delta: Double) {
        subDelay = (subDelay + delta * 10).rounded() / 10
        vc.setSubtitleDelayMs(Int(subDelay * 1000))
        if store?.feature(.subtitleDelayPerTitle) ?? false { store?.saveSubDelay(request.meta.id, subDelay) }
    }

    func applySubtitleLook() {
        let size = Float(46 * (store?.subtitleSize ?? 1))
        vc.applySubtitleStyle(textColor: "#FFFFFFFF", backgroundColor: "#00000000", outlineColor: "#E6000000",
                              outlineSize: 2.2, shadowOffset: 1.2, bold: true, fontSize: size, subPos: 96, stripSdh: false)
        vc.setSubtitleDelayMs(Int(subDelay * 1000))
    }

    private func fetchAddonSubtitles() async {
        guard let store else { return }
        let list = await Addons.subtitles(type: request.meta.type, videoId: request.videoId, urls: store.activeAddonUrls)
        let pref = store.preferredSubtitle
        addonSubtitles = list.sorted { a, b in
            let pa = a.lang.lowercased().hasPrefix(pref), pb = b.lang.lowercased().hasPrefix(pref)
            return pa != pb ? pa : a.label < b.label
        }
    }

    /// «ذاكرة إعدادات كل مسلسل»: the speed and audio language last chosen for this title come back.
    private func applySeriesMemory() {
        guard !memoryApplied, let store, store.feature(.seriesMemory), !loading, duration > 0 else { return }
        memoryApplied = true
        let d = UserDefaults.standard
        if let s = d.object(forKey: "speed:\(request.meta.id)") as? Double, abs(s - 1) > 0.01 { vc.setSpeed(Float(s)); speed = Float(s) }
        if let lang = d.string(forKey: "audiolang:\(request.meta.id)"), !lang.isEmpty,
           let t = audioTracks.first(where: { $0.lang == lang }), !t.selected {
            vc.selectAudio(t.id)
        }
    }

    /// «الترجمة العربية أولاً»: once tracks are known, an Arabic track (or the first Arabic addon
    /// subtitle) is turned on by itself.
    private func pickArabicIfNeeded() {
        guard !autoSubPicked, let store, store.feature(.arabicSubtitlesFirst), !loading, duration > 0 else { return }
        let remembered = UserDefaults.standard.string(forKey: "sublang:\(request.meta.id)")
        if remembered == "off" { autoSubPicked = true; return }
        let pref = (remembered?.isEmpty == false ? remembered! : store.preferredSubtitle).lowercased()
        func isPref(_ lang: String) -> Bool {
            let l = lang.lowercased()
            return l.hasPrefix(pref) || (pref == "ar" && (l.hasPrefix("ara") || l.contains("arab")))
        }
        if let t = subtitleTracks.first(where: { isPref($0.lang) || isPref($0.title) }) {
            if !t.selected { vc.selectSubtitle(t.id) }
            autoSubPicked = true
        } else if let s = addonSubtitles.first(where: { isPref($0.lang) }) {
            vc.addSubtitleUrl(s.url)
            autoSubPicked = true
        } else if position > 20_000 {
            autoSubPicked = true
        }
    }

    // MARK: next episode

    private func startNextCountdown() {
        guard let store, store.feature(.autoNext), request.next != nil else { return }
        countdownTask?.cancel()
        countdownTask = Task { [weak self] in
            for n in stride(from: 8, through: 1, by: -1) {
                self?.nextCountdown = n
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { self?.nextCountdown = nil; return }
            }
            self?.nextCountdown = nil
            await self?.playNext()
        }
    }

    func cancelNext() {
        countdownTask?.cancel()
        nextCountdown = nil
    }

    // MARK: «أفكار موج»

    /// A then B, then off.
    func cycleAB() {
        let t = Double(position) / 1000
        if abA == nil {
            abA = t
            vc.setStringProperty("ab-loop-a", String(format: "%.2f", t))
        } else if abB == nil, let a = abA {
            guard t > a + 0.5 else { return }
            abB = t
            vc.setStringProperty("ab-loop-b", String(format: "%.2f", t))
        } else {
            abA = nil
            abB = nil
            vc.setStringProperty("ab-loop-a", "no")
            vc.setStringProperty("ab-loop-b", "no")
        }
    }

    func setSleep(minutes: Int?) {
        sleepAtEnd = false
        sleepAt = minutes.map { Date().addingTimeInterval(Double($0) * 60) }
    }

    func setSleepAtEnd() {
        sleepAt = nil
        sleepAtEnd = true
    }

    /// 0 off, 1 clearer dialogue, 2 night (loud parts held down).
    func setAudioFx(_ mode: Int) {
        audioFx = mode
        applyAudioChain()
    }

    /// One audio chain from every sound switch: dialogue or night, levelling, headphone surround.
    func applyAudioChain() {
        var chain: [String] = []
        switch audioFx {
        case 1: chain.append("lavfi=[highpass=f=120,lowpass=f=7500,dynaudnorm=f=150:g=15:p=0.9]")
        case 2: chain.append("lavfi=[acompressor=threshold=0.05:ratio=8:attack=10:release=300:makeup=3,dynaudnorm=f=250:g=21]")
        default: if loudnessMatch { chain.append("lavfi=[loudnorm=I=-16:TP=-1.5:LRA=11]") }
        }
        // «صوت محيطي للسماعات»: wider stereo, then crossfeed so the sound sits around the listener (as on the tablet).
        if surround { chain.append("lavfi=[extrastereo=m=1.35]"); chain.append("lavfi=[crossfeed=strength=0.3:range=0.6]") }
        vc.setStringProperty("af", chain.joined(separator: ","))
    }

    var surround = false

    func setSurround(_ on: Bool) {
        surround = on
        applyAudioChain()
    }

    /// «تحسين الصورة» upscaling: 0 off, 1 sharp scaler (live action), 2 Anime4K light, 3 Anime4K strong.
    var upscale = 0

    static let anime4kLight = ["Anime4K_Clamp_Highlights.glsl", "Anime4K_Restore_CNN_S.glsl", "Anime4K_Upscale_CNN_x2_S.glsl", "Anime4K_AutoDownscalePre_x2.glsl"]
    static let anime4kStrong = ["Anime4K_Clamp_Highlights.glsl", "Anime4K_Restore_CNN_M.glsl", "Anime4K_Upscale_CNN_x2_M.glsl", "Anime4K_AutoDownscalePre_x2.glsl"]
    static let upscaleNames = ["بدون", "حدّة (للأفلام)", "أنمي · خفيف", "أنمي · قوي"]

    func setUpscale(_ level: Int) {
        upscale = level
        let names = level == 2 ? Self.anime4kLight : (level == 3 ? Self.anime4kStrong : [])
        let dir = Bundle.main.resourceURL?.appendingPathComponent("luxo_shaders")
        let paths = names.compactMap { n in dir.map { $0.appendingPathComponent(n).path } }.filter { FileManager.default.fileExists(atPath: $0) }
        vc.setStringProperty("scale", level == 1 ? "ewa_lanczossharp" : "bilinear")
        vc.setStringProperty("glsl-shaders", paths.joined(separator: ":"))
    }

    /// «ترميز الترجمة»: one rule (UTF-8 kept, Arabic Windows-1256 repaired) with a manual choice.
    var subCodepage = "auto"
    static let codepages: [(key: String, title: String)] = [("auto", "تلقائي"), ("utf-8", "UTF-8"), ("cp1256", "عربي (Windows-1256)")]

    func setSubCodepage(_ key: String) {
        subCodepage = key
        vc.setStringProperty("sub-codepage", key == "auto" ? "auto" : key)
        vc.command("sub-reload", args: [], checkForErrors: false)
    }

    // «تحسين الصورة» and «تحسين الصوت» (mpv on the GPU).
    var smoothMotion = false
    var deband = false
    var loudnessMatch = false
    var audioDelay: Double = 0

    /// «نعومة الحركة»: frames blended to the screen's rate.
    func setSmoothMotion(_ on: Bool) {
        smoothMotion = on
        vc.setStringProperty("video-sync", on ? "display-resample" : "audio")
        vc.setStringProperty("interpolation", on ? "yes" : "no")
        vc.setStringProperty("tscale", "oversample")
    }

    /// «إزالة التكتل»: smooths banding in dark gradients.
    func setDeband(_ on: Bool) {
        deband = on
        vc.setStringProperty("deband", on ? "yes" : "no")
    }

    /// «توحيد مستوى الصوت»: one loudness across sources (when no dialogue or night mode is on).
    func setLoudnessMatch(_ on: Bool) {
        loudnessMatch = on
        applyAudioChain()
    }

    /// The headphones or speaker in use now (their delay is kept per device).
    static var outputName: String { AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName ?? "speaker" }

    /// «تعويض تأخير السماعات»: kept for each Bluetooth headset or speaker.
    func changeAudioDelay(_ delta: Double) {
        audioDelay = ((audioDelay + delta) * 20).rounded() / 20
        vc.setStringProperty("audio-delay", String(format: "%.2f", audioDelay))
        UserDefaults.standard.set(audioDelay, forKey: "adelay:\(Self.outputName)")
    }

    func applySavedAudioDelay() {
        audioDelay = UserDefaults.standard.double(forKey: "adelay:\(Self.outputName)")
        if audioDelay != 0 { vc.setStringProperty("audio-delay", String(format: "%.2f", audioDelay)) }
    }

    func setColor(_ key: String, _ value: Int) {
        let v = min(100, max(-100, value))
        colors[key] = v
        vc.setStringProperty(key, "\(v)")
    }

    func resetColors() { for k in Array(colors.keys) { setColor(k, 0) } }

    /// The current frame as a picture (mpv writes it, then it is read back).
    func screenshot() async -> UIImage? {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("mawj-\(Int(Date().timeIntervalSince1970)).png").path
        vc.command("screenshot-to-file", args: [path, "video"])
        for _ in 0..<40 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if let img = UIImage(contentsOfFile: path) { return img }
        }
        return nil
    }

    func addBookmark() {
        guard let store, position > 0 else { return }
        bookmarks.append(Bookmark(ms: position, label: "علامة \(bookmarks.count + 1)"))
        bookmarks.sort { $0.ms < $1.ms }
        store.setBookmarks(request.videoId, bookmarks)
    }

    func removeBookmark(_ b: Bookmark) {
        bookmarks.removeAll { $0.ms == b.ms }
        store?.setBookmarks(request.videoId, bookmarks)
    }

    func playNext() async {
        guard let store, let next = request.next else { return }
        countdownTask?.cancel()
        nextCountdown = nil
        loading = true
        let addons = await Addons.streamAddons(type: request.meta.type, videoId: next.id, urls: store.activeAddonUrls)
        var candidates: [Stream] = []
        // The same addon first (same release group across episodes), then the others.
        let same = request.stream.addonName
        let ordered = addons.filter { $0.name == same } + addons.filter { $0.name != same }
        for a in ordered {
            if let list = await Addons.streams(from: a, type: request.meta.type, videoId: next.id), !list.isEmpty {
                candidates += list
                if a.name == request.stream.addonName { break }
            }
        }
        let pick = candidates.first { $0.bingeGroup != nil && $0.bingeGroup == request.stream.bingeGroup }
            ?? candidates.filter { $0.addonName == request.stream.addonName }.max { $0.quality < $1.quality }
            ?? candidates.max { $0.quality < $1.quality }
        guard let pick else { loading = false; return }
        let meta = await Addons.meta(type: request.meta.type, id: request.meta.id, urls: store.activeAddonUrls)
        var after: Episode? = nil
        if let vids = meta?.videos, let i = vids.firstIndex(where: { $0.id == next.id }) {
            after = Filler.shared.next(after: i, in: vids, skip: store.feature(.fillerGuide) && store.feature(.fillerSkip))
        }
        store.rememberSource(request.meta.id, pick)
        request = PlayRequest(meta: request.meta, videoId: next.id, episode: next, stream: pick, startMs: store.position(for: next.id), next: after)
        position = 0
        duration = 0
        addonSubtitles = []
        skips = []
        dismissedSkips = []
        load(request)
        await fetchAddonSubtitles()
        await fetchSkips()
    }
}

/// The mpv view inside SwiftUI.
struct MPVView: UIViewControllerRepresentable {
    let vc: MPVPlayerViewController
    func makeUIViewController(context: Context) -> MPVPlayerViewController { vc }
    func updateUIViewController(_ uiViewController: MPVPlayerViewController, context: Context) {}
}

/// «مشغل موج»: the video, and the Mawj controls in glass over it.
struct PlayerScreen: View {
    let request: PlayRequest
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var model: PlayerModel
    @State private var chrome = true
    @State private var hideTask: Task<Void, Never>?
    @State private var panel: Panel?
    @State private var seekFlash: Int? = nil
    @State private var locked = false
    @State private var importing = false
    @State private var shot: SharedImage?
    @State private var companion: CompanionAnswer?
    @State private var myRating = 0
    @State private var recap: String?
    @State private var recordingGif = false
    @State private var glow: Color?
    @State private var recapShown = false
    @Environment(AppModel.self) private var app

    enum Panel: String, Identifiable {
        case subtitles, audio, speed, more, chapters, fonts, sleep, colors, marks, audioDelay
        var id: String { rawValue }
        var title: String {
            switch self {
            case .subtitles: "الترجمة"
            case .audio: "الصوت"
            case .speed: "السرعة"
            case .more: "المزيد"
            case .chapters: "الفصول"
            case .fonts: "خط الترجمة"
            case .sleep: "مؤقت النوم"
            case .colors: "ألوان الصورة"
            case .marks: "العلامات"
            case .audioDelay: "تأخير السماعات"
            }
        }
    }

    init(request: PlayRequest) {
        self.request = request
        _model = State(initialValue: PlayerModel(request: request))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            MPVView(vc: model.vc).ignoresSafeArea()
            if let glow, store.feature(.ambientGlow) {
                // «إضاءة حول الفيديو»: a soft light of the scene's colour on the screen's edges.
                // «شدة التوهج»: none, soft or strong (the tablet's glowLevel).
                let level = UserDefaults.standard.object(forKey: "settings.glowLevel") as? Int ?? 1
                RoundedRectangle(cornerRadius: 0).stroke(glow.opacity(level == 0 ? 0 : (level == 2 ? 0.8 : 0.55)), lineWidth: level == 2 ? 80 : 60).blur(radius: 40)
                    .ignoresSafeArea().allowsHitTesting(false).animation(.easeInOut(duration: 1.5), value: glow)
            }
            gestures
            if model.loading && model.error.isEmpty {
                ProgressView().controlSize(.large).tint(p.accent)
                    .padding(22).mawjGlassCapsule(interactive: false)
            }
            if !model.error.isEmpty { errorCard }
            if let flash = seekFlash { seekBubble(flash) }
            if chrome && !locked {
                Group { if store.feature(.mawjStage) { stageControls } else { controls } }.transition(.opacity)
            }
            if chrome && locked { lockedBadge.transition(.opacity) }
            if let s = model.activeSkip, !locked { skipButton(s).transition(.move(edge: .bottom).combined(with: .opacity)) }
            if model.stalled && store.feature(.stallGuard) && model.error.isEmpty { stallCard }
            if model.kidsStop {
                VStack(spacing: 12) {
                    Image(systemName: "moon.zzz.fill").font(.largeTitle).foregroundStyle(p.accent)
                    Text("انتهى وقت المشاهدة لليوم").font(MawjFont.heading(20)).foregroundStyle(.white)
                    GoldButton(title: "إغلاق", symbol: "xmark") { close() }
                }
                .padding(28).mawjGlass(radius: 28)
            }
            if recapShown { recapCard }
            if let n = model.nextCountdown { nextCard(n) }
            if model.sleepStop { sleepCard }
            if model.askRating && model.nextCountdown == nil { ratingCard }
            if let panel {
                if panel == .more && store.feature(.mawjStage) {
                    toolsSheet.transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    side(panel).transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: chrome)
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: panel)
        .animation(.spring(response: 0.4), value: model.activeSkip)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { model.addSubtitleFile(url) }
        }
        .sheet(item: $shot) { item in ShareSheet(items: [item.image]) }
        .sheet(item: $companion) { a in
            CompanionAnswerSheet(answer: a).environment(\.mawj, p)
                .presentationDetents([.medium, .large])
                .presentationBackground(Color(hex: 0x0B1520))
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .environment(\.layoutDirection, .rightToLeft)
        .onAppear {
            AppDelegate.lock(.landscape)
            model.start(store: store, account: account)
            scheduleHide()
            startRecapIfNeeded()
        }
        .task {
            while !Task.isCancelled && store.feature(.ambientGlow) {
                try? await Task.sleep(for: .seconds(4))
                if model.playing, let img = await model.screenshot() { glow = SceneTools.averageColor(img) }
            }
        }
        .onDisappear {
            model.stop()
            AppDelegate.lock(AppDelegate.defaultMask)
        }
    }

    // MARK: pieces

    private var gestures: some View {
        HStack(spacing: 0) {
            // In RTL the first area is on the right: double tap there jumps forward.
            Color.clear.contentShape(Rectangle())
                .onTapGesture(count: 2) { if !locked { jump(10) } }
            Color.clear.contentShape(Rectangle())
                .onTapGesture(count: 2) { if !locked { jump(-10) } }
        }
        .simultaneousGesture(TapGesture().onEnded { toggleChrome() })
        .ignoresSafeArea()
    }

    private var controls: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.65), .clear, .clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack {
                topBar
                Spacer()
                centerButtons
                Spacer()
                bottomBar
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            GlassIconButton(symbol: "xmark", label: "إغلاق") { close() }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.request.meta.name).font(MawjFont.heading(18)).foregroundStyle(.white).lineLimit(1)
                if let ep = model.request.episode {
                    Text("\(ep.code)\(ep.title.isEmpty ? "" : " · \(ep.title)")").font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
            }
            Spacer()
            if let q = model.request.stream.qualityLabel { Chip(text: q) }
            GlassIconButton(symbol: "lock.open", label: "قفل الشاشة") { locked = true; panel = nil; bump() }
            GlassIconButton(symbol: "pip.enter", label: "صورة داخل صورة") { model.vc.startPictureInPicture(); bump() }
        }
    }

    private var lockedBadge: some View {
        VStack {
            HStack {
                GlassIconButton(symbol: "lock.fill", label: "فتح القفل", active: true) { locked = false; bump() }
                Spacer()
            }
            Spacer()
        }
        .padding(24)
    }

    private func skipButton(_ s: SkipSegment) -> some View {
        if store.feature(.mawjStage) { return AnyView(stageSkipButton(s)) }
        return AnyView(classicSkipButton(s))
    }

    private func classicSkipButton(_ s: SkipSegment) -> some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button { model.skip(); bump() } label: {
                    HStack(spacing: 8) {
                        Text(s.kind == "outro" && model.request.next != nil ? "الحلقة التالية" : s.title).font(MawjFont.body(15).weight(.bold))
                        Image(systemName: "forward.end.fill")
                    }
                    .foregroundStyle(p.onAccent)
                    .padding(.horizontal, 20).frame(minHeight: 50)
                    .background(LinearGradient(colors: [p.accentLight, p.accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .shadow(color: p.accent.opacity(0.4), radius: 12)
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, chrome ? 150 : 40)
    }

    // MARK: «تصميم مشغّل موج» (the tablet player's look; every button does what it did)

    private static let dockInk = Color(hex: 0xF4F1EA)
    private static let dockMuted = Color(hex: 0xA9B6C4)
    private static let dockGlass = Color(hex: 0x0B1520)

    /// A glass pill that fills with gold while the part runs out.
    private func stageSkipButton(_ s: SkipSegment) -> some View {
        let length = max(1, s.end - s.start)
        let done = min(1, max(0, (Double(model.position) / 1000 - s.start) / length))
        let gold = p.accent
        return VStack {
            Spacer()
            HStack {
                Spacer()
                Button { model.skip(); bump() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "forward.end.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(gold)
                        Text(s.kind == "outro" && model.request.next != nil ? "الحلقة التالية" : s.title)
                            .font(MawjFont.body(14).weight(.semibold)).foregroundStyle(Self.dockInk)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .background {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Self.dockGlass.opacity(0.74)
                                if !chrome { gold.opacity(0.3).frame(width: g.size.width * done) }
                            }
                        }
                        // The fill grows from the reading side.
                        .environment(\.layoutDirection, .rightToLeft)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(gold.opacity(0.55), lineWidth: 1))
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, chrome ? 150 : 40)
    }

    private var stageControls: some View {
        ZStack {
            // The veil: soft at the top for the name, deeper at the bottom for the dock.
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.62), .clear], startPoint: .top, endPoint: .bottom).frame(height: 190)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.74)], startPoint: .top, endPoint: .bottom).frame(height: 300)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            VStack(spacing: 0) {
                stageTop
                Spacer()
                stageCenter.padding(.bottom, 36)
                Spacer()
                stageDock
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private func glassCircle(_ symbol: String, _ label: String, gold: Bool = false, action: @escaping () -> Void) -> some View {
        Button { action(); bump() } label: {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                .foregroundStyle(gold ? p.accent : Self.dockInk)
                .frame(width: 46, height: 46)
                .background(Self.dockGlass.opacity(0.55), in: Circle())
                .overlay(Circle().strokeBorder(gold ? p.accent.opacity(0.7) : .white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    /// The back button and the name on the reading side; the touch buttons on the other.
    private var stageTop: some View {
        HStack(alignment: .top, spacing: 14) {
            glassCircle("chevron.right", "إغلاق") { close() }
            VStack(alignment: .leading, spacing: 2) {
                if let ep = model.request.episode {
                    Text("الموسم \(ep.season) · الحلقة \(ep.number)").font(MawjFont.body(13)).foregroundStyle(Self.dockMuted).lineLimit(1)
                }
                let name = model.request.meta.name
                let arabic = name.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
                Text(name).font(arabic ? MawjFont.logo(24) : MawjFont.title(24)).foregroundStyle(Self.dockInk).lineLimit(1)
                if let t = model.request.episode?.title, !t.isEmpty, t != name {
                    Text("«\(t)»").font(MawjFont.body(15).italic()).foregroundStyle(p.accent).lineLimit(1)
                }
            }
            .padding(.top, 2)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                glassCircle("lock", "قفل الشاشة") { locked = true; panel = nil }
                glassCircle("pip.enter", "صورة داخل صورة") { model.vc.startPictureInPicture() }
            }
        }
    }

    /// Play inside a thin gold ring of how much has been watched.
    private var stageCenter: some View {
        let watched = model.duration > 0 ? min(1, max(0, Double(model.position) / Double(model.duration))) : 0
        return HStack(spacing: 46) {
            roundButton("gobackward.10", "رجوع ١٠ ثوانٍ", size: 26) { jump(-10) }
            ZStack {
                Circle().stroke(.white.opacity(0.16), lineWidth: 2)
                Circle().trim(from: 0, to: watched)
                    .stroke(p.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Button { model.togglePlay(); bump() } label: {
                    Image(systemName: model.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(Self.dockInk)
                        .frame(width: 84, height: 84)
                        .background(Self.dockGlass.opacity(0.55), in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1))
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(model.playing ? "إيقاف مؤقت" : "تشغيل")
            }
            .frame(width: 98, height: 98)
            roundButton("goforward.10", "تقديم ١٠ ثوانٍ", size: 26) { jump(10) }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func toolChip(_ label: String, _ symbol: String, value: String? = nil, gold: Bool = false, on: Bool = false, action: @escaping () -> Void) -> some View {
        let tint = gold || on ? p.accent : Self.dockInk
        return Button { action(); bump() } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(tint).frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 0) {
                    Text(label).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(tint).lineLimit(1)
                    if let value { Text(value).font(MawjFont.body(11)).foregroundStyle(Self.dockMuted).lineLimit(1) }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(gold || on ? p.accent.opacity(0.12) : .white.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(gold || on ? p.accent.opacity(0.45) : .white.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(PressStyle())
    }

    private func panelChip(_ label: String, _ symbol: String, _ which: Panel, value: String? = nil, gold: Bool = false) -> some View {
        toolChip(label, symbol, value: value, gold: gold, on: panel == which) { panel = panel == which ? nil : which }
    }

    /// «ينتهي»: the clock time the title ends at, at the current speed.
    private var endsAt: String? {
        guard model.duration > 0 else { return nil }
        let left = Double(model.duration - model.position) / 1000 / Double(max(0.25, model.speed))
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar")
        f.dateFormat = "h:mm a"
        return f.string(from: Date().addingTimeInterval(left))
    }

    /// One glass «رصيف» at the bottom: the time line, the main tools by name, «ينتهي» and the next episode.
    private var stageDock: some View {
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                Text(timeText(model.position)).monospacedDigit().foregroundStyle(Self.dockInk)
                ScrubBar(model: model, accent: p.accent, onChange: bump)
                Text(timeText(model.duration)).monospacedDigit().foregroundStyle(Self.dockMuted)
            }
            .font(MawjFont.body(13))
            .environment(\.layoutDirection, .leftToRight)
            HStack(spacing: 10) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        panelChip("الترجمة", "captions.bubble", .subtitles)
                        panelChip("الصوت", "speaker.wave.2", .audio)
                        panelChip("السرعة", "gauge.with.dots.needle.67percent", .speed,
                                  value: model.speed == 1 ? "عادية" : String(format: "%.2g×", model.speed))
                        toolChip("الأبعاد", model.zoomFill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                                 value: model.zoomFill ? "ملء الشاشة" : "ملاءمة", on: model.zoomFill) { model.toggleZoom() }
                        panelChip("المزيد", "sparkles", .more, gold: true)
                    }
                }
                .scrollIndicators(.hidden)
                if let endsAt {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("ينتهي").font(MawjFont.body(11)).foregroundStyle(Self.dockMuted)
                        Text(endsAt).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(Self.dockInk)
                    }
                    .fixedSize()
                }
                if model.request.next != nil {
                    toolChip("الحلقة التالية", "forward.end.fill") { Task { await model.playNext() } }
                        .fixedSize()
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(Self.dockGlass.opacity(0.66), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }

    /// «سابقًا في…»: back to a series after a break (a week or more), a short recap of the episode
    /// before this one, without spoilers past it.
    private func startRecapIfNeeded() {
        guard store.feature(.previouslyOn), Gemini.available, let ep = request.episode, ep.season > 0, ep.number > 1 || ep.season > 1 else { return }
        guard let last = store.history.last(where: { $0.metaId == request.meta.id }), Date().timeIntervalSince(last.date) >= 7 * 86400 else { return }
        model.holdForRecap = true
        recapShown = true
        let prev = ep.number > 1 ? "الحلقة \(ep.number - 1) من الموسم \(ep.season)" : "الحلقة الأخيرة من الموسم \(ep.season - 1)"
        let prompt = "اكتب بالعربية الفصحى ملخصاً قصيراً (٤ إلى ٦ جمل) لأحداث \(prev) من مسلسل «\(request.meta.name)»\(request.meta.year.map { " (\($0))" } ?? ""), ليتذكرها المشاهد قبل مشاهدة الحلقة \(ep.number) من الموسم \(ep.season). لا تكشف أي حدث بعد تلك الحلقة."
        Task {
            switch await Gemini.ask(prompt) {
            case .success(let t): recap = t
            case .failure: closeRecap()
            }
        }
    }

    private func closeRecap() {
        recapShown = false
        model.holdForRecap = false
        if !model.playing { model.togglePlay() }
    }

    private var recapCard: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Text("سابقًا في…").font(MawjFont.body(13)).foregroundStyle(p.accent)
                Text(request.meta.name).font(MawjFont.title(26)).foregroundStyle(.white)
                if let recap {
                    ScrollView { Text(recap).font(MawjFont.body(15)).foregroundStyle(.white.opacity(0.9)).lineSpacing(6) }
                        .frame(maxHeight: 200)
                } else {
                    HStack(spacing: 10) { MawjLoader(); Text("يُجهَّز الملخص…").font(MawjFont.body(14)).foregroundStyle(.white.opacity(0.7)) }
                }
                HStack {
                    GoldButton(title: "متابعة المشاهدة", symbol: "play.fill") { closeRecap() }
                    Spacer()
                }
            }
            .padding(24)
            .frame(maxWidth: 520)
            .mawjGlass(radius: 26)
        }
    }

    private var stallCard: some View {
        VStack(spacing: 12) {
            Text("المصدر بطيء في التحميل").font(MawjFont.heading(18)).foregroundStyle(.white)
            Text("يمكن الانتظار قليلاً أو اختيار مصدر آخر.").font(MawjFont.body(13)).foregroundStyle(.white.opacity(0.75))
            HStack(spacing: 12) {
                GoldButton(title: "مصدر آخر", symbol: "arrow.triangle.swap") {
                    let pick = StreamPick(meta: model.request.meta, episode: model.request.episode, next: model.request.next)
                    close()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.picking = pick }
                }
                Button("انتظار") { model.stalled = false }
                    .foregroundStyle(.white).frame(minHeight: 48).padding(.horizontal, 18).mawjGlassCapsule()
            }
        }
        .padding(24)
        .frame(maxWidth: 420)
        .mawjGlass(radius: 26)
    }

    private var centerButtons: some View {
        HStack(spacing: 46) {
            roundButton("gobackward.10", "رجوع ١٠ ثوانٍ", size: 26) { jump(-10) }
            Button { model.togglePlay(); bump() } label: {
                Image(systemName: model.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(p.onAccent)
                    .frame(width: 84, height: 84)
                    .background(LinearGradient(colors: [p.accentLight, p.accent], startPoint: .top, endPoint: .bottom), in: Circle())
                    .contentTransition(.symbolEffect(.replace))
                    .shadow(color: p.accent.opacity(0.4), radius: 18)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(model.playing ? "إيقاف مؤقت" : "تشغيل")
            roundButton("goforward.10", "تقديم ١٠ ثوانٍ", size: 26) { jump(10) }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func roundButton(_ symbol: String, _ label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button { action(); bump() } label: {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 62, height: 62)
        }
        .buttonStyle(PressStyle())
        .mawjGlassCapsule()
        .accessibilityLabel(label)
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            ScrubBar(model: model, accent: p.accent, onChange: bump)
                .environment(\.layoutDirection, .leftToRight)
            HStack(spacing: 10) {
                Text(timeText(model.position)).monospacedDigit()
                Text("/").opacity(0.5)
                Text(timeText(model.duration)).monospacedDigit().opacity(0.75)
                Spacer()
                toolButton("captions.bubble", "الترجمة", .subtitles)
                toolButton("speaker.wave.2", "الصوت", .audio)
                toolButton("gauge.with.dots.needle.67percent", "السرعة", .speed)
                toolButton("ellipsis", "المزيد", .more)
                GlassIconButton(symbol: model.zoomFill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                                label: "ملء الشاشة", active: model.zoomFill) { model.toggleZoom(); bump() }
                if model.request.next != nil {
                    GlassIconButton(symbol: "forward.end.fill", label: "الحلقة التالية") { Task { await model.playNext() } }
                }
            }
            .font(MawjFont.body(13))
            .foregroundStyle(.white)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func toolButton(_ symbol: String, _ label: String, _ which: Panel) -> some View {
        GlassIconButton(symbol: symbol, label: label, active: panel == which) {
            panel = panel == which ? nil : which
            bump()
        }
    }

    private func side(_ which: Panel) -> some View {
        HStack {
            Spacer()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(which.title)
                        .font(MawjFont.heading(20)).foregroundStyle(.white)
                    Spacer()
                    Button { panel = nil } label: { Image(systemName: "xmark").foregroundStyle(.white).frame(width: 44, height: 44) }
                        .accessibilityLabel("إغلاق")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        switch which {
                        case .subtitles: subtitleList
                        case .audio: audioList
                        case .speed: speedList
                        case .more: moreList
                        case .chapters: chapterList
                        case .fonts: fontList
                        case .sleep: sleepList
                        case .colors: colorList
                        case .marks: markList
                        case .audioDelay: delayList
                        }
                    }
                }
            }
            .padding(16)
            .frame(width: 340)
            .frame(maxHeight: .infinity)
            .mawjGlass(radius: 26)
            .padding(12)
        }
    }

    @ViewBuilder private var subtitleList: some View {
        option("بدون ترجمة", selected: !model.subtitleTracks.contains { $0.selected }) { model.selectSubtitle(nil) }
        ForEach(model.subtitleTracks, id: \.id) { t in
            option(t.title.isEmpty ? Addons.languageName(t.lang) : t.title, detail: Addons.languageName(t.lang), selected: t.selected) {
                model.selectSubtitle(t)
            }
        }
        if !model.addonSubtitles.isEmpty {
            Text("من الإضافات").font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.6)).padding(.top, 8)
            ForEach(Array(model.addonSubtitles.prefix(40).enumerated()), id: \.offset) { i, s in
                option("\(s.label) \(i + 1)", selected: false) { model.addSubtitle(s) }
            }
        }
        Text("التأخير").font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.6)).padding(.top, 8)
        HStack {
            stepButton("minus") { model.changeDelay(-0.1) }
            Text(String(format: "%+.1f ث", model.subDelay)).monospacedDigit().foregroundStyle(.white).frame(maxWidth: .infinity)
            stepButton("plus") { model.changeDelay(0.1) }
        }
        Text("الحجم").font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.6)).padding(.top, 8)
        Slider(value: Binding(get: { store.subtitleSize }, set: { store.subtitleSize = $0; model.applySubtitleLook() }), in: 0.6...1.8)
            .tint(p.accent)
    }

    @ViewBuilder private var audioList: some View {
        if model.audioTracks.isEmpty { Text("مسار صوت واحد").foregroundStyle(.white.opacity(0.7)) }
        ForEach(model.audioTracks, id: \.id) { t in
            option(t.title.isEmpty ? Addons.languageName(t.lang) : t.title, detail: Addons.languageName(t.lang), selected: t.selected) {
                model.selectAudio(t)
            }
        }
        if store.feature(.nightAudio) {
            Text("تحسين الصوت").font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.6)).padding(.top, 8)
            option("بدون", selected: model.audioFx == 0) { model.setAudioFx(0) }
            option("توضيح الحوار", detail: "يبرز الكلام ويخفض الضجيج", selected: model.audioFx == 1) { model.setAudioFx(1) }
            option("الصوت الليلي", detail: "يخفف الانفجارات ويرفع الهمس", selected: model.audioFx == 2) { model.setAudioFx(2) }
        }
    }

    @ViewBuilder private var speedList: some View {
        ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { s in
            option(s == 1 ? "عادية" : String(format: "×%.2g", s), selected: abs(Double(model.speed) - s) < 0.01) {
                model.setSpeed(Float(s))
            }
        }
    }

    @ViewBuilder private var moreList: some View {
        if store.feature(.subtitleFromFile) { option("ترجمة من ملف…", selected: false) { importing = true } }
        option("خط الترجمة", detail: PlayerModel.subtitleFonts.first { $0.key == model.subtitleFont }?.title, selected: false) { panel = .fonts }
        if !model.chapters.isEmpty { option("الفصول", detail: "\(model.chapters.count)", selected: false) { panel = .chapters } }
        option("الأبعاد", detail: model.zoomFill ? "تكبير" : "ملاءمة", selected: model.zoomFill) { model.toggleZoom() }
        if store.feature(.abLoop) {
            option("تكرار مقطع A-B", detail: abLabel, selected: model.abA != nil) { model.cycleAB() }
        }
        if store.feature(.sleepTimer) {
            option("مؤقت النوم", detail: sleepLabel, selected: model.sleepAt != nil || model.sleepAtEnd) { panel = .sleep }
        }
        if store.feature(.screenshot) {
            option("لقطة شاشة", selected: false) {
                panel = nil
                Task { if let img = await model.screenshot() { shot = SharedImage(image: img) } else { app.show("تعذّر التقاط الصورة.") } }
            }
        }
        if store.feature(.pictureColors) {
            option("ألوان الصورة", detail: model.colors.values.allSatisfy { $0 == 0 } ? "الأصلية" : "معدّلة", selected: false) { panel = .colors }
        }
        if store.feature(.bookmarks) {
            option("العلامات", detail: model.bookmarks.isEmpty ? nil : "\(model.bookmarks.count)", selected: false) { panel = .marks }
        }
        option("صورة داخل صورة", selected: false) { panel = nil; model.vc.startPictureInPicture() }
        option("قفل الشاشة", selected: false) { panel = nil; locked = true }
        if model.request.next != nil { option("الحلقة التالية", selected: false) { panel = nil; Task { await model.playNext() } } }
        option("مصدر آخر", selected: false) {
            let pick = StreamPick(meta: model.request.meta, episode: model.request.episode, next: model.request.next)
            close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.picking = pick }
        }
    }

    // MARK: «أدوات موج» — the tablet's «المزيد»: every tool by name, in groups, as tiles.

    private struct ToolTileItem: Identifiable {
        let id = UUID()
        let name: String
        var state: String? = nil
        let symbol: String
        var on = false
        let action: () -> Void
    }

    private var toolGroups: [(String, [ToolTileItem])] {
        var subs: [ToolTileItem] = [
            ToolTileItem(name: "خط الترجمة", state: PlayerModel.subtitleFonts.first { $0.key == model.subtitleFont }?.title, symbol: "textformat") { panel = .fonts },
        ]
        if store.feature(.subtitleFromFile) {
            subs.append(ToolTileItem(name: "ترجمة من ملف", symbol: "doc.badge.plus") { panel = nil; importing = true })
        }
        if store.feature(.subtitleEncodingFix) {
            let i = PlayerModel.codepages.firstIndex { $0.key == model.subCodepage } ?? 0
            subs.append(ToolTileItem(name: "ترميز الترجمة", state: PlayerModel.codepages[i].title, symbol: "character.textbox", on: i != 0) {
                model.setSubCodepage(PlayerModel.codepages[(i + 1) % PlayerModel.codepages.count].key)
            })
        }
        subs.append(ToolTileItem(name: "توقيت الترجمة", state: String(format: "%+.1f ث", model.subDelay), symbol: "timer", on: model.subDelay != 0) { panel = .subtitles })
        if store.feature(.subtitleTranslate) && Gemini.available && SubTranslate.source(model.addonSubtitles) != nil {
            let busy = model.translating.map { "\(Int($0 * 100))٪" }
            subs.append(ToolTileItem(name: "ترجمة للعربي", state: busy, symbol: "character.bubble", on: busy != nil) {
                panel = nil
                Task { app.show(await model.translateSubtitle()) }
            })
        }
        var picture: [ToolTileItem] = [
            ToolTileItem(name: "الصوت", symbol: "speaker.wave.2.fill") { panel = .audio },
        ]
        if store.feature(.nightAudio) {
            picture.append(ToolTileItem(name: "توضيح الحوار", state: model.audioFx == 1 ? "مفعّل" : nil, symbol: "person.wave.2", on: model.audioFx == 1) {
                model.setAudioFx(model.audioFx == 1 ? 0 : 1)
            })
            picture.append(ToolTileItem(name: "صوت ليلي", state: model.audioFx == 2 ? "مفعّل" : nil, symbol: "moon.stars", on: model.audioFx == 2) {
                model.setAudioFx(model.audioFx == 2 ? 0 : 2)
            })
        }
        if store.feature(.pictureColors) {
            let changed = !model.colors.values.allSatisfy { $0 == 0 }
            picture.append(ToolTileItem(name: "ألوان الصورة", state: changed ? "معدّلة" : nil, symbol: "paintpalette", on: changed) { panel = .colors })
        }
        if store.feature(.picturePack) {
            picture.append(ToolTileItem(name: "نعومة الحركة", state: model.smoothMotion ? "مفعّلة" : nil, symbol: "wind", on: model.smoothMotion) { model.setSmoothMotion(!model.smoothMotion) })
            picture.append(ToolTileItem(name: "إزالة التكتل", state: model.deband ? "مفعّلة" : nil, symbol: "square.grid.3x3.square", on: model.deband) { model.setDeband(!model.deband) })
            picture.append(ToolTileItem(name: "تحسين الدقة", state: model.upscale == 0 ? nil : PlayerModel.upscaleNames[model.upscale], symbol: "sparkles.tv", on: model.upscale != 0) {
                model.setUpscale((model.upscale + 1) % PlayerModel.upscaleNames.count)
            })
        }
        if store.feature(.soundPack) {
            picture.append(ToolTileItem(name: "توحيد مستوى الصوت", state: model.loudnessMatch ? "مفعّل" : nil, symbol: "speaker.badge.exclamationmark", on: model.loudnessMatch) { model.setLoudnessMatch(!model.loudnessMatch) })
            picture.append(ToolTileItem(name: "صوت محيطي للسماعات", state: model.surround ? "مفعّل" : nil, symbol: "airpodspro", on: model.surround) { model.setSurround(!model.surround) })
            picture.append(ToolTileItem(name: "تأخير السماعات", state: String(format: "%+.2f ث", model.audioDelay), symbol: "headphones", on: model.audioDelay != 0) { panel = .audioDelay })
        }
        picture.append(ToolTileItem(name: "الأبعاد", state: model.zoomFill ? "تكبير" : "ملاءمة", symbol: "aspectratio", on: model.zoomFill) { model.toggleZoom() })
        var moment: [ToolTileItem] = []
        if store.feature(.bookmarks) {
            moment.append(ToolTileItem(name: "علامة هنا", symbol: "bookmark.circle") { model.addBookmark(); app.show("حُفظت العلامة.") })
            moment.append(ToolTileItem(name: "العلامات", state: model.bookmarks.isEmpty ? nil : "\(model.bookmarks.count)", symbol: "bookmark") { panel = .marks })
        }
        if store.feature(.screenshot) {
            moment.append(ToolTileItem(name: "لقطة شاشة", symbol: "camera") {
                panel = nil
                Task { if let img = await model.screenshot() { shot = SharedImage(image: img) } else { app.show("تعذّر التقاط الصورة.") } }
            })
        }
        if store.feature(.shareScene) {
            moment.append(ToolTileItem(name: "شارك المشهد", symbol: "square.and.arrow.up.on.square") {
                panel = nil
                let line = SceneTools.subtitleLine(model)
                let title = model.request.episode.map { "\(model.request.meta.name) · \($0.code)" } ?? model.request.meta.name
                Task {
                    guard let img = await model.screenshot(), let card = SceneTools.sceneCard(img, line: line, title: title, palette: p) else { app.show("تعذّر التقاط المشهد."); return }
                    shot = SharedImage(image: card)
                }
            })
        }
        if store.feature(.quotes) {
            moment.append(ToolTileItem(name: "حفظ العبارة", symbol: "quote.bubble") {
                guard let line = SceneTools.subtitleLine(model) else { app.show("لا توجد ترجمة ظاهرة الآن."); return }
                SceneTools.addQuote(model.request.meta.id, SavedQuote(videoId: model.request.videoId, ms: model.position, text: line, code: model.request.episode?.code))
                app.show("حُفظت العبارة في صفحة العمل.")
            })
        }
        if store.feature(.gifClip) {
            moment.append(ToolTileItem(name: "مقطع متحرك", state: recordingGif ? "يُسجَّل…" : nil, symbol: "film.stack", on: recordingGif) {
                guard !recordingGif else { return }
                panel = nil
                recordingGif = true
                Task {
                    let data = await SceneTools.recordGif(model)
                    recordingGif = false
                    guard let data else { app.show("تعذّر تسجيل المقطع."); return }
                    app.show(await SceneTools.saveGif(data) ? "حُفظ المقطع المتحرك في الصور." : "يلزم السماح بالحفظ في الصور.")
                }
            })
        }
        if store.feature(.sceneWallpaper) {
            moment.append(ToolTileItem(name: "خلفية من المشهد", symbol: "photo.badge.arrow.down") {
                panel = nil
                Task {
                    guard let img = await model.screenshot() else { app.show("تعذّر التقاط المشهد."); return }
                    // iOS has no wallpaper API for apps: the still goes to Photos, where it is set as wallpaper.
                    app.show(await SceneTools.saveImage(img) ? "حُفظت اللقطة في الصور؛ تُعيَّن خلفيةً من تطبيق الصور." : "يلزم السماح بالحفظ في الصور.")
                }
            })
        }
        if store.feature(.whoInScene) && Gemini.available {
            moment.append(ToolTileItem(name: "من في المشهد؟", symbol: "person.2.crop.square.stack") {
                panel = nil
                let r = model.request
                Task {
                    guard let img = await model.screenshot() else { app.show("تعذّر التقاط الصورة."); return }
                    let who = r.episode.map { "\(r.meta.name) الموسم \($0.season) الحلقة \($0.number)" } ?? r.meta.name
                    companion = CompanionAnswer(title: "من في المشهد؟",
                        prompt: "هذه لقطة من «\(who)». تعرّف على الممثلين الظاهرين فيها وأسماء شخصياتهم، بالعربية الفصحى وبنقاط قصيرة، دون كشف أحداث.", image: img)
                }
            })
        }
        if store.feature(.episodeQuiz) && Gemini.available {
            moment.append(ToolTileItem(name: "اختبار الحلقة", symbol: "questionmark.bubble") {
                panel = nil
                let r = model.request
                let who = r.episode.map { "الحلقة \($0.number) من الموسم \($0.season) من مسلسل «\(r.meta.name)»" } ?? "فيلم «\(r.meta.name)»"
                companion = CompanionAnswer(title: "اختبار الحلقة",
                    prompt: "اكتب ثلاثة أسئلة خفيفة متعددة الخيارات عن \(who)، بالعربية الفصحى، ثم الإجابات الصحيحة في النهاية تحت عنوان «الإجابات».")
            })
        }
        if store.feature(.abLoop) {
            moment.append(ToolTileItem(name: "تكرار مقطع", state: abLabel, symbol: "repeat", on: model.abA != nil) { model.cycleAB() })
        }
        var watch: [ToolTileItem] = []
        if !model.chapters.isEmpty {
            watch.append(ToolTileItem(name: "الفصول", state: "\(model.chapters.count)", symbol: "list.bullet.rectangle") { panel = .chapters })
        }
        if store.feature(.sleepTimer) {
            let on = model.sleepAt != nil || model.sleepAtEnd
            watch.append(ToolTileItem(name: "مؤقت النوم", state: on ? sleepLabel : nil, symbol: "bed.double", on: on) { panel = .sleep })
        }
        watch.append(ToolTileItem(name: "مصدر آخر", symbol: "arrow.triangle.branch") {
            let pick = StreamPick(meta: model.request.meta, episode: model.request.episode, next: model.request.next)
            close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.picking = pick }
        })
        if store.feature(.remote) && MawjRemote.shared.paired != nil && !model.request.stream.isTorrent {
            watch.append(ToolTileItem(name: "أكمل على الشاشة", symbol: "tv") {
                panel = nil
                let r = model.request
                let pos = model.position
                Task {
                    let ok = await MawjRemote.shared.play(meta: r.meta, episode: r.episode, videoId: r.videoId, stream: r.stream, positionMs: pos)
                    app.show(ok ? "أُرسل إلى \(MawjRemote.shared.paired?.name ?? "الشاشة")." : "تعذّر الوصول إلى الشاشة.")
                    if ok { close() }
                }
            })
        }
        watch.append(ToolTileItem(name: "صورة داخل صورة", symbol: "pip.enter") { panel = nil; model.vc.startPictureInPicture() })
        watch.append(ToolTileItem(name: "قفل الشاشة", symbol: "lock") { panel = nil; locked = true })
        return [("الترجمة", subs), ("الصوت والصورة", picture), ("اللحظة", moment), ("المشاهدة", watch)].filter { !$0.1.isEmpty }
    }

    private var toolsSheet: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture { panel = nil }
            VStack(alignment: .leading, spacing: 0) {
                Capsule().fill(.white.opacity(0.22)).frame(width: 44, height: 4).frame(maxWidth: .infinity).padding(.top, 12)
                Text("أدوات موج").font(MawjFont.title(21)).foregroundStyle(Self.dockInk).padding(.top, 12).padding(.bottom, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(toolGroups, id: \.0) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(group.0).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.accent)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 124, maximum: 124), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                                    ForEach(group.1) { t in toolTile(t) }
                                }
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: 1000)
            .frame(maxHeight: 340)
            .background(Color(red: 11 / 255, green: 21 / 255, blue: 32 / 255).opacity(0.95), in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
            .overlay(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).stroke(.white.opacity(0.08), lineWidth: 1))
            .padding(.horizontal, 24)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func toolTile(_ t: ToolTileItem) -> some View {
        Button {
            t.action()
            bump()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: t.symbol).font(.system(size: 21, weight: .medium)).foregroundStyle(t.on ? p.accent : Self.dockInk).frame(height: 24)
                Text(t.name).font(MawjFont.body(12)).foregroundStyle(Self.dockInk).lineLimit(2).multilineTextAlignment(.center)
                if let s = t.state { Text(s).font(MawjFont.body(10)).foregroundStyle(t.on ? p.accent : Self.dockMuted).lineLimit(1) }
            }
            .padding(10)
            .frame(width: 124)
            .frame(minHeight: 84)
            .background(t.on ? p.accent.opacity(0.12) : .white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(t.on ? p.accent.opacity(0.5) : .white.opacity(0.07), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.state.map { "\(t.name)، \($0)" } ?? t.name)
    }

    @ViewBuilder private var chapterList: some View {
        ForEach(Array(model.chapters.enumerated()), id: \.offset) { _, ch in
            let current = Double(model.position) / 1000 >= ch.time
            option(ch.title, detail: timeText(Int64(ch.time * 1000)), selected: current && model.chapters.last(where: { Double(model.position) / 1000 >= $0.time })?.time == ch.time) {
                model.seekChapter(ch.time)
            }
        }
    }

    @ViewBuilder private var fontList: some View {
        ForEach(PlayerModel.subtitleFonts, id: \.key) { f in
            option(f.title, selected: model.subtitleFont == f.key) { model.setSubtitleFont(f.key) }
        }
    }

    private var abLabel: String {
        if let a = model.abA, let b = model.abB { return "\(timeText(Int64(a * 1000))) ← \(timeText(Int64(b * 1000))) · إلغاء" }
        if let a = model.abA { return "من \(timeText(Int64(a * 1000))) · تحديد النهاية" }
        return "تحديد البداية"
    }

    private var sleepLabel: String? {
        if model.sleepAtEnd { return "نهاية الحلقة" }
        if let at = model.sleepAt { return "عند \(at.formatted(date: .omitted, time: .shortened))" }
        return nil
    }

    @ViewBuilder private var sleepList: some View {
        option("إيقاف المؤقت", selected: model.sleepAt == nil && !model.sleepAtEnd) { model.setSleep(minutes: nil) }
        ForEach([15, 30, 45, 60, 90], id: \.self) { m in
            option("بعد \(m) دقيقة", selected: false) { model.setSleep(minutes: m); panel = nil }
        }
        option("عند نهاية الحلقة", selected: model.sleepAtEnd) { model.setSleepAtEnd(); panel = nil }
    }

    @ViewBuilder private var colorList: some View {
        ForEach([("brightness", "السطوع"), ("contrast", "التباين"), ("saturation", "التشبع"), ("gamma", "جاما")], id: \.0) { key, title in
            Text(title).font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.6)).padding(.top, 6)
            HStack {
                stepButton("minus") { model.setColor(key, (model.colors[key] ?? 0) - 5) }
                Text("\(model.colors[key] ?? 0)").monospacedDigit().foregroundStyle(.white).frame(maxWidth: .infinity)
                stepButton("plus") { model.setColor(key, (model.colors[key] ?? 0) + 5) }
            }
        }
        option("الألوان الأصلية", selected: false) { model.resetColors() }
    }

    @ViewBuilder private var delayList: some View {
        Text("للسماعات اللاسلكية: يُقدَّم الصوت أو يُؤخَّر حتى يطابق الصورة، ويُحفظ لكل سماعة (\(PlayerModel.outputName)).")
            .font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.7))
        HStack(spacing: 12) {
            Button { model.changeAudioDelay(-0.05) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
            Text(String(format: "%+.2f ث", model.audioDelay)).font(MawjFont.body(16).weight(.bold)).foregroundStyle(.white).frame(maxWidth: .infinity)
            Button { model.changeAudioDelay(0.05) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
        }
        .foregroundStyle(.white)
        option("إعادة الضبط", selected: model.audioDelay == 0) { model.changeAudioDelay(-model.audioDelay) }
    }

    @ViewBuilder private var markList: some View {
        option("علامة عند \(timeText(model.position))", detail: "إضافة", selected: false) { model.addBookmark() }
        if model.bookmarks.isEmpty {
            Text("لا توجد علامات في هذه الحلقة.").font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.6)).padding(.top, 6)
        }
        ForEach(model.bookmarks) { b in
            HStack {
                option(b.label, detail: timeText(b.ms), selected: false) { model.seek(to: b.ms) }
                Button { model.removeBookmark(b) } label: {
                    Image(systemName: "trash").foregroundStyle(.white.opacity(0.7)).frame(width: 44, height: 44)
                }
                .accessibilityLabel("حذف العلامة")
            }
        }
    }

    private var sleepCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "moon.zzz.fill").font(.largeTitle).foregroundStyle(p.accent)
            Text("توقف التشغيل بمؤقت النوم").font(MawjFont.heading(18)).foregroundStyle(.white)
            HStack(spacing: 12) {
                GoldButton(title: "متابعة", symbol: "play.fill") { model.sleepStop = false; if !model.playing { model.togglePlay() } }
                Button("إغلاق") { close() }.foregroundStyle(.white).frame(minHeight: 48).padding(.horizontal, 18).mawjGlassCapsule()
            }
        }
        .padding(26).mawjGlass(radius: 28)
    }

    private var ratingCard: some View {
        VStack(spacing: 14) {
            Text("تقييم «\(model.request.meta.name)»").font(MawjFont.heading(18)).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(.center)
            MoonPicker(value: $myRating, size: 34)
            HStack(spacing: 12) {
                GoldButton(title: "حفظ", symbol: "checkmark") {
                    if myRating > 0 { store.ratings[model.request.meta.id] = myRating }
                    model.askRating = false
                }
                Button("لاحقاً") { model.askRating = false }.foregroundStyle(.white).frame(minHeight: 48).padding(.horizontal, 18).mawjGlassCapsule()
            }
        }
        .padding(26).frame(maxWidth: 420).mawjGlass(radius: 28)
    }

    private func option(_ title: String, detail: String? = nil, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { action(); bump() } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(MawjFont.body(14)).foregroundStyle(.white).lineLimit(1)
                    if let detail, detail != title { Text(detail).font(MawjFont.body(11)).foregroundStyle(.white.opacity(0.6)) }
                }
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(p.accent) }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(selected ? p.accent.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button { action(); bump() } label: {
            Image(systemName: symbol).foregroundStyle(.white).frame(width: 48, height: 44)
        }
        .mawjGlassCapsule()
    }

    private var errorCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(p.accent)
            Text("تعذّر تشغيل هذا المصدر.").font(MawjFont.heading(18)).foregroundStyle(.white)
            Text(model.error).font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.7)).lineLimit(3).multilineTextAlignment(.center)
            HStack(spacing: 12) {
                GoldButton(title: "إعادة المحاولة", symbol: "arrow.clockwise") { model.vc.retryPlayback() }
                Button("إغلاق") { close() }.foregroundStyle(.white).frame(minHeight: 48).padding(.horizontal, 18).mawjGlassCapsule()
            }
        }
        .padding(26)
        .frame(maxWidth: 420)
        .mawjGlass(radius: 28)
    }

    private func nextCard(_ n: Int) -> some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                VStack(alignment: .leading, spacing: 10) {
                    Text("الحلقة التالية بعد \(n)").font(MawjFont.heading(16)).foregroundStyle(.white)
                    if let next = model.request.next {
                        Text("\(next.code) · \(next.title)").font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                    }
                    HStack(spacing: 10) {
                        GoldButton(title: "تشغيل الآن", symbol: "forward.fill") { Task { await model.playNext() } }
                        Button("إلغاء") { model.cancelNext() }.foregroundStyle(.white).frame(minHeight: 48).padding(.horizontal, 16).mawjGlassCapsule()
                    }
                }
                .padding(18)
                .mawjGlass(radius: 24, tint: p.accent)
            }
        }
        .padding(24)
    }

    private func seekBubble(_ s: Int) -> some View {
        Label(s > 0 ? "+\(s)" : "\(s)", systemImage: s > 0 ? "goforward" : "gobackward")
            .font(MawjFont.heading(20)).foregroundStyle(.white)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .mawjGlassCapsule(interactive: false)
            .transition(.scale.combined(with: .opacity))
    }

    // MARK: behaviour

    private func jump(_ s: Int) {
        model.seek(by: s)
        withAnimation(.spring(response: 0.3)) { seekFlash = (seekFlash ?? 0).signum() == s.signum() ? (seekFlash ?? 0) + s : s }
        let mine = seekFlash
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            if seekFlash == mine { withAnimation { seekFlash = nil } }
        }
    }

    private func toggleChrome() {
        if panel != nil { panel = nil; return }
        chrome.toggle()
        if chrome { scheduleHide() }
    }

    private func bump() { chrome = true; scheduleHide() }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, model.playing, panel == nil, !model.scrubbing else { return }
            chrome = false
        }
    }

    private func close() {
        model.save(force: true)
        dismiss()
    }

    private func timeText(_ ms: Int64) -> String {
        let s = max(0, ms / 1000)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}

/// The time line: buffered part, watched part in gold, and a thumb that grows while dragging.
struct ScrubBar: View {
    let model: PlayerModel
    let accent: Color
    let onChange: () -> Void
    @Environment(Store.self) private var store
    @State private var dragging = false
    // «بكرة الفيلم»: where the drag began, how fine it is, and the frame under the finger.
    @State private var startX: CGFloat = 0
    @State private var startValue: Double = 0
    @State private var fine: Double = 1
    @State private var thumbs: FilmReelThumbs?
    @State private var frame: UIImage?

    private func clock(_ ms: Int64) -> String {
        let s = Int(ms / 1000)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let dur = max(1, Double(model.duration))
            let f = min(1, max(0, Double(model.position) / dur))
            let b = min(1, max(0, Double(model.buffered) / dur))
            let reel = store.feature(.filmReel)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.22)).frame(height: dragging ? 8 : 5)
                Capsule().fill(.white.opacity(0.35)).frame(width: w * b, height: dragging ? 8 : 5)
                Capsule().fill(accent).frame(width: w * f, height: dragging ? 8 : 5)
                if reel && dragging {
                    // 10-second ticks once they are far enough apart to read.
                    let step = w * 10_000 / dur
                    if step >= 5 {
                        Canvas { ctx, size in
                            var x: CGFloat = 0
                            var i = 0
                            while x <= size.width {
                                let tall = i % 6 == 0
                                ctx.fill(Path(CGRect(x: x, y: size.height / 2 - (tall ? 7 : 4), width: 1, height: tall ? 14 : 8)), with: .color(.white.opacity(tall ? 0.7 : 0.4)))
                                x += step; i += 1
                            }
                        }
                        .frame(width: w, height: 30)
                        .allowsHitTesting(false)
                    }
                }
                Circle().fill(accent).frame(width: dragging ? 22 : 14, height: dragging ? 22 : 14)
                    .shadow(color: accent.opacity(0.6), radius: 6)
                    .offset(x: w * f - (dragging ? 11 : 7))
                if reel && dragging {
                    FilmReelBubble(image: frame, time: clock(model.position),
                                   fine: fine < 1 ? (fine <= 0.1 ? "دقيق جداً" : (fine <= 0.25 ? "دقيق" : "نصف السرعة")) : nil, accent: accent)
                        .fixedSize()
                        .position(x: min(max(w * f, 82), w - 82), y: frame == nil ? -22 : -70)
                }
            }
            .frame(height: 30)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if !dragging {
                        startX = v.startLocation.x
                        startValue = min(1, max(0, v.startLocation.x / w))
                    }
                    dragging = true
                    model.scrubbing = true
                    var x = min(1, max(0, v.location.x / w))
                    if reel {
                        // Moving the finger away from the bar slows the scrub (as in iOS's own players).
                        let away = abs(v.location.y - 15)
                        fine = away > 180 ? 0.1 : (away > 120 ? 0.25 : (away > 60 ? 0.5 : 1))
                        if fine < 1 { x = min(1, max(0, startValue + Double(v.location.x - startX) / w * fine)) }
                        else { startX = v.location.x; startValue = x }
                    }
                    model.position = Int64(x * dur)
                    onChange()
                    if reel, let t = thumbs {
                        let at = model.position
                        Task { if let img = await t.frame(atMs: at), model.scrubbing { frame = img } }
                    }
                }
                .onEnded { _ in
                    model.seek(to: model.position)
                    model.scrubbing = false
                    dragging = false
                    fine = 1
                    frame = nil
                    onChange()
                })
            .animation(.spring(response: 0.25), value: dragging)
        }
        .frame(height: 30)
        .onAppear {
            if store.feature(.filmReel), thumbs == nil { thumbs = FilmReelThumbs(url: model.request.stream.url, headers: model.request.stream.headers) }
        }
        .accessibilityElement()
        .accessibilityLabel("موضع التشغيل")
        .accessibilityAdjustableAction { dir in
            model.seek(by: dir == .increment ? 10 : -10)
        }
    }
}
