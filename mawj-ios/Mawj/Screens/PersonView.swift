import SwiftUI
import WebKit

/// «صفحة الممثل بتصميم موج»: a large photo, «اشتهر بـ», the actor extras, and every film and series
/// with sorting and a rating filter, films and series apart — as on the tablet.
struct PersonView: View {
    let person: TmdbPerson
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.horizontalSizeClass) private var size
    @State private var detail: TmdbPersonDetail?
    @State private var failed = false
    @State private var kind = "movie"
    @State private var sort = 0 // 0 popular, 1 newest, 2 rating
    @State private var goodOnly = false
    @State private var opening: Int?
    @State private var bioOpen = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                stage
                if let d = detail {
                    VStack(alignment: .leading, spacing: 24) {
                        if store.feature(.releaseReminders) { FollowPersonButton(id: d.id, name: d.name) }
                        if let bio = d.bio, !bio.isEmpty, store.feature(.arabicTranslate), MawjTranslate.needs(bio) {
                            ArabicText(text: bio, lines: 4)
                        } else if let bio = d.bio, !bio.isEmpty {
                            Text(bio).font(MawjFont.body(15)).foregroundStyle(p.ink.opacity(0.85)).lineSpacing(5)
                                .lineLimit(bioOpen ? nil : 4)
                                .onTapGesture { withAnimation { bioOpen.toggle() } }
                        }
                        if store.feature(.actorProgress) { progressCard(d) }
                        row("اشتهر بـ", knownFor(d))
                        if store.feature(.actorStartHere) { startHere(d) }
                        if store.feature(.actorMarathon) { marathon(d) }
                        if store.feature(.actorVoiceRoles) {
                            let voice = d.works.filter { d.voice.contains($0.id) }
                            if !voice.isEmpty { row("الأدوار الصوتية", voice) }
                        }
                        if store.feature(.actorPhotosYears) && d.photos.count > 1 { photos(d) }
                        ActorExtras(detail: d)
                        works(d)
                    }
                    .padding(.horizontal, 20)
                } else if failed {
                    ErrorState(message: "تعذّر جلب صفحة الممثل.") { Task { await load() } }.padding(20)
                } else {
                    MawjLoader().frame(maxWidth: .infinity).padding(40)
                }
            }
            .padding(.bottom, 40)
        }
        .ignoresSafeArea(edges: .top)
        .scrollIndicators(.hidden)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await load() }
    }

    private func load() async {
        failed = false
        detail = await Tmdb.person(person.id)
        failed = detail == nil
        if let d = detail, !d.works.contains(where: { $0.mediaType == "movie" }) { kind = "tv" }
    }

    // MARK: pieces

    private var stage: some View {
        let h: CGFloat = size == .regular ? 460 : MawjScreen.capped(520)
        return ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(hex: 0x1B2C3F), Color(hex: 0x3B2A24), Color(hex: 0x14202D)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let u = detail?.bigPhoto ?? person.photo { RemoteImage(url: u) }
            LinearGradient(stops: [.init(color: p.background.opacity(0.1), location: 0), .init(color: p.background.opacity(0.35), location: 0.45),
                                   .init(color: p.background.opacity(0.92), location: 0.82), .init(color: p.background, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 8) {
                if let dep = detail?.department { Text(department(dep)).font(MawjFont.body(14)).foregroundStyle(p.accent) }
                Text(detail?.name ?? person.name).font(MawjFont.title(40)).foregroundStyle(p.ink).multilineTextAlignment(.center)
                let facts = [detail?.birthday.map { String($0.prefix(4)) }, detail?.place].compactMap { $0 }
                if !facts.isEmpty { Text(facts.joined(separator: " · ")).font(MawjFont.body(13)).foregroundStyle(p.muted) }
            }
            .padding(.horizontal, 24).padding(.bottom, 30)
        }
        .frame(height: h)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private func department(_ d: String) -> String {
        switch d {
        case "Acting": "تمثيل"
        case "Directing": "إخراج"
        case "Writing": "كتابة"
        case "Production": "إنتاج"
        default: d
        }
    }

    private func knownFor(_ d: TmdbPersonDetail) -> [TmdbTitle] {
        Array(d.works.sorted { (d.popularity[$0.id] ?? 0) > (d.popularity[$1.id] ?? 0) }.prefix(12))
    }

    private func seen(_ t: TmdbTitle) -> Bool {
        let n = t.name.lowercased()
        return store.history.contains { $0.name.lowercased() == n } || store.progress.contains { $0.meta.name.lowercased() == n }
    }

    private func progressCard(_ d: TmdbPersonDetail) -> some View {
        let total = d.works.count
        let done = d.works.filter(seen).count
        let f = total == 0 ? 0 : Double(done) / Double(total)
        return HStack(spacing: 16) {
            ZStack {
                Circle().stroke(p.ink.opacity(0.12), lineWidth: 6)
                Circle().trim(from: 0, to: f).stroke(p.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(done)").font(MawjFont.title(20)).foregroundStyle(p.ink)
            }
            .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text("تمت مشاهدة \(done) من \(total)").font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.ink)
                Text("من أعماله في موج").font(MawjFont.body(12)).foregroundStyle(p.muted)
            }
            Spacer()
        }
        .padding(16)
        .background(Color(hex: 0x0D1620), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent.opacity(0.16), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func startHere(_ d: TmdbPersonDetail) -> some View {
        let unseen = d.works.filter { !seen($0) && ($0.score ?? 0) > 0 }
        let top = unseen.max { ($0.score ?? 0) < ($1.score ?? 0) }
        let famous = unseen.filter { $0.id != top?.id }.max { (d.popularity[$0.id] ?? 0) < (d.popularity[$1.id] ?? 0) }
        let gem = unseen.filter { $0.id != top?.id && $0.id != famous?.id && ($0.score ?? 0) >= 7 }
            .min { (d.popularity[$0.id] ?? 0) < (d.popularity[$1.id] ?? 0) }
        let picks: [(String, TmdbTitle)] = [("الأعلى تقييماً", top), ("الأشهر", famous), ("جوهرة مخفية", gem)].compactMap { l, t in t.map { (l, $0) } }
        return Group {
            if !picks.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "من أين أبدأ؟")
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(picks, id: \.1.id) { label, t in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(label).font(MawjFont.body(12)).foregroundStyle(p.accent)
                                poster(t, width: size == .regular ? 160 : 104)
                            }
                        }
                    }
                }
            }
        }
    }

    private func marathon(_ d: TmdbPersonDetail) -> some View {
        let list = d.works.filter { !seen($0) && ($0.score ?? 0) >= 7 }.sorted { ($0.year ?? "") < ($1.year ?? "") }.prefix(10)
        return Group {
            if list.count >= 2 {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SectionTitle(text: "ماراثون الممثل")
                        Spacer()
                        Button("إضافة الكل") { Task { await addAll(Array(list)) } }
                            .font(MawjFont.body(13)).foregroundStyle(p.accent).frame(minHeight: 44)
                    }
                    rowContent(Array(list))
                }
            }
        }
    }

    private func addAll(_ list: [TmdbTitle]) async {
        var added = 0
        for t in list {
            guard let imdb = await Tmdb.imdbId(t) else { continue }
            let m = MetaPreview(id: imdb, type: t.mediaType == "tv" ? "series" : "movie", name: t.name, poster: t.poster, background: t.backdrop, year: t.year)
            if !store.inLibrary(imdb) { store.toggleLibrary(m); added += 1 }
        }
        model.show(added > 0 ? "أُضيف \(added) إلى القائمة." : "الأعمال في القائمة مسبقاً.")
    }

    private func photos(_ d: TmdbPersonDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "صوره عبر السنين")
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(d.photos, id: \.self) { u in
                        RemoteImage(url: u).frame(width: 110, height: 165).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func works(_ d: TmdbPersonDetail) -> some View {
        var list = d.works.filter { $0.mediaType == kind }
        if goodOnly { list = list.filter { ($0.score ?? 0) >= 7 } }
        switch sort {
        case 1: list.sort { ($0.year ?? "") > ($1.year ?? "") }
        case 2: list.sort { ($0.score ?? 0) > ($1.score ?? 0) }
        default: list.sort { (d.popularity[$0.id] ?? 0) > (d.popularity[$1.id] ?? 0) }
        }
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(text: "الأعمال")
            Picker("النوع", selection: $kind) {
                Text("أفلام").tag("movie")
                Text("مسلسلات").tag("tv")
            }
            .pickerStyle(.segmented)
            HStack(spacing: 8) {
                FlowChips(items: ["الأشهر", "الأحدث", "الأعلى تقييماً"]) { sort = ["الأشهر", "الأحدث", "الأعلى تقييماً"].firstIndex(of: $0) ?? 0 }
                Spacer()
                Toggle("٧ فأعلى", isOn: $goodOnly).toggleStyle(.button).tint(p.accent).font(MawjFont.body(13))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: size == .regular ? 150 : 104), spacing: 14)], spacing: 18) {
                ForEach(list) { t in poster(t, width: size == .regular ? 150 : 104) }
            }
        }
    }

    private func row(_ title: String, _ items: [TmdbTitle]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: title)
            rowContent(items)
        }
    }

    private func rowContent(_ items: [TmdbTitle]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 14) {
                ForEach(items) { t in poster(t, width: size == .regular ? 150 : 108) }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func poster(_ t: TmdbTitle, width: CGFloat) -> some View {
        Button { Task { await open(t) } } label: {
            ZStack {
                PosterCard(meta: MetaPreview(id: "tmdb:\(t.id)", type: t.mediaType == "tv" ? "series" : "movie", name: t.name, poster: t.poster, year: t.year), width: width)
                if opening == t.id { MawjLoader() }
            }
        }
        .buttonStyle(PressStyle())
    }

    private func open(_ t: TmdbTitle) async {
        opening = t.id
        defer { opening = nil }
        guard let imdb = await Tmdb.imdbId(t) else { model.show("تعذّر فتح هذا العمل."); return }
        model.push(.detail(MetaPreview(id: imdb, type: t.mediaType == "tv" ? "series" : "movie", name: t.name, poster: t.poster, background: t.backdrop, year: t.year)))
    }
}

/// «ملاحظاتي» and «شاهدته خارج موج» on the title page.
struct TitleNotes: View {
    let meta: MetaPreview
    let minutes: Int?
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var editing = false
    @State private var draft = ""
    @State private var logging = false
    @State private var date = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if store.feature(.personalNotes) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("ملاحظاتي").font(MawjFont.title(20)).foregroundStyle(p.ink)
                        Spacer()
                        Button(store.notes[meta.id] == nil ? "إضافة" : "تعديل") { draft = store.notes[meta.id] ?? ""; editing = true }
                            .font(MawjFont.body(13)).foregroundStyle(p.accent).frame(minHeight: 44)
                    }
                    if let n = store.notes[meta.id] {
                        Text(n).font(MawjFont.body(14)).foregroundStyle(p.ink.opacity(0.85)).frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text("ملاحظة خاصة لا يراها غيرك.").font(MawjFont.body(13)).foregroundStyle(p.muted)
                    }
                }
                .padding(16)
                .background(Color(hex: 0x0D1620), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent.opacity(0.16), lineWidth: 1))
            }
            if store.feature(.watchedOutside) {
                Button { logging = true } label: {
                    Label("شاهدته خارج موج", systemImage: "ticket").font(MawjFont.body(14)).foregroundStyle(p.ink)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(Color(hex: 0x0D1620), in: Capsule())
                        .overlay(Capsule().stroke(p.accent.opacity(0.16), lineWidth: 1))
                }
                .buttonStyle(PressStyle())
            }
        }
        .sheet(isPresented: $editing) {
            NavigationStack {
                TextEditor(text: $draft).padding().scrollContentBackground(.hidden)
                    .navigationTitle("ملاحظاتي").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("حفظ") {
                                let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                                store.notes[meta.id] = t.isEmpty ? nil : t
                                editing = false
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { editing = false } }
                    }
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $logging) {
            NavigationStack {
                Form {
                    DatePicker("تاريخ المشاهدة", selection: $date, in: ...Date(), displayedComponents: .date)
                }
                .navigationTitle("شاهدته خارج موج").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("تسجيل") {
                            store.history.append(WatchLog(meta: meta, videoId: meta.id + ":outside", season: 0, episode: 0, minutes: minutes ?? 0, date: date))
                            logging = false
                            model.show("سُجّلت المشاهدة.")
                        }
                    }
                    ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { logging = false } }
                }
            }
            .presentationDetents([.medium])
        }
    }
}

/// «إعلان الواجهة»: the title's YouTube trailer, muted and looping behind the stage (the tablet
/// resolves the stream and plays it in its own player; iOS uses YouTube's embedded player).
struct StageTrailer: UIViewRepresentable {
    let key: String
    /// «الإعلان كاملاً دون قص»: the whole picture, not cropped to fill the stage.
    var fit = false

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        let v = WKWebView(frame: .zero, configuration: c)
        v.isOpaque = false
        v.backgroundColor = .clear
        v.scrollView.isScrollEnabled = false
        v.isUserInteractionEnabled = false
        load(v)
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {
        if context.coordinator.key != key || context.coordinator.fit != fit { load(v) }
        context.coordinator.key = key
        context.coordinator.fit = fit
    }

    func makeCoordinator() -> Box { Box(key: key, fit: fit) }
    final class Box { var key: String; var fit: Bool; init(key: String, fit: Bool) { self.key = key; self.fit = fit } }

    private func load(_ v: WKWebView) {
        let html = """
        <html><head><meta name="viewport" content="width=device-width,initial-scale=1"><style>html,body{margin:0;background:transparent;overflow:hidden}
        \(fit ? ".f{position:absolute;top:50%;left:50%;width:100vw;height:56.25vw;max-height:100vh;max-width:177.78vh;transform:translate(-50%,-50%)}" : ".f{position:absolute;top:50%;left:50%;width:177.78vh;height:100vh;min-width:100vw;min-height:56.25vw;transform:translate(-50%,-50%)}")</style></head>
        <body><iframe class="f" src="https://www.youtube-nocookie.com/embed/\(key)?autoplay=1&mute=1&controls=0&loop=1&playlist=\(key)&playsinline=1&modestbranding=1&rel=0&iv_load_policy=3"
        frameborder="0" allow="autoplay; encrypted-media"></iframe></body></html>
        """
        v.loadHTMLString(html, baseURL: URL(string: "https://www.youtube-nocookie.com"))
    }
}
