import CoreMotion
import SwiftUI

// «واجهة موج الجديدة»: the tablet app's new look (its `mawjStage` flag), drawn the same way here.
// Every measure below is the tablet's (dp → pt): the gold wave, the horizon under section titles,
// the moon rating, the slim side rail (iPad) and the floating dock (iPhone, the tablet app's bar at
// phone width).

// MARK: - Drift

/// The slow, endless 0…1 drift behind the waves. Still when the system asks for less motion.
struct MawjDrift<Content: View>: View {
    let period: Double
    var still: Double = 0.3
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            content(still)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
                content(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period)
            }
        }
    }
}

// MARK: - Waves and lines

/// Mawj's signature: a thin gold wave drifting slowly sideways (one pass every 14 s), 22 pt high.
struct MawjWave: View {
    var alpha: Double = 0.55
    @Environment(\.mawj) private var p

    var body: some View {
        MawjDrift(period: 14) { phase in
            Canvas { ctx, size in
                let waves = 8.0, amp = size.height * 0.32, mid = size.height / 2
                var path = Path()
                for i in 0...160 {
                    let f = Double(i) / 160
                    let pt = CGPoint(x: size.width * f, y: mid + amp * sin((f * waves + phase * 2) * .pi))
                    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                ctx.stroke(path, with: .color(p.accent.opacity(alpha)), lineWidth: 1.2)
            }
        }
        .frame(height: 22)
        .accessibilityHidden(true)
    }
}

/// The lower edge of a stage: the picture ends on a wave filled with the page colour, a thin gold
/// line drifting along the crest (16 s), 44 pt high.
struct MawjWaveEdge: View {
    @Environment(\.mawj) private var p

    var body: some View {
        MawjDrift(period: 16) { phase in
            Canvas { ctx, size in
                let waves = 2.5, amp = size.height * 0.28, mid = size.height * 0.45
                var crest = Path()
                for i in 0...120 {
                    let f = Double(i) / 120
                    let pt = CGPoint(x: size.width * f, y: mid + amp * sin((f * waves * 2 + phase * 2) * .pi))
                    if i == 0 { crest.move(to: pt) } else { crest.addLine(to: pt) }
                }
                var body = crest
                body.addLine(to: CGPoint(x: size.width, y: size.height))
                body.addLine(to: CGPoint(x: 0, y: size.height))
                body.closeSubpath()
                ctx.fill(body, with: .color(p.background))
                ctx.stroke(crest, with: .color(p.accent.opacity(0.8)), lineWidth: 1.4)
            }
        }
        .frame(height: 44)
        .accessibilityHidden(true)
    }
}

/// «خط الأفق»: a 1.5 pt gold line that fades towards its end, a short glint running along it (6 s).
struct MawjHorizonLine: View {
    @Environment(\.mawj) private var p

    var body: some View {
        MawjDrift(period: 6) { run in
            Canvas { ctx, size in
                let rect = CGRect(origin: .zero, size: size)
                // Reading start is on the right in Arabic: the line is strongest beside the title.
                ctx.fill(Path(rect), with: .linearGradient(Gradient(colors: [p.accent.opacity(0.7), p.accent.opacity(0)]),
                                                           startPoint: CGPoint(x: size.width, y: 0), endPoint: .zero))
                let x = size.width * (1 - run)
                ctx.fill(Path(CGRect(x: x - 30, y: 0, width: 60, height: size.height)),
                         with: .linearGradient(Gradient(colors: [.clear, p.accent, .clear]),
                                               startPoint: CGPoint(x: x - 30, y: 0), endPoint: CGPoint(x: x + 30, y: 0)))
            }
        }
        .frame(height: 1.5)
        .accessibilityHidden(true)
    }
}

/// The thin gold wave under page titles (14 pt high, two waves across).
struct MawjGoldWaveLine: View {
    var width: CGFloat = 220
    @Environment(\.mawj) private var p

    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            let mid = size.height / 2, amp = size.height * 0.36
            var x: CGFloat = 0
            path.move(to: CGPoint(x: 0, y: mid))
            while x <= size.width {
                path.addLine(to: CGPoint(x: x, y: mid + sin(x / size.width * 4 * .pi) * amp))
                x += 3
            }
            ctx.stroke(path, with: .color(p.accent.opacity(0.7)), lineWidth: 1.3)
        }
        .frame(width: width, height: 14)
        .accessibilityHidden(true)
    }
}

// MARK: - Moon

/// «التقييم بأطوار القمر»: a thin crescent for a weak rating, filling to a full moon at 9 and above
/// (out of 10), lit from the right as Arabic reads.
struct MoonPhase: View {
    let rating: Double
    var size: CGFloat = 18
    @Environment(\.mawj) private var p

    var body: some View {
        Canvas { ctx, sz in
            let r = min(sz.width, sz.height) / 2
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            ctx.fill(disc, with: .color(p.moonDark))
            let fill = min(1, max(0.08, (rating - 5) / 4))
            if fill >= 0.999 { ctx.fill(disc, with: .color(p.moon)); return }
            var lit = ctx
            lit.clip(to: disc)
            lit.fill(disc, with: .color(p.moon))
            let shift = 2 * r * fill
            lit.fill(Path(ellipseIn: CGRect(x: c.x - shift - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(p.moonDark))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The rating line under the new look: the moon phase and the number.
struct StageRating: View {
    let value: Double
    @Environment(\.mawj) private var p

    var body: some View {
        HStack(spacing: 6) {
            MoonPhase(rating: value, size: 18)
            Text(String(format: "%.1f", value)).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel("التقييم \(String(format: "%.1f", value)) من ١٠")
    }
}

// MARK: - Section title

/// The tablet's «عرض الكل»: a small square with a chevron on the card colour (32 pt, radius 12).
struct MawjViewAllPill: View {
    let action: () -> Void
    @Environment(\.mawj) private var p

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).foregroundStyle(p.muted)
                .frame(width: 32, height: 32)
                .background(p.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("عرض الكل")
    }
}

// MARK: - Toast

/// The gold toast: a raised sea card with a gold edge and a gold dot (as on the tablet).
struct MawjToast: View {
    let text: String
    let stage: Bool
    @Environment(\.mawj) private var p

    var body: some View {
        if stage {
            HStack(spacing: 10) {
                Circle().fill(p.accent).frame(width: 8, height: 8)
                Text(text).font(MawjFont.body(14)).foregroundStyle(p.ink)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(p.light ? p.card : Color(hex: 0x13202D), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(p.accent.opacity(0.45), lineWidth: 1))
        } else {
            Text(text).font(MawjFont.body(14)).foregroundStyle(p.ink)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .mawjGlassCapsule(interactive: false)
        }
    }
}

// MARK: - Navigation

extension Tab {
    /// The filled symbol for the open tab (the tablet swaps line icons for solid ones).
    var solidSymbol: String {
        switch self {
        case .home: "house.fill"
        case .movies: "film.fill"
        case .series: "tv.fill"
        case .anime: "sparkles.tv.fill"
        case .lists: "bookmark.fill"
        case .search: "magnifyingglass"
        case .library: "books.vertical.fill"
        case .liveTv: "antenna.radiowaves.left.and.right"
        case .settings: "slider.horizontal.3"
        }
    }
}

/// The open profile as a round picture (its colour and first letter), as at the top of the rail.
struct ProfileDot: View {
    var size: CGFloat = 38
    @Environment(Account.self) private var account
    @Environment(\.mawj) private var p

    var body: some View {
        let profile = account.activeProfile
        let tint = profile.map { Color(hexString: $0.color) } ?? p.accent
        Circle().fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay(Text(String((profile?.name ?? "م").prefix(1))).font(MawjFont.heading(size * 0.44)).foregroundStyle(.white))
            .overlay(Circle().strokeBorder(p.accent.opacity(0.5), lineWidth: 1))
    }
}

/// iPad: the slim rail — 64 pt along the start edge, top to bottom, icons only and see-through, so
/// the sea runs behind it (only a faint shade on the screen edge). The profile sits at the top; the
/// open tab is tinted gold with a short gold bar on the outer edge; a long press shows the name.
struct MawjSlimRail: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var nameShown: String?

    static let width: CGFloat = 64

    var body: some View {
        VStack(spacing: 10) {
            Button {
                Haptic.tap(store)
                if model.tab == .settings { model.paths[.settings] = [] } else { model.tab = .settings }
            } label: { ProfileDot(size: 38).overlay(Circle().strokeBorder(model.tab == .settings ? p.accent : .clear, lineWidth: 2).padding(-3)) }
            .buttonStyle(PressStyle())
            .simultaneousGesture(LongPressGesture().onEnded { _ in if account.profiles.count > 1 { account.needsProfilePick = true } })
            .accessibilityLabel("الملف الشخصي والإعدادات")
            .padding(.bottom, 8)
            ForEach(Tab.shown(store, rail: true)) { tab in item(tab) }
            Spacer(minLength: 0)
        }
        .padding(.top, 14)
        .padding(.bottom, 14)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background {
            // The rail sits on the right (Arabic start): the shade is on the screen edge only.
            LinearGradient(colors: [p.background.opacity(0.32), p.background.opacity(0)], startPoint: .trailing, endPoint: .leading)
                .ignoresSafeArea()
        }
        .overlay(alignment: .leading) {
            if let nameShown {
                Text(nameShown).font(MawjFont.body(13)).foregroundStyle(p.ink)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(p.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .fixedSize()
                    .offset(x: -74)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: nameShown)
        .task(id: nameShown) {
            guard nameShown != nil else { return }
            try? await Task.sleep(for: .seconds(1.4))
            nameShown = nil
        }
    }

    private func item(_ tab: Tab) -> some View {
        let on = model.tab == tab
        let tint = on ? p.accent : p.muted
        return ZStack(alignment: .leading) {
            if on {
                RoundedRectangle(cornerRadius: 2).fill(p.accent).frame(width: 3, height: 22)
            }
            Group {
                if store.feature(.animatedIcons) {
                    MotionIcon(name: tab.motion, tint: tint, size: 23, playKey: on, active: on)
                } else {
                    Image(systemName: on ? tab.solidSymbol : tab.symbol).font(.system(size: 19, weight: .medium)).foregroundStyle(tint)
                        .frame(width: 23, height: 23)
                }
            }
            .frame(width: 44, height: 44)
            .background(on ? p.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .frame(maxWidth: .infinity)
        }
        .frame(height: 48)
        .contentShape(Rectangle())
        .onTapGesture {
            Haptic.tap(store)
            if on { model.paths[tab] = [] } else { model.tab = tab }
        }
        .onLongPressGesture { nameShown = tab.title }
        .accessibilityElement()
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: on)
    }
}

/// iPhone: the dock — the tablet app's bar at phone width. A floating capsule (64 pt high, 32 pt
/// corners) on the sea; the open tab grows into a gold gradient pill with its name, a ring of light
/// bursts and the icon bounces; a slow light runs along the rim (6 s).
struct MawjDock: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
        // All tabs share the width when they fit; on a narrow iPhone with many tabs the dock scrolls
        // sideways instead, so every target stays at least 44 pt wide.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ForEach(Tab.shown(store)) { tab in
                    MawjDockItem(tab: tab).frame(minWidth: 44, maxWidth: .infinity)
                }
                // The profile picture at the end opens the settings (as on the tablet's phone bar).
                MawjDockProfile().frame(minWidth: 44, maxWidth: .infinity)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(Tab.shown(store)) { tab in MawjDockItem(tab: tab).frame(minWidth: 46) }
                    MawjDockProfile().frame(minWidth: 46)
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 8)
        .frame(height: 64)
        .frame(maxWidth: 560)
        .background {
            ZStack {
                LinearGradient(colors: [p.elevated.opacity(0.94), p.background.opacity(0.96)], startPoint: .top, endPoint: .bottom)
                MawjDrift(period: 6) { sweep in
                    GeometryReader { g in
                        let x = g.size.width * (sweep * 1.4 - 0.2)
                        shape.stroke(LinearGradient(stops: [
                            .init(color: .clear, location: max(0, (x - g.size.width * 0.18) / g.size.width)),
                            .init(color: p.accentLight.opacity(0.42), location: min(1, max(0, x / g.size.width))),
                            .init(color: .clear, location: min(1, (x + g.size.width * 0.18) / g.size.width)),
                        ], startPoint: .leading, endPoint: .trailing), lineWidth: 2)
                    }
                }
            }
            .clipShape(shape)
        }
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.12), p.accent.opacity(0.25), .white.opacity(0.05)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .background {
            // A pool of the accent's light under the dock.
            Ellipse().fill(RadialGradient(colors: [p.accent.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 220))
                .frame(height: 110).offset(y: 22).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.5), radius: 18, y: 6)
        .padding(.horizontal, 14)
        .animation(.spring(response: 0.38, dampingFraction: 0.7), value: model.tab)
    }
}

/// The dock's last item: the profile picture; it opens the settings, and with several profiles a
/// long press picks one.
private struct MawjDockProfile: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        let on = model.tab == .settings
        Button {
            Haptic.tap(store)
            if on { model.paths[.settings] = [] } else { model.tab = .settings }
        } label: {
            ProfileDot(size: 32)
                .padding(3)
                .overlay(Circle().strokeBorder(on ? p.accent : .clear, lineWidth: 2))
                .frame(width: 46, height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .simultaneousGesture(LongPressGesture().onEnded { _ in if account.profiles.count > 1 { account.needsProfilePick = true } })
        .accessibilityLabel("الملف الشخصي والإعدادات")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct MawjDockItem: View {
    let tab: Tab
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var bounce: CGFloat = 1
    @State private var burst: CGFloat = 1

    var body: some View {
        let on = model.tab == tab
        // Dark ink on the light gold pill (the tablet picks it by the accent's lightness).
        let onPill: Color = p.light ? .white : Color(hex: 0x111111)
        Button {
            Haptic.tap(store)
            if on { model.paths[tab] = [] } else { model.tab = tab }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: on ? tab.solidSymbol : tab.symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .scaleEffect(bounce)
                    .foregroundStyle(on ? onPill : p.muted)
                if on {
                    Text(tab.title).font(MawjFont.body(13).weight(.bold)).foregroundStyle(onPill)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
                }
            }
            .padding(.horizontal, on ? 14 : 11)
            .frame(height: 46)
            .background {
                if on {
                    Capsule().fill(LinearGradient(colors: [p.accentDeep, p.accent, p.accentLight], startPoint: .leading, endPoint: .trailing))
                        .shadow(color: p.accent.opacity(0.6), radius: 8)
                }
            }
            .background {
                Circle().stroke(p.accent.opacity(Double(1 - burst) * 0.7), lineWidth: (1 - burst) * 4)
                    .frame(width: 46 * (0.6 + burst * 1.1), height: 46 * (0.6 + burst * 1.1))
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? .isSelected : [])
        .onChange(of: on) { _, now in
            guard now else { return }
            burst = 0
            bounce = 0.7
            withAnimation(.easeOut(duration: 0.52)) { burst = 1 }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.35)) { bounce = 1 }
        }
    }
}


/// The device's tilt, for «خلفية الرئيسية تتحرك مع الميلان» (small, smoothed offsets).
@MainActor
@Observable
final class MawjTilt {
    static let shared = MawjTilt()
    var x: CGFloat = 0
    var y: CGFloat = 0
    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            MainActor.assumeIsolated {
                self.x = self.x * 0.85 + CGFloat(g.x) * 18 * 0.15
                self.y = self.y * 0.85 + CGFloat(g.y + 0.6) * 12 * 0.15
            }
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates() }
    }
}

/// «ألوان حسب الوقت»: a warm light at sunset and a calmer one at night over the background.
struct TimeTint: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 600)) { ctx in
            let h = Calendar.current.component(.hour, from: ctx.date)
            let color: Color? = (17...19).contains(h) ? Color(red: 1, green: 0.55, blue: 0.25)
                : (h >= 22 || h < 5) ? Color(red: 0.2, green: 0.3, blue: 0.7) : nil
            if let color {
                LinearGradient(colors: [color.opacity(0.10), .clear], startPoint: .top, endPoint: .center)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
