import SwiftUI
import UIKit
import UserNotifications

/// The shortcuts at the top of the Library: the wheel, the time budget, the tiers and «قريباً».
struct IdeasShortcuts: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        let all: [(Feature, String, String, Route)] = [
            (.pickWheel, "عجلة الاختيار", "circle.dashed", .pickWheel),
            (.timeBudget, "كم عندي وقت؟", "clock", .timeBudget),
            (.tierList, "ترتيبي الخاص", "square.stack.3d.up", .tiers),
            (.countdown, "قريباً", "ticket", .upcoming),
            (.discoveryQueue, "طابور الاستكشاف", "rectangle.stack", .discovery),
            (.guessGame, "خمّن العمل", "questionmark.square.dashed", .guess),
        ]
        let items = all.filter { store.feature($0.0) }
        if !items.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(items, id: \.1) { item in
                        Button { Haptic.tap(store); model.push(item.3) } label: {
                            Label(item.1, systemImage: item.2)
                                .font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink)
                                .padding(.horizontal, 16).frame(minHeight: 46)
                                .mawjGlassCapsule()
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// Opens a TMDB title through its IMDb id.
@MainActor
func openTmdb(_ t: TmdbTitle, model: AppModel) async {
    guard let imdb = await Tmdb.imdbId(t) else { model.show("تعذّر فتح هذا العمل."); return }
    model.push(.detail(MetaPreview(id: imdb, type: t.mediaType == "tv" ? "series" : "movie", name: t.name,
                                   poster: t.poster, background: t.backdrop, year: t.year)))
}

// MARK: عجلة الاختيار

struct PickWheelView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var rotation: Double = 0
    @State private var picked: MetaPreview?
    @State private var spinning = false

    private var pool: [MetaPreview] {
        var seen = Set<String>()
        let all = store.library + store.lists.flatMap(\.items) + store.progress.map(\.meta)
        return Array(all.filter { seen.insert($0.id).inserted }.prefix(12))
    }

    var body: some View {
        let items = pool
        ScrollView {
            VStack(spacing: 26) {
                if items.count < 2 {
                    EmptyState(symbol: "circle.dashed", title: "العجلة تحتاج عملين على الأقل", detail: "تُملأ العجلة من «قائمتي» والقوائم الخاصة وما يُشاهد الآن.")
                } else {
                    wheel(items)
                    GoldButton(title: spinning ? "تدور…" : "تدوير العجلة", symbol: "arrow.clockwise") { spin(items) }
                        .disabled(spinning)
                    if let picked, !spinning {
                        VStack(spacing: 12) {
                            Text("الاختيار الليلة").font(MawjFont.body(13)).foregroundStyle(p.muted)
                            Button { model.push(.detail(picked)) } label: { PosterCard(meta: picked, width: 140) }
                                .buttonStyle(PressStyle())
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("عجلة الاختيار")
        .toolbarBackground(.hidden, for: .navigationBar)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: picked)
    }

    private func wheel(_ items: [MetaPreview]) -> some View {
        let size: CGFloat = 300
        let step = 360 / Double(items.count)
        return ZStack {
            Circle().fill(p.accent.opacity(0.06)).overlay(Circle().strokeBorder(p.accent.opacity(0.45), lineWidth: 2))
            ForEach(Array(items.enumerated()), id: \.offset) { i, m in
                RemoteImage(url: m.poster)
                    .frame(width: 54, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                    .offset(y: -size / 2 + 50)
                    .rotationEffect(.degrees(Double(i) * step))
            }
            Text("موج").font(MawjFont.logo(30)).foregroundStyle(p.accent)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(rotation))
        .overlay(alignment: .top) {
            Image(systemName: "arrowtriangle.down.fill").font(.title2).foregroundStyle(p.accent).offset(y: -18)
        }
        .padding(.top, 20)
        .accessibilityHidden(true)
    }

    private func spin(_ items: [MetaPreview]) {
        Haptic.tap(store)
        let target = Int.random(in: 0..<items.count)
        let step = 360 / Double(items.count)
        // The item at the top after turning by R has angle (i·step + R) ≡ 0.
        let current = rotation.truncatingRemainder(dividingBy: 360)
        var delta = (-Double(target) * step - current).truncatingRemainder(dividingBy: 360)
        if delta < 0 { delta += 360 }
        let duration = reduce ? 0.3 : 3.2
        spinning = true
        picked = nil
        withAnimation(.timingCurve(0.15, 0.85, 0.25, 1, duration: duration)) { rotation += (reduce ? 0 : 360 * 5) + delta }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            spinning = false
            picked = items[target]
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }
}

// MARK: كم عندي وقت؟

struct TimeBudgetView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var minutes = 90
    @State private var items: [TmdbTitle] = []
    @State private var loading = false
    @State private var opening: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("أفلام بمدة لا تتجاوز الوقت المتاح.").font(MawjFont.body(14)).foregroundStyle(p.muted)
                Picker("الوقت", selection: $minutes) {
                    ForEach([60, 90, 105, 120, 150], id: \.self) { m in Text(m < 60 ? "\(m) د" : (m % 60 == 0 ? "\(m / 60) س" : "\(m / 60) س \(m % 60) د")).tag(m) }
                }
                .pickerStyle(.segmented)
                if !Tmdb.available {
                    EmptyState(symbol: "key", title: "يتطلب مفتاح TMDB", detail: "تعمل هذه الصفحة مع بيانات TMDB.")
                } else if loading && items.isEmpty {
                    MawjLoader().frame(maxWidth: .infinity).padding(40)
                } else if items.isEmpty {
                    EmptyState(symbol: "film", title: "لا توجد نتائج", detail: "يُجرَّب وقت آخر.")
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                        ForEach(items) { t in
                            Button { Task { opening = t.id; await openTmdb(t, model: model); opening = nil } } label: {
                                PosterCard(meta: MetaPreview(id: "tmdb:\(t.id)", type: "movie", name: t.name, poster: t.poster, year: t.year), width: 108)
                                    .overlay { if opening == t.id { MawjLoader() } }
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("كم عندي وقت؟")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: minutes) {
            loading = true
            items = await Tmdb.films(upTo: minutes)
            loading = false
        }
    }
}

// MARK: ترتيبي الخاص

struct TierListView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    static let tiers: [(String, UInt32)] = [("S", 0xE8B04B), ("A", 0x6BBF59), ("B", 0x4FA3D9), ("C", 0x9C7BD9), ("D", 0xD9655A)]

    private var unranked: [MetaPreview] {
        var seen = Set(store.tiers.keys)
        let all = store.library + store.history.reversed().map(\.preview) + store.progress.map(\.meta)
        return all.filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Self.tiers, id: \.0) { tier, color in
                    HStack(alignment: .top, spacing: 10) {
                        Text(tier).font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(Color(hex: 0x0A0E14))
                            .frame(width: 54, height: 84)
                            .background(Color(hex: color), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                let row = store.tierItems.filter { store.tiers[$0.id] == tier }
                                if row.isEmpty { Text("—").foregroundStyle(p.muted).frame(height: 84) }
                                ForEach(row) { m in poster(m) }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                }
                SectionTitle(text: "بلا ترتيب").padding(.top, 8)
                if unranked.isEmpty {
                    Text("تُضاف الأعمال من «قائمتي» وما شوهد.").font(MawjFont.body(13)).foregroundStyle(p.muted)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 10) {
                        ForEach(unranked) { m in poster(m) }
                    }
                }
                Text("يُضغط على الملصق لاختيار درجته.").font(MawjFont.body(12)).foregroundStyle(p.muted)
            }
            .padding(20)
        }
        .navigationTitle("ترتيبي الخاص")
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func poster(_ m: MetaPreview) -> some View {
        Menu {
            ForEach(Self.tiers, id: \.0) { tier, _ in
                Button("الدرجة \(tier)") { withAnimation(.spring(response: 0.4)) { store.setTier(m, tier) } }
            }
            Button("فتح صفحة العمل", systemImage: "info.circle") { model.push(.detail(m)) }
            if store.tiers[m.id] != nil {
                Button("إزالة من الترتيب", systemImage: "xmark", role: .destructive) { withAnimation { store.setTier(m, nil) } }
            }
        } label: {
            RemoteImage(url: m.poster)
                .frame(width: 56, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityLabel(m.name)
        }
    }
}

// MARK: قريباً (the countdown for the saved series)

struct UpcomingView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var rows: [(MetaPreview, TmdbNextEpisode)] = []
    @State private var loading = true
    /// 0 «قائمتي», 1 «العالم» (every airing series, as on the tablet's world countdown).
    @State private var scope = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("", selection: $scope) { Text("قائمتي").tag(0); Text("العالم").tag(1) }.pickerStyle(.segmented)
                if scope == 1 {
                    WorldScheduleList()
                } else if loading {
                    MawjLoader().frame(maxWidth: .infinity).padding(40)
                } else if rows.isEmpty {
                    EmptyState(symbol: "ticket", title: "لا حلقات قادمة", detail: "تظهر هنا مواعيد الحلقات القادمة لمسلسلات «قائمتي».")
                } else {
                    ForEach(rows, id: \.0.id) { m, n in
                        Button { model.push(.detail(m)) } label: { row(m, n) }.buttonStyle(PressStyle())
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("قريباً")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await load() }
    }

    private func row(_ m: MetaPreview, _ n: TmdbNextEpisode) -> some View {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: n.airDate)).day ?? 0
        return HStack(spacing: 14) {
            RemoteImage(url: m.poster).frame(width: 54, height: 80).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(m.name).font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1)
                Text("م\(n.season) · ح\(n.number)\(n.name.isEmpty ? "" : " · \(n.name)")").font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(1)
                Text(n.airDate.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "ar")))).font(MawjFont.body(12)).foregroundStyle(p.muted)
            }
            Spacer()
            VStack(spacing: 0) {
                Text(days <= 0 ? "اليوم" : "\(days)").font(MawjFont.title(days <= 0 ? 18 : 28)).foregroundStyle(p.accent)
                if days > 0 { Text(days == 1 ? "يوم" : "يوم متبقٍّ").font(MawjFont.body(10)).foregroundStyle(p.muted) }
            }
            .frame(minWidth: 60)
        }
        .padding(12)
        .mawjGlass(radius: 18, interactive: true)
    }

    private func load() async {
        let series = Array(store.library.filter(\.isSeries).prefix(25))
        var got: [(MetaPreview, TmdbNextEpisode)] = []
        await withTaskGroup(of: (MetaPreview, TmdbNextEpisode?).self) { group in
            for m in series { group.addTask { (m, await Tmdb.nextEpisode(imdb: m.id)) } }
            for await (m, n) in group { if let n { got.append((m, n)) } }
        }
        rows = got.sorted { $0.1.airDate < $1.1.airDate }
        loading = false
    }
}

// MARK: التنبيهات

struct NotificationsView: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var status: UNAuthorizationStatus = .notDetermined

    var body: some View {
        @Bindable var store = store
        List {
            Section {
                toggle(.newEpisodeAlerts)
                toggle(.eveningPick)
                if store.feature(.eveningPick) {
                    Stepper(value: $store.eveningHour, in: 16...23) {
                        Text("موعد الاقتراح: \(store.eveningHour > 12 ? store.eveningHour - 12 : store.eveningHour):00 مساءً").font(MawjFont.body(14))
                    }
                }
                toggle(.memories)
            } footer: {
                Text("التنبيهات محلية على الجهاز، وتُحدَّث عند فتح موج وفي التحديث الخلفي حين يسمح النظام.").font(MawjFont.body(12))
            }
            .listRowBackground(Color.clear.background(.ultraThinMaterial))
            if status == .denied {
                Section {
                    Text("الإشعارات مغلقة لموج في إعدادات الجهاز.").font(MawjFont.body(14))
                    Button("فتح إعدادات الجهاز") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                    .foregroundStyle(p.accent)
                }
                .listRowBackground(Color.clear.background(.ultraThinMaterial))
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("التنبيهات")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await readStatus() }
    }

    private func toggle(_ f: Feature) -> some View {
        Toggle(isOn: Binding(get: { store.feature(f) }, set: { on in
            store.setFeature(f, on)
            Task {
                if on { _ = await MawjAlerts.requestAuth() }
                await readStatus()
                await MawjAlerts.refresh(store)
            }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(f.title).font(MawjFont.body(15))
                Text(f.detail).font(MawjFont.body(12)).foregroundStyle(p.muted)
            }
        }
        .tint(p.accent)
    }

    private func readStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}

// MARK: «حسابي»: the unfinished titles, the month challenge, the year and the badges

struct ProfileIdeas: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(spacing: 10) {
                if store.feature(.tasteBento) { HallRow(title: "لوحة الذوق", motion: "podium-rise", detail: "اللقب والساعة والأنواع ومزاج كل شهر") { model.push(.tasteBento) } }
                if store.feature(.animeSeason) { HallRow(title: "تقويم الأنمي الموسمي", motion: "sparkles-spark", detail: "أنميات الموسم بأيام العرض وأوقاتها") { model.push(.animeSeason) } }
                if store.feature(.youtube) { HallRow(title: "يوتيوب", motion: "film-advance", detail: store.feature(.youtubeAdBlock) ? "داخل موج، بلا إعلانات" : "داخل موج") { model.push(.youtube) } }
                if store.feature(.franchises) { HallRow(title: "السلاسل", motion: "film-advance", detail: "عوالم المسلسلات وسلاسل الأنمي بترتيب المشاهدة") { model.push(.franchises) } }
                if store.feature(.secondScreen) { HallRow(title: "الشاشة الثانية", motion: "film-advance", detail: "معلومات ما يُعرض على الشاشة المرتبطة") { model.push(.secondScreen) } }
                if store.feature(.watchTogether) { HallRow(title: "ماذا نشاهد معاً؟", motion: "user-switch-swap", detail: "الأعمال المشتركة بين الملفات الحاضرة") { model.push(.watchTogether) } }
            }
            if store.feature(.monthChallenge) { monthChallenge }
            if store.feature(.yearInMawj) { yearCard }
            if store.feature(.unfinished) { unfinished }
            if store.feature(.badges) { badges }
        }
    }

    private var monthLogs: [WatchLog] {
        let cal = Calendar.current
        return store.history.filter { cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
    }

    private var monthChallenge: some View {
        @Bindable var store = store
        let done = monthLogs.count
        let f = min(1, Double(done) / Double(max(store.monthGoal, 1)))
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "تحدي الشهر")
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(p.line, lineWidth: 10)
                    Circle().trim(from: 0, to: f).stroke(p.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(done)").font(MawjFont.title(26)).foregroundStyle(p.ink)
                        Text("من \(store.monthGoal)").font(MawjFont.body(11)).foregroundStyle(p.muted)
                    }
                }
                .frame(width: 96, height: 96)
                .animation(.spring(response: 0.6), value: f)
                VStack(alignment: .leading, spacing: 8) {
                    Text(f >= 1 ? "اكتمل تحدي الشهر." : "متبقٍّ \(max(store.monthGoal - done, 0)) حتى نهاية التحدي.").font(MawjFont.body(14)).foregroundStyle(p.ink)
                    Stepper(value: $store.monthGoal, in: 5...200, step: 5) { Text("الهدف: \(store.monthGoal)").font(MawjFont.body(13)).foregroundStyle(p.muted) }
                        .tint(p.accent)
                }
            }
            .padding(16)
            .mawjGlass(radius: 20)
        }
    }

    private var yearCard: some View {
        let cal = Calendar.current
        let year = cal.component(.year, from: Date())
        let logs = store.history.filter { cal.component(.year, from: $0.date) == year }
        let hours = logs.reduce(0) { $0 + $1.minutes } / 60
        let titles = Set(logs.map(\.metaId)).count
        let genre = Dictionary(grouping: logs.flatMap(\.genres), by: { $0 }).max { $0.value.count < $1.value.count }?.key
        let top = Dictionary(grouping: logs, by: \.metaId).max { $0.value.count < $1.value.count }?.value.first
        let month = Dictionary(grouping: logs) { cal.component(.month, from: $0.date) }.max { $0.value.count < $1.value.count }?.key
        let monthName = month.map { DateFormatter.arabicMonths[max(0, min(11, $0 - 1))] }
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "السنة في موج")
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("\(String(year))").font(.system(size: 34, weight: .black, design: .rounded)).foregroundStyle(p.onAccent)
                    Spacer()
                    Text("موج").font(MawjFont.logo(24)).foregroundStyle(p.onAccent.opacity(0.8))
                }
                if logs.isEmpty {
                    Text("تمتلئ البطاقة مع كل مشاهدة مكتملة هذه السنة.").font(MawjFont.body(13)).foregroundStyle(p.onAccent.opacity(0.85))
                } else {
                    HStack(spacing: 22) {
                        yearFigure("\(logs.count)", "مشاهدة")
                        yearFigure("\(hours)", "ساعة")
                        yearFigure("\(titles)", "عملاً")
                    }
                    if let top { Text("الأكثر مشاهدة: \(top.name)").font(MawjFont.body(13)).foregroundStyle(p.onAccent) }
                    if let genre { Text("النوع الأقرب: \(genre)").font(MawjFont.body(13)).foregroundStyle(p.onAccent) }
                    if let monthName, !monthName.isEmpty { Text("أنشط شهر: \(monthName)").font(MawjFont.body(13)).foregroundStyle(p.onAccent) }
                }
            }
            .padding(20)
            .background(LinearGradient(colors: [p.accentLight, p.accent, p.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    private func yearFigure(_ n: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(n).font(MawjFont.title(28)).foregroundStyle(p.onAccent)
            Text(label).font(MawjFont.body(11)).foregroundStyle(p.onAccent.opacity(0.8))
        }
    }

    @ViewBuilder private var unfinished: some View {
        let weekAgo = Date().addingTimeInterval(-7 * 86400).millis
        let items = store.progress.filter { $0.updatedAt < weekAgo }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(text: "ما بدأته ولم يكتمل")
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(items) { pr in
                            Button { model.push(.detail(pr.meta)) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    PosterCard(meta: pr.meta, width: 100)
                                    ProgressView(value: pr.fraction).tint(p.accent).frame(width: 100)
                                    Text(pr.remainingLabel).font(MawjFont.body(10)).foregroundStyle(p.muted)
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

    private var badges: some View {
        let list = MawjBadge.all(store)
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "الأوسمة · \(list.filter(\.unlocked).count) من \(list.count)")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
                ForEach(list) { b in
                    VStack(spacing: 6) {
                        Image(systemName: b.unlocked ? b.symbol : "lock.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(b.unlocked ? p.accent : p.muted)
                            .frame(width: 54, height: 54)
                            .background(Circle().fill(b.unlocked ? p.accent.opacity(0.15) : p.line))
                        Text(b.title).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.ink)
                        Text(b.detail).font(MawjFont.body(10)).foregroundStyle(p.muted).multilineTextAlignment(.center).lineLimit(2)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, minHeight: 130)
                    .mawjGlass(radius: 18)
                    .opacity(b.unlocked ? 1 : 0.55)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(b.title)، \(b.detail)، \(b.unlocked ? "مفتوح" : "مقفل")")
                }
            }
        }
    }
}

extension DateFormatter {
    /// Gregorian month names as used in Saudi Arabia.
    static let arabicMonths = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
}

/// «ختم موج للمكتمل»: the round stamp on a finished film's poster.
struct MawjStamp: View {
    @Environment(\.mawj) private var p
    var body: some View {
        ZStack {
            Circle().strokeBorder(p.accent, lineWidth: 2)
            Circle().strokeBorder(p.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [2, 2])).padding(4)
            VStack(spacing: 0) {
                Text("موج").font(MawjFont.logo(13)).foregroundStyle(p.accent)
                Text("شوهد").font(.system(size: 8, weight: .bold)).foregroundStyle(p.accent)
            }
        }
        .frame(width: 44, height: 44)
        .background(Circle().fill(.black.opacity(0.45)))
        .rotationEffect(.degrees(-16))
        .accessibilityLabel("مكتمل")
    }
}
