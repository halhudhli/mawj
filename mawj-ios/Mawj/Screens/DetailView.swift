import SwiftUI
import UIKit

/// A title's page: the backdrop, the play button (continue or start), save, seasons and episodes, cast.
struct DetailView: View {
    let preview: MetaPreview
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.horizontalSizeClass) private var size
    @State private var meta: Meta?
    @State private var failed = false
    @State private var season = 1
    @State private var expanded = false
    @State private var extras: TmdbExtras?
    /// The kids gate stops waiting for the rating once the page has loaded (no rating = not for kids).
    @State private var kidsChecked = false
    @State private var sections = TitleSections.shared
    @State private var opening: Int?
    @State private var creatingList = false
    @State private var newListName = ""
    @Environment(\.openURL) private var openURL

    private var m: MetaPreview { meta?.preview ?? preview }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if store.feature(.mawjStage) { stageBackdrop } else { backdrop }
                VStack(alignment: .leading, spacing: 16) {
                    if store.feature(.mawjStage) { stageMeta }
                    actions
                    if let d = m.description, sections.shows("overview") {
                        if store.feature(.arabicTranslate) && MawjTranslate.needs(d) {
                            ArabicText(text: d)
                        } else {
                            Text(d).font(MawjFont.body(15)).foregroundStyle(p.ink.opacity(0.9))
                                .lineLimit(expanded ? nil : 4)
                                .lineSpacing(4)
                                .onTapGesture { withAnimation(.easeInOut) { expanded.toggle() } }
                        }
                    }
                    if store.feature(.releaseReminders), !m.isSeries, let date = extras?.releaseDate, date > Date() {
                        ReleaseReminderButton(meta: m, date: date)
                    }
                    if store.feature(.mawjStage), let meta {
                        // The tablet's title page: «خط الحلقات» and «لماذا قد يعجب».
                        if m.isSeries && !meta.videos.isEmpty {
                            MawjEpisodeLine(meta: meta, tmdbId: extras?.tmdbId) { pick($0, in: meta) }
                        }
                        MawjWhyCard(meta: meta, extras: extras)
                    }
                    if sections.shows("actions"), store.feature(.personalNotes) || store.feature(.watchedOutside) {
                        TitleNotes(meta: m, minutes: extras?.runtime)
                    }
                    if sections.shows("actions"), store.feature(.quotes) { SavedQuotesSection(meta: m) }
                    if sections.shows("companion") { CompanionCard(meta: m) }
                    if sections.shows("cast") {
                        if let extras, !extras.cast.isEmpty || !extras.crew.isEmpty { castRow(extras) }
                        else if let meta, !meta.cast.isEmpty || !meta.directors.isEmpty { people(meta) }
                    }
                    if sections.shows("episodes"), let meta, m.isSeries, !meta.videos.isEmpty { episodes(meta) }
                    if sections.shows("collection"), store.feature(.franchises), let cid = extras?.collectionId { FranchiseRow(collectionId: cid, current: m.name) }
                    if sections.shows("similar"), let extras, !extras.similar.isEmpty { similarRow(extras.similar) }
                    if sections.shows("production"), let extras, !extras.studios.isEmpty || !extras.networks.isEmpty {
                        CompanyChips(companies: extras.networks + extras.studios)
                    }
                    if sections.shows("actions") { TitleIdeas(meta: m, full: meta, extras: extras) }
                    if sections.shows("media"), store.feature(.mediaGallery), let extras {
                        TitleMediaExtras(meta: m, tmdbId: extras.tmdbId, kind: extras.mediaType,
                                         anime: m.type == "anime" || (meta?.preview.genres ?? m.genres).contains { $0.localizedCaseInsensitiveContains("anim") || $0.contains("أنمي") || $0.contains("رسوم") })
                    }
                    if store.feature(.compareTitles), let extras { CompareButton(tmdbId: extras.tmdbId, kind: extras.mediaType) }
                    if failed && meta == nil {
                        ErrorState(message: "تعذّر جلب تفاصيل العمل.") { Task { await load() } }
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 40)
        }
        .ignoresSafeArea(edges: .top)
        .scrollIndicators(.hidden)
        .overlay { KidsGate(metaId: m.id, ratings: extras?.ratings ?? (kidsChecked ? [] : nil)) }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { Haptic.tap(store); store.toggleLibrary(m) } label: {
                    Image(systemName: store.inLibrary(m.id) ? "bookmark.fill" : "bookmark")
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel(store.inLibrary(m.id) ? "إزالة من قائمتي" : "حفظ في قائمتي")
            }
            if store.feature(.userLists) {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        AddToListMenu(meta: m, creating: $creatingList)
                    } label: { Image(systemName: "text.badge.plus") }
                    .accessibilityLabel("إضافة إلى قائمة")
                }
            }
        }
        .alert("قائمة جديدة", isPresented: $creatingList) {
            TextField("اسم القائمة", text: $newListName)
            Button("إنشاء وإضافة") {
                if let l = store.createList(newListName) { store.toggle(m, inList: l.id) }
                newListName = ""
            }
            Button("إلغاء", role: .cancel) { newListName = "" }
        }
        .task { await load() }
        .task(id: preview.id) { kidsChecked = false; extras = await Tmdb.extras(imdb: preview.id, type: preview.type); kidsChecked = true }
    }

    @State private var stageWidth: CGFloat = 390

    /// «واجهة موج الجديدة»: the tablet's title stage — the picture from the top edge, a long fade
    /// into the page, the logo (or the name) and the genres centred over its foot.
    private var stageBackdrop: some View {
        let pad = size == .regular
        let h = pad ? min(420, max(300, stageWidth * 0.42)) : MawjScreen.capped(min(760, max(420, stageWidth * 1.33)))
        let fade: CGFloat = pad ? 360 : 320
        return ZStack(alignment: .bottom) {
            RemoteImage(url: m.background ?? m.poster)
                .frame(height: h)
                .frame(maxWidth: .infinity)
                .clipped()
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: p.background.opacity(0.04), location: 0.16),
                .init(color: p.background.opacity(0.14), location: 0.32),
                .init(color: p.background.opacity(0.34), location: 0.50),
                .init(color: p.background.opacity(0.62), location: 0.68),
                .init(color: p.background.opacity(0.84), location: 0.84),
                .init(color: p.background, location: 1),
            ], startPoint: .top, endPoint: .bottom)
                .frame(height: fade)
            VStack(spacing: 8) {
                if let logo = m.logo {
                    RemoteImage(url: logo, contentMode: .fit)
                        .frame(width: stageWidth * (pad ? 0.56 : 0.6), height: pad ? 72 : 80)
                } else {
                    let arabic = store.feature(.swashTitles) && m.name.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
                    Text(m.name)
                        .font(arabic ? MawjFont.logo(pad ? 40 : 46) : MawjFont.title(pad ? 36 : 44))
                        .foregroundStyle(p.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                }
                if !m.genres.isEmpty {
                    Text(m.genres.prefix(3).joined(separator: " • ")).font(MawjFont.body(14)).foregroundStyle(p.muted)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, pad ? 32 : 18)
            .padding(.bottom, 46)
            .riseIn()
        }
        .frame(height: h)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { stageWidth = $0 }
    }

    /// The facts the classic backdrop carried (moon rating, year, length, age, tagline), centred
    /// under the stage.
    private var stageMeta: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                if let r = m.rating.flatMap(Double.init) ?? extras?.score { StageRating(value: r) }
                if let y = m.year { Text(y) }
                if let rt = meta?.runtime ?? extras?.runtime.map({ "\($0) د" }) { Text(rt) }
                if let c = extras?.certification { Chip(text: c) }
            }
            .font(MawjFont.body(14))
            .foregroundStyle(p.muted)
            if let tagline = extras?.tagline {
                Text(tagline).font(MawjFont.body(13).italic()).foregroundStyle(p.accent.opacity(0.9))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var backdrop: some View {
        let h: CGFloat = size == .regular ? 520 : MawjScreen.capped(420)
        return ZStack(alignment: .bottomLeading) {
            RemoteImage(url: m.background ?? m.poster)
                .frame(height: h)
                .frame(maxWidth: .infinity)
                .clipped()
                .overlay {
                    LinearGradient(stops: [.init(color: .clear, location: 0.35),
                                           .init(color: p.background.opacity(0.7), location: 0.75),
                                           .init(color: p.background, location: 1)], startPoint: .top, endPoint: .bottom)
                }
            VStack(alignment: .leading, spacing: 10) {
                if let logo = m.logo {
                    RemoteImage(url: logo, contentMode: .fit).frame(maxWidth: 280, maxHeight: 100, alignment: .leading)
                } else {
                    Text(m.name).font(MawjFont.title(34)).foregroundStyle(p.ink).lineLimit(3)
                }
                if let tagline = extras?.tagline {
                    Text(tagline).font(MawjFont.body(13).italic()).foregroundStyle(p.accent.opacity(0.9))
                }
                HStack(spacing: 10) {
                    if let r = m.rating.flatMap(Double.init) ?? extras?.score {
                        MoonRating(value: r, label: m.rating != nil ? "IMDb" : "TMDB")
                    }
                    if let y = m.year { Text(y) }
                    if let rt = meta?.runtime ?? extras?.runtime.map({ "\($0) د" }) { Text(rt) }
                    if let c = extras?.certification { Chip(text: c) }
                }
                .font(MawjFont.body(14))
                .foregroundStyle(p.muted)
                if !m.genres.isEmpty {
                    HStack(spacing: 6) { ForEach(m.genres.prefix(4), id: \.self) { Chip(text: $0) } }
                }
            }
            .padding(.horizontal, 20)
            .riseIn()
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            let resume = store.progress(for: m.id)
            GoldButton(title: resume != nil ? "متابعة" : "تشغيل") { play(resume) }
            if let resume {
                VStack(alignment: .leading, spacing: 4) {
                    if resume.season > 0 { Text("م\(resume.season) · ح\(resume.episode)").font(MawjFont.body(12)).foregroundStyle(p.ink) }
                    ProgressView(value: resume.fraction).tint(p.accent).frame(width: 90)
                    Text(resume.remainingLabel).font(MawjFont.body(11)).foregroundStyle(p.muted)
                }
            }
            Spacer()
            if let key = extras?.trailerKey {
                GlassIconButton(symbol: "play.rectangle", label: "الإعلان") {
                    if let u = URL(string: "youtube://watch?v=\(key)"), UIApplication.shared.canOpenURL(u) { openURL(u) }
                    else if let u = URL(string: "https://www.youtube.com/watch?v=\(key)") { openURL(u) }
                }
            }
            GlassIconButton(symbol: store.inLibrary(m.id) ? "bookmark.fill" : "plus", label: "قائمتي", active: store.inLibrary(m.id)) {
                store.toggleLibrary(m)
            }
        }
    }

    private func people(_ meta: Meta) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "طاقم العمل")
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(meta.directors, id: \.self) { person($0, role: "إخراج") }
                    ForEach(meta.cast.prefix(14), id: \.self) { person($0, role: nil) }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func castRow(_ x: TmdbExtras) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "طاقم العمل")
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(x.crew + x.cast) { person in
                        Button { if store.feature(.personPage) { model.push(.person(person)) } } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle().fill(p.card)
                                if let photo = person.photo { RemoteImage(url: photo).clipShape(Circle()) }
                                else { Text(String(person.name.prefix(1))).font(MawjFont.heading(22)).foregroundStyle(p.accent) }
                            }
                            .frame(width: 66, height: 66)
                            .overlay(Circle().strokeBorder(p.accent.opacity(0.35), lineWidth: 1))
                            Text(person.name).font(MawjFont.body(11)).foregroundStyle(p.ink).lineLimit(2).multilineTextAlignment(.center)
                            if !person.role.isEmpty { Text(person.role).font(MawjFont.body(10)).foregroundStyle(p.muted).lineLimit(1) }
                        }
                        .frame(width: 84)
                        .accessibilityElement(children: .combine)
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func similarRow(_ items: [TmdbTitle]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "أعمال مشابهة")
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(items) { t in
                        Button { Task { await open(t) } } label: {
                            ZStack {
                                PosterCard(meta: MetaPreview(id: "tmdb:\(t.id)", type: t.mediaType == "tv" ? "series" : "movie", name: t.name,
                                                             poster: t.poster, year: t.year), width: 108)
                                if opening == t.id { MawjLoader() }
                            }
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// TMDB titles open through the addons by their IMDb id.
    private func open(_ t: TmdbTitle) async {
        opening = t.id
        defer { opening = nil }
        guard let imdb = await Tmdb.imdbId(t) else { model.show("تعذّر فتح هذا العمل."); return }
        model.push(.detail(MetaPreview(id: imdb, type: t.mediaType == "tv" ? "series" : "movie", name: t.name,
                                       poster: t.poster, background: t.backdrop, year: t.year)))
    }

    private func person(_ name: String, role: String?) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(p.card)
                Text(String(name.prefix(1))).font(MawjFont.heading(22)).foregroundStyle(p.accent)
            }
            .frame(width: 58, height: 58)
            .overlay(Circle().strokeBorder(p.accent.opacity(0.35), lineWidth: 1))
            Text(name).font(MawjFont.body(11)).foregroundStyle(p.ink).lineLimit(2).multilineTextAlignment(.center)
            if let role { Text(role).font(MawjFont.body(10)).foregroundStyle(p.muted) }
        }
        .frame(width: 78)
    }

    private func episodes(_ meta: Meta) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "الحلقات")
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(meta.seasons, id: \.self) { s in
                        let on = s == season
                        Button { withAnimation(.spring(response: 0.35)) { season = s } } label: {
                            Text(s == 0 ? "إضافات" : "الموسم \(s)")
                                .font(MawjFont.body(14).weight(on ? .bold : .regular))
                                .foregroundStyle(on ? p.onAccent : p.ink)
                                .padding(.horizontal, 16).frame(minHeight: 44)
                                .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(Color.clear), in: Capsule())
                        }
                        .buttonStyle(PressStyle())
                        .mawjGlassCapsule(interactive: !on)
                    }
                }
            }
            .scrollIndicators(.hidden)
            let list = meta.videos.filter { $0.season == season }
            LazyVStack(spacing: 10) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, ep in
                    Button { pick(ep, in: meta) } label: { episodeRow(ep) }
                        .buttonStyle(PressStyle())
                        .contextMenu {
                            Button(store.isWatched(ep.id) ? "تعليم كغير مشاهدة" : "تعليم كمشاهدة", systemImage: "eye") {
                                store.toggleWatched(ep.id)
                            }
                        }
                        .riseIn(delay: min(0.3, Double(i) * 0.03))
                }
            }
        }
    }

    private func episodeRow(_ ep: Episode) -> some View {
        let watched = store.isWatched(ep.id)
        let pos = store.position(for: ep.id)
        return HStack(spacing: 12) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(url: ep.thumbnail ?? m.background)
                    .frame(width: 136, height: 77)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                if watched {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(p.accent).padding(6)
                        .background(.black.opacity(0.4), in: Circle()).padding(4)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(ep.code).font(MawjFont.body(11)).foregroundStyle(p.accent)
                    if store.feature(.fillerGuide), let k = Filler.shared.kind(ep.id) { FillerBadge(kind: k) }
                }
                Text(ep.title.isEmpty ? "الحلقة \(ep.number)" : ep.title).font(MawjFont.body(14).weight(.semibold))
                    .foregroundStyle(p.ink).lineLimit(2)
                if let o = ep.overview { Text(o).font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(2) }
                if pos > 0 && !watched { ProgressView(value: min(1, Double(pos) / 2_700_000)).tint(p.accent) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(8)
        .mawjGlass(radius: 18)
        .opacity(watched ? 0.7 : 1)
    }

    private func load() async {
        failed = false
        guard let got = await Addons.meta(type: preview.type, id: preview.id, urls: store.activeAddonUrls) else {
            failed = true
            return
        }
        meta = got
        if store.feature(.fillerGuide) && got.preview.isSeries { Task { await Filler.shared.load(got) } }
        if let r = store.progress(for: preview.id), r.season > 0 { season = r.season }
        else { season = got.seasons.first ?? 1 }
    }

    private func next(after ep: Episode, in meta: Meta) -> Episode? {
        guard let i = meta.videos.firstIndex(of: ep), i + 1 < meta.videos.count else { return nil }
        // «تخطّي الحشو تلقائياً»: the next episode of the real story.
        let skip = store.feature(.fillerGuide) && store.feature(.fillerSkip)
        guard let n = Filler.shared.next(after: i, in: meta.videos, skip: skip) else { return nil }
        return n.season == 0 && ep.season != 0 ? nil : n
    }

    private func pick(_ ep: Episode, in meta: Meta) {
        Haptic.tap(store)
        model.picking = StreamPick(meta: m, episode: ep, next: next(after: ep, in: meta))
    }

    private func play(_ resume: Progress?) {
        Haptic.tap(store)
        if let resume {
            let ep = meta?.videos.first { $0.id == resume.videoId }
                ?? (resume.season > 0 ? Episode(id: resume.videoId, season: resume.season, number: resume.episode, title: resume.episodeTitle ?? "") : nil)
            if let src = store.rememberedSource(m.id) {
                model.playing = PlayRequest(meta: m, videoId: resume.videoId, episode: ep, stream: src, startMs: resume.positionMs,
                                            next: ep.flatMap { e in meta.flatMap { next(after: e, in: $0) } })
            } else {
                model.picking = StreamPick(meta: m, episode: ep, next: ep.flatMap { e in meta.flatMap { next(after: e, in: $0) } })
            }
            return
        }
        if m.isSeries, let meta {
            let first = meta.videos.first { $0.season == (meta.seasons.first ?? 1) && !store.isWatched($0.id) }
                ?? meta.videos.first { $0.season > 0 } ?? meta.videos.first
            if let first { pick(first, in: meta) }
        } else {
            model.picking = StreamPick(meta: m, episode: nil, next: nil)
        }
    }
}


/// «حشو» / «مختلط» next to the episode number.
struct FillerBadge: View {
    let kind: Filler.Kind
    var body: some View {
        Text(kind == .filler ? "حشو" : "مختلط").font(MawjFont.body(10).weight(.bold)).foregroundStyle(.white)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background((kind == .filler ? Color(hex: 0xE0565B) : Color(hex: 0xD9A43A)).opacity(0.9), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
