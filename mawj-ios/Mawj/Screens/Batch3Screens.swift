import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - الشبكة / الاستوديو

/// A network's or studio's page: its titles, most popular first, page after page.
struct StudioView: View {
    let company: TmdbCompany
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var kind: String
    @State private var items: [TmdbTitle] = []
    @State private var page = 0
    @State private var loading = false
    @State private var finished = false
    @State private var opening: Int?
    @State private var decade: Int?
    @Environment(Store.self) private var store

    init(company: TmdbCompany) {
        self.company = company
        _kind = State(initialValue: company.kind == "network" ? "tv" : "movie")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if store.feature(.companyHall) {
                    CompanyHallHeader(company: company, items: items, decade: $decade)
                } else {
                HStack(spacing: 14) {
                    if let logo = company.logo {
                        RemoteImage(url: logo, contentMode: .fit)
                            .frame(width: 72, height: 44)
                            .padding(8)
                            .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(company.name).font(MawjFont.title(28)).foregroundStyle(p.ink).lineLimit(2)
                        Text(company.kind == "network" ? "شبكة" : "استوديو").font(MawjFont.body(13)).foregroundStyle(p.muted)
                    }
                }
                }
                if company.kind != "network" {
                    Picker("النوع", selection: $kind) {
                        Text("أفلام").tag("movie")
                        Text("مسلسلات").tag("tv")
                    }
                    .pickerStyle(.segmented)
                }
                if items.isEmpty && !loading && finished {
                    EmptyState(symbol: "film.stack", title: "لا توجد أعمال", detail: "لم تُرجع TMDB أعمالاً لهذا الاسم.")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                    ForEach(items.filter { t in decade.map { d in (t.year.flatMap(Int.init) ?? 0) / 10 * 10 == d } ?? true }) { t in
                        Button { Task { await open(t) } } label: {
                            ZStack {
                                PosterCard(meta: MetaPreview(id: "tmdb:\(t.id)", type: t.mediaType == "tv" ? "series" : "movie",
                                                             name: t.name, poster: t.poster, year: t.year), width: 108)
                                if opening == t.id { MawjLoader() }
                            }
                        }
                        .buttonStyle(PressStyle())
                        .onAppear { if t.id == items.last?.id { Task { await more() } } }
                    }
                }
                if loading { MawjLoader().frame(maxWidth: .infinity).padding() }
            }
            .padding(20)
        }
        .navigationTitle(company.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: kind) { items = []; page = 0; finished = false; await more() }
    }

    private func more() async {
        guard !loading, !finished else { return }
        loading = true
        defer { loading = false }
        let next = page + 1
        let got = await Tmdb.discover(company, mediaType: kind, page: next)
        page = next
        if got.isEmpty || next >= 20 { finished = true }
        let known = Set(items.map(\.id))
        items += got.filter { !known.contains($0.id) }
    }

    private func open(_ t: TmdbTitle) async {
        opening = t.id
        defer { opening = nil }
        guard let imdb = await Tmdb.imdbId(t) else { model.show("تعذّر فتح هذا العمل."); return }
        model.push(.detail(MetaPreview(id: imdb, type: t.mediaType == "tv" ? "series" : "movie", name: t.name,
                                       poster: t.poster, background: t.backdrop, year: t.year)))
    }
}

/// The networks and studios under a title; each opens its page.
struct CompanyChips: View {
    let companies: [TmdbCompany]
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        if store.feature(.studioPages) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(companies) { c in
                        Button { model.push(.studio(c)) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: c.kind == "network" ? "tv" : "film").font(.system(size: 12))
                                Text(c.name).font(MawjFont.body(13)).lineLimit(1)
                            }
                            .foregroundStyle(p.ink)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .mawjGlassCapsule()
                        }
                        .overlay { if store.feature(.animatedCatalog) { GlintSweep().clipShape(Capsule()).allowsHitTesting(false) } }
                        .buttonStyle(PressStyle())
                        .accessibilityHint("يفتح صفحة الأعمال")
                    }
                }
            }
            .scrollIndicators(.hidden)
        } else {
            Text(companies.map(\.name).joined(separator: " · ")).font(MawjFont.body(12)).foregroundStyle(p.muted)
        }
    }
}

// MARK: - القوائم الخاصة

/// The lists strip in the library, with a button to make a new one.
struct UserListsSection: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var naming = false
    @State private var newName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(text: "القوائم الخاصة")
                Spacer()
                Button { newName = ""; naming = true } label: {
                    Label("قائمة جديدة", systemImage: "plus").font(MawjFont.body(13)).foregroundStyle(p.accent)
                        .padding(.horizontal, 12).frame(minHeight: 44)
                }
                .buttonStyle(PressStyle())
            }
            .padding(.horizontal, 20)
            if store.lists.isEmpty {
                Text("تُنشأ القائمة هنا، ويُضاف إليها من صفحة العمل.").font(MawjFont.body(13)).foregroundStyle(p.muted).padding(.horizontal, 20)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(store.lists) { l in
                            Button { model.push(.list(l.id)) } label: { ListCard(list: l) }
                                .buttonStyle(PressStyle())
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
            }
        }
        .alert("قائمة جديدة", isPresented: $naming) {
            TextField("اسم القائمة", text: $newName)
            Button("إنشاء") { store.createList(newName) }
            Button("إلغاء", role: .cancel) {}
        }
    }
}

private struct ListCard: View {
    let list: UserList
    @Environment(\.mawj) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                HStack(spacing: -28) {
                    ForEach(Array(list.items.prefix(3).enumerated()), id: \.offset) { i, m in
                        RemoteImage(url: m.poster)
                            .frame(width: 70, height: 104)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                            .zIndex(Double(3 - i))
                    }
                    if list.items.isEmpty {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.card)
                            .frame(width: 70, height: 104)
                            .overlay(Image(systemName: "rectangle.stack").foregroundStyle(p.muted))
                    }
                }
            }
            .frame(width: 150, height: 108, alignment: .leading)
            Text(list.name).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1)
            Text("\(list.items.count) عمل").font(MawjFont.body(11)).foregroundStyle(p.muted)
        }
        .frame(width: 150, alignment: .leading)
        .padding(12)
        .mawjGlass(radius: 18)
    }
}

/// One list: its titles, rename and delete.
struct UserListView: View {
    let id: String
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmDelete = false

    private var list: UserList? { store.lists.first { $0.id == id } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let list {
                    Text(list.name).font(MawjFont.title(30)).foregroundStyle(p.ink)
                    if list.items.isEmpty {
                        EmptyState(symbol: "rectangle.stack.badge.plus", title: "القائمة فارغة",
                                   detail: "يُضاف العمل من صفحته بزر «قائمتي» ← الإضافة إلى قائمة.")
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                        ForEach(list.items) { m in
                            Button { model.push(.detail(m)) } label: { PosterCard(meta: m, width: 108) }
                                .buttonStyle(PressStyle())
                                .contextMenu {
                                    Button("إزالة من القائمة", systemImage: "minus.circle", role: .destructive) { store.toggle(m, inList: id) }
                                }
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("إعادة التسمية", systemImage: "pencil") { newName = list?.name ?? ""; renaming = true }
                    Button("حذف القائمة", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("خيارات القائمة")
            }
        }
        .alert("إعادة التسمية", isPresented: $renaming) {
            TextField("اسم القائمة", text: $newName)
            Button("حفظ") { store.renameList(id, newName) }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("تُحذف القائمة وما فيها من أسماء (الأعمال نفسها لا تتأثر).", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف", role: .destructive) { store.deleteList(id); dismiss() }
        }
    }
}

/// The «إضافة إلى قائمة» menu items for a title.
struct AddToListMenu: View {
    let meta: MetaPreview
    @Environment(Store.self) private var store
    @Binding var creating: Bool

    var body: some View {
        if store.feature(.userLists) {
            Menu("إضافة إلى قائمة", systemImage: "text.badge.plus") {
                ForEach(store.lists) { l in
                    Button {
                        store.toggle(meta, inList: l.id)
                    } label: {
                        if store.list(l.id, contains: meta.id) { Label(l.name, systemImage: "checkmark") } else { Text(l.name) }
                    }
                }
                Button("قائمة جديدة…", systemImage: "plus") { creating = true }
            }
        }
    }
}

// MARK: - استوديو الألوان

extension MawjPalette {
    /// The same world with another accent; the deep and light tones are mixed from it.
    func withAccent(_ hex: Int) -> MawjPalette {
        guard hex > 0 else { return self }
        let u = UInt32(hex)
        func mix(_ c: UInt32, toward t: UInt32, _ f: Double) -> UInt32 {
            func ch(_ v: UInt32, _ s: UInt32) -> UInt32 { (v >> s) & 0xFF }
            func m(_ s: UInt32) -> UInt32 { UInt32(Double(ch(c, s)) * (1 - f) + Double(ch(t, s)) * f) << s }
            return m(16) | m(8) | m(0)
        }
        let r = Double((u >> 16) & 0xFF), g = Double((u >> 8) & 0xFF), b = Double(u & 0xFF)
        let lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255
        return MawjPalette(copy: self, accent: Color(hex: u), accentDeep: Color(hex: mix(u, toward: 0x000000, 0.25)),
                           accentLight: Color(hex: mix(u, toward: 0xFFFFFF, 0.45)), onAccent: lum > 0.55 ? Color(hex: 0x0A0E14) : Color(hex: 0xFFFAF0))
    }

    init(copy base: MawjPalette, accent: Color, accentDeep: Color, accentLight: Color, onAccent: Color) {
        self.accent = accent
        self.accentDeep = accentDeep
        self.accentLight = accentLight
        self.onAccent = onAccent
        self.background = base.background
        self.elevated = base.elevated
        self.card = base.card
        self.moon = base.moon
        self.moonDark = base.moonDark
        self.light = base.light
    }
}

struct ThemeStudioView: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var picked: Color = .yellow

    static let presets: [(String, Int)] = [
        ("ذهب موج", 0xD6B36A), ("لؤلؤ", 0xE8E2D4), ("فيروز", 0x3FC7C1), ("زمرد", 0x41C98A), ("مرجان", 0xFF7D66),
        ("ورد", 0xF27BA6), ("خزامى", 0xA88BFF), ("سماء", 0x5FA8FF), ("عنبر", 0xF0A23B), ("عنّاب", 0xC2455A),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("يحل اللون المختار محل لون العالم في الأزرار والإشارات، ويبقى المشهد خلف الصفحات كما هو.")
                    .font(MawjFont.body(13)).foregroundStyle(p.muted)
                if !store.feature(.themeStudio) {
                    Label("الميزة متوقفة من «ميزات موج».", systemImage: "pause.circle").font(MawjFont.body(14)).foregroundStyle(p.muted)
                }
                SectionTitle(text: "ألوان جاهزة")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 12)], spacing: 12) {
                    swatch("لون العالم", nil)
                    ForEach(Self.presets, id: \.1) { name, hex in swatch(name, hex) }
                }
                SectionTitle(text: "لون مخصص")
                ColorPicker("اختيار لون", selection: $picked, supportsOpacity: false)
                    .font(MawjFont.body(15)).foregroundStyle(p.ink)
                    .padding(16).mawjGlass(radius: 18)
                    .onChange(of: picked) { _, c in store.customAccent = Self.hex(c) }
                preview
            }
            .padding(20)
        }
        .navigationTitle("استوديو الألوان")
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func swatch(_ name: String, _ hex: Int?) -> some View {
        let on = (hex ?? 0) == store.customAccent
        let color = hex.map { Color(hex: UInt32($0)) } ?? currentWorld(store).palette.accent
        return Button { store.customAccent = hex ?? 0 } label: {
            VStack(spacing: 8) {
                Circle().fill(color).frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(p.ink, lineWidth: on ? 3 : 0))
                Text(name).font(MawjFont.body(12)).foregroundStyle(p.ink).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 88)
            .mawjGlass(radius: 16)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "معاينة")
            HStack(spacing: 10) {
                GoldButton(title: "تشغيل") {}
                Chip(text: "4K", strong: true)
                Chip(text: "HDR")
            }
            ProgressView(value: 0.6).tint(p.accent)
        }
        .padding(16).mawjGlass(radius: 18)
    }

    static func hex(_ c: Color) -> Int {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        let v = (Int(max(0, min(1, r)) * 255) << 16) | (Int(max(0, min(1, g)) * 255) << 8) | Int(max(0, min(1, b)) * 255)
        return max(1, v)
    }
}

// MARK: - النسخة الاحتياطية

struct BackupView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var exporting = false
    @State private var importing = false
    @State private var doc = BackupDocument(data: Data())

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("ملف واحد يحمل الإضافات والإعدادات والمكتبة والقوائم الخاصة ومواضع المشاهدة. لا يُكتب فيه أي مفتاح أو تسجيل دخول.")
                    .font(MawjFont.body(13)).foregroundStyle(p.muted)
                VStack(alignment: .leading, spacing: 10) {
                    Label("\(store.addonUrls.count) إضافة · \(store.library.count) في قائمتي · \(store.lists.count) قائمة خاصة · \(store.progress.count) موضع",
                          systemImage: "shippingbox").font(MawjFont.body(14)).foregroundStyle(p.ink)
                    GoldButton(title: "حفظ نسخة احتياطية", symbol: "square.and.arrow.up") {
                        doc = BackupDocument(data: Backup.make())
                        exporting = true
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).mawjGlass()
                VStack(alignment: .leading, spacing: 10) {
                    Text("الاستعادة تستبدل الإعدادات والمكتبة الحالية بما في الملف.").font(MawjFont.body(13)).foregroundStyle(p.muted)
                    Button { importing = true } label: {
                        Label("استعادة من ملف", systemImage: "square.and.arrow.down")
                            .font(MawjFont.body(15)).foregroundStyle(p.ink)
                            .frame(maxWidth: .infinity, minHeight: 48).mawjGlassCapsule()
                    }
                    .buttonStyle(PressStyle())
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).mawjGlass()
            }
            .padding(20)
        }
        .navigationTitle("النسخة الاحتياطية")
        .toolbarBackground(.hidden, for: .navigationBar)
        .fileExporter(isPresented: $exporting, document: doc, contentType: .json, defaultFilename: Backup.fileName) { r in
            if case .success = r { model.show("حُفظت النسخة الاحتياطية.") }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
            guard case .success(let url) = r else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url), let n = Backup.restore(data, into: store) else {
                model.show("الملف ليس نسخة احتياطية من موج.")
                return
            }
            model.show("استُعيد \(n) من العناصر.")
        }
    }
}

// MARK: - التحكم عن بعد

struct RemoteView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var remote = MawjRemote.shared
    @State private var pairing: RemoteDevice?
    @State private var code = ""
    @State private var address = ""
    @State private var scrub: Double?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !store.feature(.remote) {
                    Label("الميزة متوقفة من «ميزات موج».", systemImage: "pause.circle").font(MawjFont.body(14)).foregroundStyle(p.muted)
                } else if let d = remote.paired {
                    controller(d)
                } else {
                    finder
                }
            }
            .padding(20)
        }
        .navigationTitle("التحكم عن بعد")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: remote.paired) {
            guard store.feature(.remote) else { return }
            if remote.paired == nil { await remote.scan(); return }
            while !Task.isCancelled {
                await remote.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .alert("رمز الشاشة", isPresented: Binding(get: { pairing != nil }, set: { if !$0 { pairing = nil } })) {
            TextField("٤ أرقام", text: $code).keyboardType(.numberPad)
            Button("ربط") {
                guard let d = pairing else { return }
                Task { if await remote.confirm(d, code: code) { model.show("تم الربط بـ\(d.name).") } else { model.show("الرمز غير صحيح.") } }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("يظهر الرمز على الشاشة الآن، أو في إعداداتها ← الريموت.")
        }
    }

    private var finder: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("يتصل بموج على التلفاز أو التابلت في الشبكة نفسها، بالرمز ذي الأرقام الأربعة نفسه المستخدم في «ريموت موج».")
                .font(MawjFont.body(13)).foregroundStyle(p.muted)
            HStack {
                SectionTitle(text: "الشاشات القريبة")
                Spacer()
                if remote.scanning { MawjLoader() } else {
                    Button("بحث مجدداً") { Task { await remote.scan() } }.font(MawjFont.body(13)).frame(minHeight: 44)
                }
            }
            if remote.found.isEmpty && !remote.scanning {
                EmptyState(symbol: "tv.slash", title: "لم تُعثر على شاشة", detail: "يُفتح موج على الشاشة ويُتأكد من أن الجهازين على شبكة Wi-Fi واحدة.")
            }
            ForEach(remote.found) { d in
                Button {
                    code = ""
                    Task { _ = await remote.askCode(d); pairing = d }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "tv").font(.system(size: 22)).foregroundStyle(p.accent).frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.name).font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.ink)
                            Text(d.host).font(.system(size: 12, design: .monospaced)).foregroundStyle(p.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.left").foregroundStyle(p.muted)
                    }
                    .padding(14).mawjGlass(radius: 18)
                }
                .buttonStyle(PressStyle())
            }
            SectionTitle(text: "بالعنوان")
            HStack(spacing: 10) {
                TextField("192.168.1.20", text: $address)
                    .keyboardType(.decimalPad).font(.system(size: 15, design: .monospaced))
                    .padding(.horizontal, 14).frame(minHeight: 48).mawjGlass(radius: 14)
                Button("إضافة") {
                    Task { if await remote.manual(address) == nil { model.show("لا يُجيب موج على هذا العنوان.") } }
                }
                .font(MawjFont.body(14)).frame(minHeight: 48).padding(.horizontal, 16).mawjGlassCapsule()
            }
        }
    }

    private func controller(_ d: RemoteDevice) -> some View {
        let s = remote.state ?? RemoteState()
        return VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                Circle().fill(remote.reachable ? Color.green : p.muted).frame(width: 9, height: 9)
                Text(d.name).font(MawjFont.body(14)).foregroundStyle(p.ink)
                Spacer()
                Button("فك الربط", role: .destructive) { remote.forget() }.font(MawjFont.body(13)).frame(minHeight: 44)
            }
            if s.active {
                HStack(spacing: 14) {
                    RemoteImage(url: s.poster).frame(width: 64, height: 94).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.title).font(MawjFont.heading(18)).foregroundStyle(p.ink).lineLimit(2)
                        if let se = s.season, let ep = s.episode { Text("م\(se) · ح\(ep)\(s.epTitle.map { " · \($0)" } ?? "")").font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(1) }
                    }
                }
                VStack(spacing: 6) {
                    Slider(value: Binding(get: { scrub ?? Double(s.posMs) }, set: { scrub = $0 }), in: 0...Double(max(1, s.durMs)), onEditingChanged: { editing in
                        if !editing, let v = scrub { Task { await remote.seek(to: Int64(v)); scrub = nil } }
                    })
                    .tint(p.accent)
                    HStack {
                        Text(clock(Int64(scrub ?? Double(s.posMs)))); Spacer(); Text(clock(s.durMs))
                    }
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(p.muted)
                }
                HStack(spacing: 18) {
                    round("gobackward.10", "ترجيع 10 ثوانٍ") { await remote.seek(by: -10_000) }
                    Button { Task { await remote.playPause() } } label: {
                        Image(systemName: s.playing ? "pause.fill" : "play.fill").font(.system(size: 30)).foregroundStyle(p.onAccent)
                            .frame(width: 76, height: 76).background(p.accent, in: Circle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(s.playing ? "إيقاف مؤقت" : "تشغيل")
                    round("goforward.10", "تقديم 10 ثوانٍ") { await remote.seek(by: 10_000) }
                }
                .frame(maxWidth: .infinity)
                if s.hasNext {
                    Button { Task { await remote.send(["t": "next"]) } } label: {
                        Label("الحلقة التالية", systemImage: "forward.end.fill").font(MawjFont.body(14)).foregroundStyle(p.ink)
                            .frame(maxWidth: .infinity, minHeight: 46).mawjGlassCapsule()
                    }
                    .buttonStyle(PressStyle())
                }
                tracks(s)
            } else {
                Text("لا يُعرض شيء على الشاشة الآن؛ يُتنقل فيها بالأسهم.").font(MawjFont.body(13)).foregroundStyle(p.muted)
            }
            dpad
            HStack(spacing: 14) {
                round("speaker.slash.fill", "كتم الصوت") { await remote.volume("mute") }
                round("speaker.minus.fill", "خفض الصوت") { await remote.volume("down") }
                Text(s.volume >= 0 ? "\(s.volume)٪" : "—").font(.system(size: 14, design: .monospaced)).foregroundStyle(p.muted).frame(minWidth: 48)
                round("speaker.plus.fill", "رفع الصوت") { await remote.volume("up") }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func tracks(_ s: RemoteState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !s.audio.isEmpty {
                Menu {
                    ForEach(s.audio) { t in Button(t.label) { Task { await remote.send(["t": "audio", "i": t.id]) } } }
                } label: { trackLabel("waveform", "الصوت", s.audio.first { $0.id == s.audioSel }?.label ?? "—") }
            }
            Menu {
                Button("بدون ترجمة") { Task { await remote.send(["t": "sub", "i": -1]) } }
                ForEach(s.subs) { t in Button(t.label) { Task { await remote.send(["t": "sub", "i": t.id]) } } }
            } label: { trackLabel("captions.bubble", "الترجمة", s.subs.first { $0.id == s.subSel }?.label ?? "بدون") }
            HStack(spacing: 10) {
                Text("توقيت الترجمة").font(MawjFont.body(13)).foregroundStyle(p.muted)
                Spacer()
                round("minus", "تأخير الترجمة") { await remote.send(["t": "subDelay", "ms": s.subDelayMs - 250]) }
                Text(String(format: "%+.2f ث", Double(s.subDelayMs) / 1000)).font(.system(size: 13, design: .monospaced)).foregroundStyle(p.ink)
                round("plus", "تقديم الترجمة") { await remote.send(["t": "subDelay", "ms": s.subDelayMs + 250]) }
            }
        }
        .padding(14).mawjGlass(radius: 18)
    }

    private func trackLabel(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack {
            Label(title, systemImage: symbol).font(MawjFont.body(14)).foregroundStyle(p.ink)
            Spacer()
            Text(value).font(MawjFont.body(13)).foregroundStyle(p.accent).lineLimit(1)
        }
        .frame(minHeight: 44)
    }

    private var dpad: some View {
        VStack(spacing: 8) {
            round("chevron.up", "أعلى") { await remote.key("up") }
            HStack(spacing: 8) {
                round("chevron.right", "يمين") { await remote.key("right") }
                Button { Task { await remote.key("ok") } } label: {
                    Text("موافق").font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.onAccent)
                        .frame(width: 84, height: 84).background(p.accent, in: Circle())
                }
                .buttonStyle(PressStyle())
                round("chevron.left", "يسار") { await remote.key("left") }
            }
            HStack(spacing: 40) {
                round("arrow.uturn.backward", "رجوع") { await remote.key("back") }
                round("chevron.down", "أسفل") { await remote.key("down") }
                Color.clear.frame(width: 56, height: 56)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () async -> Void) -> some View {
        Button { Haptic.tap(store); Task { await action() } } label: {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(p.ink)
                .frame(width: 56, height: 56).mawjGlass(radius: 28, interactive: true)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private func clock(_ ms: Int64) -> String {
        let t = Int(ms / 1000)
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }
}


/// «الكتالوج المتحرك»: a light that crosses the card every few seconds.
struct GlintSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        TimelineView(.animation(paused: reduce)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4
            GeometryReader { g in
                LinearGradient(colors: [.clear, .white.opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.4)
                    .offset(x: CGFloat(t * 2.2 - 0.6) * g.size.width)
            }
        }
        .accessibilityHidden(true)
    }
}
