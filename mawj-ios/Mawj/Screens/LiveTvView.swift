import SwiftUI
import UniformTypeIdentifiers

/// «البث المباشر»: the channels of every playlist and Xtream account, by category, with favourites,
/// search, the last channel watched («متابعة») and what is on now and next.
struct LiveTvView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var live = LiveTv.shared
    @State private var query = ""
    @State private var category: String? = nil
    @State private var favoritesOnly = false
    @State private var picking = false
    @State private var guideFor: LiveChannel?

    private var categories: [String] {
        var seen = Set<String>()
        return live.channels.compactMap { $0.group ?? "بدون تصنيف" }.filter { seen.insert($0).inserted }
    }

    private var shown: [LiveChannel] {
        live.channels.filter { ch in
            (!favoritesOnly || live.favorites.contains(ch.id))
                && (category == nil || (ch.group ?? "بدون تصنيف") == category)
                && (query.isEmpty || ch.name.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .bottom) {
                    PageTitle(text: "البث المباشر")
                    Spacer()
                    Button { model.push(.liveSources) } label: {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 17, weight: .semibold)).foregroundStyle(p.ink)
                            .frame(width: 44, height: 44).background(p.elevated, in: Circle())
                    }
                    .accessibilityLabel("مصادر البث")
                }
                if !live.hasSource {
                    EmptyState(symbol: "antenna.radiowaves.left.and.right", title: "لا توجد قائمة قنوات",
                               detail: "تُضاف قائمة M3U برابط أو ملف، أو حساب Xtream، من مصادر البث.")
                    GoldButton(title: "إضافة مصدر") { model.push(.liveSources) }
                } else {
                    if let id = live.lastWatched, let ch = live.channels.first(where: { $0.id == id }) {
                        continueCard(ch)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(p.muted)
                        TextField("بحث في القنوات", text: $query).foregroundStyle(p.ink)
                    }
                    .padding(.horizontal, 16).frame(height: 46)
                    .background(p.elevated, in: Capsule())
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            chip("المفضلة", on: favoritesOnly, symbol: "star.fill") { favoritesOnly.toggle() }
                            chip(category ?? "كل القنوات", on: category != nil, symbol: "line.3.horizontal.decrease") { picking = true }
                            if category != nil { chip("الكل", on: false, symbol: nil) { category = nil } }
                        }
                    }
                    .scrollIndicators(.hidden)
                    if live.loading && live.channels.isEmpty { MawjLoader().frame(maxWidth: .infinity).padding() }
                    if let e = live.error { Text(e).font(MawjFont.body(13)).foregroundStyle(.orange) }
                    if !live.loading && shown.isEmpty && !live.channels.isEmpty {
                        EmptyState(symbol: "magnifyingglass", title: "لا توجد قنوات مطابقة", detail: "يُغيَّر البحث أو التصنيف.")
                    }
                    ForEach(shown.prefix(1500)) { ch in row(ch) }
                }
            }
            .padding(20)
            .padding(.bottom, 80)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await live.reload() }
        .task {
            store.liveTvHasSource = live.hasSource
            if live.channels.isEmpty && live.hasSource { await live.reload() }
        }
        .sheet(isPresented: $picking) { categorySheet }
        .sheet(item: $guideFor) { ch in guideSheet(ch).presentationDetents([.medium, .large]) }
    }

    private func chip(_ t: String, on: Bool, symbol: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12)) }
                Text(t).font(MawjFont.body(13)).lineLimit(1)
            }
            .foregroundStyle(on ? p.onAccent : p.ink)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(p.elevated), in: Capsule())
        }
        .buttonStyle(PressStyle())
    }

    private func continueCard(_ ch: LiveChannel) -> some View {
        Button { play(ch) } label: {
            HStack(spacing: 14) {
                logo(ch, size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("آخر قناة شوهدت").font(MawjFont.body(12)).foregroundStyle(p.accent)
                    Text(ch.name).font(MawjFont.title(19)).foregroundStyle(p.ink).lineLimit(1)
                    if let now = live.now(ch).0 { Text(now.title).font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(1) }
                }
                Spacer()
                Text("متابعة").font(MawjFont.body(13).weight(.bold)).foregroundStyle(p.onAccent)
                    .padding(.horizontal, 16).frame(height: 38).background(p.accent, in: Capsule())
            }
            .padding(14)
            .background(p.elevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.accent.opacity(0.25)))
        }
        .buttonStyle(PressStyle())
    }

    private func logo(_ ch: LiveChannel, size: CGFloat) -> some View {
        ZStack {
            p.card
            if let l = ch.logo { RemoteImage(url: l, contentMode: .fit).padding(6) }
            else { Text(String(ch.name.prefix(2))).font(MawjFont.body(15).weight(.bold)).foregroundStyle(p.muted) }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func row(_ ch: LiveChannel) -> some View {
        let (now, next) = live.now(ch)
        let fav = live.favorites.contains(ch.id)
        return HStack(spacing: 12) {
            Button { play(ch) } label: {
                HStack(spacing: 12) {
                    logo(ch, size: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ch.name).font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1)
                        if let now {
                            Text(now.title).font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(1)
                            ProgressView(value: now.progress(Date())).tint(p.accent).frame(maxWidth: 160)
                        } else if let g = ch.group {
                            Text(g).font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(1)
                        }
                        if let next { Text("التالي: \(next.title)").font(MawjFont.body(11)).foregroundStyle(p.muted.opacity(0.8)).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            if !live.programs(ch).isEmpty {
                Button { guideFor = ch } label: { Image(systemName: "list.bullet.rectangle").frame(width: 44, height: 44) }
                    .foregroundStyle(p.muted).accessibilityLabel("دليل البرامج")
            }
            Button { if fav { live.favorites.remove(ch.id) } else { live.favorites.insert(ch.id) } } label: {
                Image(systemName: fav ? "star.fill" : "star").frame(width: 44, height: 44)
            }
            .foregroundStyle(fav ? p.accent : p.muted)
            .accessibilityLabel(fav ? "إزالة من المفضلة" : "إضافة إلى المفضلة")
        }
        .padding(.vertical, 4)
    }

    private var categorySheet: some View {
        NavigationStack {
            List {
                Button("كل القنوات") { category = nil; picking = false }
                ForEach(categories, id: \.self) { c in
                    Button { category = c; picking = false } label: {
                        HStack {
                            Text(c).foregroundStyle(p.ink)
                            Spacer()
                            Text("\(live.channels.filter { ($0.group ?? "بدون تصنيف") == c }.count)").foregroundStyle(p.muted)
                        }
                    }
                }
            }
            .navigationTitle("التصنيفات")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { picking = false } } }
        }
    }

    private func guideSheet(_ ch: LiveChannel) -> some View {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar")
        f.dateFormat = "h:mm a"
        let now = Date()
        return NavigationStack {
            List {
                ForEach(live.programs(ch).filter { $0.end > now }.prefix(40), id: \.self) { pr in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(pr.title).font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.ink)
                            Spacer()
                            if pr.start <= now { Text("الآن").font(MawjFont.body(11).weight(.bold)).foregroundStyle(p.accent) }
                        }
                        Text("\(f.string(from: pr.start)) – \(f.string(from: pr.end))").font(MawjFont.body(12)).foregroundStyle(p.muted)
                        if pr.start <= now {
                            ProgressView(value: pr.progress(now)).tint(p.accent)
                            Text("متبقٍ \(Int(pr.end.timeIntervalSince(now) / 60)) دقيقة").font(MawjFont.body(11)).foregroundStyle(p.muted)
                        }
                        if let d = pr.desc { Text(d).font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(3) }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(ch.name)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تشغيل") { guideFor = nil; play(ch) } }
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { guideFor = nil } }
            }
        }
    }

    private func play(_ chosen: LiveChannel) {
        if chosen.stalkerCmd != nil {
            Task { start(await live.playable(chosen)) }
        } else {
            start(chosen)
        }
    }

    private func start(_ ch: LiveChannel) {
        live.lastWatched = ch.id
        let meta = MetaPreview(id: "live:\(ch.id)", type: "tv", name: ch.name, poster: ch.logo, background: nil, logo: ch.logo)
        let stream = Stream(addonName: ch.playlist ?? "البث المباشر", url: ch.url, name: ch.name, title: ch.name, headers: ch.headers)
        model.playing = PlayRequest(meta: meta, videoId: meta.id, episode: nil, stream: stream, startMs: 0)
    }
}

/// «مصادر البث»: M3U links and files, the Xtream account, guide links, and the tab switch.
struct LiveTvSourcesView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var live = LiveTv.shared
    @State private var name = ""
    @State private var url = ""
    @State private var epg = ""
    @State private var importing = false
    @State private var x = LiveTv.shared.xtream
    @State private var st = LiveTv.shared.stalker

    var body: some View {
        Form {
            Section("قوائم M3U") {
                ForEach(live.playlists) { pl in
                    Toggle(isOn: Binding(get: { pl.enabled }, set: { v in
                        if let i = live.playlists.firstIndex(where: { $0.id == pl.id }) { live.playlists[i].enabled = v }
                    })) {
                        VStack(alignment: .leading) {
                            Text(pl.name)
                            Text(pl.type == "file" ? "ملف" : pl.source).font(MawjFont.body(11)).foregroundStyle(p.muted).lineLimit(1)
                        }
                    }
                }
                .onDelete { idx in for i in idx { live.removePlaylist(live.playlists[i].id) }; changed() }
                TextField("الاسم (اختياري)", text: $name)
                TextField("رابط القائمة", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("إضافة الرابط") { live.addPlaylist(name: name, url: url); name = ""; url = ""; changed() }
                    .disabled(url.trimmingCharacters(in: .whitespaces).isEmpty)
                Button { importing = true } label: { Label("استيراد ملف قائمة", systemImage: "doc.badge.plus") }
            }
            Section {
                TextField("عنوان الخادم", text: $x.server).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("اسم المستخدم", text: $x.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("كلمة المرور", text: $x.password)
                Toggle("مفعّل", isOn: $x.enabled)
                Button("حفظ الحساب") { live.xtream = x; changed() }
                if live.xtream.configured { Button("إزالة الحساب", role: .destructive) { x = XtreamAccount(); live.xtream = x; changed() } }
            } header: { Text("حساب Xtream") } footer: { Text("تُحفظ بيانات الدخول في سلسلة مفاتيح الجهاز.") }
            Section {
                TextField("رابط البوابة (…/c أو portal.php)", text: $st.portal).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("عنوان MAC (00:1A:79:…)", text: $st.mac).textInputAutocapitalization(.characters).autocorrectionDisabled()
                TextField("اسم المستخدم (اختياري)", text: $st.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("كلمة المرور (اختيارية)", text: $st.password)
                Toggle("مفعّلة", isOn: $st.enabled)
                Button("حفظ البوابة") { live.stalker = st; changed() }
                if live.stalker.configured { Button("إزالة البوابة", role: .destructive) { st = StalkerAccount(); live.stalker = st; changed() } }
            } header: { Text("بوابة Stalker") } footer: { Text("بوابات MAG: القنوات وتصنيفاتها ودليل اليومين، ويُطلب رابط كل قناة عند تشغيلها. تُحفظ البيانات في سلسلة مفاتيح الجهاز.") }
            Section("دليل البرامج (XMLTV)") {
                Toggle("اكتشاف الدليل من القوائم تلقائياً", isOn: $live.epgAuto)
                ForEach(live.epgUrls, id: \.self) { Text($0).font(MawjFont.body(12)).lineLimit(1) }
                    .onDelete { live.epgUrls.remove(atOffsets: $0) }
                TextField("رابط الدليل (‎.xml أو ‎.xml.gz)", text: $epg).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("إضافة الدليل") { live.epgUrls.append(epg.trimmingCharacters(in: .whitespaces)); epg = ""; Task { await live.loadGuide() } }
                    .disabled(epg.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Section {
                Toggle("إظهار «البث المباشر» في الشريط", isOn: Binding(get: { store.liveTvInNav }, set: { store.liveTvInNav = $0 }))
                Button("تحديث القنوات") { Task { await live.reload() } }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("مصادر البث")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .plainText, .text]) { result in
            guard case .success(let u) = result else { return }
            if live.addPlaylistFile(u) { changed() } else { model.show("تعذّر قراءة الملف.") }
        }
    }

    private func changed() {
        store.liveTvHasSource = live.hasSource
        Task { await live.reload() }
    }
}
