import SwiftUI

/// «لعبة خمّن العمل»: a blurred still from a watched title; its name is picked from four.
struct GuessGameView: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var round: (answer: MetaPreview, still: String, options: [MetaPreview])?
    @State private var picked: String?
    @State private var score = 0
    @State private var played = 0
    @State private var loading = false

    private var pool: [MetaPreview] {
        var seen = Set<String>()
        return (store.history.map(\.preview) + store.progress.map(\.meta) + store.library)
            .filter { $0.id.hasPrefix("tt") && seen.insert($0.id).inserted }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("النتيجة \(score) من \(played)").font(MawjFont.body(14)).foregroundStyle(p.muted)
                if pool.count < 4 {
                    EmptyState(symbol: "film.stack", title: "أعمال قليلة", detail: "تبدأ اللعبة بعد مشاهدة أربعة أعمال على الأقل.")
                } else if let round {
                    RemoteImage(url: round.still)
                        .frame(maxWidth: .infinity).frame(height: 220)
                        .blur(radius: picked == nil ? 14 : 0)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .animation(.easeOut(duration: 0.6), value: picked)
                        .accessibilityLabel("لقطة مموّهة")
                    ForEach(round.options) { o in
                        let isAnswer = o.id == round.answer.id
                        Button { guard picked == nil else { return }; picked = o.id; played += 1; if isAnswer { score += 1 } } label: {
                            Text(o.name).font(MawjFont.body(16).weight(.semibold))
                                .foregroundStyle(picked != nil && isAnswer ? Color(hex: 0x070D14) : p.ink)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(picked != nil && isAnswer ? AnyShapeStyle(p.accent)
                                            : (picked == o.id ? AnyShapeStyle(Color.red.opacity(0.35)) : AnyShapeStyle(Color(hex: 0x0D1620))),
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(p.accent.opacity(0.2), lineWidth: 1))
                        }
                        .buttonStyle(PressStyle())
                    }
                    if picked != nil { GoldButton(title: "اللقطة التالية", symbol: "arrow.left") { Task { await next() } } }
                } else {
                    MawjLoader().padding(40)
                }
            }
            .padding(20)
        }
        .navigationTitle("خمّن العمل")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { if round == nil { await next() } }
    }

    private func next() async {
        guard pool.count >= 4, !loading else { return }
        loading = true
        defer { loading = false }
        picked = nil
        for _ in 0..<5 {
            let answer = pool.randomElement()!
            guard let f = await Tmdb.find(imdb: answer.id) else { continue }
            let stills = await Tmdb.images(tmdbId: f.0, kind: f.1).backdrops
            guard let still = stills.dropFirst().randomElement() ?? stills.first else { continue }
            let others = pool.filter { $0.id != answer.id }.shuffled().prefix(3)
            round = (answer, still, ([answer] + others).shuffled())
            return
        }
    }
}

/// «طابور الاستكشاف»: cards from the home rows; a swipe to the right keeps it in «قائمتي», to the left
/// skips it.
struct DiscoveryQueueView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var queue: [MetaPreview] = []
    @State private var drag: CGSize = .zero
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 20) {
            if let top = queue.first {
                ZStack {
                    ForEach(Array(queue.prefix(3).enumerated().reversed()), id: \.element.id) { i, m in
                        card(m)
                            .offset(i == 0 ? drag : .zero)
                            .rotationEffect(.degrees(i == 0 ? Double(drag.width / 18) : 0))
                            .scaleEffect(1 - CGFloat(i) * 0.04)
                            .offset(y: CGFloat(i) * 10)
                            .gesture(DragGesture().onChanged { drag = $0.translation }.onEnded { v in finish(v.translation.width) }, including: i == 0 ? .all : .none)
                    }
                }
                .frame(maxHeight: 520)
                HStack(spacing: 40) {
                    roundButton("xmark", "تخطٍّ") { finish(-500) }
                    roundButton("info", "التفاصيل") { model.push(.detail(top)) }
                    roundButton("heart.fill", "إعجاب") { finish(500) }
                }
            } else if loaded {
                EmptyState(symbol: "sparkles", title: "انتهى الطابور", detail: "تُضاف أعمال جديدة من صفوف الرئيسية.")
            } else {
                MawjLoader().padding(40)
            }
        }
        .padding(20)
        .navigationTitle("طابور الاستكشاف")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await load() }
    }

    private func card(_ m: MetaPreview) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: m.poster)
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text(m.name).font(MawjFont.title(26)).foregroundStyle(.white)
                Text([m.year, m.genres.prefix(2).joined(separator: " · ")].compactMap { $0 }.joined(separator: " · "))
                    .font(MawjFont.body(13)).foregroundStyle(.white.opacity(0.8))
            }
            .padding(20)
        }
        .aspectRatio(2 / 3, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(p.accent.opacity(0.25), lineWidth: 1))
    }

    private func roundButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title2).foregroundStyle(p.accent)
                .frame(width: 60, height: 60)
                .background(Color(hex: 0x0D1620), in: Circle())
                .overlay(Circle().stroke(p.accent.opacity(0.3), lineWidth: 1))
        }
        .accessibilityLabel(label)
    }

    private func finish(_ dx: CGFloat) {
        guard let top = queue.first else { return }
        if abs(dx) < 110 { withAnimation(.spring()) { drag = .zero }; return }
        withAnimation(.easeOut(duration: 0.25)) { drag = CGSize(width: dx > 0 ? 600 : -600, height: 0) }
        if dx > 0 && !store.inLibrary(top.id) { store.toggleLibrary(top); Haptic.tap(store) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            queue.removeFirst()
            drag = .zero
        }
    }

    private func load() async {
        guard queue.isEmpty else { return }
        let rows = await Addons.homeRows(store.activeAddonUrls).prefix(6)
        var seen = Set<String>()
        var out: [MetaPreview] = []
        for def in rows {
            for m in await Addons.catalog(def) where !store.inLibrary(m.id) && seen.insert(m.id).inserted { out.append(m) }
        }
        queue = out.shuffled()
        loaded = true
    }
}

/// «قوائمي» tab, as on the tablet: the user's own named lists, then the titles rated after watching.
struct ListsTabView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        let rated: [(MetaPreview, Int)] = store.ratings.compactMap { id, score in
            (store.history.first { $0.metaId == id }?.preview ?? store.library.first { $0.id == id }).map { ($0, score) }
        }
        .sorted { $0.1 > $1.1 }
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageTitle(text: "قوائمي").padding(.horizontal, 20)
                UserListsSection()
                if !rated.isEmpty {
                    SectionTitle(text: "ما تم تقييمه").padding(.horizontal, 20)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: size == .regular ? 150 : 104), spacing: 14)], spacing: 18) {
                        ForEach(rated, id: \.0.id) { m, score in
                            Button { model.push(.detail(m)) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    PosterCard(meta: m, width: size == .regular ? 150 : 104)
                                    Text("☾ \(score)/10").font(MawjFont.body(12)).foregroundStyle(p.accent)
                                }
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.top, 12).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
    }
}
