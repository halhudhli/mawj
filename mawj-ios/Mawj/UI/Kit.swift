import SwiftUI
import UIKit

enum Haptic {
    @MainActor static func tap(_ store: Store) {
        guard store.feature(.haptics) else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)
    }
}

/// A remote image with a soft shimmer while it loads.
struct RemoteImage: View {
    let url: String?
    var contentMode: ContentMode = .fill

    var body: some View {
        if let s = url, let u = URL(string: s) {
            AsyncImage(url: u, transaction: Transaction(animation: .easeOut(duration: 0.35))) { phase in
                switch phase {
                case .success(let image): image.resizable().aspectRatio(contentMode: contentMode)
                case .failure: Placeholder()
                default: Shimmer()
                }
            }
        } else {
            Placeholder()
        }
    }
}

struct Placeholder: View {
    @Environment(\.mawj) private var p
    var body: some View {
        ZStack {
            p.card
            Image(systemName: "film").font(.title2).foregroundStyle(p.muted.opacity(0.5))
        }
    }
}

struct Shimmer: View {
    @Environment(\.mawj) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var phase: CGFloat = -1

    var body: some View {
        GeometryReader { geo in
            p.card.overlay {
                LinearGradient(colors: [.clear, p.ink.opacity(0.08), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: geo.size.width * 0.6)
                    .offset(x: phase * geo.size.width)
            }
            .clipped()
        }
        .onAppear {
            guard !reduce else { return }
            withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1.4 }
        }
    }
}

/// Section title with the gold line fading off to the side.
struct SectionTitle: View {
    let text: String
    var action: (() -> Void)? = nil
    @Environment(\.mawj) private var p
    @Environment(Store.self) private var store: Store?

    var body: some View {
        if store?.feature(.mawjStage) == true {
            // The tablet's section title: the serif title standing on «خط الأفق», «عرض الكل» at the end.
            HStack(spacing: 12) {
                Text(text).font(MawjFont.title(22)).foregroundStyle(p.ink).lineLimit(1)
                    .layoutPriority(1)
                MawjHorizonLine().frame(maxWidth: .infinity)
                if let action { MawjViewAllPill(action: action) } else { Color.clear.frame(width: 44, height: 44) }
            }
        } else {
            classic
        }
    }

    private var classic: some View {
        HStack(spacing: 10) {
            Text(text).font(MawjFont.heading(20)).foregroundStyle(p.ink)
            LinearGradient(colors: [p.accent.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(height: 1.5)
            if let action {
                Button(action: action) {
                    Image(systemName: "chevron.left").font(.footnote.weight(.semibold)).foregroundStyle(p.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("عرض الكل")
            }
        }
    }
}

/// A poster card that presses in softly.
struct PosterCard: View {
    let meta: MetaPreview
    var width: CGFloat = 116
    @Environment(\.mawj) private var p
    @Environment(Store.self) private var store: Store?
    @State private var alternates: [String] = []
    @State private var shown = 0

    var body: some View {
        // The tablet's poster: 0.675 wide for 1 tall, 16 pt corners.
        let stage = store?.feature(.mawjStage) == true
        let look = AppSettings.shared
        let radius: CGFloat = look.posterRadius == "rounded" ? (stage ? 16 : 14) : look.posterCorner
        let width = self.width * look.posterScale
        VStack(alignment: .leading, spacing: 6) {
            RemoteImage(url: alternates.isEmpty ? meta.poster : alternates[shown % alternates.count])
                .id(shown)
                .transition(.opacity)
                .frame(width: width, height: stage ? width / 0.675 : width * 1.5)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(p.line, lineWidth: 0.6))
                .shadow(color: .black.opacity(p.light ? 0.12 : 0.45), radius: 10, y: 6)
                .overlay(alignment: .topTrailing) {
                    if let store, store.feature(.completedStamp), !meta.isSeries, store.isWatched(meta.id) { MawjStamp().padding(6) }
                }
            if !look.posterHideLabels {
                Text(meta.name).font(MawjFont.body(13)).foregroundStyle(p.ink).lineLimit(1)
                    .frame(width: width, alignment: .leading)
                if let year = meta.year {
                    Text(year).font(MawjFont.body(11)).foregroundStyle(p.muted).lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .task(id: meta.id) {
            // «تبديل البوسترات»: while the card is on screen its posters take turns slowly, Arabic first.
            guard store?.feature(.posterRotate) == true, meta.id.hasPrefix("tt") else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            let list = await Tmdb.posters(imdb: String(meta.id.split(separator: ":")[0]))
            guard list.count > 1 else { return }
            alternates = list
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(7))
                withAnimation(.easeInOut(duration: 0.8)) { shown += 1 }
            }
        }
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// The gold call to action.
struct GoldButton: View {
    let title: String
    var symbol: String? = "play.fill"
    let action: () -> Void
    @Environment(\.mawj) private var p

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).font(MawjFont.body(16).weight(.bold))
            }
            .foregroundStyle(p.onAccent)
            .padding(.horizontal, 22)
            .frame(minHeight: 48)
            .background(LinearGradient(colors: [p.accentLight, p.accent, p.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: Capsule())
            .shadow(color: p.accent.opacity(0.35), radius: 14, y: 6)
        }
        .buttonStyle(PressStyle())
    }
}

/// A round glass button with a symbol.
struct GlassIconButton: View {
    let symbol: String
    let label: String
    var active: Bool = false
    let action: () -> Void
    @Environment(\.mawj) private var p
    @Environment(Store.self) private var store

    var body: some View {
        Button(action: { Haptic.tap(store); action() }) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(active ? p.accent : p.ink)
                .frame(width: 48, height: 48)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressStyle())
        .mawjGlassCapsule(tint: active ? p.accent : nil)
        .accessibilityLabel(label)
    }
}

struct ErrorState: View {
    let message: String
    let retry: () -> Void
    @Environment(\.mawj) private var p

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark").font(.largeTitle).foregroundStyle(p.accent)
            Text(message).font(MawjFont.body(15)).foregroundStyle(p.muted).multilineTextAlignment(.center)
            Button("إعادة المحاولة", action: retry)
                .font(MawjFont.body(15).weight(.semibold))
                .foregroundStyle(p.accent)
                .frame(minHeight: 44)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let detail: String
    @Environment(\.mawj) private var p
    @Environment(Store.self) private var store: Store?

    var body: some View {
        VStack(spacing: 10) {
            if store?.feature(.sceneArt) ?? false {
                SceneArt(kind: symbol.contains("wifi") ? .lighthouse : (symbol.contains("magnifyingglass") ? .net : .boat))
            } else {
                Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(p.accent.opacity(0.8))
                    .symbolEffect(.pulse, options: .repeating)
            }
            Text(title).font(MawjFont.heading(20)).foregroundStyle(p.ink)
            Text(detail).font(MawjFont.body(14)).foregroundStyle(p.muted).multilineTextAlignment(.center)
        }
        .padding(36)
        .frame(maxWidth: .infinity)
    }
}

/// A small chip (quality, HDR, audio…).
struct Chip: View {
    let text: String
    var strong: Bool = false
    @Environment(\.mawj) private var p

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(strong ? p.onAccent : p.ink.opacity(0.9))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(strong ? AnyShapeStyle(p.accent) : AnyShapeStyle(p.ink.opacity(0.08)), in: Capsule())
    }
}

extension View {
    /// Content fades and rises in on first appearance.
    func riseIn(delay: Double = 0) -> some View { modifier(RiseIn(delay: delay)) }
}

private struct RiseIn: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduce ? 1 : 0)
            .offset(y: shown || reduce ? 0 : 14)
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.85).delay(delay)) { shown = true }
            }
    }
}

/// «أطوار القمر»: a rating out of 10 as five moons, each filling through its phases.
struct MoonRating: View {
    let value: Double
    var label: String? = nil
    @Environment(\.mawj) private var p

    private func phase(_ i: Int) -> String {
        let f = min(1, max(0, value / 2 - Double(i)))
        switch f {
        case ..<0.125: return "moonphase.new.moon"
        case ..<0.375: return "moonphase.waxing.crescent"
        case ..<0.625: return "moonphase.first.quarter"
        case ..<0.875: return "moonphase.waxing.gibbous"
        default: return "moonphase.full.moon"
        }
    }

    @Environment(Store.self) private var store: Store?

    var body: some View {
        if store?.feature(.mawjStage) == true {
            // The tablet's moon: one phase for the whole rating, then the number.
            HStack(spacing: 6) {
                StageRating(value: value)
                if let label { Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(p.muted) }
            }
            .environment(\.layoutDirection, .leftToRight)
        } else {
            classic
        }
    }

    private var classic: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { i in
                Image(systemName: phase(i)).font(.system(size: 12)).foregroundStyle(p.moon)
            }
            Text(String(format: "%.1f", value)).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.moon).padding(.leading, 4)
            if let label { Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(p.muted) }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel("التقييم \(String(format: "%.1f", value)) من ١٠")
    }
}

/// «التحميل بأطوار القمر»: a moon passing from crescent to full and back, in place of the spinner.
struct MawjLoader: View {
    @Environment(\.mawj) private var p
    @Environment(Store.self) private var store: Store?

    var body: some View {
        if store?.feature(.moonLoader) ?? true {
            TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                let lit = 0.5 - 0.5 * cos(t * 2 * .pi) // 0 new → 1 full → 0
                Canvas { g, size in
                    let r = min(size.width, size.height) / 2
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                    g.fill(disc, with: .color(p.ink.opacity(0.12)))
                    // The lit part: the disc minus a second disc that slides across it.
                    var shade = Path(ellipseIn: CGRect(x: c.x - r + CGFloat(lit) * r * 2.1, y: c.y - r, width: r * 2, height: r * 2))
                    shade = disc.subtracting(shade)
                    g.fill(shade, with: .color(p.accent))
                }
                .frame(width: 30, height: 30)
            }
            .accessibilityLabel("جارٍ التحميل")
        } else {
            ProgressView().tint(p.accent)
        }
    }
}

/// «ملمس الفيلم»: very faint still grain over the background.
struct FilmGrain: View {
    var body: some View {
        Canvas { g, size in
            guard size.width >= 1, size.height >= 1 else { return }
            var rng = SystemRandomNumberGenerator()
            let count = Int(size.width * size.height / 90)
            for _ in 0..<count {
                let x = CGFloat.random(in: 0..<size.width, using: &rng)
                let y = CGFloat.random(in: 0..<size.height, using: &rng)
                let a = Double.random(in: 0.02...0.07, using: &rng)
                g.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color(.white.opacity(a)))
            }
        }
        .drawingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// «رسومات الصفحات الفارغة»: a boat for empty lists, a lighthouse when offline, an empty net when a
/// search finds nothing.
struct SceneArt: View {
    enum Kind { case boat, lighthouse, net }
    let kind: Kind
    @Environment(\.mawj) private var p

    var body: some View {
        Canvas { g, size in
            let w = size.width, h = size.height
            let ink = GraphicsContext.Shading.color(p.accent)
            let stroke = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            // The sea line.
            var sea = Path()
            sea.move(to: CGPoint(x: 0, y: h * 0.8))
            for i in 0..<6 {
                let x0 = w * CGFloat(i) / 6, x1 = w * CGFloat(i + 1) / 6
                sea.addQuadCurve(to: CGPoint(x: x1, y: h * 0.8), control: CGPoint(x: (x0 + x1) / 2, y: h * (i % 2 == 0 ? 0.74 : 0.86)))
            }
            g.stroke(sea, with: .color(p.accent.opacity(0.5)), style: stroke)
            switch kind {
            case .boat:
                var hull = Path()
                hull.move(to: CGPoint(x: w * 0.3, y: h * 0.62)); hull.addLine(to: CGPoint(x: w * 0.7, y: h * 0.62))
                hull.addLine(to: CGPoint(x: w * 0.62, y: h * 0.74)); hull.addLine(to: CGPoint(x: w * 0.38, y: h * 0.74)); hull.closeSubpath()
                g.stroke(hull, with: ink, style: stroke)
                var mast = Path(); mast.move(to: CGPoint(x: w * 0.5, y: h * 0.62)); mast.addLine(to: CGPoint(x: w * 0.5, y: h * 0.2))
                g.stroke(mast, with: ink, style: stroke)
                var sail = Path(); sail.move(to: CGPoint(x: w * 0.5, y: h * 0.24)); sail.addLine(to: CGPoint(x: w * 0.66, y: h * 0.56)); sail.addLine(to: CGPoint(x: w * 0.5, y: h * 0.56)); sail.closeSubpath()
                g.fill(sail, with: .color(p.accent.opacity(0.25))); g.stroke(sail, with: ink, style: stroke)
            case .lighthouse:
                var tower = Path()
                tower.move(to: CGPoint(x: w * 0.42, y: h * 0.74)); tower.addLine(to: CGPoint(x: w * 0.46, y: h * 0.3))
                tower.addLine(to: CGPoint(x: w * 0.54, y: h * 0.3)); tower.addLine(to: CGPoint(x: w * 0.58, y: h * 0.74)); tower.closeSubpath()
                g.stroke(tower, with: ink, style: stroke)
                g.fill(Path(CGRect(x: w * 0.45, y: h * 0.18, width: w * 0.1, height: h * 0.12)), with: .color(p.accent.opacity(0.6)))
                var beam = Path(); beam.move(to: CGPoint(x: w * 0.55, y: h * 0.24)); beam.addLine(to: CGPoint(x: w * 0.95, y: h * 0.12)); beam.addLine(to: CGPoint(x: w * 0.95, y: h * 0.34)); beam.closeSubpath()
                g.fill(beam, with: .color(p.accent.opacity(0.12)))
            case .net:
                var net = Path()
                for i in 0...5 {
                    let x = w * (0.3 + 0.08 * CGFloat(i))
                    net.move(to: CGPoint(x: x, y: h * 0.25)); net.addLine(to: CGPoint(x: w * 0.5 + (x - w * 0.5) * 0.5, y: h * 0.7))
                }
                for j in 0...4 {
                    let y = h * (0.25 + 0.11 * CGFloat(j)); let k = 1 - 0.5 * CGFloat(j) / 4
                    net.move(to: CGPoint(x: w * 0.5 - w * 0.2 * k, y: y)); net.addLine(to: CGPoint(x: w * 0.5 + w * 0.2 * k, y: y))
                }
                g.stroke(net, with: .color(p.accent.opacity(0.7)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }
        .frame(width: 140, height: 100)
        .accessibilityHidden(true)
    }
}
