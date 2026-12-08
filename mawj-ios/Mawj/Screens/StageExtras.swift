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
                                .padding(.horizontal, 18).frame(minHeight: 40)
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
                                    .padding(.horizontal, 14).frame(height: 36)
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
        let minutes = meta.runtime.flatMap { $0.firstMatch(of: /\d+/).map { String($0.output) } } ?? extras?.runtime.map(String.init)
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
