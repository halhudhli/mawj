import SwiftUI
import UIKit

/// «أفكار موج» on a title's page: the next-episode ticket, the finish plan, the episode map,
/// where it is shown officially, the media gallery, the share card and the title's own rating.
struct TitleIdeas: View {
    let meta: MetaPreview
    let full: Meta?
    let extras: TmdbExtras?
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.openURL) private var openURL
    @State private var next: TmdbNextEpisode?
    @State private var scores: [TmdbEpisodeScore] = []
    @State private var providers: [TmdbProvider] = []
    @State private var providerLink: String?
    @State private var backdrops: [String] = []
    @State private var posters: [String] = []
    @State private var share: SharedImage?
    @State private var perDay = 2
    @State private var busy: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if store.feature(.countdown), let next { ticket(next) }
            if store.feature(.finishPlan), meta.isSeries, let full { finishPlan(full) }
            if store.feature(.episodeMap), !scores.isEmpty { episodeMap }
            if store.feature(.whereToWatch), !providers.isEmpty { whereToWatch }
            if store.feature(.mediaGallery), TitleSections.shared.shows("media"), !backdrops.isEmpty || !posters.isEmpty { gallery }
            if store.feature(.rateAfter) { myRating }
            if store.feature(.shareCard) {
                Button { Task { await makeCard() } } label: {
                    Label(busy == "card" ? "تُجهَّز البطاقة…" : "مشاركة بطاقة العمل", systemImage: "square.and.arrow.up")
                        .font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .mawjGlass(radius: 18, interactive: true)
                }
                .buttonStyle(PressStyle())
                .disabled(busy != nil)
            }
        }
        .task(id: extras?.tmdbId) { await load() }
        .sheet(item: $share) { item in ShareSheet(items: [item.image]).presentationDetents([.medium, .large]) }
    }

    private func load() async {
        guard let x = extras else { return }
        if x.mediaType == "tv" {
            if store.feature(.countdown) || store.feature(.calendar) { next = await Tmdb.nextEpisode(tmdbId: x.tmdbId) }
            if store.feature(.episodeMap) { scores = await Tmdb.episodeScores(tmdbId: x.tmdbId) }
        }
        if store.feature(.whereToWatch) {
            let r = await Tmdb.providers(tmdbId: x.tmdbId, kind: x.mediaType)
            providers = r.list
            providerLink = r.link
        }
        if store.feature(.mediaGallery) {
            let r = await Tmdb.images(tmdbId: x.tmdbId, kind: x.mediaType)
            backdrops = r.backdrops
            posters = r.posters
        }
    }

    // MARK: the ticket («العد التنازلي»)

    private func ticket(_ n: TmdbNextEpisode) -> some View {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: n.airDate)).day ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("الحلقة القادمة").font(MawjFont.body(12)).foregroundStyle(p.muted)
                    Text("م\(n.season) · ح\(n.number)").font(MawjFont.title(26)).foregroundStyle(p.ink)
                    if !n.name.isEmpty { Text(n.name).font(MawjFont.body(13)).foregroundStyle(p.ink.opacity(0.8)).lineLimit(1) }
                    Text(n.airDate.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "ar"))))
                        .font(MawjFont.body(12)).foregroundStyle(p.muted)
                }
                Spacer()
                VStack(spacing: 2) {
                    Text(days <= 0 ? "اليوم" : "\(days)").font(MawjFont.title(days <= 0 ? 26 : 40)).foregroundStyle(p.accent)
                    if days > 0 { Text(days == 1 ? "يوم" : (days <= 10 ? "أيام" : "يوماً")).font(MawjFont.body(12)).foregroundStyle(p.muted) }
                }
                .frame(minWidth: 70)
            }
            // The perforation of a ticket.
            HStack(spacing: 6) { ForEach(0..<24, id: \.self) { _ in Circle().fill(p.line).frame(width: 4, height: 4) } }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            HStack(spacing: 10) {
                if store.feature(.calendar) {
                    smallButton("إلى التقويم", "calendar.badge.plus") {
                        let at = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: n.airDate) ?? n.airDate
                        let ok = await MawjCalendar.add(title: "\(meta.name) · م\(n.season) ح\(n.number)", notes: n.name.isEmpty ? nil : n.name, at: at)
                        model.show(ok ? "أُضيف الموعد إلى التقويم." : "تعذّر الوصول إلى التقويم.")
                    }
                }
                smallButton("تنبيه عند النزول", "bell.badge") {
                    let ok = await MawjAlerts.remind(meta, n)
                    model.show(ok ? "سيصل تنبيه يوم نزول الحلقة." : "تعذّر ضبط التنبيه؛ تُراجع أذونات الإشعارات.")
                }
            }
        }
        .padding(18)
        .mawjGlass(radius: 22)
        .accessibilityElement(children: .contain)
    }

    private func smallButton(_ title: String, _ symbol: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Label(title, systemImage: symbol).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.ink)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .mawjGlassCapsule()
        }
        .buttonStyle(PressStyle())
    }

    // MARK: the finish plan

    private func finishPlan(_ full: Meta) -> some View {
        let now = Date()
        let left = full.videos.filter { $0.season > 0 && !store.isWatched($0.id) && (Tmdb.airDate($0.released).map { $0 <= now } ?? true) }
        let perEpisode = extras?.runtime ?? full.runtime.flatMap { Int($0.filter(\.isNumber)) } ?? 45
        let minutes = left.count * max(perEpisode, 1)
        let days = Int((Double(left.count) / Double(perDay)).rounded(.up))
        let end = Calendar.current.date(byAdding: .day, value: max(days - 1, 0), to: now) ?? now
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "الوقت المتبقي")
            if left.isEmpty {
                Text("شوهدت كل الحلقات المتاحة.").font(MawjFont.body(14)).foregroundStyle(p.muted)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 18) {
                    figure("\(left.count)", left.count == 1 ? "حلقة" : "حلقة متبقية")
                    figure(minutes >= 60 ? "\(minutes / 60)" : "\(minutes)", minutes >= 60 ? "ساعة تقريباً" : "دقيقة")
                }
                Stepper(value: $perDay, in: 1...12) {
                    Text("بمعدل \(perDay) \(perDay == 1 ? "حلقة" : "حلقات") يومياً يكتمل في \(end.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "ar"))))")
                        .font(MawjFont.body(13)).foregroundStyle(p.ink)
                }
                .tint(p.accent)
            }
        }
        .padding(16)
        .mawjGlass(radius: 20)
    }

    private func figure(_ n: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(n).font(MawjFont.title(30)).foregroundStyle(p.accent)
            Text(label).font(MawjFont.body(12)).foregroundStyle(p.muted)
        }
    }

    // MARK: the episode map

    private var episodeMap: some View {
        let seasons = Dictionary(grouping: scores, by: \.season).sorted { $0.key < $1.key }
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "خريطة تقييم الحلقات")
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(seasons, id: \.key) { season, eps in
                        HStack(spacing: 5) {
                            Text("م\(season)").font(MawjFont.body(11)).foregroundStyle(p.muted).frame(width: 30, alignment: .leading)
                            ForEach(eps.sorted { $0.number < $1.number }, id: \.number) { e in
                                Text(e.score > 0 ? String(format: "%.1f", e.score) : "–")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(e.score >= 7 || e.score == 0 ? Color.white : Color.black.opacity(0.8))
                                    .frame(width: 34, height: 30)
                                    .background(heat(e.score), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .accessibilityLabel("الموسم \(season) الحلقة \(e.number): \(e.name)، التقييم \(String(format: "%.1f", e.score))")
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            HStack(spacing: 10) {
                ForEach([(9.0, "ممتازة"), (8.0, "جيدة جداً"), (7.0, "جيدة"), (6.0, "متوسطة"), (5.0, "ضعيفة")], id: \.0) { v, l in
                    HStack(spacing: 4) { RoundedRectangle(cornerRadius: 3).fill(heat(v)).frame(width: 12, height: 12); Text(l).font(MawjFont.body(11)).foregroundStyle(p.muted) }
                }
            }
        }
    }

    private func heat(_ s: Double) -> Color {
        switch s {
        case 0: Color.gray.opacity(0.35)
        case 8.6...: Color(hex: 0x1E7F4F)
        case 8.0..<8.6: Color(hex: 0x2FA866)
        case 7.0..<8.0: Color(hex: 0x6BBF59)
        case 6.0..<7.0: Color(hex: 0xE8C547)
        default: Color(hex: 0xE0685A)
        }
    }

    // MARK: where to watch

    private var whereToWatch: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "أين يُعرض رسمياً؟")
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(providers) { pr in
                        VStack(spacing: 6) {
                            RemoteImage(url: pr.logo).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            Text(pr.name).font(MawjFont.body(11)).foregroundStyle(p.ink).lineLimit(1).frame(width: 76)
                            Text(pr.kind).font(MawjFont.body(10)).foregroundStyle(p.muted)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .scrollIndicators(.hidden)
            if let link = providerLink, let u = URL(string: link) {
                Button("تفاصيل العرض (JustWatch عبر TMDB)") { openURL(u) }.font(MawjFont.body(12)).foregroundStyle(p.accent).frame(minHeight: 44)
            }
        }
    }

    // MARK: the gallery

    private var gallery: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "الوسائط")
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(backdrops, id: \.self) { u in
                        galleryItem(u, width: 240, height: 135)
                    }
                    ForEach(posters, id: \.self) { u in
                        galleryItem(u, width: 100, height: 150)
                    }
                }
            }
            .scrollIndicators(.hidden)
            Text(store.feature(.saveImages) ? "ضغطة للمشاركة، وضغطة مطوّلة للحفظ في الصور." : "يُضغط على الصورة لمشاركتها.").font(MawjFont.body(11)).foregroundStyle(p.muted)
        }
    }

    private func galleryItem(_ url: String, width: CGFloat, height: CGFloat) -> some View {
        Button {
            Task {
                busy = url
                if let img = await ImageLoader.load(url) { share = SharedImage(image: img) } else { model.show("تعذّر تحميل الصورة.") }
                busy = nil
            }
        } label: {
            RemoteImage(url: url.replacingOccurrences(of: "/original/", with: "/w780/"))
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay { if busy == url { MawjLoader() } }
        }
        .buttonStyle(PressStyle())
        .contextMenu {
            if store.feature(.saveImages) {
                Button {
                    Task {
                        // The full size, not the preview.
                        if let img = await ImageLoader.load(url), await SceneTools.saveImage(img) { model.show("حُفظت الصورة في الصور.") }
                        else { model.show("تعذّر حفظ الصورة.") }
                    }
                } label: { Label("حفظ في الصور", systemImage: "square.and.arrow.down") }
            }
        }
        .accessibilityLabel("صورة من العمل")
    }

    // MARK: the title's own rating

    private var myRating: some View {
        HStack(spacing: 12) {
            Text("التقييم الخاص").font(MawjFont.body(14)).foregroundStyle(p.muted)
            MoonPicker(value: Binding(get: { store.ratings[meta.id] ?? 0 }, set: { store.ratings[meta.id] = $0 == 0 ? nil : $0 }))
            Spacer()
        }
    }

    // MARK: the share card

    private func makeCard() async {
        busy = "card"
        defer { busy = nil }
        let poster = await ImageLoader.load(meta.poster)
        let card = ShareCard(meta: meta, poster: poster, rating: store.ratings[meta.id].map(Double.init) ?? meta.rating.flatMap(Double.init) ?? extras?.score,
                             own: store.ratings[meta.id] != nil, tagline: extras?.tagline)
            .environment(\.mawj, p)
            .environment(\.layoutDirection, .rightToLeft)
        let r = ImageRenderer(content: card)
        r.scale = 3
        if let img = r.uiImage { share = SharedImage(image: img) } else { model.show("تعذّر تجهيز البطاقة.") }
    }
}

/// Five moons to tap: each moon is two points out of ten; tapping the same value clears it.
struct MoonPicker: View {
    @Binding var value: Int
    var size: CGFloat = 26
    @Environment(\.mawj) private var p

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { i in
                let v = i * 2
                Button {
                    value = value == v ? 0 : v
                } label: {
                    Image(systemName: value >= v ? "moon.fill" : (value == v - 1 ? "moon.haze.fill" : "moon"))
                        .font(.system(size: size * 0.75))
                        .foregroundStyle(value >= v - 1 ? p.accent : p.muted)
                        .frame(width: max(size, 44), height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(v) من ١٠")
                .accessibilityAddTraits(value == v ? .isSelected : [])
            }
        }
    }
}

/// The card shared from a title page.
struct ShareCard: View {
    let meta: MetaPreview
    let poster: UIImage?
    let rating: Double?
    let own: Bool
    let tagline: String?
    @Environment(\.mawj) private var p

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [p.background, p.elevated, p.background], startPoint: .top, endPoint: .bottom)
            if let poster {
                Image(uiImage: poster).resizable().scaledToFill().frame(width: 360, height: 450).clipped().blur(radius: 26).opacity(0.45)
            }
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("موج").font(MawjFont.logo(28)).foregroundStyle(p.accent)
                    Spacer()
                    if own { Text("تقييم خاص").font(MawjFont.body(11)).foregroundStyle(p.muted) }
                }
                Spacer()
                HStack(alignment: .bottom, spacing: 14) {
                    if let poster {
                        Image(uiImage: poster).resizable().scaledToFill().frame(width: 120, height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(meta.name).font(MawjFont.title(26)).foregroundStyle(p.ink).lineLimit(3)
                        Text([meta.year, meta.genres.prefix(2).joined(separator: " · ")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(MawjFont.body(12)).foregroundStyle(p.muted)
                        if let rating { MoonRating(value: rating) }
                    }
                }
                if let tagline { Text(tagline).font(MawjFont.body(13).italic()).foregroundStyle(p.accent.opacity(0.9)).lineLimit(2) }
                LinearGradient(colors: [p.accent.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing).frame(height: 1.5)
            }
            .padding(24)
        }
        .frame(width: 360, height: 450)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}
