import AVFoundation
import BackgroundTasks
import SwiftUI
import UIKit

@main
struct MawjApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = Store()
    @State private var account = Account()
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(account)
                .environment(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .task {
                    account.attach(store)
                    store.onCollectionsChange = { [weak account] in account?.pushCollectionsSoon() }
                    store.onLibraryChange = { [weak account] m, adding in
                        if adding { account?.pushLibrary(add: m) } else { account?.pushLibrary(remove: m) }
                    }
                    CrashLog.shared.start(enabled: store.feature(.crashReader))
                    _ = Downloads.shared
                    await account.syncNow()
                    await MawjAlerts.refresh(store)
                    if store.feature(.plugins) { Task { await Plugins.shared.refreshIfDue() } }
                    if let v = await UpdateCheck.newer() { model.show("نسخة جديدة \(v) متوفرة في إصدار iphone-swift.") }
                }
                .onOpenURL { url in model.open(url, store: store) }
        }
        .onChange(of: phase) { _, now in
            if now == .active { Task { await account.syncNow(); await MawjAlerts.refresh(store) } }
            if now == .background, MawjAlerts.anyOn(store) { AppDelegate.scheduleRefresh() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// iPhone pages stay upright; the iPad turns freely. The player turns the iPhone to landscape.
    static var defaultMask: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .phone ? .allButUpsideDown : .all
    }
    static var orientationLock: UIInterfaceOrientationMask = UIDevice.current.userInterfaceIdiom == .phone ? .allButUpsideDown : .all

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        // The background refresh rebuilds the episode alerts while the app is closed.
        BGTaskScheduler.shared.register(forTaskWithIdentifier: MawjAlerts.refreshTask, using: nil) { task in
            Task { @MainActor in
                await MawjAlerts.refresh(Store())
                AppDelegate.scheduleRefresh()
                task.setTaskCompleted(success: true)
            }
        }
        return true
    }

    static func scheduleRefresh() {
        let r = BGAppRefreshTaskRequest(identifier: MawjAlerts.refreshTask)
        r.earliestBeginDate = Date().addingTimeInterval(6 * 3600)
        try? BGTaskScheduler.shared.submit(r)
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        Task { @MainActor in Downloads.shared.backgroundDone = completionHandler }
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        AppDelegate.orientationLock
    }

    /// Turns the screen (iPhone only; the iPad keeps whatever way it is held).
    @MainActor static func lock(_ mask: UIInterfaceOrientationMask) {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        orientationLock = mask
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            ws.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
            ws.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case home, movies, series, anime, lists, search, library, liveTv, settings
    var id: String { rawValue }

    /// The tabs shown, in the tablet's order; «أنمي» follows its switch, «البث المباشر» shows once a
    /// playlist is added. Under the new look the settings are the profile picture (at the top of the
    /// slim rail, at the end of the dock), as on the tablet, so they are not a tab of their own.
    @MainActor static func shown(_ store: Store, rail: Bool = false) -> [Tab] {
        allCases.filter { t in
            switch t {
            case .movies: store.navShowMovies
            case .series: store.navShowSeries
            case .anime: store.feature(.animeSection)
            case .lists: store.feature(.userLists) && store.navShowLists
            case .liveTv: store.liveTvHasSource && store.liveTvInNav
            case .settings: !store.feature(.mawjStage)
            default: true
            }
        }
    }

    var title: String {
        switch self {
        case .home: "الرئيسية"
        case .movies: "أفلام"
        case .series: "مسلسلات"
        case .anime: "أنمي"
        case .lists: "قوائمي"
        case .search: "البحث"
        case .library: "المكتبة"
        case .liveTv: "البث المباشر"
        case .settings: "الإعدادات"
        }
    }

    var motion: String {
        switch self {
        case .home: "home-write"
        case .movies: "clapperboard-clap"
        case .series: "tv-channel"
        case .anime: "tv-channel"
        case .lists: "book-open-turn"
        case .search: "search-scan"
        case .library: "book-open-turn"
        case .liveTv: "radio-tower-broadcast"
        case .settings: "sliders-move"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .movies: "film"
        case .series: "tv"
        case .anime: "sparkles.tv"
        case .lists: "bookmark"
        case .search: "magnifyingglass"
        case .library: "books.vertical"
        case .liveTv: "antenna.radiowaves.left.and.right"
        case .settings: "slider.horizontal.3"
        }
    }
}

enum Route: Hashable {
    case detail(MetaPreview)
    case catalog(CatalogDef)
    case addons
    case features
    case advanced
    case account
    case services
    case downloads
    case profile
    case studio(TmdbCompany)
    case list(String)
    case theme
    case backup
    case remote
    case pickWheel
    case timeBudget
    case tiers
    case upcoming
    case notifications
    case person(TmdbPerson)
    case discovery
    case guess
    case folder(String, String)
    case collections
    case collectionEdit(String)
    case folderEdit(String, String)
    case navSettings
    case liveSources
    case settingsPage(String)
    case mediaServers
    case serverBrowse(String)
    case tasteBento
    case animeSeason
    case watchTogether
    case youtube
    case secondScreen
    case plugins
    case franchises
}

/// App-wide navigation state: the tab, each tab's path, and the player.
@MainActor
@Observable
final class AppModel {
    var tab: Tab = .home
    /// «إخفاء الشريط أثناء التمرير»: set while the page scrolls down.
    var navHidden = false
    /// Each tab's pages as routes (not an opaque path), so the shell knows which page is on top.
    var paths: [Tab: [Route]] = [:]
    var playing: PlayRequest?
    /// Streams sheet for a title/episode.
    var picking: StreamPick?
    var toast: String?

    func path(_ tab: Tab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    func push(_ route: Route) {
        MawjSounds.play(.open)
        paths[tab, default: []].append(route)
    }

    func pop() {
        if paths[tab]?.isEmpty == false { paths[tab]?.removeLast() }
    }

    /// The page on top of the open tab, if any.
    var topRoute: Route? { paths[tab]?.last }

    func show(_ message: String) {
        toast = message
        let current = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            if self?.toast == current { self?.toast = nil }
        }
    }

    /// mawj://addon?url=… and stremio://…/manifest.json links add an addon.
    func open(_ url: URL, store: Store) {
        if url.scheme == "stremio" {
            if store.addAddon(url.absoluteString) { show("أُضيفت الإضافة.") }
            return
        }
        if url.host == "title", let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            // From the home-screen widget: the title's page.
            let q = { (n: String) in comps.queryItems?.first { $0.name == n }?.value }
            if let id = q("id"), !id.isEmpty {
                tab = .home
                push(.detail(MetaPreview(id: id, type: q("type") ?? "series", name: q("name") ?? "", poster: q("poster"))))
            }
            return
        }
        if url.host == "addon", let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let target = comps.queryItems?.first(where: { $0.name == "url" })?.value {
            if store.addAddon(target) { show("أُضيفت الإضافة.") }
        }
    }
}

struct StreamPick: Identifiable, Hashable {
    let id = UUID()
    let meta: MetaPreview
    let episode: Episode?
    let next: Episode?

    var videoId: String { episode?.id ?? meta.id }
}
