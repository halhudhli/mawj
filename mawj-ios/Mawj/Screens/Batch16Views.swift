import SwiftUI

// MARK: - «جدول العالم»: the next episodes of every airing series (TVmaze), not only the saved ones

struct WorldAiring: Identifiable, Hashable {
    let id: String
    let title: String
    let poster: String?
    let season: Int?
    let episode: Int?
    let air: Date
    let country: String?
    let imdb: String?
}

enum WorldSchedule {
    /// As on the tablet: Chinese, Indian and Arabic productions are left out of this list.
    private static let excludedCountries: Set<String> = ["CN", "TW", "HK", "MO", "IN", "SA", "AE", "EG", "KW", "QA", "BH", "OM", "JO", "LB", "SY", "IQ", "MA", "DZ", "TN", "LY", "SD", "YE", "PS", "MR"]
    private static let excludedLanguages: Set<String> = ["chinese", "mandarin", "cantonese", "hindi", "tamil", "telugu", "malayalam", "kannada", "bengali", "marathi", "punjabi", "gujarati", "arabic"]

    static func load(days: Int = 7) async -> [WorldAiring] {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        var urls: [String] = []
        for d in 0..<days {
            let date = f.string(from: Date().addingTimeInterval(Double(d) * 86400))
            urls += ["US", "GB", "KR", "JP"].map { "https://api.tvmaze.com/schedule?country=\($0)&date=\(date)" }
            urls.append("https://api.tvmaze.com/schedule/web?date=\(date)")
        }
        var out: [String: WorldAiring] = [:]
        // TVmaze allows about 20 calls in 10 seconds: three at a time.
        for start in stride(from: 0, to: urls.count, by: 3) {
            let batch = Array(urls[start..<min(start + 3, urls.count)])
            let lists = await withTaskGroup(of: [WorldAiring].self) { g -> [[WorldAiring]] in
                for u in batch { g.addTask { await fetch(u) } }
                var all: [[WorldAiring]] = []
                for await l in g { all.append(l) }
                return all
            }
            for l in lists { for a in l where out[a.id] == nil || a.air < out[a.id]!.air { out[a.id] = a } }
            if start + 3 < urls.count { try? await Task.sleep(for: .milliseconds(1200)) }
        }
        return out.values.filter { $0.air > Date().addingTimeInterval(-3 * 3600) }.sorted { $0.air < $1.air }
    }

    private static func fetch(_ url: String) async -> [WorldAiring] {
        let (code, body) = await Http.send(url, method: "GET")
        guard (200..<300).contains(code), let arr = body as? [JSON] else { return [] }
        return arr.compactMap { e in
            guard let show = e.obj("show") ?? e.obj("_embedded")?.obj("show"), let sid = show.int("id"),
                  let stamp = e.str("airstamp"), let air = ISO8601DateFormatter().date(from: stamp) else { return nil }
            let country = show.obj("network")?.obj("country")?.str("code") ?? show.obj("webChannel")?.obj("country")?.str("code")
            if let c = country, excludedCountries.contains(c.uppercased()) { return nil }
            if let l = show.str("language")?.lowercased(), excludedLanguages.contains(l) { return nil }
            return WorldAiring(id: "tvmaze:\(sid)", title: show.str("name") ?? "", poster: show.obj("image")?.str("medium"),
                               season: e.int("season"), episode: e.int("number"), air: air, country: country, imdb: show.obj("externals")?.str("imdb"))
        }
    }
}

struct WorldScheduleList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var items: [WorldAiring]?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let items {
                if items.isEmpty { EmptyState(symbol: "globe", title: "تعذّر تحميل الجدول", detail: "يُعاد المحاولة لاحقاً.") }
                let days = Dictionary(grouping: items) { Calendar.current.startOfDay(for: $0.air) }.sorted { $0.key < $1.key }
                ForEach(days, id: \.key) { day, list in
                    Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "ar"))))
                        .font(MawjFont.body(14).weight(.bold)).foregroundStyle(p.accent).padding(.top, 8)
                    ForEach(list) { a in
                        Button { open(a) } label: {
                            HStack(spacing: 12) {
                                RemoteImage(url: a.poster).frame(width: 44, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(a.title).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1)
                                    Text([a.season.map { "الموسم \($0)" }, a.episode.map { "الحلقة \($0)" }].compactMap { $0 }.joined(separator: " · "))
                                        .font(MawjFont.body(12)).foregroundStyle(p.muted)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 3) {
                                    Text(a.air.formatted(date: .omitted, time: .shortened)).font(MawjFont.body(13).weight(.bold)).foregroundStyle(p.ink)
                                    if let c = a.country { Text(ActorExtras.flag(c)).font(.system(size: 14)) }
                                }
                            }
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(PressStyle())
                        .disabled(a.imdb == nil)
                    }
                }
            } else {
                MawjLoader().frame(maxWidth: .infinity).padding(30)
            }
        }
        .task { if items == nil { items = await WorldSchedule.load() } }
    }

    private func open(_ a: WorldAiring) {
        guard let imdb = a.imdb else { return }
        model.push(.detail(MetaPreview(id: imdb, type: "series", name: a.title, poster: a.poster)))
    }
}

// MARK: - «السلاسل»: series universes and anime franchises (the tablet's franchise home)

struct FranchisePart: Identifiable, Hashable {
    let id: String
    let title: String
    let date: String?
    let poster: String?
    let note: String?
    let optional: Bool
    let tmdb: (Int, String)?
    let search: String?

    static func == (a: FranchisePart, b: FranchisePart) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Franchises {
    struct Universe: Identifiable, Hashable { let id: String; let title: String; let members: [(Character, Int)]
        static func == (a: Universe, b: Universe) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    static let universes: [Universe] = [
        Universe(id: "bb", title: "عالم Breaking Bad", members: [("t", 1396), ("t", 60059), ("m", 559969)]),
        Universe(id: "got", title: "عالم Game of Thrones", members: [("t", 1399), ("t", 94997), ("t", 224372)]),
        Universe(id: "twd", title: "عالم The Walking Dead", members: [("t", 1402), ("t", 62286), ("t", 94305), ("t", 194583), ("t", 211684), ("t", 206586)]),
        Universe(id: "sw", title: "مسلسلات Star Wars", members: [("t", 82856), ("t", 115036), ("t", 92830), ("t", 83867), ("t", 114461), ("t", 114478), ("t", 202879)]),
        Universe(id: "mcu", title: "مسلسلات Marvel", members: [("t", 85271), ("t", 88396), ("t", 84958), ("t", 88329), ("t", 92749), ("t", 92782), ("t", 114472), ("t", 138501), ("t", 138505)]),
        Universe(id: "boys", title: "عالم The Boys", members: [("t", 76479), ("t", 205715), ("t", 108249)]),
        Universe(id: "dexter", title: "عالم Dexter", members: [("t", 1405), ("t", 131927), ("t", 219937), ("t", 259909)]),
        Universe(id: "arrow", title: "عالم Arrowverse", members: [("t", 1412), ("t", 60735), ("t", 62688), ("t", 62643), ("t", 89247), ("t", 79501)]),
    ]

    static let animeSeeds = ["Bleach", "Naruto", "One Piece", "Shingeki no Kyojin", "Kimetsu no Yaiba", "Jujutsu Kaisen", "Boku no Hero Academia",
                             "Dragon Ball", "Fullmetal Alchemist", "Hunter x Hunter (2011)", "Sword Art Online", "Re:Zero kara Hajimeru Isekai Seikatsu",
                             "Fate/Zero", "Gintama", "Haikyuu!!", "Mob Psycho 100", "Tokyo Ghoul", "Black Clover", "Fairy Tail", "Code Geass",
                             "Steins;Gate", "Bakemonogatari", "JoJo no Kimyou na Bouken", "Chainsaw Man", "SPY×FAMILY", "Vinland Saga", "Overlord",
                             "Tensei shitara Slime Datta Ken", "Kaguya-sama wa Kokurasetai", "Mushoku Tensei", "Dr. STONE"]

    struct AnimeCard: Identifiable, Hashable { let id: Int; let title: String; let cover: String?; let parts: Int }

    private static func anilist(_ q: String, _ vars: [String: Any] = [:]) async -> JSON? {
        let (code, body) = await Http.send("https://graphql.anilist.co", headers: ["Accept": "application/json"], body: ["query": q, "variables": vars])
        return (200..<300).contains(code) ? (body as? JSON)?.obj("data") : nil
    }

    static func animeCards() async -> [AnimeCard] {
        var q = "query {"
        for (i, s) in animeSeeds.enumerated() {
            let lit = String(data: (try? JSONSerialization.data(withJSONObject: [s])) ?? Data(), encoding: .utf8).map { String($0.dropFirst().dropLast()) } ?? "\"\""
            q += " a\(i): Media(search: \(lit), type: ANIME, sort: POPULARITY_DESC) { id title { romaji english } coverImage { large } relations { edges { relationType } } }"
        }
        q += " }"
        guard let data = await anilist(q) else { return [] }
        var seen = Set<Int>()
        return animeSeeds.indices.compactMap { i in
            guard let m = data.obj("a\(i)"), let id = m.int("id"), seen.insert(id).inserted else { return nil }
            let count = m.obj("relations")?.arr("edges").filter { ["PREQUEL", "SEQUEL", "SIDE_STORY", "SPIN_OFF", "PARENT"].contains($0.str("relationType") ?? "") }.count ?? 0
            return AnimeCard(id: id, title: m.obj("title")?.str("english") ?? m.obj("title")?.str("romaji") ?? "", cover: m.obj("coverImage")?.str("large"), parts: count + 1)
        }
    }

    /// The whole anime franchise: prequels, sequels, side stories and films (three levels deep), oldest first.
    static func anime(_ id: Int) async -> [FranchisePart] {
        let node = "id type format episodes title { romaji english } startDate { year month day } coverImage { large }"
        let q = "query ($id: Int) { Media(id: $id, type: ANIME) { \(node) relations { edges { relationType node { \(node) relations { edges { relationType node { \(node) relations { edges { relationType node { \(node) } } } } } } } } } } }"
        guard let root = await anilist(q, ["id": id])?.obj("Media") else { return [] }
        var found: [(JSON, String?)] = []
        var ids = Set<Int>()
        func walk(_ m: JSON, _ rel: String?, _ depth: Int) {
            guard let mid = m.int("id"), m.str("type") == "ANIME", ids.insert(mid).inserted else { return }
            found.append((m, rel))
            guard depth < 3 else { return }
            for e in m.obj("relations")?.arr("edges") ?? [] {
                let r = e.str("relationType") ?? ""
                if ["PREQUEL", "SEQUEL", "SIDE_STORY", "SPIN_OFF", "PARENT", "SUMMARY", "ALTERNATIVE"].contains(r), let n = e.obj("node") { walk(n, r, depth + 1) }
            }
        }
        walk(root, nil, 0)
        return found.map { m, rel -> FranchisePart in
            let sd = m.obj("startDate")
            let date = sd?.int("year").map { y in String(format: "%04d-%02d-%02d", y, sd?.int("month") ?? 1, sd?.int("day") ?? 1) }
            let format = m.str("format") ?? ""
            let optional = ["SIDE_STORY", "SUMMARY", "SPIN_OFF", "ALTERNATIVE"].contains(rel ?? "") || ["OVA", "ONA", "SPECIAL", "MUSIC"].contains(format)
            let kind: String? = switch format {
            case "MOVIE": "فيلم"
            case "OVA", "ONA": format
            case "SPECIAL": "حلقة خاصة"
            case "TV", "TV_SHORT": m.int("episodes").map { "\($0) حلقة" }
            default: nil
            }
            let note = [kind, optional ? "يمكن تخطيه" : nil].compactMap { $0 }.joined(separator: " · ")
            let title = m.obj("title")?.str("english") ?? m.obj("title")?.str("romaji") ?? "?"
            return FranchisePart(id: "anilist:\(m.int("id") ?? 0)", title: title, date: date, poster: m.obj("coverImage")?.str("large"),
                                 note: note.isEmpty ? nil : note, optional: optional, tmdb: nil, search: title)
        }.sorted { ($0.date ?? "9999") < ($1.date ?? "9999") }
    }

    static func universe(_ u: Universe) async -> [FranchisePart] {
        var parts: [FranchisePart] = []
        for (t, id) in u.members {
            let kind = t == "m" ? "movie" : "tv"
            guard let f = await Tmdb.facts(tmdbId: id, kind: kind) else { continue }
            parts.append(FranchisePart(id: "\(kind):\(id)", title: f.name, date: f.year, poster: f.poster,
                                       note: kind == "movie" ? "فيلم" : f.seasons.map { "\($0) مواسم" }, optional: false, tmdb: (id, kind), search: nil))
        }
        return parts.sorted { ($0.date ?? "9999") < ($1.date ?? "9999") }
    }
}

struct FranchisesView: View {
    @Environment(\.mawj) private var p
    @State private var tab = 0
    @State private var anime: [Franchises.AnimeCard] = []
    @State private var open: FranchiseTarget?

    struct FranchiseTarget: Identifiable, Hashable { let id: String; let title: String; let universe: Franchises.Universe?; let anime: Int? }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(text: "السلاسل")
                Picker("", selection: $tab) { Text("عوالم المسلسلات").tag(0); Text("الأنمي").tag(1) }.pickerStyle(.segmented)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 14)], spacing: 16) {
                    if tab == 0 {
                        ForEach(Franchises.universes) { u in
                            card(u.title, nil, "\(u.members.count) أعمال") { open = FranchiseTarget(id: u.id, title: u.title, universe: u, anime: nil) }
                        }
                    } else {
                        ForEach(anime) { a in
                            card(a.title, a.cover, "\(a.parts)+ أجزاء") { open = FranchiseTarget(id: "a\(a.id)", title: a.title, universe: nil, anime: a.id) }
                        }
                    }
                }
                if tab == 1 && anime.isEmpty { MawjLoader().frame(maxWidth: .infinity) }
            }
            .padding(20)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: tab) { if tab == 1 && anime.isEmpty { anime = await Franchises.animeCards() } }
        .sheet(item: $open) { t in FranchiseSheet(target: t).presentationDetents([.large]) }
    }

    private func card(_ title: String, _ image: String?, _ detail: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [p.accent.opacity(0.5), p.elevated], startPoint: .top, endPoint: .bottom))
                    if let image { RemoteImage(url: image) } else { Image(systemName: "rectangle.stack").font(.system(size: 30)).foregroundStyle(p.onAccent.opacity(0.8)) }
                }
                .aspectRatio(2.0 / 3.0, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14))
                Text(title).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.ink).lineLimit(2)
                Text(detail).font(MawjFont.body(11)).foregroundStyle(p.muted)
            }
        }
        .buttonStyle(PressStyle())
    }
}

struct FranchiseSheet: View {
    let target: FranchisesView.FranchiseTarget
    @Environment(AppModel.self) private var model
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var parts: [FranchisePart]?
    @State private var opening: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("ترتيب المشاهدة").font(MawjFont.body(13)).foregroundStyle(p.muted)
                    if let parts {
                        ForEach(Array(parts.enumerated()), id: \.element.id) { i, part in
                            Button { Task { await go(part) } } label: {
                                HStack(spacing: 12) {
                                    Text("\(i + 1)").font(MawjFont.title(20)).foregroundStyle(part.optional ? p.muted : p.accent).frame(width: 30)
                                    RemoteImage(url: part.poster).frame(width: 50, height: 74).clipShape(RoundedRectangle(cornerRadius: 8))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(part.title).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink).lineLimit(2)
                                        Text([part.date.map { String($0.prefix(4)) }, part.note].compactMap { $0 }.joined(separator: " · "))
                                            .font(MawjFont.body(12)).foregroundStyle(p.muted)
                                    }
                                    Spacer()
                                    if opening == part.id { MawjLoader() }
                                }
                                .padding(10).mawjGlass()
                                .opacity(part.optional ? 0.75 : 1)
                            }
                            .buttonStyle(PressStyle())
                        }
                    } else {
                        MawjLoader().frame(maxWidth: .infinity).padding(30)
                    }
                }
                .padding(20)
            }
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button { dismiss() } label: { Image(systemName: "xmark") } } }
            .task {
                if let u = target.universe { parts = await Franchises.universe(u) }
                else if let a = target.anime { parts = await Franchises.anime(a) }
            }
        }
    }

    /// Opens a part's page through its IMDb id (an anime part is found on TMDB by its title).
    private func go(_ part: FranchisePart) async {
        opening = part.id
        defer { opening = nil }
        var t: TmdbTitle?
        if let tm = part.tmdb {
            t = TmdbTitle(id: tm.0, mediaType: tm.1, name: part.title, poster: part.poster, backdrop: nil, year: part.date.map { String($0.prefix(4)) }, score: nil)
        } else if let q = part.search {
            t = await Tmdb.suggest(q).first
        }
        guard let t, let imdb = await Tmdb.imdbId(t) else { model.show("تعذّر العثور على هذا الجزء."); return }
        dismiss()
        model.push(.detail(MetaPreview(id: imdb, type: t.mediaType == "tv" ? "series" : "movie", name: t.name, poster: t.poster ?? part.poster)))
    }
}

// MARK: - «بطاقة عضوية موج» and «غلاف الملف»

struct MembershipCard: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(\.mawj) private var p
    @State private var tilt = MawjTilt.shared

    private var hours: Int { store.history.reduce(0) { $0 + $1.minutes } / 60 }
    private var films: Int { store.history.filter { $0.season == 0 }.count }
    private var episodes: Int { store.history.filter { $0.season > 0 }.count }
    private var since: String {
        let first = store.history.map(\.date).min() ?? Date()
        return first.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "ar")))
    }
    private var tier: String { hours > 300 ? "ربّان" : hours > 100 ? "بحّار" : hours > 20 ? "مستكشف" : "عضو جديد" }
    private var number: String {
        var h: UInt64 = 1469598103934665603
        for b in (account.email ?? account.activeProfile?.name ?? "mawj").utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        let n = String(h % 10_000_000_000_000_000)
        return String(repeating: "0", count: max(0, 16 - n.count)) + n
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("موج").font(MawjFont.logo(30)).foregroundStyle(p.onAccent)
                    Text("بطاقة العضوية").font(MawjFont.body(11)).foregroundStyle(p.onAccent.opacity(0.75))
                }
                Spacer()
                Text(tier).font(MawjFont.body(12).weight(.bold)).foregroundStyle(p.accentDeep)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(p.onAccent.opacity(0.85), in: Capsule())
            }
            Text(stride(from: 0, to: 16, by: 4).map { i in String(number.dropFirst(i).prefix(4)) }.joined(separator: "  "))
                .font(.system(size: 19, weight: .semibold, design: .monospaced)).foregroundStyle(p.onAccent.opacity(0.9))
                .environment(\.layoutDirection, .leftToRight)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.activeProfile?.name ?? "ضيف").font(MawjFont.heading(20)).foregroundStyle(p.onAccent)
                    Text("عضو منذ \(since)").font(MawjFont.body(11)).foregroundStyle(p.onAccent.opacity(0.75))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(hours) ساعة").font(MawjFont.body(14).weight(.bold)).foregroundStyle(p.onAccent)
                    Text("\(films) فيلم · \(episodes) حلقة").font(MawjFont.body(11)).foregroundStyle(p.onAccent.opacity(0.75))
                }
            }
        }
        .padding(22)
        .frame(maxWidth: 460, minHeight: 210, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: [p.accentLight, p.accent, p.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(.white.opacity(0.08)).frame(width: 260).offset(x: 140, y: -90)
                Circle().fill(.white.opacity(0.06)).frame(width: 180).offset(x: -150, y: 100)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .shadow(color: p.accent.opacity(0.35), radius: 20, y: 10)
        // «ميلان البطاقة»: a slight turn with the device.
        .rotation3DEffect(.degrees(store.feature(.passTilt) ? Double(tilt.x) * 0.5 : 0), axis: (x: 0, y: 1, z: 0))
        .rotation3DEffect(.degrees(store.feature(.passTilt) ? Double(-tilt.y) * 0.5 : 0), axis: (x: 1, y: 0, z: 0))
        .onAppear { if store.feature(.passTilt) { tilt.start() } }
        .onDisappear { if store.feature(.passTilt) { tilt.stop() } }
    }
}

/// «الأصوات والتوهج»: the sounds' level, the opening sound and how strong the glow is.
struct SoundGlowSettingsView: View {
    @Environment(Store.self) private var store
    @State private var volume = Double(MawjSounds.volume)
    @State private var glow = UserDefaults.standard.object(forKey: "settings.glowLevel") as? Int ?? 1

    var body: some View {
        Form {
            Section("الأصوات") {
                Toggle("أصوات التنقل", isOn: store.binding(.uiSounds))
                Toggle("بحر هادئ في الخلفية", isOn: store.binding(.ambientSea))
                Toggle("صوت الافتتاح", isOn: store.binding(.openingSound))
                VStack(alignment: .leading) {
                    Text("مستوى الأصوات: \(Int(volume * 100))٪")
                    Slider(value: $volume, in: 0...1, step: 0.05)
                }
                Button("تجربة") { MawjSounds.playOpening() }
            }
            Section {
                Picker("شدة التوهج", selection: $glow) { Text("بدون").tag(0); Text("خفيف").tag(1); Text("قوي").tag(2) }.pickerStyle(.segmented)
            } header: { Text("التوهج") } footer: { Text("الإضاءة حول الفيديو بألوان المشهد.") }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("الأصوات والتوهج")
        .onChange(of: volume) { MawjSounds.volume = Float(volume); UserDefaults.standard.set(Float(volume), forKey: "sounds.volume") }
        .onChange(of: glow) { UserDefaults.standard.set(glow, forKey: "settings.glowLevel") }
    }
}

struct ProfileCover: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.horizontalSizeClass) private var size
    @State private var index = UserDefaults.standard.integer(forKey: "profile.coverIndex")

    private var covers: [String] {
        var seen = Set<String>()
        return (store.progress.compactMap(\.meta.background) + store.library.compactMap(\.background) + store.lists.flatMap { $0.items.compactMap(\.background) })
            .filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(20).map { $0 }
    }

    var body: some View {
        let list = covers
        let cover = list.isEmpty ? nil : list[index % list.count]
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [p.accent.opacity(0.55), p.elevated], startPoint: .topLeading, endPoint: .bottomTrailing)
                if let cover { RemoteImage(url: cover) }
                LinearGradient(colors: [.clear, p.background.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(Color(badgeHex: account.activeProfile?.color ?? "") ?? p.accent)
                        if let u = account.activeProfile?.avatarUrl, !u.isEmpty { RemoteImage(url: u).clipShape(Circle()) }
                        else { Text(String((account.activeProfile?.name ?? "م").prefix(1))).font(MawjFont.title(28)).foregroundStyle(.white) }
                    }
                    .frame(width: 66, height: 66)
                    .overlay(Circle().stroke(p.accent, lineWidth: 2))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.activeProfile?.name ?? "ملفي").font(MawjFont.heading(24)).foregroundStyle(p.ink).lineLimit(1)
                        Text("\(store.history.filter { $0.season == 0 }.count) فيلم · \(store.history.filter { $0.season > 0 }.count) حلقة · \(store.history.reduce(0) { $0 + $1.minutes } / 60) ساعة")
                            .font(MawjFont.body(13)).foregroundStyle(p.muted)
                    }
                }
                .padding(16)
            }
            .aspectRatio(size == .regular ? 3.2 : 2.1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if list.count > 1 {
                    Text("يُضغط لتغيير الغلاف").font(MawjFont.body(11)).foregroundStyle(.white.opacity(0.8))
                        .padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.4), in: Capsule()).padding(12)
                }
            }
            .onTapGesture {
                guard list.count > 1 else { return }
                index = (index + 1) % list.count
                UserDefaults.standard.set(index, forKey: "profile.coverIndex")
            }
            let lists = store.lists.filter { !$0.items.isEmpty }
            if !lists.isEmpty {
                SectionTitle(text: "قوائمي")
                ForEach(lists) { l in
                    Button { model.push(.list(l.id)) } label: {
                        Text(l.name).font(MawjFont.body(14)).foregroundStyle(p.muted)
                    }
                    .frame(minHeight: 30)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(l.items.prefix(20)) { m in
                                Button { model.push(.detail(m)) } label: { PosterCard(meta: m, width: size == .regular ? 96 : 78) }.buttonStyle(PressStyle())
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
    }
}
