import SwiftUI

// MARK: - Settings pages: «المصدر الذكي», «شارات المصادر», «أقسام صفحة العمل»

struct SmartSourceSettingsView: View {
    @Environment(Store.self) private var store
    @State private var rules = StreamRules.shared

    var body: some View {
        Form {
            Section {
                Toggle("تفعيل المصدر الذكي", isOn: $rules.smart.enabled)
            } footer: {
                Text("يُرتَّب كل مصدر حسب هذه القواعد، ثم يبدأ التشغيل بأفضلها بعد ثانيتين من وصول المصادر (مع إمكانية الإلغاء).")
            }
            Section("أدنى جودة") {
                Picker("أدنى جودة", selection: $rules.smart.minQuality) {
                    Text("أي جودة").tag(0); Text("720p").tag(720); Text("1080p").tag(1080); Text("4K").tag(2160)
                }
                .pickerStyle(.segmented)
            }
            Section("أقصى حجم") {
                Picker("أقصى حجم", selection: $rules.smart.maxSizeGb) {
                    Text("دون حد").tag(0); Text("2 GB").tag(2); Text("5 GB").tag(5); Text("10 GB").tag(10); Text("20 GB").tag(20)
                }
                .pickerStyle(.segmented)
            }
            Section {
                Toggle("تفضيل المصادر ذات الترجمة العربية", isOn: $rules.smart.preferArabicSubs)
                TextField("كلمات مفضّلة (مفصولة بفواصل)", text: $rules.smart.preferWords).autocorrectionDisabled()
                TextField("كلمات مستبعدة", text: $rules.smart.avoidWords).autocorrectionDisabled()
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("المصدر الذكي")
    }
}

struct BadgePackSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var rules = StreamRules.shared
    @State private var link = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                Toggle("شارة حجم الملف", isOn: $rules.showSizeBadge)
            }
            if !rules.packs.isEmpty {
                Section("الحزم") {
                    ForEach(rules.packs) { pack in
                        Button { rules.activate(pack.url) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(URL(string: pack.url)?.host ?? pack.url).foregroundStyle(p.ink)
                                    Text("\(pack.badges.count) شارة").font(MawjFont.body(11)).foregroundStyle(p.muted)
                                }
                                Spacer()
                                if pack.active { Image(systemName: "checkmark.circle.fill").foregroundStyle(p.accent) }
                            }
                        }
                        .swipeActions { Button("إزالة", role: .destructive) { rules.remove(pack.url) } }
                    }
                }
                if let active = rules.packs.first(where: \.active) {
                    Section("معاينة") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 6) { ForEach(active.badges.prefix(30), id: \.self) { BadgeChip(badge: $0) } }
                        }
                    }
                }
            }
            Section {
                TextField("رابط حزمة الشارات (JSON)", text: $link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button {
                    busy = true
                    Task {
                        message = await rules.importPack(link)
                        busy = false
                        if message == nil { link = ""; model.show("استوردت الحزمة.") }
                    }
                } label: { if busy { MawjLoader() } else { Text("استيراد") } }
                .disabled(busy || link.isEmpty)
                if let message { Text(message).font(MawjFont.body(12)).foregroundStyle(.orange) }
            } header: { Text("استيراد حزمة") } footer: {
                Text("حزم الشارات نفسها التي يقرؤها التابلت: كل شارة نمط يُطابق اسم المصدر وصورة تظهر على بطاقته.")
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("شارات المصادر")
    }
}

/// A badge from a pack: its picture, or its name as a coloured tag.
struct BadgeChip: View {
    let badge: StreamBadge

    var body: some View {
        let filled = badge.tagStyle.lowercased() == "filled"
        Group {
            if let u = URL(string: badge.imageURL), !badge.imageURL.isEmpty {
                AsyncImage(url: u) { img in img.resizable().scaledToFit() } placeholder: { Text(badge.name).font(.system(size: 10, weight: .bold)) }
                    .frame(minWidth: 30, maxWidth: 92).frame(height: 16)
            } else {
                Text(badge.name).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 3).padding(.vertical, 2)
        .background(filled ? (Color(badgeHex: badge.tagColor) ?? .clear) : .clear, in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(badgeHex: badge.borderColor) ?? .clear, lineWidth: 1))
        .accessibilityLabel(badge.name)
    }
}

struct TitleSectionsSettingsView: View {
    @State private var sections = TitleSections.shared

    var body: some View {
        Form {
            Section {
                ForEach(TitleSections.all, id: \.key) { s in
                    Toggle(isOn: Binding(get: { sections.shows(s.key) }, set: { on in
                        if on { sections.hidden.remove(s.key) } else { sections.hidden.insert(s.key) }
                    })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title)
                            Text(s.detail).font(MawjFont.body(11)).foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: { Text("الأقسام المخفية لا تظهر في صفحة أي عمل.") }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("أقسام صفحة العمل")
    }
}

// MARK: - «قارن بين عملين»

struct CompareSheet: View {
    let first: TmdbFacts
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [TmdbTitle] = []
    @State private var second: TmdbFacts?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let second {
                        table(first, second)
                        Button("اختيار عمل آخر") { self.second = nil }.font(MawjFont.body(14)).frame(minHeight: 44)
                    } else {
                        TextField("يُبحث عن العمل الثاني…", text: $query)
                            .padding(12).background(p.elevated, in: RoundedRectangle(cornerRadius: 12)).autocorrectionDisabled()
                        ForEach(results) { t in
                            Button {
                                Task { second = await Tmdb.facts(tmdbId: t.id, kind: t.mediaType == "tv" ? "tv" : "movie") }
                            } label: {
                                HStack(spacing: 10) {
                                    RemoteImage(url: t.poster).frame(width: 40, height: 60).clipShape(RoundedRectangle(cornerRadius: 6))
                                    Text(t.name + (t.year.map { " (\($0))" } ?? "")).foregroundStyle(p.ink).lineLimit(2)
                                    Spacer()
                                }
                                .frame(minHeight: 44)
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("قارن بين عملين")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button { dismiss() } label: { Image(systemName: "xmark") } } }
            .task(id: query) {
                guard query.count >= 2 else { results = []; return }
                try? await Task.sleep(for: .milliseconds(350))
                results = await Tmdb.suggest(query).filter { $0.id != first.id }.prefix(12).map { $0 }
            }
        }
    }

    private func money(_ v: Int?) -> String { v.map { "$" + String(format: "%.0f", Double($0) / 1_000_000) + " مليون" } ?? "—" }

    private func table(_ a: TmdbFacts, _ b: TmdbFacts) -> some View {
        let rows: [(String, String, String)] = [
            ("السنة", a.year ?? "—", b.year ?? "—"),
            ("التقييم", a.score.map { String(format: "%.1f", $0) } ?? "—", b.score.map { String(format: "%.1f", $0) } ?? "—"),
            ("المقيّمون", a.votes.map(String.init) ?? "—", b.votes.map(String.init) ?? "—"),
            ("المدة", a.runtime.map { "\($0) د" } ?? "—", b.runtime.map { "\($0) د" } ?? "—"),
            ("المواسم", a.seasons.map(String.init) ?? "—", b.seasons.map(String.init) ?? "—"),
            ("الحلقات", a.episodes.map(String.init) ?? "—", b.episodes.map(String.init) ?? "—"),
            ("الميزانية", money(a.budget), money(b.budget)),
            ("الإيرادات", money(a.revenue), money(b.revenue)),
            ("البلد", a.country ?? "—", b.country ?? "—"),
            ("الأنواع", a.genres.prefix(3).joined(separator: "، "), b.genres.prefix(3).joined(separator: "، ")),
            ("البطولة", a.lead.joined(separator: "، "), b.lead.joined(separator: "، ")),
        ]
        return VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                Color.clear.frame(width: 72, height: 1)
                ForEach([a, b], id: \.id) { f in
                    VStack(spacing: 6) {
                        RemoteImage(url: f.poster).frame(width: 84, height: 126).clipShape(RoundedRectangle(cornerRadius: 10))
                        Text(f.name).font(MawjFont.body(13).weight(.bold)).foregroundStyle(p.ink).multilineTextAlignment(.center).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 10)
            ForEach(rows.filter { $0.1 != "—" || $0.2 != "—" }, id: \.0) { r in
                HStack(alignment: .top, spacing: 10) {
                    Text(r.0).font(MawjFont.body(12)).foregroundStyle(p.muted).frame(width: 72, alignment: .leading)
                    Text(r.1).font(MawjFont.body(13)).foregroundStyle(p.ink).frame(maxWidth: .infinity)
                    Text(r.2).font(MawjFont.body(13)).foregroundStyle(p.ink).frame(maxWidth: .infinity)
                }
                .multilineTextAlignment(.center)
                .padding(.vertical, 8)
                Divider()
            }
        }
        .padding(14).mawjGlass()
    }
}

/// The button on a title's page that opens the comparison.
struct CompareButton: View {
    let tmdbId: Int
    let kind: String
    @Environment(\.mawj) private var p
    @State private var facts: TmdbFacts?
    @State private var loading = false

    var body: some View {
        Button {
            loading = true
            Task { facts = await Tmdb.facts(tmdbId: tmdbId, kind: kind); loading = false }
        } label: {
            Label(loading ? "يُجهَّز…" : "قارن بعمل آخر", systemImage: "rectangle.split.2x1")
                .font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(p.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .sheet(item: $facts) { f in CompareSheet(first: f).presentationDetents([.large]) }
    }
}

extension TmdbFacts: Identifiable {}

// MARK: - Media hub: logos, videos and anime openings / endings

struct AnimeTheme: Hashable, Identifiable {
    var id: String { link }
    let label: String
    let song: String
    let link: String
}

enum AnimeThemes {
    /// Openings and endings from AnimeThemes.moe (by the English title).
    static func find(_ name: String) async -> [AnimeTheme] {
        let q = Http.enc(name)
        let url = "https://api.animethemes.moe/search?q=\(q)&fields%5Bsearch%5D=anime&include%5Banime%5D=animethemes.animethemeentries.videos,animethemes.song"
        guard let o = await Http.getJSON(url, ttl: 86400, timeout: 20), let anime = o.obj("search")?.arr("anime").first else { return [] }
        var out: [AnimeTheme] = []
        for t in anime.arr("animethemes") {
            let slug = t.str("slug") ?? t.str("type") ?? ""
            guard let video = t.arr("animethemeentries").first?.arr("videos").first, let link = video.str("link") else { continue }
            out.append(AnimeTheme(label: slug.replacingOccurrences(of: "OP", with: "شارة البداية ").replacingOccurrences(of: "ED", with: "شارة النهاية "),
                                  song: t.obj("song")?.str("title") ?? "", link: link))
        }
        return out
    }
}

struct TitleMediaExtras: View {
    let meta: MetaPreview
    let tmdbId: Int
    let kind: String
    var anime = false
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.openURL) private var openURL
    @State private var logos: [String] = []
    @State private var videos: [TmdbVideo] = []
    @State private var themes: [AnimeTheme] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !logos.isEmpty {
                SectionTitle(text: "الشعارات")
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(logos, id: \.self) { u in
                            RemoteImage(url: u, contentMode: .fit).frame(width: 150, height: 70).padding(10)
                                .background(p.elevated.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                                .contextMenu {
                                    if store.feature(.saveImages) {
                                        Button("حفظ في الصور", systemImage: "square.and.arrow.down") {
                                            Task {
                                                if let img = await ImageLoader.load(u), await SceneTools.saveImage(img) { model.show("حُفظ الشعار في الصور.") }
                                                else { model.show("تعذّر حفظ الصورة.") }
                                            }
                                        }
                                    }
                                }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if !videos.isEmpty {
                SectionTitle(text: "الفيديوهات")
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(videos) { v in
                            Button { if let u = URL(string: "https://www.youtube.com/watch?v=\(v.key)") { openURL(u) } } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    RemoteImage(url: "https://i.ytimg.com/vi/\(v.key)/hqdefault.jpg").frame(width: 200, height: 112)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                        .overlay { Image(systemName: "play.circle.fill").font(.system(size: 34)).foregroundStyle(.white.opacity(0.9)) }
                                    Text(v.name).font(MawjFont.body(12)).foregroundStyle(p.ink).lineLimit(2).frame(width: 200, alignment: .leading)
                                }
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if !themes.isEmpty {
                SectionTitle(text: "شارات الأنمي")
                ForEach(themes) { t in
                    Button {
                        let m = MetaPreview(id: "theme:" + (URL(string: t.link)?.lastPathComponent ?? t.label), type: "movie", name: "\(meta.name) · \(t.label)", poster: meta.poster, background: meta.background)
                        model.playing = PlayRequest(meta: m, videoId: m.id, episode: nil,
                                                    stream: Stream(addonName: "AnimeThemes", url: t.link, name: t.label, title: t.song), startMs: 0)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "music.note.tv").foregroundStyle(p.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.label).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink)
                                if !t.song.isEmpty { Text(t.song).font(MawjFont.body(12)).foregroundStyle(p.muted) }
                            }
                            Spacer()
                            Image(systemName: "play.fill").foregroundStyle(p.muted)
                        }
                        .padding(12).frame(minHeight: 44).mawjGlass()
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .task(id: tmdbId) {
            async let l = Tmdb.logos(tmdbId: tmdbId, kind: kind)
            async let v = Tmdb.videos(tmdbId: tmdbId, kind: kind)
            logos = await l
            videos = await v
            if anime && store.feature(.animeThemes) {
                let name = await Tmdb.englishName(imdb: meta.id) ?? meta.name
                themes = await AnimeThemes.find(name)
            }
        }
    }
}
