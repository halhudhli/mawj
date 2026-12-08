import SwiftUI
import UserNotifications

/// The tablet's actor extras on the person page: أفضل المتعاونين، قارن ممثلين، الدرجات الست، من أي عمل
/// هذه اللقطة؟، مسيرته حول العالم، حقائق سريعة، تذكير بعيد ميلاده — each behind its switch.
struct ActorExtras: View {
    let detail: TmdbPersonDetail
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var collaborators: [(TmdbPerson, Int)] = []
    @State private var countries: [(String, Int)] = []
    @State private var comparing = false
    @State private var degrees = false
    @State private var quiz = false
    @State private var facts: CompanionAnswer?
    @State private var birthdayOn = false

    private var top: [TmdbTitle] {
        Array(detail.works.sorted { (detail.popularity[$0.id] ?? 0) > (detail.popularity[$1.id] ?? 0) }.prefix(14))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if store.feature(.personPage) && !collaborators.isEmpty { collaboratorsRow }
            tools
            if store.feature(.actorWorldMap) && !countries.isEmpty { worldMap }
        }
        .task(id: detail.id) {
            birthdayOn = UserDefaults.standard.bool(forKey: "bday:\(detail.id)")
            if store.feature(.personPage) { await loadCollaborators() }
            if store.feature(.actorWorldMap) { await loadCountries() }
        }
        .sheet(isPresented: $comparing) { ActorCompareSheet(a: detail).environment(\.mawj, p).presentationDetents([.large]) }
        .sheet(isPresented: $degrees) { SixDegreesSheet(from: detail).environment(\.mawj, p).presentationDetents([.large]) }
        .sheet(isPresented: $quiz) { StillQuizSheet(detail: detail).environment(\.mawj, p).presentationDetents([.large]) }
        .sheet(item: $facts) { a in
            CompanionAnswerSheet(answer: a, voice: store.feature(.companionVoice)).environment(\.mawj, p)
                .presentationDetents([.medium, .large]).presentationBackground(Color(hex: 0x0B1520))
        }
    }

    // MARK: أفضل المتعاونين

    private func loadCollaborators() async {
        var count: [Int: (TmdbPerson, Int)] = [:]
        await withTaskGroup(of: [TmdbPerson].self) { g in
            for t in top.prefix(12) { g.addTask { await Tmdb.cast(t, limit: 10) } }
            for await list in g {
                for c in list where c.id != detail.id {
                    count[c.id] = (count[c.id]?.0 ?? c, (count[c.id]?.1 ?? 0) + 1)
                }
            }
        }
        collaborators = Array(count.values.filter { $0.1 >= 2 }.sorted { $0.1 > $1.1 }.prefix(10))
    }

    private var collaboratorsRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "أفضل المتعاونين")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(collaborators, id: \.0.id) { c, n in
                        Button { model.push(.person(c)) } label: {
                            VStack(spacing: 6) {
                                RemoteImage(url: c.photo).frame(width: 76, height: 76).clipShape(Circle())
                                    .overlay(Circle().strokeBorder(p.accent.opacity(0.3)))
                                Text(c.name).font(MawjFont.body(12)).foregroundStyle(p.ink).lineLimit(2).multilineTextAlignment(.center)
                                Text("\(n) أعمال معاً").font(MawjFont.body(11)).foregroundStyle(p.accent)
                            }
                            .frame(width: 92)
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: tools

    private var tools: some View {
        let items: [(Feature, String, String, () -> Void)] = [
            (.actorCompare, "قارن ممثلين", "person.2", { comparing = true }),
            (.actorSixDegrees, "الدرجات الست", "point.3.connected.trianglepath.dotted", { degrees = true }),
            (.actorStillQuiz, "من أي عمل هذه اللقطة؟", "photo.on.rectangle", { quiz = true }),
            (.actorFacts, "حقائق سريعة", "lightbulb", {
                facts = CompanionAnswer(title: "حقائق عن \(detail.name)",
                    prompt: "اذكر بالعربية الفصحى ثماني حقائق موثوقة وقصيرة عن مسيرة \(detail.name) (\(detail.department ?? "")): البدايات والجوائز والأرقام والأدوار المؤثرة، بنقاط قصيرة.")
            }),
        ].filter { store.feature($0.0) && ($0.0 != .actorFacts || Gemini.available) }
        return VStack(alignment: .leading, spacing: 10) {
            if !items.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(items, id: \.1) { item in
                            Button(action: item.3) {
                                Label(item.1, systemImage: item.2).font(MawjFont.body(13)).foregroundStyle(p.ink)
                                    .padding(.horizontal, 14).frame(minHeight: 42)
                                    .background(Color(hex: 0x0D1620), in: Capsule())
                                    .overlay(Capsule().stroke(p.accent.opacity(0.22), lineWidth: 1))
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if store.feature(.actorBirthday), let b = detail.birthday, b.count >= 10 {
                Toggle(isOn: Binding(get: { birthdayOn }, set: { on in Task { await setBirthday(on, b) } })) {
                    Label("تذكير بعيد ميلاده (\(String(b.suffix(5))))", systemImage: "gift").font(MawjFont.body(14)).foregroundStyle(p.ink)
                }
                .tint(p.accent)
            }
        }
    }

    /// «تذكير بعيد ميلاد الممثل»: a yearly notification on the day, with one of his works.
    private func setBirthday(_ on: Bool, _ date: String) async {
        let id = "bday:\(detail.id)"
        let center = UNUserNotificationCenter.current()
        if on {
            guard await MawjAlerts.requestAuth() else { model.show("يلزم السماح بالتنبيهات من إعدادات الجهاز."); return }
            let parts = date.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return }
            var when = DateComponents()
            when.month = parts[1]; when.day = parts[2]; when.hour = 10
            let c = UNMutableNotificationContent()
            c.title = "عيد ميلاد \(detail.name) 🎂"
            c.body = top.first.map { "اقتراح لليوم: «\($0.name)»." } ?? "يوم مناسب لمشاهدة أحد أعماله."
            try? await center.add(UNNotificationRequest(identifier: id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
        } else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
        }
        UserDefaults.standard.set(on, forKey: id)
        birthdayOn = on
    }

    // MARK: مسيرته حول العالم

    private func loadCountries() async {
        var count: [String: Int] = [:]
        await withTaskGroup(of: [String].self) { g in
            for t in top.prefix(14) { g.addTask { await Tmdb.countries(t) } }
            for await list in g { for c in Set(list) { count[c, default: 0] += 1 } }
        }
        countries = count.sorted { $0.value > $1.value }.prefix(8).map { ($0.key, $0.value) }
    }

    private var worldMap: some View {
        let most = countries.first?.1 ?? 1
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "مسيرته حول العالم")
            ForEach(countries, id: \.0) { code, n in
                HStack(spacing: 10) {
                    Text(Self.flag(code)).font(.system(size: 22))
                    Text(Locale(identifier: "ar").localizedString(forRegionCode: code) ?? code).font(MawjFont.body(14)).foregroundStyle(p.ink)
                        .frame(width: 120, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(p.accent.opacity(0.8)).frame(width: max(8, g.size.width * CGFloat(n) / CGFloat(most)))
                    }
                    .frame(height: 8)
                    Text("\(n)").font(MawjFont.body(12)).foregroundStyle(p.muted)
                }
            }
        }
    }

    static func flag(_ code: String) -> String {
        code.uppercased().unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) }.map { String($0) }.joined()
    }
}

/// «قارن ممثلين»: works, average rating, career years, and the titles they share.
struct ActorCompareSheet: View {
    let a: TmdbPersonDetail
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var found: [TmdbPerson] = []
    @State private var b: TmdbPersonDetail?

    var body: some View {
        NavigationStack {
            List {
                if b == nil {
                    TextField("اسم الممثل الآخر", text: $query).submitLabel(.search).onSubmit { Task { found = await Tmdb.searchPeople(query) } }
                    ForEach(found) { x in Button(x.name) { Task { b = await Tmdb.person(x.id) } } }
                }
                if let b {
                    Section {
                        compareRow("عدد الأعمال", "\(a.works.count)", "\(b.works.count)")
                        compareRow("متوسط التقييم", avg(a), avg(b))
                        compareRow("سنوات المسيرة", years(a), years(b))
                    } header: {
                        HStack { Text(a.name); Spacer(); Text(b.name) }
                    }
                    let shared = a.works.filter { w in b.works.contains { $0.id == w.id && $0.mediaType == w.mediaType } }
                    Section("أعمال جمعتهما (\(shared.count))") {
                        ForEach(shared) { t in Text("\(t.name)\(t.year.map { " · \($0)" } ?? "")") }
                        if shared.isEmpty { Text("لا توجد أعمال مشتركة.").foregroundStyle(p.muted) }
                    }
                    Button("مقارنة بممثل آخر") { self.b = nil; found = [] }
                }
            }
            .navigationTitle("قارن ممثلين")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        }
    }

    private func compareRow(_ label: String, _ x: String, _ y: String) -> some View {
        HStack {
            Text(x).font(MawjFont.body(16).weight(.bold)).foregroundStyle(p.accent).frame(width: 80, alignment: .leading)
            Spacer()
            Text(label).font(MawjFont.body(13)).foregroundStyle(p.muted)
            Spacer()
            Text(y).font(MawjFont.body(16).weight(.bold)).foregroundStyle(p.accent).frame(width: 80, alignment: .trailing)
        }
    }

    private func avg(_ d: TmdbPersonDetail) -> String {
        let s = d.works.compactMap(\.score).filter { $0 > 0 }
        return s.isEmpty ? "—" : String(format: "%.1f", s.reduce(0, +) / Double(s.count))
    }

    private func years(_ d: TmdbPersonDetail) -> String {
        let ys = d.works.compactMap { $0.year.flatMap(Int.init) }
        guard let lo = ys.min(), let hi = ys.max() else { return "—" }
        return "\(hi - lo + 1)"
    }
}

/// «لعبة الدرجات الست»: the shortest path between two actors through shared titles (up to three steps).
struct SixDegreesSheet: View {
    let from: TmdbPersonDetail
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var found: [TmdbPerson] = []
    @State private var searching = false
    @State private var path: [String]?

    var body: some View {
        NavigationStack {
            List {
                TextField("الممثل الآخر", text: $query).submitLabel(.search).onSubmit { Task { found = await Tmdb.searchPeople(query) } }
                ForEach(found) { x in Button(x.name) { Task { await link(to: x) } } }
                if searching { HStack { MawjLoader(); Text("يُبحث عن أقصر طريق…").foregroundStyle(p.muted) } }
                if let path {
                    Section("الطريق") {
                        if path.isEmpty { Text("لم يُعثر على طريق خلال ثلاث خطوات.").foregroundStyle(p.muted) }
                        ForEach(Array(path.enumerated()), id: \.offset) { i, step in
                            Text(step).font(i % 2 == 0 ? MawjFont.body(16).weight(.bold) : MawjFont.body(13)).foregroundStyle(i % 2 == 0 ? p.ink : p.accent)
                        }
                    }
                }
            }
            .navigationTitle("الدرجات الست")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        }
    }

    private func top(_ d: TmdbPersonDetail, _ n: Int) -> [TmdbTitle] {
        Array(d.works.sorted { (d.popularity[$0.id] ?? 0) > (d.popularity[$1.id] ?? 0) }.prefix(n))
    }

    private func link(to target: TmdbPerson) async {
        searching = true
        path = nil
        defer { searching = false }
        // One step: a title they share.
        for t in top(from, 14) {
            let cast = await Tmdb.cast(t, limit: 15)
            if cast.contains(where: { $0.id == target.id }) { path = [from.name, "«\(t.name)»", target.name]; return }
        }
        // Two steps: through a co-star.
        guard let goal = await Tmdb.person(target.id) else { path = []; return }
        let goalWorks = Set(goal.works.map { "\($0.mediaType):\($0.id)" })
        for t in top(from, 10) {
            for c in await Tmdb.cast(t, limit: 10) where c.id != from.id {
                guard let mid = await Tmdb.person(c.id) else { continue }
                if let shared = mid.works.first(where: { goalWorks.contains("\($0.mediaType):\($0.id)") }) {
                    path = [from.name, "«\(t.name)»", c.name, "«\(shared.name)»", target.name]
                    return
                }
            }
        }
        path = []
    }
}

/// «من أي عمل هذه اللقطة؟»: a still from one of the actor's titles and three names to pick from.
struct StillQuizSheet: View {
    let detail: TmdbPersonDetail
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var still: String?
    @State private var answer: TmdbTitle?
    @State private var options: [TmdbTitle] = []
    @State private var picked: Int?
    @State private var score = 0
    @State private var rounds = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text("النقاط: \(score) من \(rounds)").font(MawjFont.body(14)).foregroundStyle(p.muted)
                ZStack {
                    p.elevated
                    if let still { RemoteImage(url: still) } else { MawjLoader() }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                ForEach(options) { o in
                    Button {
                        guard picked == nil else { return }
                        picked = o.id
                        rounds += 1
                        if o.id == answer?.id { score += 1 }
                    } label: {
                        Text(o.name).font(MawjFont.body(16).weight(.semibold)).foregroundStyle(p.ink)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(color(o), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                }
                if picked != nil { GoldButton(title: "التالية", symbol: "arrow.left") { Task { await next() } } }
                Spacer()
            }
            .padding(20)
            .navigationTitle("من أي عمل هذه اللقطة؟")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .task { await next() }
        }
    }

    private func color(_ o: TmdbTitle) -> Color {
        guard let picked else { return p.elevated }
        if o.id == answer?.id { return .green.opacity(0.35) }
        return o.id == picked ? .red.opacity(0.35) : p.elevated
    }

    private func next() async {
        picked = nil
        still = nil
        let pool = detail.works.filter { $0.backdrop != nil }.shuffled()
        guard let a = pool.first else { return }
        let imgs = await Tmdb.images(tmdbId: a.id, kind: a.mediaType == "tv" ? "tv" : "movie")
        answer = a
        still = imgs.backdrops.randomElement() ?? a.backdrop
        options = ([a] + pool.dropFirst().prefix(2)).shuffled()
    }
}
