import SwiftUI
import UniformTypeIdentifiers

// MARK: - «الجزر» on the home page

/// «الجزر»: every collection in one section, as on the tablet. The collections are chips; the chosen
/// one shows its folders as island cards (cover art faint behind the name) joined by dashed sea routes.
struct MawjIslands: View {
    let collections: [MawjCollection]
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var chosen: String?

    var body: some View {
        let current = collections.first { $0.id == chosen } ?? collections.first
        let chart = store.feature(.islandsChart)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("الجزر").font(MawjFont.title(26)).foregroundStyle(p.ink)
                Spacer()
                if chart { MawjCompassRose(size: 44) }
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(collections) { c in
                        let on = c.id == current?.id
                        Button { chosen = c.id; Haptic.tap(store) } label: {
                            Text(c.title).font(MawjFont.body(14))
                                .foregroundStyle(on ? Color(hex: 0x070D14) : p.ink.opacity(0.8))
                                .padding(.horizontal, 18).frame(minHeight: 44)
                                .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(Color.clear), in: Capsule())
                                .overlay(Capsule().strokeBorder(on ? .clear : Color.white.opacity(0.18), lineWidth: 1))
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            if let current {
                ScrollView(.horizontal) {
                    HStack(spacing: chart ? 22 : 14) {
                        ForEach(current.folders) { f in
                            Button { model.push(.folder(current.id, f.id)) } label: { island(f, chart: chart) }
                                .buttonStyle(PressStyle())
                                .accessibilityLabel(f.label)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 6)
                    .background {
                        if chart {
                            TimelineView(.animation(paused: reduce)) { ctx in
                                let phase = reduce ? 0 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                                SeaRoutes(phase: phase).stroke(p.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 9], dashPhase: -phase * 14))
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func island(_ f: MawjFolder, chart: Bool) -> some View {
        let seed: Int = f.id.unicodeScalars.reduce(7) { acc, u in (acc &* 31) &+ Int(u.value) }
        let shape: AnyShape = chart ? AnyShape(IslandShape(seed: seed)) : AnyShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        return ZStack(alignment: chart ? .center : .bottomLeading) {
            p.elevated
            if let cover = f.coverImageUrl, !cover.isEmpty { RemoteImage(url: cover).opacity(0.45) }
            LinearGradient(colors: [.clear, Color(hex: 0x070D14).opacity(0.9)], startPoint: .top, endPoint: .bottom)
            Text(f.label).font(MawjFont.title(19)).foregroundStyle(Color(hex: 0xF6F1E4)).lineLimit(2)
                .multilineTextAlignment(chart ? .center : .leading)
                .padding(14)
        }
        .frame(width: chart ? 214 : 200, height: chart ? 124 : 104)
        .clipShape(shape)
        .overlay(shape.stroke(p.accent.opacity(chart ? 0.55 : 0.2), lineWidth: chart ? 1.5 : 1))
    }
}

/// An island outline of its own shape (the same each time for a folder).
struct IslandShape: Shape {
    let seed: Int

    func path(in r: CGRect) -> Path {
        var rng = SeededRandom(seed: UInt64(bitPattern: Int64(seed)))
        let n = 11
        let cx = r.midX, cy = r.midY
        var pts: [CGPoint] = []
        for i in 0..<n {
            let a: Double = Double(i) / Double(n) * 2 * Double.pi
            let k: Double = 0.84 + rng.next() * 0.16
            let x: CGFloat = cx + CGFloat(cos(a) * k) * r.width / 2
            let y: CGFloat = cy + CGFloat(sin(a) * k) * r.height / 2
            pts.append(CGPoint(x: x, y: y))
        }
        var p = Path()
        let mid = { (a: CGPoint, b: CGPoint) in CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        p.move(to: mid(pts[n - 1], pts[0]))
        for i in 0..<n { p.addQuadCurve(to: mid(pts[i], pts[(i + 1) % n]), control: pts[i]) }
        p.closeSubpath()
        return p
    }
}

struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> Double {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return Double(state % 10_000) / 10_000
    }
}

/// The dashed routes between the islands.
struct SeaRoutes: Shape {
    var phase: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        let y = r.height * 0.5
        p.move(to: CGPoint(x: 0, y: y))
        p.addCurve(to: CGPoint(x: r.width * 0.75, y: y), control1: CGPoint(x: r.width * 0.25, y: y - r.height * 0.35),
                   control2: CGPoint(x: r.width * 0.5, y: y + r.height * 0.35))
        p.addCurve(to: CGPoint(x: r.width, y: y - r.height * 0.1), control1: CGPoint(x: r.width * 0.85, y: y - r.height * 0.2),
                   control2: CGPoint(x: r.width * 0.95, y: y))
        return p
    }
}

/// A compass rose that sways a little.
struct MawjCompassRose: View {
    var size: CGFloat = 44
    @Environment(\.mawj) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        TimelineView(.animation(paused: reduce)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let sway = reduce ? 0 : sin(t * 2 * .pi / 4.4) * 6
            Canvas { c, s in
                let r = min(s.width, s.height) / 2
                let center = CGPoint(x: s.width / 2, y: s.height / 2)
                c.stroke(Path(ellipseIn: CGRect(x: center.x - r + 1, y: center.y - r + 1, width: r * 2 - 2, height: r * 2 - 2)),
                         with: .color(p.accent.opacity(0.5)), lineWidth: 1)
                for i in 0..<8 {
                    let a = Double(i) * .pi / 4 - .pi / 2
                    let long = i % 2 == 0
                    let tip = CGPoint(x: center.x + cos(a) * r * (long ? 0.92 : 0.55), y: center.y + sin(a) * r * (long ? 0.92 : 0.55))
                    let l = CGPoint(x: center.x + cos(a - .pi / 2) * r * 0.12, y: center.y + sin(a - .pi / 2) * r * 0.12)
                    let rr = CGPoint(x: center.x + cos(a + .pi / 2) * r * 0.12, y: center.y + sin(a + .pi / 2) * r * 0.12)
                    var path = Path()
                    path.move(to: l); path.addLine(to: tip); path.addLine(to: rr); path.addLine(to: center); path.closeSubpath()
                    c.fill(path, with: .color(long ? p.accent : p.accent.opacity(0.5)))
                }
            }
            .rotationEffect(.degrees(sway))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - A folder's page

struct FolderView: View {
    let collectionId: String
    let folderId: String
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var tab = 0
    @State private var items: [MetaPreview] = []
    @State private var page = 0
    @State private var loading = false
    @State private var finished = false
    @State private var addons: [Addon] = []
    @State private var opening: String?

    private var collection: MawjCollection? { store.collections.first { $0.id == collectionId } }
    private var folder: MawjFolder? { collection?.folders.first { $0.id == folderId } }

    /// The tabs: «الكل» first when the collection shows it and the folder has several sources.
    private var tabs: [(String, [CollectionSource])] {
        guard let folder else { return [] }
        var t = folder.sources.map { ($0.displayName, [$0]) }
        if folder.sources.count > 1 && (collection?.showAllTab ?? true) { t.insert(("الكل", folder.sources), at: 0) }
        return t
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if tabs.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(Array(tabs.enumerated()), id: \.offset) { i, t in
                                Button { tab = i } label: {
                                    Text(t.0).font(MawjFont.body(13)).foregroundStyle(i == tab ? p.onAccent : p.ink)
                                        .padding(.horizontal, 14).frame(minHeight: 44)
                                        .background(i == tab ? AnyShapeStyle(p.accent) : AnyShapeStyle(p.elevated), in: Capsule())
                                }
                                .buttonStyle(PressStyle())
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
                if items.isEmpty && finished {
                    EmptyState(symbol: "folder", title: "المجلد فارغ", detail: "لم تُرجع مصادر هذا المجلد أعمالاً، أو أن الإضافة غير مثبتة.")
                }
                let wide = folder?.tileShape == "landscape" || folder?.tileShape == "wide"
                LazyVGrid(columns: [GridItem(.adaptive(minimum: wide ? 200 : 108), spacing: 14)], spacing: 18) {
                    ForEach(items) { m in
                        Button { Task { await open(m) } } label: {
                            ZStack {
                                if wide { WideCard(meta: m) } else { PosterCard(meta: m, width: 108) }
                                if opening == m.id { MawjLoader() }
                            }
                        }
                        .buttonStyle(PressStyle())
                        .onAppear { if m.id == items.last?.id { Task { await more() } } }
                    }
                }
                if loading { MawjLoader().frame(maxWidth: .infinity).padding() }
            }
            .padding(20)
        }
        .navigationTitle(folder?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { addons = await Addons.installed(store.activeAddonUrls) }
        .task(id: "\(tab)|\(addons.count)") { items = []; page = 0; finished = false; await more() }
    }

    private var header: some View {
        HStack(spacing: 14) {
            if let cover = folder?.coverImageUrl, !cover.isEmpty {
                RemoteImage(url: cover).frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else if let e = folder?.coverEmoji, !e.isEmpty {
                Text(e).font(.system(size: 40)).frame(width: 72, height: 72).background(p.elevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(folder?.title ?? "").font(MawjFont.title(28)).foregroundStyle(p.ink).lineLimit(2)
                if let c = collection { Text(c.title).font(MawjFont.body(13)).foregroundStyle(p.accent) }
            }
        }
    }

    private func more() async {
        guard !loading, !finished else { return }
        guard tab < tabs.count else { finished = true; return }
        let sources = tabs[tab].1
        // Addon sources wait for the installed addons (the task runs again when they arrive).
        if addons.isEmpty && !sources.allSatisfy(\.isTmdb) { return }
        loading = true
        defer { loading = false }
        let next = page + 1
        var got: [MetaPreview] = []
        if sources.count == 1 {
            got = await CollectionResolver.titles(sources[0], addons: addons, page: next, skip: items.count)
        } else {
            // «الكل»: the first page of every source, side by side.
            for s in sources { got += await CollectionResolver.titles(s, addons: addons, page: 1, skip: 0) }
            finished = true
        }
        page = next
        let known = Set(items.map(\.id))
        let fresh = got.filter { !known.contains($0.id) }
        if fresh.isEmpty || next >= 15 { finished = true }
        items += fresh
    }

    private func open(_ m: MetaPreview) async {
        if let t = CollectionResolver.tmdbTitle(m) {
            opening = m.id
            defer { opening = nil }
            await openTmdb(t, model: model)
        } else {
            model.push(.detail(m))
        }
    }
}

/// A wide card for landscape folders.
struct WideCard: View {
    let meta: MetaPreview
    @Environment(\.mawj) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RemoteImage(url: meta.background ?? meta.poster)
                .frame(height: 118).frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(p.line, lineWidth: 0.6))
            Text(meta.name).font(MawjFont.body(13)).foregroundStyle(p.ink).lineLimit(1)
        }
    }
}

// MARK: - Editing collections (Settings → المجموعات)

struct CollectionsEditorView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var naming = false
    @State private var name = ""
    @State private var importing = false
    @State private var exportURL: URL?

    var body: some View {
        List {
            Section {
                ForEach(store.collections) { c in
                    Button { model.push(.collectionEdit(c.id)) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.title).font(MawjFont.body(16)).foregroundStyle(p.ink)
                                Text("\(c.folders.count) مجلد").font(MawjFont.body(12)).foregroundStyle(p.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.left").foregroundStyle(p.muted)
                        }
                        .frame(minHeight: 44)
                    }
                }
                .onDelete { idx in var l = store.collections; l.remove(atOffsets: idx); store.saveCollections(l) }
                .onMove { from, to in var l = store.collections; l.move(fromOffsets: from, toOffset: to); store.saveCollections(l) }
                Button { name = ""; naming = true } label: { Label("مجموعة جديدة", systemImage: "plus") }
            } footer: {
                Text("تظهر المجموعات في الرئيسية ضمن «الجزر»، وكل مجلد يجمع قوائم من الإضافات أو من TMDB. تُزامن مع حساب نوفيو عند تسجيل الدخول.")
            }
            Section("ملف المجموعات") {
                Button { importing = true } label: { Label("استيراد ملف مجموعات", systemImage: "square.and.arrow.down") }
                if let data = store.exportCollectionsJSON(), !store.collections.isEmpty {
                    ShareLink(item: CollectionsFile(data: data), preview: SharePreview("مجموعات موج")) {
                        Label("تصدير المجموعات", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("المجموعات")
        .toolbar { EditButton() }
        .alert("مجموعة جديدة", isPresented: $naming) {
            TextField("الاسم", text: $name)
            Button("إنشاء") {
                let t = name.trimmingCharacters(in: .whitespaces)
                guard !t.isEmpty else { return }
                store.saveCollections(store.collections + [MawjCollection(title: t)])
            }
            Button("إلغاء", role: .cancel) {}
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText]) { result in
            guard case .success(let url) = result else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { model.show("تعذّر قراءة الملف."); return }
            let n = store.importCollections(data, replace: false)
            model.show(n > 0 ? "استُوردت \(n) مجموعة." : "الملف لا يحوي مجموعات صالحة.")
        }
    }
}

/// The collections file for the share sheet.
struct CollectionsFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
            .suggestedFileName("mawj-collections.json")
    }
}

struct CollectionEditView: View {
    let id: String
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var naming = false
    @State private var name = ""

    private var index: Int? { store.collections.firstIndex { $0.id == id } }

    var body: some View {
        if let i = index {
            let c = store.collections[i]
            List {
                Section("المجموعة") {
                    TextField("الاسم", text: Binding(get: { c.title }, set: { v in update { $0.title = v } }))
                    Toggle("تبويب «الكل» في المجلدات", isOn: Binding(get: { c.showAllTab ?? true }, set: { v in update { $0.showAllTab = v } }))
                    Toggle("تثبيت في الأعلى", isOn: Binding(get: { c.pinToTop ?? false }, set: { v in update { $0.pinToTop = v } }))
                }
                Section("المجلدات") {
                    ForEach(c.folders) { f in
                        Button { model.push(.folderEdit(id, f.id)) } label: {
                            HStack {
                                Text(f.label).foregroundStyle(p.ink)
                                Spacer()
                                Text("\(f.sources.count) مصدر").font(MawjFont.body(12)).foregroundStyle(p.muted)
                            }
                            .frame(minHeight: 44)
                        }
                    }
                    .onDelete { idx in update { $0.folders.remove(atOffsets: idx) } }
                    .onMove { from, to in update { $0.folders.move(fromOffsets: from, toOffset: to) } }
                    Button { name = ""; naming = true } label: { Label("مجلد جديد", systemImage: "folder.badge.plus") }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(c.title)
            .toolbar { EditButton() }
            .alert("مجلد جديد", isPresented: $naming) {
                TextField("الاسم", text: $name)
                Button("إنشاء") {
                    let t = name.trimmingCharacters(in: .whitespaces)
                    guard !t.isEmpty else { return }
                    let f = MawjFolder(title: t)
                    update { $0.folders.append(f) }
                    model.push(.folderEdit(id, f.id))
                }
                Button("إلغاء", role: .cancel) {}
            }
        } else {
            EmptyState(symbol: "folder", title: "المجموعة غير موجودة", detail: "")
        }
    }

    private func update(_ change: (inout MawjCollection) -> Void) {
        guard let i = index else { return }
        var l = store.collections
        change(&l[i])
        store.saveCollections(l)
    }
}

struct FolderEditView: View {
    let collectionId: String
    let folderId: String
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var addingCatalog = false
    @State private var addingTmdb = false
    @State private var addingTrakt = false

    private var path: (Int, Int)? {
        guard let ci = store.collections.firstIndex(where: { $0.id == collectionId }),
              let fi = store.collections[ci].folders.firstIndex(where: { $0.id == folderId }) else { return nil }
        return (ci, fi)
    }

    var body: some View {
        if let at = path {
            let f = store.collections[at.0].folders[at.1]
            List {
                Section("المجلد") {
                    TextField("الاسم", text: Binding(get: { f.title }, set: { v in update { $0.title = v } }))
                    TextField("رمز تعبيري (اختياري)", text: Binding(get: { f.coverEmoji ?? "" }, set: { v in update { $0.coverEmoji = v.isEmpty ? nil : String(v.prefix(2)) } }))
                    TextField("رابط صورة الغلاف (اختياري)", text: Binding(get: { f.coverImageUrl ?? "" }, set: { v in update { $0.coverImageUrl = v.isEmpty ? nil : v } }))
                        .keyboardType(.URL).textInputAutocapitalization(.never)
                    Picker("شكل البطاقات", selection: Binding(get: { f.tileShape }, set: { v in update { $0.tileShape = v } })) {
                        Text("ملصق").tag("poster")
                        Text("عريض").tag("landscape")
                        Text("مربع").tag("square")
                    }
                }
                Section("المصادر") {
                    ForEach(f.sources) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.displayName).foregroundStyle(p.ink)
                            Text(s.isTmdb ? "TMDB" : (s.isTrakt ? "Trakt" : (s.addonId ?? ""))).font(MawjFont.body(11)).foregroundStyle(p.muted)
                        }
                    }
                    .onDelete { idx in update { $0.sources.remove(atOffsets: idx) } }
                    .onMove { from, to in update { $0.sources.move(fromOffsets: from, toOffset: to) } }
                    Button { addingCatalog = true } label: { Label("قائمة من إضافة", systemImage: "puzzlepiece.extension") }
                    Button { addingTmdb = true } label: { Label("مصدر من TMDB", systemImage: "film.stack") }
                    Button { addingTrakt = true } label: { Label("قائمة Trakt عامة", systemImage: "list.star") }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(f.title)
            .toolbar { EditButton() }
            .sheet(isPresented: $addingCatalog) { CatalogPickSheet { s in update { $0.sources.append(s) } } }
            .sheet(isPresented: $addingTmdb) { TmdbSourceSheet { s in update { $0.sources.append(s) } } }
            .sheet(isPresented: $addingTrakt) { TraktSourceSheet { s in update { $0.sources.append(s) } } }
        } else {
            EmptyState(symbol: "folder", title: "المجلد غير موجود", detail: "")
        }
    }

    private func update(_ change: (inout MawjFolder) -> Void) {
        guard let at = path else { return }
        var l = store.collections
        change(&l[at.0].folders[at.1])
        store.saveCollections(l)
    }
}

/// Picks one catalog of the installed addons.
struct CatalogPickSheet: View {
    let onPick: (CollectionSource) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var addons: [Addon] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(addons, id: \.manifestUrl) { a in
                    Section(a.name) {
                        ForEach(a.catalogs, id: \.key) { c in
                            Button {
                                onPick(CollectionSource(provider: "addon", addonId: a.id, type: c.type, catalogId: c.id, title: c.name.isEmpty ? nil : c.name))
                                dismiss()
                            } label: { Text(c.title).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading) }
                        }
                    }
                }
            }
            .overlay { if addons.isEmpty { MawjLoader() } }
            .navigationTitle("قائمة من إضافة")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .task { addons = await Addons.installed(store.activeAddonUrls) }
        }
    }
}

/// Builds a TMDB source: discover (a genre and an order), a studio, a network, a person, a film
/// collection or a TMDB list.
struct TmdbSourceSheet: View {
    let onPick: (CollectionSource) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mawj) private var p
    @State private var kind = "DISCOVER"
    @State private var media = "movie"
    @State private var genres: [(id: Int, name: String)] = []
    @State private var genre: Int?
    @State private var sort = "popularity.desc"
    @State private var query = ""
    @State private var idText = ""
    @State private var companies: [TmdbCompany] = []
    @State private var people: [TmdbPerson] = []
    @State private var sets: [TmdbTitle] = []

    /// Well-known networks (TMDB has no network search).
    private let networks: [(String, Int)] = [("Netflix", 213), ("HBO", 49), ("Apple TV+", 2552), ("Disney+", 2739), ("Prime Video", 1024),
                                             ("Hulu", 453), ("AMC", 174), ("BBC One", 4), ("Shahid", 3940), ("OSN+", 4495), ("Crunchyroll", 1112)]

    var body: some View {
        NavigationStack {
            Form {
                Picker("النوع", selection: $kind) {
                    Text("اكتشاف").tag("DISCOVER")
                    Text("استوديو").tag("COMPANY")
                    Text("شبكة").tag("NETWORK")
                    Text("شخص").tag("PERSON")
                    Text("سلسلة أفلام").tag("COLLECTION")
                    Text("قائمة TMDB").tag("LIST")
                }
                if kind != "NETWORK" && kind != "COLLECTION" {
                    Picker("الأعمال", selection: $media) {
                        Text("أفلام").tag("movie")
                        Text("مسلسلات").tag("tv")
                    }
                    .pickerStyle(.segmented)
                }
                switch kind {
                case "DISCOVER":
                    Picker("التصنيف", selection: $genre) {
                        Text("الكل").tag(Int?.none)
                        ForEach(genres, id: \.id) { g in Text(g.name).tag(Optional(g.id)) }
                    }
                    Picker("الترتيب", selection: $sort) {
                        Text("الأشهر").tag("popularity.desc")
                        Text("الأعلى تقييماً").tag("vote_average.desc")
                        Text("الأحدث").tag(media == "tv" ? "first_air_date.desc" : "primary_release_date.desc")
                    }
                    Button("إضافة") {
                        let name = genres.first { $0.id == genre }?.name
                        onPick(CollectionSource(provider: "tmdb", genre: genre.map(String.init), tmdbSourceType: "DISCOVER",
                                                title: name ?? (media == "tv" ? "مسلسلات" : "أفلام"), mediaType: media, sortBy: sort))
                        dismiss()
                    }
                case "NETWORK":
                    Section("الشبكات") {
                        ForEach(networks, id: \.1) { n in
                            Button(n.0) { onPick(CollectionSource(provider: "tmdb", tmdbSourceType: "NETWORK", title: n.0, tmdbId: n.1, mediaType: "tv")); dismiss() }
                        }
                    }
                    idEntry("رقم الشبكة في TMDB")
                case "LIST":
                    idEntry("رقم القائمة في TMDB")
                default:
                    TextField("بحث بالاسم", text: $query).submitLabel(.search).onSubmit { Task { await search() } }
                    ForEach(companies) { c in Button(c.name) { pick(c.id, c.name) } }
                    ForEach(people) { x in Button(x.name) { pick(x.id, x.name) } }
                    ForEach(sets) { s in Button(s.name) { pick(s.id, s.name) } }
                }
            }
            .navigationTitle("مصدر من TMDB")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .task(id: media) { genres = await Tmdb.genres(media) }
            .onChange(of: kind) { companies = []; people = []; sets = []; query = "" }
        }
    }

    private func idEntry(_ label: String) -> some View {
        Section {
            TextField(label, text: $idText).keyboardType(.numberPad)
            Button("إضافة") {
                guard let id = Int(idText) else { return }
                onPick(CollectionSource(provider: "tmdb", tmdbSourceType: kind, title: nil, tmdbId: id, mediaType: kind == "NETWORK" ? "tv" : media))
                dismiss()
            }
        }
    }

    private func pick(_ id: Int, _ name: String) {
        onPick(CollectionSource(provider: "tmdb", tmdbSourceType: kind, title: name, tmdbId: id, mediaType: kind == "COLLECTION" ? "movie" : media))
        dismiss()
    }

    private func search() async {
        switch kind {
        case "COMPANY": companies = await Tmdb.searchCompanies(query)
        case "PERSON": people = await Tmdb.searchPeople(query)
        case "COLLECTION": sets = await Tmdb.searchCollections(query)
        default: break
        }
    }
}

/// A public Trakt list as a folder source: by link or id, by search, or from the popular lists.
struct TraktSourceSheet: View {
    let onPick: (CollectionSource) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mawj) private var p
    @State private var input = ""
    @State private var media = "movie"
    @State private var sort = "rank"
    @State private var found: [TraktLists.Found] = []
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Picker("المحتوى", selection: $media) { Text("أفلام").tag("movie"); Text("مسلسلات").tag("tv") }.pickerStyle(.segmented)
                Picker("الترتيب", selection: $sort) {
                    Text("ترتيب القائمة").tag("rank"); Text("الأحدث إضافة").tag("added"); Text("الاسم").tag("title")
                    Text("تاريخ الصدور").tag("released"); Text("الأعلى تقييماً").tag("percentage")
                }
                Section {
                    TextField("رابط القائمة أو رقمها، أو كلمة للبحث", text: $input).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button {
                        busy = true
                        Task {
                            if TraktLists.parse(input) != nil, input.contains("trakt.tv") || Int(input.trimmingCharacters(in: .whitespaces)) != nil,
                               let f = await TraktLists.resolve(input) {
                                pick(f)
                            } else {
                                found = await TraktLists.search(input)
                                message = found.isEmpty ? "لم تُعثر على قوائم." : nil
                            }
                            busy = false
                        }
                    } label: { if busy { MawjLoader() } else { Text("إضافة أو بحث") } }
                    .disabled(busy || input.trimmingCharacters(in: .whitespaces).isEmpty)
                    if let message { Text(message).font(MawjFont.body(12)).foregroundStyle(.orange) }
                }
                Section(found.isEmpty ? "قوائم رائجة" : "النتائج") {
                    ForEach(found) { f in
                        Button { pick(f) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.title).foregroundStyle(p.ink)
                                Text(f.subtitle).font(MawjFont.body(11)).foregroundStyle(p.muted)
                            }
                        }
                    }
                }
            }
            .navigationTitle("قائمة Trakt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
            .task { if found.isEmpty { found = await TraktLists.popular() } }
        }
    }

    private func pick(_ f: TraktLists.Found) {
        onPick(CollectionSource(provider: "trakt", title: f.title, traktListId: f.id, mediaType: media, sortBy: sort, sortHow: "asc"))
        dismiss()
    }
}
