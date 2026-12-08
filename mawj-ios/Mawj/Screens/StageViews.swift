import SwiftUI
import UIKit

/// The window's current size (it follows rotation), for caps on tall pictures in landscape.
@MainActor
enum MawjScreen {
    static var size: CGSize {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return scene?.keyWindow?.bounds.size ?? scene?.screen.bounds.size ?? CGSize(width: 390, height: 844)
    }
    /// A picture's height on a phone: never more than 85% of the screen's height (landscape).
    static func capped(_ h: CGFloat) -> CGFloat { min(h, size.height * 0.85) }
}

/// The tablet's measures for the home stage («مدّ الليلة»), by the width the page has.
struct StageHeroLayout {
    let pad: Bool
    let height: CGFloat
    let side: CGFloat           // the content's distance from the screen sides
    let bottom: CGFloat         // the content's distance from the stage's lower edge
    let widthFraction: CGFloat  // how much of the width the text may take (iPad)
    let maxContent: CGFloat
    let logoFraction: CGFloat
    let fade: CGFloat           // the height of the fade into the page at the bottom

    @MainActor static func of(width w: CGFloat, pad: Bool) -> StageHeroLayout {
        guard pad else {
            // Phone: as tall as one and a half widths, the text centred.
            // In landscape the height is capped at 85% of the screen's height.
            return StageHeroLayout(pad: false, height: MawjScreen.capped(w * 1.5), side: 24, bottom: 16 + 40, widthFraction: 1,
                                   maxContent: 480, logoFraction: 0.62, fade: 220)
        }
        let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds.size ?? CGSize(width: w, height: w)
        let landscape = screen.width > screen.height && min(screen.width, screen.height) >= 600
        func boost(_ h: CGFloat) -> CGFloat { landscape ? h * 1.5 : h }
        if w >= 1200 {
            return StageHeroLayout(pad: true, height: boost(min(440, max(360, w * 0.42))), side: 56, bottom: 22 + 40,
                                   widthFraction: 0.56, maxContent: 640, logoFraction: 0.58, fade: 190)
        } else if w >= 840 {
            return StageHeroLayout(pad: true, height: boost(min(420, max(340, w * 0.46))), side: 40, bottom: 20 + 40,
                                   widthFraction: 0.62, maxContent: 560, logoFraction: 0.56, fade: 180)
        }
        return StageHeroLayout(pad: true, height: boost(min(380, max(320, w * 0.58))), side: 32, bottom: 18 + 40,
                               widthFraction: 0.72, maxContent: 520, logoFraction: 0.54, fade: 170)
    }
}

/// The home stage under «واجهة موج الجديدة»: the picture runs edge to edge from the top of the
/// screen (no card, no corners), fades into the page, and «مدّ الليلة» sits over its dark part —
/// on the reading side on iPad, centred on iPhone — with the page dots under it.
struct StageHero: View {
    let items: [MetaPreview]
    @Binding var index: Int
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.horizontalSizeClass) private var size
    @State private var width: CGFloat = 390
    @State private var trailerKey: String?
    @Environment(Store.self) private var store
    @State private var tilt = MawjTilt.shared

    var body: some View {
        let layout = StageHeroLayout.of(width: width, pad: size == .regular)
        ZStack(alignment: .bottom) {
            TabView(selection: $index) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, m in
                    RemoteImage(url: m.background ?? m.poster)
                        .frame(width: width + 40, height: layout.height + 30)
                        .offset(x: store.feature(.heroTilt) ? tilt.x : 0, y: store.feature(.heroTilt) ? tilt.y : 0)
                        .frame(width: width, height: layout.height)
                        .clipped()
                        .contentShape(Rectangle())
                        .onTapGesture { model.push(.detail(m)) }
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: layout.height)
            .allowsHitTesting(true)

            if let key = trailerKey, store.feature(.heroTrailer) {
                // «إعلان الواجهة»: muted, behind the fades, after a short wait on the same title.
                StageTrailer(key: key, fit: store.feature(.trailerFit))
                    .frame(width: width, height: layout.height)
                    .clipped()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            // The fades: over the whole picture, then into the page at the bottom.
            LinearGradient(colors: [p.background.opacity(0.02), p.background.opacity(0.12), p.background.opacity(0.34), p.background.opacity(0.78)],
                           startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            LinearGradient(colors: [p.background.opacity(0), p.background], startPoint: .top, endPoint: .bottom)
                .frame(height: layout.fade)
                .allowsHitTesting(false)
            if layout.pad {
                // The reading side (right in Arabic) is calm and dark; the picture breathes on the other.
                LinearGradient(stops: [.init(color: p.background.opacity(0.88), location: 0),
                                       .init(color: p.background.opacity(0.55), location: 0.36),
                                       .init(color: p.background.opacity(0), location: 0.7)],
                               startPoint: .trailing, endPoint: .leading)
                    .allowsHitTesting(false)
            }

            if items.indices.contains(index) {
                VStack(alignment: layout.pad ? .leading : .center, spacing: 0) {
                    StageHeroContent(meta: items[index], layout: layout, width: contentWidth(layout))
                        .id(items[index].id)
                        .transition(.opacity)
                        .onTapGesture { model.push(.detail(items[index])) }
                    if items.count > 1 {
                        dots.padding(.top, layout.pad ? 16 : 18)
                    }
                }
                .frame(maxWidth: .infinity, alignment: layout.pad ? .leading : .center)
                .padding(.horizontal, layout.side)
                .padding(.bottom, layout.bottom)
            }
        }
        .frame(height: layout.height)
        .frame(maxWidth: .infinity)
        .clipped()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .animation(.easeInOut(duration: 0.45), value: index)
        .task(id: items.count) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(7))
                // While a trailer plays the stage stays on its title.
                guard !items.isEmpty, trailerKey == nil else { continue }
                withAnimation(.easeInOut(duration: 0.6)) { index = (index + 1) % items.count }
            }
        }
        .onAppear { if store.feature(.heroTilt) { tilt.start() } }
        .onDisappear { if store.feature(.heroTilt) { tilt.stop() } }
        .task(id: "\(index)|\(store.feature(.heroTrailer))") {
            trailerKey = nil
            guard store.feature(.heroTrailer), items.indices.contains(index) else { return }
            let m = items[index]
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, m.id.hasPrefix("tt") else { return }
            let key = await Tmdb.extras(imdb: m.id, type: m.type)?.trailerKey
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.8)) { trailerKey = key }
        }
    }

    private func contentWidth(_ l: StageHeroLayout) -> CGFloat {
        let inner = max(0, width - l.side * 2)
        return min(l.maxContent, inner * l.widthFraction)
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                Button { withAnimation(.easeInOut(duration: 0.45)) { index = i } } label: {
                    Capsule().fill(p.ink.opacity(i == index ? 0.92 : 0.35))
                        .frame(width: i == index ? 32 : 8, height: 8)
                        .frame(height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("الشريحة \(i + 1)")
            }
        }
        .animation(.spring(response: 0.35), value: index)
    }
}

/// «مدّ الليلة» over the stage: a gold eyebrow, the logo (or the name), the moon rating line and two
/// lines of the story.
struct StageHeroContent: View {
    let meta: MetaPreview
    let layout: StageHeroLayout
    let width: CGFloat
    @Environment(\.mawj) private var p

    var body: some View {
        let align: HorizontalAlignment = layout.pad ? .leading : .center
        VStack(alignment: align, spacing: 0) {
            HStack(spacing: 10) {
                Text("مدّ الليلة").font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.accent)
                Rectangle().fill(p.accent).frame(width: 24, height: 1)
                Text(eyebrow).font(MawjFont.body(13)).foregroundStyle(Color(hex: 0xA9B6C4)).lineLimit(1)
            }
            .padding(.bottom, 12)
            if let logo = meta.logo {
                RemoteImage(url: logo, contentMode: .fit)
                    .frame(width: width * layout.logoFraction, height: width * layout.logoFraction / 2.6,
                           alignment: layout.pad ? .leading : .center)
            } else {
                Text(meta.name).font(MawjFont.title(34)).foregroundStyle(p.ink)
                    .multilineTextAlignment(layout.pad ? .leading : .center).lineLimit(2)
            }
            HStack(spacing: 8) { metaLine }
                .padding(.top, 14)
            if let d = meta.description, !d.isEmpty {
                Text(d).font(MawjFont.body(14)).foregroundStyle(p.ink.opacity(0.72))
                    .multilineTextAlignment(layout.pad ? .leading : .center)
                    .lineLimit(2)
                    .padding(.top, 10)
            }
        }
        .frame(width: width, alignment: layout.pad ? .leading : .center)
    }

    private var eyebrow: String {
        let g = meta.genres.prefix(2).joined(separator: " · ")
        return g.isEmpty ? (meta.year ?? "") : g
    }

    @ViewBuilder private var metaLine: some View {
        let rating = meta.rating.flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil }
        if let rating { StageRating(value: rating) }
        if let y = meta.year {
            if rating != nil { dot }
            Text(y).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink)
        }
        if let g = meta.genres.first {
            dot
            Text(g).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1)
        }
        dot
        Text(meta.isSeries ? "مسلسل" : "فيلم").font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.ink)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(p.ink.opacity(0.16), in: Capsule())
    }

    private var dot: some View {
        Circle().fill(p.ink.opacity(0.7)).frame(width: 4, height: 4)
    }
}

/// A page's title. Under the new look, as on the tablet: a gold eyebrow with the page's sea name,
/// the serif title, and the thin gold wave under it.
struct PageTitle: View {
    let text: String
    var size: CGFloat = 32
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p

    static func eyebrow(_ title: String) -> String? {
        switch true {
        case title.contains("بحث"): "المنارة"
        case title.contains("مكتب"): "الخزانة"
        case title.contains("تحميل"), title.contains("تنزيل"): "المخزن"
        case title.contains("إضاف"), title.contains("اضاف"): "الأشرعة"
        case title.contains("تقويم"), title.contains("القادم"), title.contains("قريباً"): "جدول المدّ"
        case title.contains("قوائم"), title.contains("قائمت"): "الخزانة"
        case title.contains("ملف"): "الشاطئ"
        default: nil
        }
    }

    var body: some View {
        if store.feature(.mawjStage) {
            VStack(alignment: .leading, spacing: 2) {
                if let e = Self.eyebrow(text) {
                    Text(e).font(MawjFont.body(13)).foregroundStyle(p.accent)
                }
                Text(text).font(MawjFont.title(size + 2)).foregroundStyle(p.ink)
                MawjGoldWaveLine(width: 220).padding(.top, 4)
            }
        } else {
            Text(text).font(MawjFont.title(size)).foregroundStyle(p.ink)
        }
    }
}
