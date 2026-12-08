import SwiftUI

/// الرئيسية (all types), or أفلام / مسلسلات (one type): a hero, «متابعة المشاهدة», then every
/// catalog row of the installed addons.
struct HomeView: View {
    let type: String?
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var rows: [CatalogDef] = []
    @State private var loaded = false
    @State private var hero: [MetaPreview] = []
    @State private var heroIndex = 0
    @State private var animeOnly = false
    @State private var pool: [String: [MetaPreview]] = [:]

    private var shownRows: [CatalogDef] {
        guard type == "series" else { return rows }
        return animeOnly ? rows.filter(Self.isAnime) : rows.filter { !Self.isAnime($0) }
    }

    static func isAnime(_ d: CatalogDef) -> Bool {
        d.type == "anime" || "\(d.id) \(d.name) \(d.addonName)".lowercased().contains("anime") || d.addonName.lowercased().contains("kitsu")
    }

    private var stage: Bool { store.feature(.mawjStage) }
    private var fullBleed: Bool { stage && !hero.isEmpty && AppSettings.shared.showHero && AppSettings.shared.heroStyle == "fullBleed" }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: stage ? 30 : 26) {
                if !AppSettings.shared.showHero {
                    header
                } else if stage && !hero.isEmpty && AppSettings.shared.heroStyle == "fullBleed" {
                    // «واجهة موج الجديدة»: the stage runs from the top edge, as on the tablet.
                    StageHero(items: hero, index: $heroIndex)
                } else {
                    header
                    if !hero.isEmpty { HeroCarousel(items: hero, index: $heroIndex).riseIn() }
                }
                if type == "series" && rows.contains(where: Self.isAnime) {
                    HStack(spacing: 8) {
                        FlowChips(items: ["مسلسلات", "أنمي"]) { animeOnly = $0 == "أنمي" }
                    }
                    .padding(.horizontal, 20)
                }
                if type == nil && store.feature(.continueWatching) && !store.progress.isEmpty {
                    ContinueRow()
                }
                if type == nil && stage && !pool.isEmpty {
                    // «بوصلة المزاج», as on the tablet, under «متابعة المشاهدة».
                    MawjMoodCompass(pool: shownRows.flatMap { pool[$0.key] ?? [] })
                    TonightCard(pool: shownRows.flatMap { pool[$0.key] ?? [] })
                }
                if type == nil && !stage && store.feature(.topTen), let top = rows.first(where: { $0.type == "movie" }) ?? rows.first {
                    TopTenRow(def: top)
                }
                if type == nil && !stage && store.feature(.becauseWatched), let last = store.progress.first, last.meta.id.hasPrefix("tt") {
                    BecauseRow(source: last.meta)
                }
                if loaded && rows.isEmpty {
                    EmptyState(symbol: "puzzlepiece.extension", title: "لا توجد قوائم",
                               detail: "تُضاف الإضافات من الإعدادات ← الإضافات، أو بتسجيل الدخول بحساب نوفيو.")
                }
                ForEach(Array(shownRows.enumerated()), id: \.element.key) { i, def in
                    CatalogRow(def: def, isFirst: i == 0, onLoaded: { pool[def.key] = $0 }) { items in
                        if hero.isEmpty { hero = Array(items.filter { $0.background != nil }.prefix(6)) }
                    }
                }
                if !loaded { ForEach(0..<3, id: \.self) { _ in RowSkeleton() } }
                if type == nil && stage {
                    // «الجزر»: the collections with folders, after the rows (as on the tablet).
                    let islands = store.collections.filter { !$0.folders.isEmpty }
                    if !islands.isEmpty { MawjIslands(collections: islands).padding(.top, 10) }
                } else if type == nil {
                    // The classic look: a row of folder chips per collection.
                    ForEach(store.collections.filter { !$0.folders.isEmpty }) { c in
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(text: c.title).padding(.horizontal, 20)
                            ScrollView(.horizontal) {
                                HStack(spacing: 10) {
                                    ForEach(c.folders) { f in
                                        Button { model.push(.folder(c.id, f.id)) } label: {
                                            Text(f.label).font(MawjFont.body(14)).foregroundStyle(p.ink)
                                                .padding(.horizontal, 18).frame(minHeight: 44)
                                                .background(p.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(p.accent.opacity(0.22)))
                                        }
                                        .buttonStyle(PressStyle())
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                            .scrollIndicators(.hidden)
                        }
                    }
                }
                if type == nil && stage && store.feature(.countdown) { NextStrip() }
            }
            .padding(.top, fullBleed ? 0 : 12)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: fullBleed ? .top : [])
        .toolbar(.hidden, for: .navigationBar)
        .task(id: "\(store.catalogVersion)|\(type ?? "all")") { await load() }
        .refreshable { await load() }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(type == nil ? "موج" : (type == "movie" ? "أفلام" : (type == "anime" ? "أنمي" : "مسلسلات")))
                .font(type == nil ? MawjFont.logo(38) : MawjFont.title(32))
                .foregroundStyle(type == nil ? p.accent : p.ink)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private func load() async {
        let all = await Addons.homeRows(store.activeAddonUrls)
        if type == "anime" {
            rows = all.filter(Self.isAnime)
        } else if type == "series" {
            rows = all.filter { $0.type == "series" || $0.type == "anime" }
        } else {
            rows = type.map { t in all.filter { $0.type == t } } ?? all
        }
        // «الرئيسية» settings: the chosen order, hidden rows and names.
        rows = AppSettings.shared.arrange(rows)
        hero = []
        loaded = true
    }
}

/// The wide pictures at the top, sliding by themselves every few seconds.
struct HeroCarousel: View {
    let items: [MetaPreview]
    @Binding var index: Int
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        let height: CGFloat = size == .regular ? 420 : MawjScreen.capped(300)
        TabView(selection: $index) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, m in
                Button { model.push(.detail(m)) } label: { slide(m, height: height) }
                    .buttonStyle(PressStyle())
                    .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: height)
        .overlay(alignment: .bottom) {
            HStack(spacing: 6) {
                ForEach(items.indices, id: \.self) { i in
                    Capsule().fill(i == index ? p.accent : p.ink.opacity(0.3))
                        .frame(width: i == index ? 18 : 6, height: 6)
                }
            }
            .animation(.spring(response: 0.35), value: index)
            .padding(.bottom, 12)
        }
        .task(id: items.count) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(7))
                guard !items.isEmpty else { continue }
                withAnimation(.easeInOut(duration: 0.6)) { index = (index + 1) % items.count }
            }
        }
    }

    private func slide(_ m: MetaPreview, height: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: m.background ?? m.poster)
                .frame(height: height)
                .clipped()
            LinearGradient(colors: [.clear, p.background.opacity(0.55), p.background.opacity(0.95)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                if let logo = m.logo {
                    RemoteImage(url: logo, contentMode: .fit).frame(maxWidth: 240, maxHeight: 80, alignment: .leading)
                } else {
                    Text(m.name).font(MawjFont.title(30)).foregroundStyle(p.ink).lineLimit(2)
                }
                HStack(spacing: 8) {
                    if let r = m.rating { Label(r, systemImage: "moon.stars.fill").foregroundStyle(p.accent) }
                    if let y = m.year { Text(y) }
                    if let g = m.genres.first { Text(g) }
                }
                .font(MawjFont.body(13))
                .foregroundStyle(p.muted)
                if let d = m.description {
                    Text(d).font(MawjFont.body(13)).foregroundStyle(p.ink.opacity(0.85)).lineLimit(2).frame(maxWidth: 520, alignment: .leading)
                }
            }
            .padding(20)
            .padding(.bottom, 14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 16)
    }
}

/// One catalog row; loads by itself when it scrolls into view.
struct CatalogRow: View {
    /// Popular and trending rows (the tablet's «أفضل 10» rule).
    static func isRanked(_ title: String) -> Bool {
        let t = title.lowercased()
        return ["popular", "trending", "top", "رائج", "الأكثر", "شائع", "شعبي"].contains { t.contains($0) }
    }

    let def: CatalogDef
    var isFirst: Bool = false
    var onLoaded: ([MetaPreview]) -> Void = { _ in }
    var onFirst: ([MetaPreview]) -> Void = { _ in }
    @Environment(AppModel.self) private var model
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var size
    @State private var items: [MetaPreview] = []
    @State private var state = 0 // 0 loading, 1 done, 2 failed

    var body: some View {
        // The tablet's posters under the new look: 200 pt wide on iPad (150 on iPhone), 22 pt apart.
        let stage = store.feature(.mawjStage)
        let w: CGFloat = stage ? (size == .regular ? 200 : 150) : 116
        let h: CGFloat = stage ? w / 0.675 : w * 1.5
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: def.title) { model.push(.catalog(def)) }
                .padding(.horizontal, 20)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: stage ? 22 : 12) {
                    if state == 0 {
                        ForEach(0..<6, id: \.self) { _ in
                            Shimmer().frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: stage ? 16 : 14))
                        }
                    }
                    let ranked = !stage && store.feature(.top10Rank) && Self.isRanked(def.title) && items.count >= 5
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, m in
                        Button { model.push(.detail(m)) } label: {
                            if ranked && i < 10 {
                                // «أفضل 10»: a big rank number beside the first ten.
                                HStack(alignment: .bottom, spacing: -14) {
                                    Text("\(i + 1)").font(.system(size: 86, weight: .black, design: .rounded))
                                        .foregroundStyle(.clear)
                                        .overlay(Text("\(i + 1)").font(.system(size: 86, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.14)))
                                        .shadow(color: .black.opacity(0.4), radius: 4)
                                        .environment(\.layoutDirection, .leftToRight)
                                    PosterCard(meta: m, width: w)
                                }
                            } else {
                                PosterCard(meta: m, width: w)
                            }
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .frame(minHeight: h + 40)
        }
        .opacity(state == 2 && items.isEmpty ? 0 : 1)
        .frame(height: state == 2 && items.isEmpty ? 0 : nil)
        .task(id: def.key) {
            let list = await Addons.catalog(def)
            items = list
            state = list.isEmpty ? 2 : 1
            onLoaded(list)
            if isFirst { onFirst(list) }
        }
    }
}

struct RowSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Shimmer().frame(width: 160, height: 18).clipShape(Capsule()).padding(.horizontal, 20)
            HStack(spacing: 12) {
                ForEach(0..<4, id: \.self) { _ in Shimmer().frame(width: 116, height: 174).clipShape(RoundedRectangle(cornerRadius: 14)) }
            }
            .padding(.horizontal, 20)
        }
    }
}

/// «متابعة المشاهدة»: wide cards with the time left; a tap plays the remembered source or opens sources.
struct ContinueRow: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "متابعة المشاهدة").padding(.horizontal, 20)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 14) {
                    ForEach(store.progress) { item in
                        Button { resume(item) } label: { card(item) }
                            .buttonStyle(PressStyle())
                            .contextMenu {
                                Button("فتح الصفحة", systemImage: "info.circle") { model.push(.detail(item.meta)) }
                                Button("إزالة من القائمة", systemImage: "xmark", role: .destructive) { store.removeProgress(item.meta.id) }
                            }
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private func card(_ item: Progress) -> some View {
        if AppSettings.shared.continueStyle == "poster" { posterCard(item) } else { wideCard(item) }
    }

    /// «ملصق»: the poster first, with the time left and the progress under it.
    private func posterCard(_ item: Progress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottom) {
                RemoteImage(url: item.meta.poster ?? item.meta.background).frame(width: 130, height: 195)
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                VStack(spacing: 6) {
                    Text(item.remainingLabel).font(MawjFont.body(11)).foregroundStyle(.white.opacity(0.9))
                    ProgressView(value: item.fraction).tint(p.accent)
                }
                .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(item.meta.name).font(MawjFont.body(13)).foregroundStyle(p.ink).lineLimit(1)
            if item.season > 0 { Text("م\(item.season) · ح\(item.episode)").font(MawjFont.body(11)).foregroundStyle(p.muted) }
        }
        .frame(width: 130)
    }

    private func wideCard(_ item: Progress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottom) {
                RemoteImage(url: item.meta.background ?? item.meta.poster)
                    .frame(width: 250, height: 141)
                    .clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "play.fill").font(.caption).padding(8).mawjGlassCapsule(tint: p.accent, interactive: false)
                        Spacer()
                        Text(item.remainingLabel).font(MawjFont.body(11)).foregroundStyle(.white.opacity(0.9))
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.25))
                            Capsule().fill(p.accent).frame(width: g.size.width * item.fraction)
                        }
                    }
                    .frame(height: 4)
                }
                .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(item.meta.name).font(MawjFont.body(13)).foregroundStyle(p.ink).lineLimit(1)
            if item.season > 0 {
                Text("م\(item.season) · ح\(item.episode)" + (item.episodeTitle.map { " — \($0)" } ?? ""))
                    .font(MawjFont.body(11)).foregroundStyle(p.muted).lineLimit(1)
            }
        }
        .frame(width: 250)
    }

    private func resume(_ item: Progress) {
        Haptic.tap(store)
        let ep = item.season > 0 ? Episode(id: item.videoId, season: item.season, number: item.episode, title: item.episodeTitle ?? "") : nil
        if let src = store.rememberedSource(item.meta.id) {
            model.playing = PlayRequest(meta: item.meta, videoId: item.videoId, episode: ep, stream: src, startMs: item.positionMs)
        } else {
            model.picking = StreamPick(meta: item.meta, episode: ep, next: nil)
        }
    }
}

/// A whole catalog in a grid, loading more as it scrolls.
struct CatalogView: View {
    let def: CatalogDef
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var items: [MetaPreview] = []
    @State private var done = false
    @State private var loading = false

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                ForEach(items) { m in
                    Button { model.push(.detail(m)) } label: { PosterCard(meta: m, width: 108) }
                        .buttonStyle(PressStyle())
                        .onAppear { if m.id == items.last?.id { Task { await more() } } }
                }
            }
            .padding(16)
            if loading { MawjLoader().padding() }
        }
        .navigationTitle(def.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { if items.isEmpty { await more() } }
    }

    private func more() async {
        guard !done, !loading else { return }
        loading = true
        let next = await Addons.catalog(def, skip: items.count)
        let fresh = next.filter { n in !items.contains { $0.id == n.id } }
        if fresh.isEmpty { done = true }
        items += fresh
        loading = false
    }
}


/// «الأعلى الآن»: the first ten of a catalog with big outlined numbers.
struct TopTenRow: View {
    let def: CatalogDef
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var items: [MetaPreview] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "الأعلى الآن").padding(.horizontal, 20)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 4) {
                    ForEach(Array(items.prefix(10).enumerated()), id: \.element.id) { i, m in
                        Button { model.push(.detail(m)) } label: {
                            HStack(alignment: .bottom, spacing: -18) {
                                Text("\(i + 1)")
                                    .font(.system(size: 110, weight: .black, design: .serif))
                                    .foregroundStyle(p.background)
                                    .overlay(Text("\(i + 1)").font(.system(size: 110, weight: .black, design: .serif))
                                        .foregroundStyle(LinearGradient(colors: [p.accentLight, p.accent.opacity(0.2)], startPoint: .top, endPoint: .bottom)).opacity(0.9))
                                    .shadow(color: p.accent.opacity(0.35), radius: 1)
                                    .frame(width: 80, alignment: .trailing)
                                RemoteImage(url: m.poster)
                                    .frame(width: 104, height: 156)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                            }
                            .environment(\.layoutDirection, .leftToRight)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("المرتبة \(i + 1): \(m.name)")
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
        }
        .task(id: def.key) { items = await Addons.catalog(def) }
    }
}

/// «لأنه تمت مشاهدة…»: recommendations after the last title watched (from TMDB).
struct BecauseRow: View {
    let source: MetaPreview
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var items: [TmdbTitle] = []
    @State private var opening: Int?

    var body: some View {
        Group {
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "لأنه تمت مشاهدة «\(source.name)»").padding(.horizontal, 20)
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 12) {
                            ForEach(items) { t in
                                Button { Task { await open(t) } } label: {
                                    ZStack {
                                        PosterCard(meta: MetaPreview(id: "tmdb:\(t.id)", type: t.mediaType == "tv" ? "series" : "movie", name: t.name, poster: t.poster, year: t.year))
                                        if opening == t.id { MawjLoader() }
                                    }
                                }
                                .buttonStyle(PressStyle())
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
        .task(id: source.id) { items = await Tmdb.recommendations(imdb: source.id) }
    }

    private func open(_ t: TmdbTitle) async {
        opening = t.id
        defer { opening = nil }
        guard let imdb = await Tmdb.imdbId(t) else { model.show("تعذّر فتح هذا العمل."); return }
        model.push(.detail(MetaPreview(id: imdb, type: t.mediaType == "tv" ? "series" : "movie", name: t.name, poster: t.poster, background: t.backdrop, year: t.year)))
    }
}
