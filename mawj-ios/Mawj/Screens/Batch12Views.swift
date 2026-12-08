import SwiftUI
import UIKit

// MARK: - «القصة والسيرة بالعربية»

/// A story or biography: the Arabic version when the original is not Arabic, with the original one tap away.
struct ArabicText: View {
    let text: String
    var size: CGFloat = 15
    var lines: Int = 4
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var arabic: String?
    @State private var original = false
    @State private var open = false

    var body: some View {
        let showing = (!original ? arabic : nil) ?? text
        VStack(alignment: .leading, spacing: 6) {
            Text(showing).font(MawjFont.body(size)).foregroundStyle(p.ink.opacity(0.88))
                .lineLimit(open ? nil : lines).lineSpacing(4)
                .onTapGesture { withAnimation(.easeInOut) { open.toggle() } }
            if arabic != nil {
                Button(original ? "النص المترجم" : "النص الأصلي") { withAnimation { original.toggle() } }
                    .font(MawjFont.body(12)).foregroundStyle(p.accent).frame(minHeight: 44)
            }
        }
        .task(id: text) {
            guard store.feature(.arabicTranslate), MawjTranslate.needs(text) else { arabic = nil; return }
            arabic = MawjTranslate.cached(text)
            if arabic == nil { arabic = await MawjTranslate.arabic(text) }
        }
    }
}

// MARK: - «ملف الأطفال»

enum KidsRatings {
    static let ok: Set<String> = ["G", "PG", "TV-Y", "TV-Y7", "TV-Y7-FV", "TV-G", "TV-PG", "U", "0", "6", "7", "+6", "G-", "TP", "AL"]
    static func allowed(_ ratings: [String]) -> Bool { !ratings.isEmpty && ratings.allSatisfy { ok.contains($0.uppercased()) } }
}

/// Covers a title's page while the kids profile is on and the title is not rated for children.
struct KidsGate: View {
    let metaId: String
    let ratings: [String]?
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var pin = ""
    @State private var wrong = false
    @State private var opened = false

    var body: some View {
        if store.kidsMode, store.feature(.kidsProfile), !opened, !store.kidsUnlocked.contains(metaId), !KidsRatings.allowed(ratings ?? []) {
            ZStack {
                Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
                VStack(spacing: 14) {
                    Image(systemName: "figure.and.child.holdinghands").font(.system(size: 44)).foregroundStyle(p.accent)
                    Text(ratings == nil ? "يُتحقق من تصنيف العمل…" : "هذا العمل غير مصنَّف للأطفال")
                        .font(MawjFont.title(20)).foregroundStyle(p.ink)
                    if ratings != nil {
                        Text("يُفتح بإدخال رمز ملف الأطفال.").font(MawjFont.body(13)).foregroundStyle(p.muted)
                        SecureField("الرمز", text: $pin).keyboardType(.numberPad).multilineTextAlignment(.center)
                            .font(MawjFont.title(22)).frame(width: 160, height: 48).background(p.elevated, in: RoundedRectangle(cornerRadius: 12))
                        if wrong { Text("الرمز غير صحيح.").font(MawjFont.body(12)).foregroundStyle(.red) }
                        HStack(spacing: 12) {
                            GoldButton(title: "فتح", symbol: "lock.open") {
                                if pin == store.kidsPin { store.kidsUnlocked.insert(metaId); opened = true } else { wrong = true; pin = "" }
                            }
                            Button("رجوع") { model.pop() }.font(MawjFont.body(15)).frame(minHeight: 44)
                        }
                    }
                }
                .padding(24)
            }
            .transition(.opacity)
        }
    }
}

/// Turning the kids profile on sets a code; turning it off asks for it.
struct KidsProfileToggle: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var asking = false
    @State private var pin = ""
    @State private var wrong = false

    var body: some View {
        Toggle(isOn: Binding(get: { store.kidsMode }, set: { _ in pin = ""; wrong = false; asking = true })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("وضع الأطفال").font(MawjFont.body(15))
                Text(store.feature(.kidsTimeLimit) ? "رمز سري، وتغطية الأعمال غير المناسبة، وحد يومي للمشاهدة." : "رمز سري، وتغطية الأعمال غير المناسبة لعمرهم.")
                    .font(MawjFont.body(12)).foregroundStyle(p.muted)
            }
        }
        .tint(p.accent).padding(.vertical, 10)
        .alert(store.kidsMode ? "رمز ملف الأطفال" : "رمز جديد لملف الأطفال", isPresented: $asking) {
            SecureField("أربعة أرقام", text: $pin).keyboardType(.numberPad)
            Button("تأكيد") {
                if store.kidsMode {
                    if pin == store.kidsPin { store.kidsMode = false; store.kidsUnlocked = [] } else { wrong = true }
                } else if pin.count >= 4, pin.allSatisfy(\.isNumber) {
                    store.kidsPin = pin; store.kidsMode = true
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text(store.kidsMode ? "يُدخل الرمز لإيقاف وضع الأطفال." : "يُختار رمز من أربعة أرقام أو أكثر، ويُطلب عند الإيقاف.")
        }
        .alert("الرمز غير صحيح", isPresented: $wrong) { Button("حسناً", role: .cancel) {} }
    }
}

// MARK: - «نبهني لما ينزل» and followed people

struct ReleaseReminderButton: View {
    let meta: MetaPreview
    let date: Date
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var on = false

    var body: some View {
        Button {
            Task {
                if on { MawjAlerts.cancelRelease(meta); on = false; model.show("أُلغي التنبيه.") }
                else if await MawjAlerts.remindRelease(meta, on: date) { on = true; model.show("سيصل تنبيه يوم النزول.") }
                else { model.show("تعذّر ضبط التنبيه (التنبيهات غير مسموحة).") }
            }
        } label: {
            Label(on ? "التنبيه مضبوط · \(date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "ar"))))" : "نبهني لما ينزل",
                  systemImage: on ? "bell.badge.fill" : "bell")
                .font(MawjFont.body(14)).foregroundStyle(on ? p.onAccent : p.ink)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(p.elevated), in: Capsule())
        }
        .buttonStyle(PressStyle())
        .onAppear { on = MawjAlerts.releaseSet(meta) }
    }
}

struct FollowPersonButton: View {
    let id: Int
    let name: String
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        let on = store.followedPeople[String(id)] != nil
        Button {
            if on { store.followedPeople[String(id)] = nil }
            else {
                store.followedPeople[String(id)] = name
                Task { _ = await MawjAlerts.requestAuth(); await MawjAlerts.refresh(store) }
                model.show("سيصل تنبيه عند إعلان عمل جديد.")
            }
        } label: {
            Label(on ? "متابَع" : "متابعة", systemImage: on ? "bell.fill" : "bell")
                .font(MawjFont.body(14)).foregroundStyle(on ? p.onAccent : p.ink)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(p.elevated), in: Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - «الشاشة الثانية»

/// What the linked screen is playing: picture, episode, its cast and behind-the-scenes facts.
struct SecondScreenView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var remote = MawjRemote.shared
    @State private var cast: [TmdbPerson] = []
    @State private var facts: String?
    @State private var poster: String?

    private var key: String { remote.state.map { "\($0.title)|\($0.season ?? 0)|\($0.episode ?? 0)" } ?? "" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(text: "الشاشة الثانية")
                if remote.paired == nil {
                    EmptyState(symbol: "tv.and.mediabox", title: "لا شاشة مرتبطة",
                               detail: "تُربط الشاشة أولاً من «التحكم عن بعد»، ثم تُفتح هذه الصفحة أثناء المشاهدة عليها.")
                    GoldButton(title: "التحكم عن بعد", symbol: "appletvremote.gen4") { model.push(.remote) }
                } else if let s = remote.state, s.active {
                    now(s)
                    if !cast.isEmpty {
                        SectionTitle(text: "في هذا العمل")
                        ScrollView(.horizontal) {
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(cast) { c in
                                    Button { model.push(.person(c)) } label: {
                                        VStack(spacing: 6) {
                                            RemoteImage(url: c.photo).frame(width: 76, height: 76).clipShape(Circle())
                                            Text(c.name).font(MawjFont.body(12)).foregroundStyle(p.ink).lineLimit(1)
                                            Text(c.role).font(MawjFont.body(11)).foregroundStyle(p.muted).lineLimit(1)
                                        }
                                        .frame(width: 92)
                                    }
                                    .buttonStyle(PressStyle())
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                    SectionTitle(text: "من خلف الكواليس")
                    if let facts { Text(facts).font(MawjFont.body(14)).foregroundStyle(p.ink.opacity(0.88)).lineSpacing(5) }
                    else if Gemini.available { MawjLoader().frame(maxWidth: .infinity) }
                } else if remote.reachable {
                    EmptyState(symbol: "pause.circle", title: "لا شيء يُعرض الآن", detail: "تظهر هنا معلومات ما يُشاهَد حين يبدأ التشغيل على الشاشة.")
                } else {
                    EmptyState(symbol: "wifi.exclamationmark", title: "تعذّر الوصول إلى الشاشة",
                               detail: "يُتأكد من أن موج مفتوح على الشاشة وأن الجهازين على الشبكة نفسها.")
                }
            }
            .padding(20)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            while !Task.isCancelled {
                await remote.refresh()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .task(id: key) { await load() }
    }

    private func now(_ s: RemoteState) -> some View {
        HStack(alignment: .top, spacing: 14) {
            RemoteImage(url: s.poster ?? poster).frame(width: 96, height: 144).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(s.title).font(MawjFont.title(22)).foregroundStyle(p.ink).lineLimit(3)
                if let se = s.season, let ep = s.episode { Text("الموسم \(se) · الحلقة \(ep)").font(MawjFont.body(14)).foregroundStyle(p.muted) }
                if let t = s.epTitle, !t.isEmpty { Text(t).font(MawjFont.body(13)).foregroundStyle(p.muted).lineLimit(2) }
                if s.durMs > 0 {
                    ProgressView(value: Double(s.posMs), total: Double(s.durMs)).tint(p.accent)
                    Text(s.playing ? "يُعرض الآن" : "متوقف مؤقتاً").font(MawjFont.body(12)).foregroundStyle(p.accent)
                }
            }
        }
        .padding(14).mawjGlass()
    }

    private func load() async {
        guard let s = remote.state, s.active, !s.title.isEmpty else { return }
        cast = []; facts = nil
        if let t = await Tmdb.suggest(s.title).first {
            poster = t.poster
            cast = await Tmdb.cast(t, limit: 14)
        }
        guard Gemini.available else { facts = ""; return }
        let ep = s.season.map { " (الموسم \($0)، الحلقة \(s.episode ?? 1))" } ?? ""
        let prompt = "اذكر خمس معلومات قصيرة ممتعة من خلف كواليس «\(s.title)»\(ep)، كل معلومة في سطر يبدأ بـ «• »، بلا أي حرق لما بعد هذه الحلقة. بالعربية الفصحى وبلا Markdown."
        switch await Gemini.ask(prompt) {
        case .success(let t): facts = t
        case .failure(let f): facts = Gemini.describe(f)
        }
    }
}
