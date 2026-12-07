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

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                header
                if !hero.isEmpty { HeroCarousel(items: hero, index: $heroIndex).riseIn() }
                if type == nil && store.feature(.continueWatching) && !store.progress.isEmpty {
                    ContinueRow()
                }
                if loaded && rows.isEmpty {
                    EmptyState(symbol: "puzzlepiece.extension", title: "لا توجد قوائم",
                               detail: "تُضاف الإضافات من الإعدادات ← الإضافات، أو بتسجيل الدخول بحساب نوفيو.")
                }
                ForEach(Array(rows.enumerated()), id: \.element.key) { i, def in
                    CatalogRow(def: def, isFirst: i == 0) { items in
                        if hero.isEmpty { hero = Array(items.filter { $0.background != nil }.prefix(6)) }
                    }
                }
                if !loaded { ForEach(0..<3, id: \.self) { _ in RowSkeleton() } }
            }
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: "\(store.catalogVersion)|\(type ?? "all")") { await load() }
        .refreshable { await load() }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(type == nil ? "موج" : (type == "movie" ? "أفلام" : "مسلسلات"))
                .font(type == nil ? MawjFont.logo(38) : MawjFont.title(32))
                .foregroundStyle(type == nil ? p.accent : p.ink)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private func load() async {
        let all = await Addons.homeRows(store.addonUrls)
        rows = type.map { t in all.filter { $0.type == t } } ?? all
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
        let height: CGFloat = size == .regular ? 420 : 300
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
    let def: CatalogDef
    var isFirst: Bool = false
    var onFirst: ([MetaPreview]) -> Void = { _ in }
    @Environment(AppModel.self) private var model
    @State private var items: [MetaPreview] = []
    @State private var state = 0 // 0 loading, 1 done, 2 failed

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: def.title) { model.push(.catalog(def)) }
                .padding(.horizontal, 20)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    if state == 0 {
                        ForEach(0..<6, id: \.self) { _ in
                            Shimmer().frame(width: 116, height: 174).clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    ForEach(items) { m in
                        Button { model.push(.detail(m)) } label: { PosterCard(meta: m) }
                            .buttonStyle(PressStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .frame(minHeight: 214)
        }
        .opacity(state == 2 && items.isEmpty ? 0 : 1)
        .frame(height: state == 2 && items.isEmpty ? 0 : nil)
        .task(id: def.key) {
            let list = await Addons.catalog(def)
            items = list
            state = list.isEmpty ? 2 : 1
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

    private func card(_ item: Progress) -> some View {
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
            if loading { ProgressView().tint(p.accent).padding() }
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
