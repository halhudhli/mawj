import SwiftUI

/// The shell: the world behind everything, the tabs (a floating glass bar on iPhone, a glass rail
/// on the start side on iPad), the streams sheet and the player.
struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// «شاشة الافتتاحية» at launch (its switch and length are in the settings).
    @State private var splashing = AppSettings.shared.splash
    /// «شاشة التوقف»: shown after three idle minutes (not while something plays).
    @State private var saver = false
    @State private var lastTouch = Date()

    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// The widest iPhone (Pro Max) in points.
    static let phoneWidth: CGFloat = 440

    private var padLayout: Bool {
        switch store.layout {
        case .phone: false
        case .pad: true
        // «تلقائي» on an iPhone is always the iPhone layout (a Pro Max in landscape reports a regular
        // width, but it is still a phone).
        case .auto: !Self.isPhone && sizeClass == .regular
        }
    }

    var body: some View {
        @Bindable var model = model
        let world = currentWorld(store).palette
        let custom = store.feature(.themeStudio) && store.customAccent > 0
        let season = store.feature(.seasonalThemes) && !custom ? SeasonTheme.current() : nil
        let palette = custom ? world.withAccent(store.customAccent) : (season.map { world.withAccent($0.hex) } ?? world)
        ZStack {
            MawjBackground()
            if padLayout {
                // «واجهة موج الجديدة» (as on the tablet): the slim see-through rail on the start
                // side; the old glass rail otherwise.
                HStack(spacing: 0) {
                    if store.feature(.mawjStage) {
                        MawjSlimRail()
                            .offset(x: model.navHidden ? 90 : 0)
                            .opacity(model.navHidden ? 0 : 1)
                            .frame(width: model.navHidden ? 0 : MawjSlimRail.width)
                    } else { TabRail() }
                    tabs
                }
                .animation(.easeInOut(duration: 0.24), value: model.navHidden)
            } else {
                // The iPhone shape: every page keeps iPhone measures, even on a wide screen (an iPad
                // set to «آيفون»), in a phone-wide column at the centre. The new look floats the
                // tablet app's phone bar (the dock) over the pages.
                tabs
                    .safeAreaInset(edge: .bottom) {
                        Group {
                            if store.feature(.mawjStage) { MawjDock().padding(.bottom, 2) } else { TabBar().padding(.bottom, 2) }
                        }
                        .offset(y: model.navHidden ? 160 : 0)
                        .opacity(model.navHidden ? 0 : 1)
                        .animation(.easeInOut(duration: 0.24), value: model.navHidden)
                    }
                    // On an iPad (or another wide screen) set to «آيفون» the pages keep iPhone measures in a
                    // phone-wide column; an iPhone uses its full width, portrait or landscape.
                    .frame(maxWidth: Self.isPhone ? .infinity : Self.phoneWidth)
                    .frame(maxWidth: .infinity)
            }
            if saver {
                MawjScreensaver(items: (store.library + store.progress.map(\.meta)).filter { $0.background != nil }) { saver = false; lastTouch = Date() }
                    .transition(.opacity)
                    .zIndex(9)
            }
            if splashing {
                MawjSplash(seconds: AppSettings.shared.splashSeconds) { withAnimation(.easeOut(duration: 0.5)) { splashing = false } }
                    .transition(.opacity)
                    .zIndex(10)
            }
            if store.feature(.perfMeter) {
                VStack { HStack { Spacer(); PerfMeter() }; Spacer() }.padding(.top, 4).padding(.horizontal, 12).zIndex(11)
            }
            if let toast = model.toast {
                VStack {
                    Spacer()
                    MawjToast(text: toast, stage: store.feature(.mawjStage))
                        .padding(.bottom, padLayout ? 30 : 96)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.toast)
        .animation(.easeInOut(duration: 0.8), value: saver)
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in lastTouch = Date() })
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                if store.feature(.screensaver), model.playing == nil, !saver, Date().timeIntervalSince(lastTouch) > 180 { saver = true }
            }
        }
        .environment(\.mawj, palette)
        .environment(\.horizontalSizeClass, padLayout ? .regular : .compact)
        .tint(palette.accent)
        .preferredColorScheme(palette.light ? .light : .dark)
        .sheet(item: $model.picking) { pick in
            StreamsView(pick: pick)
                .environment(\.mawj, palette)
                .environment(\.horizontalSizeClass, padLayout ? .regular : .compact)
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: Binding(get: { account.needsProfilePick }, set: { account.needsProfilePick = $0 })) {
            ProfilePickSheet()
                .environment(\.mawj, palette)
                .environment(\.horizontalSizeClass, padLayout ? .regular : .compact)
                .presentationDetents([.medium])
                .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(item: $model.playing) { req in
            PlayerScreen(request: req)
                .environment(\.mawj, palette)
                .environment(\.horizontalSizeClass, padLayout ? .regular : .compact)
        }
    }

    private var tabs: some View {
        ZStack {
            ForEach(Tab.allCases) { tab in
                NavigationStack(path: model.path(tab)) {
                    // The sea shows through every page, as on the tablet: the navigation
                    // container's own opaque (black) background is cleared.
                    page(tab)
                        .containerBackground(.clear, for: .navigation)
                        .navigationDestination(for: Route.self) { route in
                            destination(route).containerBackground(.clear, for: .navigation)
                        }
                }
                .opacity(model.tab == tab ? 1 : 0)
                .allowsHitTesting(model.tab == tab)
                .accessibilityHidden(model.tab != tab)
            }
        }
        // «إخفاء الشريط أثناء التمرير» (off by default, as on the tablet): hides on the way down and
        // comes back on the way up.
        .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { v in
            guard store.navHideOnScroll else { return }
            if v.translation.height < -28 { model.navHidden = true } else if v.translation.height > 28 { model.navHidden = false }
        })
        .onChange(of: model.tab) { model.navHidden = false; updateSea() }
        .onChange(of: model.playing == nil) { updateSea() }
        .onChange(of: model.paths.values.map(\.count).reduce(0, +)) { old, new in if new < old { MawjSounds.play(.back) } }
        .onChange(of: store.feature(.uiSounds)) { MawjSounds.uiOn = store.feature(.uiSounds) }
        .onChange(of: store.feature(.ambientSea)) { MawjSounds.seaOn = store.feature(.ambientSea); updateSea() }
        .onAppear {
            if store.feature(.openingSound) { MawjSounds.playOpening() }
            MawjSounds.uiOn = store.feature(.uiSounds)
            MawjSounds.seaOn = store.feature(.ambientSea)
            updateSea()
        }
        .onChange(of: store.navHideOnScroll) { model.navHidden = false }
    }

    /// The faint sea plays on the home page only, and never while something plays.
    private func updateSea() {
        MawjSounds.ambient(model.tab == .home && model.playing == nil && (model.paths[.home] ?? []).isEmpty)
    }

    @ViewBuilder private func page(_ tab: Tab) -> some View {
        switch tab {
        case .home: HomeView(type: nil)
        case .movies: HomeView(type: "movie")
        case .series: HomeView(type: "series")
        case .anime: HomeView(type: "anime")
        case .lists: ListsTabView()
        case .search: SearchView()
        case .library: LibraryView()
        case .liveTv: LiveTvView()
        case .settings: SettingsView()
        }
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .detail(let m): DetailView(preview: m)
        case .catalog(let c): CatalogView(def: c)
        case .addons: AddonsView()
        case .features: FeaturesView()
        case .advanced: AdvancedView()
        case .account: AccountView()
        case .services: ServicesView()
        case .downloads: DownloadsView()
        case .profile: ProfileView()
        case .studio(let c): StudioView(company: c)
        case .person(let x): PersonView(person: x)
        case .discovery: DiscoveryQueueView()
        case .guess: GuessGameView()
        case .list(let id): UserListView(id: id)
        case .theme: ThemeStudioView()
        case .backup: BackupView()
        case .remote: RemoteView()
        case .pickWheel: PickWheelView()
        case .timeBudget: TimeBudgetView()
        case .tiers: TierListView()
        case .upcoming: UpcomingView()
        case .notifications: NotificationsView()
        case .folder(let c, let f): FolderView(collectionId: c, folderId: f)
        case .collections: CollectionsEditorView()
        case .collectionEdit(let id): CollectionEditView(id: id)
        case .folderEdit(let c, let f): FolderEditView(collectionId: c, folderId: f)
        case .navSettings: NavSettingsView()
        case .liveSources: LiveTvSourcesView()
        case .settingsPage(let key): SettingsPageView(key: key)
        case .mediaServers: MediaServersView()
        case .serverBrowse(let id): ServerBrowseView(serverId: id)
        case .tasteBento: TasteBentoView()
        case .animeSeason: AnimeSeasonView()
        case .watchTogether: WatchTogetherView()
        case .youtube: YouTubeHallView()
        case .secondScreen: SecondScreenView()
        case .plugins: PluginsView()
        case .franchises: FranchisesView()
        }
    }
}

/// iPhone: a floating glass capsule with the animated icons.
struct TabBar: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Namespace private var glow

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.shown(store)) { tab in
                let on = model.tab == tab
                Button {
                    Haptic.tap(store)
                    if on { model.paths[tab] = [] } else { model.tab = tab }
                } label: {
                    VStack(spacing: 3) {
                        icon(tab, on: on, size: 22)
                        Text(tab.title).font(MawjFont.body(10)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(on ? p.accent : p.muted)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background {
                        if on {
                            Capsule().fill(p.accent.opacity(0.14)).matchedGeometryEffect(id: "pill", in: glow)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(6)
        .mawjGlass(radius: 30, interactive: true)
        .padding(.horizontal, 14)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: model.tab)
    }

    @ViewBuilder private func icon(_ tab: Tab, on: Bool, size: CGFloat) -> some View {
        if store.feature(.animatedIcons) {
            MotionIcon(name: tab.motion, tint: on ? p.accent : p.muted, size: size, playKey: on, active: on)
        } else {
            Image(systemName: tab.symbol).font(.system(size: size * 0.8, weight: .medium)).frame(width: size, height: size)
        }
    }
}

/// iPad: a glass rail on the start side, with the Mawj mark at the top.
struct TabRail: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        VStack(spacing: 10) {
            Text("موج").font(MawjFont.logo(30)).foregroundStyle(p.accent).padding(.top, 18).padding(.bottom, 8)
                .accessibilityHidden(true)
            ForEach(Tab.shown(store)) { tab in
                let on = model.tab == tab
                Button {
                    Haptic.tap(store)
                    if on { model.paths[tab] = [] } else { model.tab = tab }
                } label: {
                    VStack(spacing: 4) {
                        Group {
                            if store.feature(.animatedIcons) {
                                MotionIcon(name: tab.motion, tint: on ? p.accent : p.muted, size: 26, playKey: on, active: on)
                            } else {
                                Image(systemName: tab.symbol).font(.system(size: 21, weight: .medium)).frame(width: 26, height: 26)
                            }
                        }
                        Text(tab.title).font(MawjFont.body(11)).lineLimit(1)
                    }
                    .foregroundStyle(on ? p.accent : p.muted)
                    .frame(width: 76, height: 64)
                    .background(on ? p.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 8)
        .frame(width: 92)
        .frame(maxHeight: .infinity)
        .mawjGlass(radius: 28)
        .padding(.vertical, 12)
        .padding(.leading, 10)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: model.tab)
    }
}
