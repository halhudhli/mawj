import SwiftUI
import UniformTypeIdentifiers

/// The tablet's settings pages: التشغيل، متابعة المشاهدة، الرئيسية، البطاقات، شاشة الافتتاحية، الخطوط.
struct SettingsPageView: View {
    let key: String

    var body: some View {
        switch key {
        case "playback": PlaybackSettingsView()
        case "continue": ContinueSettingsView()
        case "home": HomeSettingsView()
        case "posters": PosterSettingsView()
        case "splash": SplashSettingsView()
        case "smart": SmartSourceSettingsView()
        case "badges": BadgePackSettingsView()
        case "title": TitleSectionsSettingsView()
        case "sounds": SoundGlowSettingsView()
        default: FontsSettingsView()
        }
    }
}

struct PlaybackSettingsView: View {
    @Environment(Store.self) private var store
    @State private var settings = AppSettings.shared
    private let languages: [(String, String)] = [("ar", "العربية"), ("en", "الإنجليزية"), ("fr", "الفرنسية"), ("tr", "التركية"), ("es", "الإسبانية"), ("ja", "اليابانية"), ("ko", "الكورية")]

    var body: some View {
        @Bindable var store = store
        Form {
            Section("المشغّل") {
                Picker("نوع المشغّل", selection: $settings.externalPlayer) {
                    Text("مشغّل موج").tag("")
                    ForEach(ExternalPlayer.all, id: \.key) { Text($0.name).tag($0.key) }
                }
                Toggle("فك الترميز بالعتاد", isOn: store.binding(.hardwareDecode))
                Toggle("منع تعليق الفيديو", isOn: store.binding(.stallGuard))
            }
            Section("التشغيل التلقائي") {
                Toggle("تشغيل الحلقة التالية تلقائياً", isOn: store.binding(.autoNext))
                Toggle("سؤال الاستكمال", isOn: store.binding(.resumePrompt))
                Toggle("تخطّي المقدمة والختام", isOn: store.binding(.skipIntro))
                Toggle("تخطّي الحشو تلقائياً", isOn: store.binding(.fillerSkip))
            }
            Section("الترجمة والصوت") {
                Picker("لغة الترجمة المفضلة", selection: $store.preferredSubtitle) {
                    ForEach(languages, id: \.0) { Text($0.1).tag($0.0) }
                }
                Picker("لغة الصوت المفضلة", selection: $store.preferredAudio) {
                    Text("الأصلية").tag("")
                    ForEach(languages, id: \.0) { Text($0.1).tag($0.0) }
                }
                Toggle("الترجمة العربية أولاً", isOn: store.binding(.arabicSubtitlesFirst))
                VStack(alignment: .leading) {
                    Text("حجم الترجمة: \(Int(store.subtitleSize * 100))٪")
                    Slider(value: $store.subtitleSize, in: 0.6...1.8, step: 0.05)
                }
            }
            if !settings.externalPlayer.isEmpty {
                Section { Text("تُفتح الروابط المباشرة في المشغّل المختار إن كان مثبتاً؛ وإلا تُشغَّل في موج.").font(MawjFont.body(12)) }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("التشغيل")
    }
}

struct ContinueSettingsView: View {
    @Environment(Store.self) private var store
    @State private var settings = AppSettings.shared

    var body: some View {
        Form {
            Section("الظهور") {
                Toggle("إظهار متابعة المشاهدة", isOn: store.binding(.continueWatching))
                Toggle("سؤال الاستكمال", isOn: store.binding(.resumePrompt))
            }
            Section("نمط البطاقات") {
                Picker("النمط", selection: $settings.continueStyle) {
                    Text("عريض").tag("wide")
                    Text("ملصق").tag("poster")
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("متابعة المشاهدة")
    }
}

/// «الرئيسية»: the stage, and each catalog row shown or hidden, renamed and reordered.
struct HomeSettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var settings = AppSettings.shared
    @State private var rows: [CatalogDef] = []
    @State private var renaming: CatalogDef?
    @State private var newName = ""

    var body: some View {
        List {
            Section("الواجهة الرئيسية") {
                Toggle("إظهار القسم المميز", isOn: $settings.showHero)
                Picker("شكل الواجهة الرئيسية", selection: $settings.heroStyle) {
                    Text("بعرض الشاشة").tag("fullBleed")
                    Text("بطاقة").tag("card")
                }
                Toggle("تشغيل الإعلان في الواجهة", isOn: store.binding(.heroTrailer))
            }
            Section {
                ForEach(rows, id: \.key) { r in
                    HStack {
                        Button {
                            if settings.hiddenRows.contains(r.key) { settings.hiddenRows.remove(r.key) } else { settings.hiddenRows.insert(r.key) }
                            store.catalogVersion += 1
                        } label: {
                            Image(systemName: settings.hiddenRows.contains(r.key) ? "eye.slash" : "eye").foregroundStyle(settings.hiddenRows.contains(r.key) ? p.muted : p.accent)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(settings.hiddenRows.contains(r.key) ? "إظهار" : "إخفاء")
                        VStack(alignment: .leading) {
                            Text(settings.title(r)).foregroundStyle(settings.hiddenRows.contains(r.key) ? p.muted : p.ink)
                            Text(r.addonName).font(MawjFont.body(11)).foregroundStyle(p.muted)
                        }
                        Spacer()
                        Button { newName = settings.rowNames[r.key] ?? ""; renaming = r } label: { Image(systemName: "pencil").frame(width: 44, height: 44) }
                            .buttonStyle(.plain).foregroundStyle(p.muted).accessibilityLabel("إعادة التسمية")
                    }
                }
                .onMove { from, to in
                    rows.move(fromOffsets: from, toOffset: to)
                    settings.rowOrder = rows.map(\.key)
                    store.catalogVersion += 1
                }
            } header: { Text("الكتالوجات") } footer: { Text("السحب يغيّر الترتيب، والعين تُخفي الصف من الرئيسية.") }
        }
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
        .navigationTitle("الرئيسية")
        .task {
            rows = settings.sortByOrder(await Addons.homeRows(store.activeAddonUrls))
        }
        .alert("اسم الصف", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("اسم العرض", text: $newName)
            Button("حفظ") {
                if let r = renaming { settings.rowNames[r.key] = newName.trimmingCharacters(in: .whitespaces).isEmpty ? nil : newName; store.catalogVersion += 1 }
                renaming = nil
            }
            Button("إلغاء", role: .cancel) { renaming = nil }
        }
    }
}

struct PosterSettingsView: View {
    @Environment(\.mawj) private var p
    @State private var settings = AppSettings.shared
    private let widths: [(String, String)] = [("compact", "مدمج"), ("dense", "كثيف"), ("standard", "قياسي"), ("balanced", "متوازن"), ("comfort", "مريح"), ("large", "كبير")]
    private let radii: [(String, String)] = [("sharp", "حاد"), ("subtle", "لطيف"), ("classic", "كلاسيكي"), ("rounded", "مستدير"), ("pill", "كبسولة")]

    var body: some View {
        Form {
            Section("معاينة مباشرة") {
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { i in
                        PosterCard(meta: MetaPreview(id: "preview\(i)", type: "movie", name: ["كثيب", "الدب", "انفصال"][i], year: "2024"), width: 90)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            Section("العرض") {
                Picker("العرض", selection: $settings.posterWidth) { ForEach(widths, id: \.0) { Text($0.1).tag($0.0) } }
                    .pickerStyle(.segmented)
            }
            Section("نصف قطر الزاوية") {
                Picker("الزوايا", selection: $settings.posterRadius) { ForEach(radii, id: \.0) { Text($0.1).tag($0.0) } }
                    .pickerStyle(.segmented)
            }
            Section { Toggle("إخفاء التسميات", isOn: $settings.posterHideLabels) }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("البطاقات")
    }
}

struct SplashSettingsView: View {
    @State private var settings = AppSettings.shared
    @State private var preview = false

    var body: some View {
        Form {
            Section {
                Toggle("شاشة الافتتاحية", isOn: $settings.splash)
                if settings.splash {
                    VStack(alignment: .leading) {
                        Text("المدة: \(String(format: "%.1f", settings.splashSeconds)) ثانية")
                        Slider(value: $settings.splashSeconds, in: 2...10, step: 0.5)
                    }
                    Button("معاينة") { preview = true }
                }
            } footer: { Text("اسم موج فوق البحر عند فتح التطبيق، بلا صوت.") }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("شاشة الافتتاحية")
        .fullScreenCover(isPresented: $preview) { MawjSplash(seconds: settings.splashSeconds) { preview = false } }
    }
}

/// The opening screen: «موج» rising over the moving sea, then it fades.
struct MawjSplash: View {
    let seconds: Double
    let done: () -> Void
    @Environment(\.mawj) private var p
    @State private var shown = false

    var body: some View {
        ZStack {
            p.background.ignoresSafeArea()
            MawjWorldScene(world: .sea, moving: true).ignoresSafeArea().opacity(0.9)
            VStack(spacing: 8) {
                Text("موج").font(MawjFont.logo(86)).foregroundStyle(LinearGradient(colors: [p.accentLight, p.accent, p.accentDeep], startPoint: .top, endPoint: .bottom))
                    .shadow(color: p.accent.opacity(0.4), radius: 20)
                Text("عالم من الحكايات، بلا حدود").font(MawjFont.body(15)).foregroundStyle(p.ink.opacity(0.8))
            }
            .scaleEffect(shown ? 1 : 0.85)
            .opacity(shown ? 1 : 0)
        }
        .task {
            withAnimation(.easeOut(duration: 0.9)) { shown = true }
            try? await Task.sleep(for: .seconds(seconds))
            done()
        }
    }
}

struct FontsSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var settings = AppSettings.shared
    @State private var importing = false
    private let bundled: [(String, String)] = [(MawjFont.cairo, "القاهرة"), ("thmanyahseriftext-Regular", "ثمانية"), (MawjFont.hand, "كاتبة"), ("", "خط النظام")]

    var body: some View {
        Form {
            Section("الخط العربي") {
                ForEach(bundled, id: \.0) { f in row(f.0, f.1) }
            }
            if !settings.addedFonts.isEmpty {
                Section("الخطوط المضافة") {
                    ForEach(settings.addedFonts, id: \.self) { n in
                        row(n, n).swipeActions { Button("حذف", role: .destructive) { settings.removeFont(n) } }
                    }
                }
            }
            Section {
                Button { importing = true } label: { Label("إضافة خط من الجهاز", systemImage: "textformat") }
            } footer: { Text("ملفات ttf أو otf من تطبيق الملفات؛ يُعاد فتح الصفحات لتظهر بالخط الجديد.") }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("الخطوط")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.font, .data]) { result in
            guard case .success(let u) = result else { return }
            switch settings.addFont(u) {
            case .success(let name): settings.bodyFont = name; model.show("تمت إضافة الخط.")
            case .failure(let f): model.show(f.message)
            }
        }
    }

    private func row(_ name: String, _ title: String) -> some View {
        Button { settings.bodyFont = name.isEmpty ? ".SFUI" : name } label: {
            HStack {
                Text(title).font(name.isEmpty ? .body : .custom(name, size: 17)).foregroundStyle(p.ink)
                Spacer()
                if settings.bodyFont == name || (name.isEmpty && settings.bodyFont == ".SFUI") { Image(systemName: "checkmark").foregroundStyle(p.accent) }
            }
            .frame(minHeight: 44)
        }
    }
}

// MARK: - خوادم الوسائط

struct MediaServersView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var servers = MediaServers.shared
    @State private var address = ""
    @State private var user = ""
    @State private var password = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                Toggle("مصادر من الخوادم في قائمة المصادر", isOn: store.binding(.mediaServers))
            }
            if !servers.servers.isEmpty {
                Section("الخوادم") {
                    ForEach(servers.servers) { s in
                        Button { model.push(.serverBrowse(s.id)) } label: {
                            VStack(alignment: .leading) {
                                Text(s.label).foregroundStyle(p.ink)
                                Text(s.address).font(MawjFont.body(11)).foregroundStyle(p.muted)
                            }
                        }
                        .swipeActions { Button("إزالة", role: .destructive) { servers.remove(s) } }
                    }
                }
            }
            Section {
                TextField("عنوان الخادم (مثل 192.168.1.10:8096)", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("اسم المستخدم", text: $user).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("كلمة المرور", text: $password)
                Button {
                    busy = true
                    Task {
                        message = await servers.signIn(address: address, user: user, password: password)
                        busy = false
                        if message == nil { address = ""; user = ""; password = ""; model.show("أُضيف الخادم.") }
                    }
                } label: { if busy { MawjLoader() } else { Text("تسجيل الدخول") } }
                .disabled(busy || address.isEmpty || user.isEmpty)
                if let message { Text(message).font(MawjFont.body(12)).foregroundStyle(.orange) }
            } header: { Text("إضافة خادم Jellyfin أو Emby") } footer: { Text("يُحفظ رمز الدخول في سلسلة مفاتيح الجهاز، ولا تُحفظ كلمة المرور.") }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("خوادم الوسائط")
    }
}

/// A server's libraries and their titles; a title opens its page (by its IMDb id) or plays directly.
struct ServerBrowseView: View {
    let serverId: String
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var libraries: [ServerLibrary] = []
    @State private var library: String?
    @State private var items: [ServerItem] = []
    @State private var loading = false
    @State private var done = false

    private var server: MediaServer? { MediaServers.shared.servers.first { $0.id == serverId } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(libraries) { l in
                            Button { library = l.id } label: {
                                Text(l.name).font(MawjFont.body(13)).foregroundStyle(library == l.id ? p.onAccent : p.ink)
                                    .padding(.horizontal, 14).frame(minHeight: 44)
                                    .background(library == l.id ? AnyShapeStyle(p.accent) : AnyShapeStyle(p.elevated), in: Capsule())
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                    ForEach(items) { it in
                        Button { open(it) } label: {
                            PosterCard(meta: MetaPreview(id: it.imdb ?? "server:\(it.id)", type: it.type == "Series" ? "series" : "movie", name: it.name, poster: it.poster, year: it.year), width: 108)
                        }
                        .buttonStyle(PressStyle())
                        .onAppear { if it.id == items.last?.id { Task { await more() } } }
                    }
                }
                if loading { MawjLoader().frame(maxWidth: .infinity).padding() }
            }
            .padding(20)
        }
        .navigationTitle(server?.name ?? "")
        .task {
            guard let s = server else { return }
            libraries = await MediaServers.shared.libraries(s).filter { $0.kind == nil || ["movies", "tvshows", "mixed", "homevideos"].contains($0.kind!) }
            library = libraries.first?.id
        }
        .task(id: library) { items = []; done = false; await more() }
    }

    private func more() async {
        guard let s = server, let library, !loading, !done else { return }
        loading = true
        defer { loading = false }
        let got = await MediaServers.shared.items(s, library: library, start: items.count)
        if got.isEmpty { done = true }
        items += got
    }

    private func open(_ it: ServerItem) {
        if let imdb = it.imdb {
            model.push(.detail(MetaPreview(id: imdb, type: it.type == "Series" ? "series" : "movie", name: it.name, poster: it.poster, year: it.year)))
        } else if it.type == "Movie", let s = server {
            let meta = MetaPreview(id: "server:\(it.id)", type: "movie", name: it.name, poster: it.poster, year: it.year)
            let stream = Stream(addonName: s.label, url: MediaServers.shared.streamURL(s, itemId: it.id), name: s.name, title: it.name)
            model.playing = PlayRequest(meta: meta, videoId: meta.id, episode: nil, stream: stream, startMs: 0)
        } else {
            model.show("لا يوجد معرّف IMDb لهذا العمل في الخادم.")
        }
    }
}
