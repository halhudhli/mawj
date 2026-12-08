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

    var body: some View {
        // The tablet's poster: 0.675 wide for 1 tall, 16 pt corners.
        let stage = store?.feature(.mawjStage) == true
        let radius: CGFloat = stage ? 16 : 14
        VStack(alignment: .leading, spacing: 6) {
            RemoteImage(url: meta.poster)
                .frame(width: width, height: stage ? width / 0.675 : width * 1.5)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(p.line, lineWidth: 0.6))
                .shadow(color: .black.opacity(p.light ? 0.12 : 0.45), radius: 10, y: 6)
                .overlay(alignment: .topTrailing) {
                    if let store, store.feature(.completedStamp), !meta.isSeries, store.isWatched(meta.id) { MawjStamp().padding(6) }
                }
            Text(meta.name).font(MawjFont.body(13)).foregroundStyle(p.ink).lineLimit(1)
                .frame(width: width, alignment: .leading)
            if let year = meta.year {
                Text(year).font(MawjFont.body(11)).foregroundStyle(p.muted).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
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

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(p.accent.opacity(0.8))
                .symbolEffect(.pulse, options: .repeating)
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
