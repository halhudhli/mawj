import SwiftUI

// MARK: - «لوحة الذوق» (Bento)

/// «لوحة الذوق»: the viewer's title, the hours of the day, the kinds, the mood of each month, the
/// series watched longest, the actors seen most, and a share card — from the watch log.
struct TasteBentoView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var actors: [(TmdbPerson, Int)] = []
    @State private var sharing: SharedImage?
    /// Which watched titles each actor was in (for «تفاصيل الممثل»).
    @State private var actorTitles: [Int: [String]] = [:]
    @State private var actorDetail: TmdbPerson?
    @State private var countries: [(String, Int)] = []
    @State private var twin: String? = UserDefaults.standard.string(forKey: "taste.twin")
    @State private var twinLoading = false

    private var logs: [WatchLog] { store.history }

    private var topGenres: [(String, Int)] {
        Dictionary(grouping: logs.flatMap(\.genres), by: { $0 }).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
    }

    private var nickname: String {
        guard let g = topGenres.first?.0 else { return "بحّار جديد" }
        let hours = logs.reduce(0) { $0 + $1.minutes } / 60
        let rank = hours > 300 ? "ربّان" : hours > 100 ? "بحّار" : "مستكشف"
        return "\(rank) \(g)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageTitle(text: "لوحة الذوق")
                if logs.isEmpty {
                    EmptyState(symbol: "square.grid.2x2", title: "لا يوجد سجل بعد", detail: "تمتلئ اللوحة مع المشاهدة.")
                } else {
                    bento.background(p.background)
                    GoldButton(title: "مشاركة اللوحة", symbol: "square.and.arrow.up") { share() }
                }
            }
            .padding(20)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await loadActors(); await loadCountries() }
        .sheet(item: $actorDetail) { a in
            NavigationStack {
                List {
                    Section("شوهد في (\(actorTitles[a.id]?.count ?? 0))") { ForEach(actorTitles[a.id] ?? [], id: \.self) { Text($0) } }
                    Button("صفحة الممثل") { actorDetail = nil; model.push(.person(a)) }
                }
                .navigationTitle(a.name)
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $sharing) { ShareSheet(items: [$0.image]) }
    }

    private var bento: some View {
        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: cols, spacing: 12) {
            tile(span: true) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("اللقب").font(MawjFont.body(12)).foregroundStyle(p.accent)
                    Text(nickname).font(MawjFont.title(30)).foregroundStyle(p.ink)
                    Text("\(logs.reduce(0) { $0 + $1.minutes } / 60) ساعة · \(Set(logs.map(\.metaId)).count) عمل").font(MawjFont.body(13)).foregroundStyle(p.muted)
                }
            }
            tile { hoursClock }
            tile { genresTile }
            tile(span: true) { monthsMood }
            tile { longestSeries }
            tile { kindsTile }
            if !actors.isEmpty { tile(span: true) { actorsTile } }
            if !countries.isEmpty { tile(span: true) { worldTile } }
            if Gemini.available { tile(span: true) { twinTile } }
        }
    }

    @ViewBuilder private func tile<C: View>(span: Bool = false, @ViewBuilder _ content: () -> C) -> some View {
        let v = content()
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            .padding(14)
            .background(Color(hex: 0x0D1620), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(p.accent.opacity(0.16), lineWidth: 1))
        if span { v.gridCellColumns(2) } else { v }
    }

    private var hoursClock: some View {
        let cal = Calendar.current
        var hours = [Int](repeating: 0, count: 24)
        for l in logs { hours[cal.component(.hour, from: l.date)] += 1 }
        let most = max(hours.max() ?? 1, 1)
        let peak = hours.firstIndex(of: hours.max() ?? 0) ?? 21
        return VStack(alignment: .leading, spacing: 8) {
            Text("ساعة المشاهدة").font(MawjFont.body(12)).foregroundStyle(p.accent)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<24, id: \.self) { h in
                    Capsule().fill(h == peak ? p.accent : p.accent.opacity(0.35)).frame(width: 3, height: max(3, 50 * CGFloat(hours[h]) / CGFloat(most)))
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            Text("الذروة: \(peak):00").font(MawjFont.body(12)).foregroundStyle(p.muted)
        }
    }

    private var genresTile: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("الأنواع").font(MawjFont.body(12)).foregroundStyle(p.accent)
            ForEach(topGenres.prefix(4), id: \.0) { g, n in
                HStack { Text(g).font(MawjFont.body(13)).foregroundStyle(p.ink).lineLimit(1); Spacer(); Text("\(n)").font(MawjFont.body(12)).foregroundStyle(p.muted) }
            }
        }
    }

    private var monthsMood: some View {
        let cal = Calendar.current
        let months: [(String, String)] = (0..<6).reversed().compactMap { back in
            guard let d = cal.date(byAdding: .month, value: -back, to: Date()) else { return nil }
            let inMonth = logs.filter { cal.isDate($0.date, equalTo: d, toGranularity: .month) }
            let g = Dictionary(grouping: inMonth.flatMap(\.genres), by: { $0 }).max { $0.value.count < $1.value.count }?.key ?? "—"
            return (DateFormatter.arabicMonths[cal.component(.month, from: d) - 1], g)
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text("مزاج كل شهر").font(MawjFont.body(12)).foregroundStyle(p.accent)
            HStack(spacing: 8) {
                ForEach(months, id: \.0) { m, g in
                    VStack(spacing: 4) {
                        Text(g).font(MawjFont.body(12).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Text(m).font(MawjFont.body(10)).foregroundStyle(p.muted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var longestSeries: some View {
        let series = Dictionary(grouping: logs.filter { $0.season > 0 }, by: \.metaId).max { $0.value.count < $1.value.count }
        return VStack(alignment: .leading, spacing: 6) {
            Text("أطول رحلة").font(MawjFont.body(12)).foregroundStyle(p.accent)
            if let s = series?.value.first {
                Text(s.name).font(MawjFont.title(18)).foregroundStyle(p.ink).lineLimit(2)
                Text("\(series?.value.count ?? 0) حلقة").font(MawjFont.body(12)).foregroundStyle(p.muted)
            } else {
                Text("لا مسلسلات بعد").font(MawjFont.body(13)).foregroundStyle(p.muted)
            }
        }
    }

    private var kindsTile: some View {
        let films = Set(logs.filter { $0.season == 0 }.map(\.metaId)).count
        let shows = Set(logs.filter { $0.season > 0 }.map(\.metaId)).count
        return VStack(alignment: .leading, spacing: 6) {
            Text("أفلام ومسلسلات").font(MawjFont.body(12)).foregroundStyle(p.accent)
            Text("\(films) فيلم").font(MawjFont.title(20)).foregroundStyle(p.ink)
            Text("\(shows) مسلسل").font(MawjFont.title(20)).foregroundStyle(p.ink)
        }
    }

    private var actorsTile: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("الممثلون الأكثر حضوراً").font(MawjFont.body(12)).foregroundStyle(p.accent)
            HStack(spacing: 12) {
                ForEach(actors.prefix(5), id: \.0.id) { a, n in
                    Button { if store.feature(.tasteActorDetail) { actorDetail = a } else { model.push(.person(a)) } } label: {
                        VStack(spacing: 4) {
                            RemoteImage(url: a.photo).frame(width: 52, height: 52).clipShape(Circle())
                            Text(a.name).font(MawjFont.body(10)).foregroundStyle(p.ink).lineLimit(2).multilineTextAlignment(.center)
                            Text("\(n)").font(MawjFont.body(10)).foregroundStyle(p.muted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
    }

    private func loadActors() async {
        let ids = Array(Set(logs.map(\.metaId).filter { $0.hasPrefix("tt") })).prefix(20)
        var count: [Int: (TmdbPerson, Int)] = [:]
        var titles: [Int: [String]] = [:]
        let names = Dictionary(logs.map { ($0.metaId, $0.name) }, uniquingKeysWith: { a, _ in a })
        for id in ids {
            guard let found = await Tmdb.find(imdb: id) else { continue }
            let t = TmdbTitle(id: found.0, mediaType: found.1, name: "", poster: nil, backdrop: nil, year: nil, score: nil)
            for c in await Tmdb.cast(t, limit: 8) {
                count[c.id] = (count[c.id]?.0 ?? c, (count[c.id]?.1 ?? 0) + 1)
                titles[c.id, default: []].append(names[id] ?? id)
            }
        }
        actorTitles = titles
        actors = count.values.filter { $0.1 >= 2 }.sorted { $0.1 > $1.1 }
    }

    /// «خريطة العالم»: the countries of the titles watched.
    private func loadCountries() async {
        let ids = Array(Set(logs.map(\.metaId).filter { $0.hasPrefix("tt") })).prefix(30)
        var count: [String: Int] = [:]
        for id in ids {
            guard let found = await Tmdb.find(imdb: id) else { continue }
            let t = TmdbTitle(id: found.0, mediaType: found.1, name: "", poster: nil, backdrop: nil, year: nil, score: nil)
            for c in Set(await Tmdb.countries(t)) { count[c, default: 0] += 1 }
        }
        countries = count.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    private var worldTile: some View {
        let most = countries.first?.1 ?? 1
        return VStack(alignment: .leading, spacing: 8) {
            Text("خريطة العالم · \(countries.count) دولة").font(MawjFont.body(12)).foregroundStyle(p.accent)
            ForEach(countries.prefix(6), id: \.0) { code, n in
                HStack(spacing: 8) {
                    Text(ActorExtras.flag(code)).font(.system(size: 18))
                    Text(Locale(identifier: "ar").localizedString(forRegionCode: code) ?? code).font(MawjFont.body(12)).foregroundStyle(p.ink)
                        .frame(width: 96, alignment: .leading).lineLimit(1)
                    GeometryReader { g in Capsule().fill(p.accent.opacity(0.8)).frame(width: max(6, g.size.width * CGFloat(n) / CGFloat(most))) }
                        .frame(height: 7)
                    Text("\(n)").font(MawjFont.body(11)).foregroundStyle(p.muted)
                }
            }
        }
    }

    /// «توأم الذوق»: a well-known director, critic or film figure whose taste is closest (Gemini).
    private var twinTile: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("توأم الذوق").font(MawjFont.body(12)).foregroundStyle(p.accent)
            if twinLoading { MawjLoader() }
            else if let twin { Text(twin).font(MawjFont.body(14)).foregroundStyle(p.ink).lineSpacing(4) }
            else { Text("يُختار شخص معروف يشبه ذوقه هذا السجل.").font(MawjFont.body(12)).foregroundStyle(p.muted) }
            Button(twin == nil ? "اكتشاف التوأم" : "↺ توأم آخر") { Task { await findTwin() } }
                .font(MawjFont.body(12).weight(.bold)).foregroundStyle(p.ink)
                .padding(.horizontal, 14).frame(minHeight: 44).background(p.ink.opacity(0.08), in: Capsule())
                .disabled(twinLoading)
        }
    }

    private func findTwin() async {
        twinLoading = true
        defer { twinLoading = false }
        let sample = Array(Set(logs.map(\.name))).shuffled().prefix(40).joined(separator: "، ")
        let prompt = "هذه عينة من أعمال تمت مشاهدتها: \(sample). وأكثر التصنيفات: \(topGenres.prefix(5).map(\.0).joined(separator: "، ")).\n" +
            "اختر «توأم ذوق» واحداً: مخرج أو ناقد أو شخصية سينمائية معروفة ذوقها الأقرب لهذا السجل. اكتب سطرين فقط بالعربية وبصيغة المجهول: الاسم أولاً ثم السبب. بدون Markdown."
        if case .success(let t) = await Gemini.ask(prompt, search: false) {
            let clean = t.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            twin = clean
            UserDefaults.standard.set(clean, forKey: "taste.twin")
        }
    }

    @MainActor private func share() {
        let r = ImageRenderer(content: bento.frame(width: 390).padding(16).background(p.background).environment(\.mawj, p).environment(store).environment(model))
        r.scale = 3
        if let img = r.uiImage { sharing = SharedImage(image: img) }
    }
}

// MARK: - «تقويم الأنمي الموسمي»

struct AnimeAiring: Identifiable, Hashable {
    let id: Int
    let title: String
    let english: String?
    let cover: String?
    let airingAt: Date?
    let episode: Int?
}

/// The anime of the current season by weekday and hour in the device's time zone (from AniList).
struct AnimeSeasonView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var list: [AnimeAiring] = []
    @State private var loading = true
    @State private var opening: Int?

    private static let days = ["الأحد", "الإثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageTitle(text: "تقويم الأنمي الموسمي")
                if loading { MawjLoader().frame(maxWidth: .infinity).padding() }
                let cal = Calendar.current
                let grouped = Dictionary(grouping: list.filter { $0.airingAt != nil }) { cal.component(.weekday, from: $0.airingAt!) }
                ForEach(grouped.keys.sorted(), id: \.self) { day in
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(text: Self.days[day - 1])
                        ForEach(grouped[day]!.sorted { $0.airingAt! < $1.airingAt! }) { a in row(a) }
                    }
                }
                let later = list.filter { $0.airingAt == nil }
                if !later.isEmpty {
                    SectionTitle(text: "بلا موعد معلن")
                    ForEach(later) { a in row(a) }
                }
            }
            .padding(20)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    private func row(_ a: AnimeAiring) -> some View {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar")
        f.dateFormat = "h:mm a"
        return Button { Task { await open(a) } } label: {
            HStack(spacing: 12) {
                RemoteImage(url: a.cover).frame(width: 54, height: 78).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(a.english ?? a.title).font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.ink).lineLimit(2)
                    if let at = a.airingAt { Text("\(f.string(from: at))\(a.episode.map { " · الحلقة \($0)" } ?? "")").font(MawjFont.body(12)).foregroundStyle(p.accent) }
                }
                Spacer()
                if opening == a.id { MawjLoader() }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }

    private func load() async {
        defer { loading = false }
        let month = Calendar.current.component(.month, from: Date())
        let season = month <= 3 ? "WINTER" : month <= 6 ? "SPRING" : month <= 9 ? "SUMMER" : "FALL"
        let year = Calendar.current.component(.year, from: Date())
        let q = "query { Page(perPage: 50) { media(season: \(season), seasonYear: \(year), type: ANIME, sort: POPULARITY_DESC, isAdult: false) { id title { romaji english } coverImage { large } nextAiringEpisode { airingAt episode } } } }"
        let (code, body) = await Http.send("https://graphql.anilist.co", headers: ["Accept": "application/json"], body: ["query": q])
        guard (200..<300).contains(code), let media = (body as? JSON)?.obj("data")?.obj("Page")?.arr("media") else { return }
        list = media.compactMap { m in
            guard let id = m.int("id") else { return nil }
            let next = m.obj("nextAiringEpisode")
            return AnimeAiring(id: id, title: m.obj("title")?.str("romaji") ?? "", english: m.obj("title")?.str("english"),
                               cover: m.obj("coverImage")?.str("large"), airingAt: next?.int("airingAt").map { Date(timeIntervalSince1970: Double($0)) },
                               episode: next?.int("episode"))
        }
    }

    private func open(_ a: AnimeAiring) async {
        opening = a.id
        defer { opening = nil }
        guard let t = await Tmdb.suggest(a.english ?? a.title).first(where: { $0.mediaType == "tv" }) else { model.show("تعذّر العثور على العمل."); return }
        await openTmdb(t, model: model)
    }
}

// MARK: - «ماذا نشاهد معاً؟»

/// The profiles present are picked; the titles in two or more of their lists that nobody watched show.
struct WatchTogetherView: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var picked: Set<Int> = []
    @State private var results: [MetaPreview]?
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(text: "ماذا نشاهد معاً؟")
                if account.profiles.count < 2 {
                    EmptyState(symbol: "person.3", title: "يلزم أكثر من ملف", detail: "تعمل هذه القاعة مع ملفات حساب نوفيو (تسجيل الدخول من الإعدادات ← الحساب).")
                } else {
                    Text("الحاضرون الآن").font(MawjFont.body(14).weight(.bold)).foregroundStyle(p.muted)
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(account.profiles) { pr in
                                let on = picked.contains(pr.index)
                                Button { if on { picked.remove(pr.index) } else { picked.insert(pr.index) } } label: {
                                    Text(pr.name).font(MawjFont.body(14)).foregroundStyle(on ? p.onAccent : p.ink)
                                        .padding(.horizontal, 16).frame(minHeight: 44)
                                        .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(p.elevated), in: Capsule())
                                }
                                .buttonStyle(PressStyle())
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    GoldButton(title: "اقتراح", symbol: "sparkles") { Task { await find() } }.disabled(picked.count < 2 || loading)
                    if loading { MawjLoader().frame(maxWidth: .infinity) }
                    if let results {
                        if results.isEmpty { Text("لا توجد أعمال مشتركة لم يشاهدها أحد.").font(MawjFont.body(14)).foregroundStyle(p.muted) }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                            ForEach(results) { m in
                                Button { model.push(.detail(m)) } label: { PosterCard(meta: m, width: 108) }.buttonStyle(PressStyle())
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func find() async {
        loading = true
        defer { loading = false }
        var count: [String: (MetaPreview, Int)] = [:]
        for i in picked {
            for m in await account.library(profile: i) { count[m.id] = (count[m.id]?.0 ?? m, (count[m.id]?.1 ?? 0) + 1) }
        }
        let watched = Set(store.history.map(\.metaId))
        results = count.values.filter { $0.1 >= 2 && !watched.contains($0.0.id) }.sorted { $0.1 > $1.1 }.map(\.0)
    }
}
