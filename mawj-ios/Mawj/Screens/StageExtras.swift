import SwiftUI

// The tablet's «واجهة موج الجديدة» pieces that sit inside pages: «بوصلة المزاج» on the home page,
// and «خط الحلقات» and «لماذا قد يعجب» on the title page.

private func arabicDigits(_ s: String) -> String {
    String(s.map { c -> Character in
        if let d = c.wholeNumberValue, c.isASCII { return Character(UnicodeScalar(0x0660 + d)!) }
        return c
    })
}

/// One mood of «بوصلة المزاج» and the genres (English and Arabic names) that carry it.
private enum MawjMood: String, CaseIterable, Identifiable {
    case calm, thrilling, funny, moving, thoughtful
    var id: String { rawValue }
    var label: String {
        switch self {
        case .calm: "هادئ"
        case .thrilling: "مشوّق"
        case .funny: "يضحك"
        case .moving: "مؤثر"
        case .thoughtful: "يدعو للتفكير"
        }
    }
    var genres: [String] {
        switch self {
        case .calm: ["drama", "romance", "family", "documentary", "دراما", "رومانس", "عائلي", "وثائقي"]
        case .thrilling: ["thriller", "action", "mystery", "crime", "إثارة", "أكشن", "حركة", "غموض", "جريمة"]
        case .funny: ["comedy", "animation", "كوميدي", "رسوم"]
        case .moving: ["drama", "romance", "war", "دراما", "رومانس", "حرب"]
        case .thoughtful: ["science fiction", "sci-fi", "mystery", "history", "documentary", "خيال علمي", "غموض", "تاريخ", "وثائقي"]
        }
    }
}

/// «بوصلة المزاج»: a row of moods under the stage. Choosing one gathers, from the rows already on the
/// home page, the titles whose genres fit that mood, in one row. Choosing it again closes it.
struct MawjMoodCompass: View {
    let pool: [MetaPreview]
    @Environment(\.mawj) private var p
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var size
    @State private var mood: MawjMood?

    private var matches: [MetaPreview] {
        guard let mood else { return [] }
        var seen = Set<String>()
        return pool.filter { m in
            m.genres.contains { g in mood.genres.contains { g.localizedCaseInsensitiveContains($0) } } && seen.insert(m.type + ":" + m.id).inserted
        }.prefix(24).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    Text("بوصلة المزاج").font(MawjFont.title(21)).foregroundStyle(p.ink).padding(.trailing, 6)
                    ForEach(MawjMood.allCases) { m in
                        let on = m == mood
                        Button { withAnimation(.spring(response: 0.35)) { mood = on ? nil : m } } label: {
                            Text(m.label).font(MawjFont.body(14))
                                .foregroundStyle(on ? Color(hex: 0x070D14) : Color(hex: 0xC3CCD6))
                                .padding(.horizontal, 18).frame(minHeight: 44)
                                .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(Color.clear), in: Capsule())
                                .overlay(Capsule().stroke(on ? .clear : .white.opacity(0.18), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            if mood != nil {
                if matches.isEmpty {
                    Text("لا توجد أعمال بهذا المزاج في الصفوف الحالية.").font(MawjFont.body(13)).foregroundStyle(Color(hex: 0x8796A8))
                        .padding(.horizontal, 20)
                } else {
                    let w: CGFloat = size == .regular ? 200 : 150
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: 16) {
                            ForEach(matches) { m in
                                Button { model.push(.detail(m)) } label: { PosterCard(meta: m, width: w) }.buttonStyle(PressStyle())
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .scrollIndicators(.hidden)
                    .transition(.opacity)
                }
            }
        }
        .padding(.top, 4).padding(.bottom, 18)
    }
}

/// «خط الحلقات»: each episode is a point, its height its rating; the gold point is the season's best.
/// Under it, the season's strongest episodes, ready to play.
struct MawjEpisodeLine: View {
    let meta: Meta
    let tmdbId: Int?
    let onPlay: (Episode) -> Void
    @Environment(\.mawj) private var p
    @Environment(\.layoutDirection) private var direction
    @State private var season: Int = 0
    @State private var scores: [TmdbEpisodeScore] = []

    private var seasons: [Int] { meta.seasons.filter { $0 > 0 } }

    var body: some View {
        let eps = meta.videos.filter { $0.season == season }.sorted { $0.number < $1.number }
        let scored: [(Episode, Double)] = eps.compactMap { e in
            scores.first { $0.season == e.season && $0.number == e.number && $0.score > 0 }.map { (e, $0.score) }
        }
        let best = scored.max { $0.1 < $1.1 }
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("خط الحلقات").font(MawjFont.title(28)).foregroundStyle(p.ink)
                Spacer()
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(seasons, id: \.self) { n in
                            let on = n == season
                            Button { withAnimation(.spring(response: 0.35)) { season = n } } label: {
                                Text("الموسم \(arabicDigits(String(n)))").font(MawjFont.body(13))
                                    .foregroundStyle(on ? Color(hex: 0x070D14) : Color(hex: 0xC3CCD6))
                                    .padding(.horizontal, 14).frame(height: 44)
                                    .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(Color.clear), in: Capsule())
                                    .overlay(Capsule().stroke(on ? p.accent : Color(hex: 0xC3CCD6).opacity(0.18), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .fixedSize(horizontal: false, vertical: true)
            }
            if scored.count >= 2 {
                Text("كل نقطة حلقة، وارتفاعها تقييمها. النقطة الذهبية أقوى حلقة في الموسم.")
                    .font(MawjFont.body(13)).foregroundStyle(Color(hex: 0x8796A8))
                ZStack(alignment: .topTrailing) {
                    chart(scored, best: best?.0)
                        .padding(.horizontal, 20).padding(.vertical, 22)
                    if let best {
                        Text("ح\(arabicDigits(String(best.0.number))) · ★ \(String(format: "%.1f", best.1))")
                            .font(MawjFont.body(12)).foregroundStyle(Color(hex: 0xF1DDA6))
                            .padding(.horizontal, 24).padding(.vertical, 10)
                    }
                }
                .frame(height: 150)
                .background(Color(hex: 0x0D1620), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent.opacity(0.14), lineWidth: 1))
            }
            let picks = Array((scored.count >= 3 ? scored.sorted { $0.1 > $1.1 }.map(\.0) : eps).prefix(3))
            HStack(alignment: .top, spacing: 16) {
                ForEach(picks) { e in
                    Button { onPlay(e) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            ZStack(alignment: .bottomLeading) {
                                LinearGradient(colors: [Color(hex: 0x2F4A5A), Color(hex: 0x14202D)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                if let t = e.thumbnail ?? meta.preview.background { RemoteImage(url: t) }
                                Text("ح\(arabicDigits(String(e.number)))").font(MawjFont.body(12)).foregroundStyle(p.accent)
                                    .padding(.horizontal, 12).padding(.vertical, 10)
                            }
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            Text(e.title).font(MawjFont.body(15)).foregroundStyle(Color(hex: 0xF6F1E4)).lineLimit(1)
                            if let s = scored.first(where: { $0.0.id == e.id })?.1 {
                                Text("★ \(String(format: "%.1f", s))").font(MawjFont.body(12)).foregroundStyle(Color(hex: 0x8796A8))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .onAppear { if season == 0 { season = seasons.last ?? 0 } }
        .task(id: tmdbId) { if let tmdbId { scores = await Tmdb.episodeScores(tmdbId: tmdbId) } }
    }

    private func chart(_ scored: [(Episode, Double)], best: Episode?) -> some View {
        GeometryReader { g in
            let lo = max(0, (scored.map(\.1).min() ?? 0) - 0.3)
            let hi = min(10, (scored.map(\.1).max() ?? 10) + 0.2)
            let span = max(0.5, hi - lo)
            let n = scored.count
            // Episode one sits at the reading start (the right edge in Arabic).
            let rtl = direction == .rightToLeft
            let pts: [CGPoint] = scored.enumerated().map { i, item in
                let fx = n == 1 ? 0.5 : CGFloat(i) / CGFloat(n - 1)
                let x = rtl ? g.size.width * (1 - fx) : g.size.width * fx
                return CGPoint(x: x, y: g.size.height * (1 - CGFloat((item.1 - lo) / span)))
            }
            let line = Path { path in
                guard let first = pts.first else { return }
                path.move(to: first)
                for i in 1..<max(1, pts.count) where i < pts.count {
                    let a = pts[i - 1], b = pts[i], mx = (a.x + b.x) / 2
                    path.addCurve(to: b, control1: CGPoint(x: mx, y: a.y), control2: CGPoint(x: mx, y: b.y))
                }
            }
            ZStack {
                Path { path in
                    path.addPath(line)
                    if let l = pts.last, let f = pts.first {
                        path.addLine(to: CGPoint(x: l.x, y: g.size.height))
                        path.addLine(to: CGPoint(x: f.x, y: g.size.height))
                        path.closeSubpath()
                    }
                }
                .fill(p.accent.opacity(0.07))
                line.stroke(p.accent.opacity(0.85), lineWidth: 2)
                ForEach(Array(scored.enumerated()), id: \.offset) { i, item in
                    let isBest = item.0.id == best?.id
                    Circle().fill(isBest ? p.accent : Color(hex: 0xF6F1E4))
                        .frame(width: isBest ? 14 : 8, height: isBest ? 14 : 8)
                        .position(pts[i])
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }
}

/// «لماذا قد يعجب»: three plain reasons from what is known about the title.
struct MawjWhyCard: View {
    let meta: Meta
    let extras: TmdbExtras?
    @Environment(\.mawj) private var p

    private var reasons: [String] {
        var out: [String] = []
        let m = meta.preview
        if let r = m.rating.flatMap(Double.init), r >= 7.5 { out.append("تقييمه \(m.rating ?? "") على IMDb، من الأعمال الأعلى تقييماً في نوعه.") }
        if let d = meta.directors.first { out.append("من إخراج \(d).") }
        if m.genres.count >= 2 { out.append("\(m.genres[0]) و\(m.genres[1]) في عمل واحد.") }
        let minutes = meta.runtime.flatMap { r in r.range(of: "[0-9]+", options: .regularExpression).map { String(r[$0]) } } ?? extras?.runtime.map { String($0) }
        if let minutes {
            out.append(m.isSeries ? "حلقاته \(arabicDigits(minutes)) دقيقة، تناسب سهرة واحدة." : "مدته \(arabicDigits(minutes)) دقيقة، تكفيها سهرة واحدة.")
        }
        if let c = meta.cast.first ?? extras?.cast.first?.name { out.append("بطولة \(c).") }
        return Array(out.prefix(3))
    }

    var body: some View {
        let list = reasons
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("لماذا قد يعجب").font(MawjFont.title(24)).foregroundStyle(Color(hex: 0xF6F1E4))
                ForEach(Array(list.enumerated()), id: \.offset) { i, r in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(arabicDigits(String(i + 1))).font(MawjFont.title(20)).foregroundStyle(p.accent)
                        Text(r).font(MawjFont.body(14)).foregroundStyle(Color(hex: 0xC3CCD6)).lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: 560, alignment: .leading)
            .background(Color(hex: 0x0D1620), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(p.accent.opacity(0.18), lineWidth: 1))
        }
    }
}

/// «ماذا يُشاهَد الليلة؟»: a card on the home page; the sheet picks three titles by mood and kind
/// from the rows on the home page.
struct TonightCard: View {
    let pool: [MetaPreview]
    @Environment(\.mawj) private var p
    @Environment(AppModel.self) private var model
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles").font(.title2).foregroundStyle(p.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ماذا يُشاهَد الليلة؟").font(MawjFont.body(16).weight(.bold)).foregroundStyle(.white)
                    Text("اختيار المزاج يعطي اقتراحات من الكتالوج").font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                Image(systemName: "chevron.left").foregroundStyle(p.accent)
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .background(LinearGradient(colors: [p.accent.opacity(0.16), Color(hex: 0x070D14).opacity(0.35)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, 20)
        .sheet(isPresented: $open) {
            TonightSheet(pool: pool) { m in
                open = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.push(.detail(m)) }
            }
            .environment(\.mawj, p)
            .presentationDetents([.large])
            .presentationBackground(Color(hex: 0x0B1520))
        }
    }
}

private struct TonightSheet: View {
    let pool: [MetaPreview]
    let onOpen: (MetaPreview) -> Void
    @Environment(\.mawj) private var p
    @State private var mood = 0
    @State private var kind = 2
    @State private var picks: [MetaPreview]?
    @State private var ask = ""
    @State private var asking = false
    @State private var note: String?

    private let moods: [(String, [String])] = [
        ("خفيف ومضحك", ["comedy", "animation", "family", "كوميدي", "رسوم", "عائلي"]),
        ("أكشن وحماس", ["action", "adventure", "thriller", "أكشن", "حركة", "مغامرة", "إثارة"]),
        ("رعب وتشويق", ["horror", "thriller", "mystery", "رعب", "إثارة", "غموض"]),
        ("رومانسي", ["romance", "drama", "رومانس", "دراما"]),
        ("دراما عميقة", ["drama", "history", "war", "crime", "دراما", "تاريخ", "حرب", "جريمة"]),
        ("عائلي", ["family", "animation", "adventure", "عائلي", "رسوم", "مغامرة"]),
    ]
    private let kinds = ["فيلم الليلة", "مسلسل أبدأه", "ما يهم"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("ماذا يُشاهَد الليلة؟").font(MawjFont.title(24)).foregroundStyle(.white).padding(.top, 20)
                Text("اختيار مزاج للحصول على اقتراح").font(MawjFont.body(13)).foregroundStyle(.white.opacity(0.7))
                Text("المزاج").font(MawjFont.body(14).weight(.bold)).foregroundStyle(.white.opacity(0.7))
                chips(moods.map(\.0), selected: mood) { mood = $0 }
                Text("المطلوب").font(MawjFont.body(14).weight(.bold)).foregroundStyle(.white.opacity(0.7))
                chips(kinds, selected: kind) { kind = $0 }
                GoldButton(title: "اقتراح", symbol: "sparkles") { run() }.frame(maxWidth: .infinity)
                if Gemini.available {
                    // A free request in words, answered from the catalogue by the companion.
                    Text("أو طلب بالكلمات").font(MawjFont.body(14).weight(.bold)).foregroundStyle(.white.opacity(0.7))
                    HStack(spacing: 8) {
                        TextField("مثل: فيلم قصير خفيف مع العائلة", text: $ask)
                            .font(MawjFont.body(14)).foregroundStyle(.white)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(.white.opacity(0.06), in: Capsule())
                            .submitLabel(.send)
                            .onSubmit { Task { await askCompanion() } }
                        Button { Task { await askCompanion() } } label: {
                            Group { if asking { MawjLoader() } else { Image(systemName: "arrow.up").font(.body.weight(.bold)) } }
                                .foregroundStyle(p.onAccent).frame(width: 44, height: 44).background(p.accent, in: Circle())
                        }
                        .disabled(asking || ask.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("إرسال")
                    }
                }
                if let note { Text(note).font(MawjFont.body(13)).foregroundStyle(.white.opacity(0.8)) }
                if let picks {
                    if picks.isEmpty {
                        Text("لم يُعثر على ما يناسب هذا الطلب في الفهرس الحالي. يمكن تجربة مزاج آخر.")
                            .font(MawjFont.body(14)).foregroundStyle(.white.opacity(0.8))
                    }
                    ForEach(picks) { m in
                        Button { onOpen(m) } label: {
                            HStack(spacing: 12) {
                                RemoteImage(url: m.poster).frame(width: 70, height: 104).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(m.name).font(MawjFont.body(16).weight(.bold)).foregroundStyle(.white).lineLimit(2)
                                    Text([m.year, m.genres.prefix(2).joined(separator: " · ")].compactMap { $0 }.joined(separator: " · "))
                                        .font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.65))
                                    if let d = m.description { Text(d).font(MawjFont.body(12)).foregroundStyle(.white.opacity(0.75)).lineLimit(2) }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 24)
        }
    }

    private func chips(_ items: [String], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, label in
                    Button { pick(i) } label: {
                        Text(label).font(MawjFont.body(14).weight(i == selected ? .bold : .medium))
                            .foregroundStyle(i == selected ? Color(hex: 0x070D14) : .white)
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .background(i == selected ? AnyShapeStyle(p.accent) : AnyShapeStyle(Color.white.opacity(0.06)), in: Capsule())
                            .overlay(Capsule().stroke(i == selected ? .clear : .white.opacity(0.14), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    /// The companion picks up to three titles of the catalogue for a request in words.
    private func askCompanion() async {
        let q = ask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !asking else { return }
        asking = true
        defer { asking = false }
        var seen = Set<String>()
        let list = pool.filter { seen.insert($0.id).inserted }.prefix(220)
        let catalogue = list.enumerated().map { "\($0.offset + 1). \($0.element.name)\($0.element.year.map { " (\($0))" } ?? "") — \($0.element.isSeries ? "مسلسل" : "فيلم") — \($0.element.genres.prefix(3).joined(separator: ", "))" }
            .joined(separator: "\n")
        let prompt = "طلب المشاهد الليلة: «\(q)». اختر من القائمة التالية حتى ثلاثة أعمال تناسب الطلب، وأعد أرقامها فقط مفصولة بفواصل في سطر واحد، ثم في السطر الثاني جملة قصيرة بالعربية الفصحى تشرح الاختيار.\n\(catalogue)"
        switch await Gemini.ask(prompt, search: false) {
        case .success(let t):
            let lines = t.split(separator: "\n")
            let nums = (lines.first ?? "").split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            let arr = Array(list)
            withAnimation { picks = nums.compactMap { $0 >= 1 && $0 <= arr.count ? arr[$0 - 1] : nil } }
            note = lines.dropFirst().first.map(String.init)
        case .failure(let f):
            note = Gemini.describe(f)
        }
    }

    private func run() {
        note = nil
        let words = moods[mood].1
        var seen = Set<String>()
        let fit = pool.filter { m in
            (kind == 2 || (kind == 0 ? !m.isSeries : m.isSeries))
                && m.genres.contains { g in words.contains { g.localizedCaseInsensitiveContains($0) } }
                && seen.insert(m.id).inserted
        }
        withAnimation { picks = Array(fit.shuffled().prefix(3)) }
    }
}

/// «التالي»: the next episodes of the series in «قائمتي» as cinema tickets, at the end of the home
/// page under the new look (the tablet's countdown strip).
struct NextStrip: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var rows: [(MetaPreview, TmdbNextEpisode)] = []

    var body: some View {
        Group {
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "التالي") { model.push(.upcoming) }.padding(.horizontal, 20)
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 14) {
                            ForEach(rows, id: \.0.id) { m, n in
                                Button { model.push(.detail(m)) } label: { ticket(m, n) }.buttonStyle(PressStyle())
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
        .task(id: store.library.count) { await load() }
    }

    private func ticket(_ m: MetaPreview, _ n: TmdbNextEpisode) -> some View {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: n.airDate)).day ?? 0
        return HStack(spacing: 0) {
            HStack(spacing: 10) {
                RemoteImage(url: m.poster).frame(width: 48, height: 72).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.name).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1)
                    Text("م\(n.season) · ح\(n.number)").font(MawjFont.body(12)).foregroundStyle(p.muted)
                    Text(n.airDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "ar"))))
                        .font(MawjFont.body(11)).foregroundStyle(p.muted)
                }
            }
            .padding(10)
            .frame(width: 200, alignment: .leading)
            // The perforated cut of a ticket.
            VStack(spacing: 4) { ForEach(0..<8, id: \.self) { _ in Circle().fill(p.background).frame(width: 4, height: 4) } }
            VStack(spacing: 0) {
                Text(days <= 0 ? "اليوم" : "\(days)").font(MawjFont.title(days <= 0 ? 16 : 26)).foregroundStyle(p.accent)
                if days > 0 { Text("يوم").font(MawjFont.body(10)).foregroundStyle(p.muted) }
            }
            .frame(width: 64)
        }
        .frame(height: 92)
        .background(Color(hex: 0x0D1620), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.accent.opacity(0.28), lineWidth: 1))
    }

    private func load() async {
        let series = Array(store.library.filter(\.isSeries).prefix(20))
        guard !series.isEmpty else { rows = []; return }
        var got: [(MetaPreview, TmdbNextEpisode)] = []
        await withTaskGroup(of: (MetaPreview, TmdbNextEpisode?).self) { group in
            for m in series { group.addTask { (m, await Tmdb.nextEpisode(imdb: m.id)) } }
            for await (m, n) in group { if let n { got.append((m, n)) } }
        }
        rows = Array(got.sorted { $0.1.airDate < $1.1.airDate }.prefix(12))
    }
}

/// «خريطة المشاهدة»: one square per day for the last six months; the more watched, the darker.
struct WatchHeatmap: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let start = cal.date(byAdding: .day, value: -181, to: today) ?? today
        var minutes: [Date: Int] = [:]
        for log in store.history where log.date >= start {
            minutes[cal.startOfDay(for: log.date), default: 0] += max(log.minutes, 20)
        }
        let days = (0...181).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        let weeks = stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }
        let total = minutes.values.reduce(0, +)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "خريطة المشاهدة")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 3) {
                    ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                        VStack(spacing: 3) {
                            ForEach(week, id: \.self) { d in
                                let m = minutes[d] ?? 0
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(m == 0 ? p.ink.opacity(0.07) : p.accent.opacity(min(1, 0.25 + Double(m) / 240)))
                                    .frame(width: 13, height: 13)
                            }
                        }
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .defaultScrollAnchor(.trailing)
            .scrollIndicators(.hidden)
            Text("\(total / 60) ساعة مشاهدة في آخر ستة أشهر").font(MawjFont.body(12)).foregroundStyle(p.muted)
        }
        .padding(16)
        .background(Color(hex: 0x0D1620), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent.opacity(0.16), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// «مذكراتي» as «دفتر الرحلة»: every watch with its date in the margin, its rating and note, on ruled
/// lines like a captain's logbook.
struct WatchDiary: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var all = false

    var body: some View {
        let list = Array(store.history.sorted { $0.date > $1.date }.prefix(all ? 200 : 8))
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionTitle(text: "مذكراتي")
                Spacer()
                if store.history.count > 8 {
                    Button(all ? "أقل" : "الكل") { withAnimation { all.toggle() } }
                        .font(MawjFont.body(13)).foregroundStyle(p.accent).frame(minHeight: 44)
                }
            }
            .padding(.bottom, 8)
            ForEach(list) { log in
                Button { model.push(.detail(log.preview)) } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Text(log.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ar"))))
                            .font(MawjFont.body(11)).foregroundStyle(p.accent).frame(width: 54, alignment: .leading)
                        Rectangle().fill(p.accent.opacity(0.35)).frame(width: 1)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(log.name + (log.season > 0 ? " · م\(log.season) ح\(log.episode)" : ""))
                                .font(MawjFont.body(14)).foregroundStyle(p.ink).lineLimit(1)
                            let note = store.notes[log.metaId]
                            let r = store.ratings[log.metaId]
                            if r != nil || note != nil {
                                Text([r.map { "☾ \($0)/10" }, note].compactMap { $0 }.joined(separator: " · "))
                                    .font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(2)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) { Rectangle().fill(p.ink.opacity(0.08)).frame(height: 1) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Color(hex: 0x0D1620), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(p.accent.opacity(0.16), lineWidth: 1))
    }
}

/// «السلاسل»: the film's parts in watching order, with a mark on the ones already watched.
struct FranchiseRow: View {
    let collectionId: Int
    let current: String
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var data: (name: String, parts: [TmdbTitle])?
    @State private var opening: Int?

    var body: some View {
        Group {
            if let data, data.parts.count > 1 {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: data.name.isEmpty ? "السلسلة" : data.name)
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: 14) {
                            ForEach(Array(data.parts.enumerated()), id: \.element.id) { i, t in
                                let seen = store.history.contains { $0.name.lowercased() == t.name.lowercased() }
                                Button { Task { await open(t) } } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        ZStack(alignment: .topLeading) {
                                            PosterCard(meta: MetaPreview(id: "tmdb:\(t.id)", type: "movie", name: t.name, poster: t.poster, year: t.year), width: 108)
                                            if seen {
                                                Image(systemName: "checkmark.circle.fill").foregroundStyle(p.accent).padding(6)
                                                    .accessibilityLabel("تمت مشاهدته")
                                            }
                                            if opening == t.id { MawjLoader().frame(maxWidth: .infinity, maxHeight: .infinity) }
                                        }
                                        Text("الجزء \(i + 1)").font(MawjFont.body(11)).foregroundStyle(t.name == current ? p.accent : p.muted)
                                    }
                                }
                                .buttonStyle(PressStyle())
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
        .task(id: collectionId) { data = await Tmdb.collection(collectionId) }
    }

    private func open(_ t: TmdbTitle) async {
        opening = t.id
        defer { opening = nil }
        guard let imdb = await Tmdb.imdbId(t) else { model.show("تعذّر فتح هذا العمل."); return }
        model.push(.detail(MetaPreview(id: imdb, type: "movie", name: t.name, poster: t.poster, background: t.backdrop, year: t.year)))
    }
}
