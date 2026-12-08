import SwiftUI
import UIKit

// MARK: - Services (Trakt, Real-Debrid)

struct ServicesView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.openURL) private var openURL
    @State private var trakt = Trakt.shared
    @State private var device: Trakt.DeviceCode?
    @State private var rdKey = ""
    @State private var rdUser: String?
    @State private var rdChecking = false
    @State private var tbKey = ""
    @State private var tbPlan: Int?
    @State private var tbChecking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SectionTitle(text: "Trakt")
                VStack(alignment: .leading, spacing: 12) {
                    if !trakt.available {
                        Text("خدمة Trakt غير مهيأة في هذه النسخة.").font(MawjFont.body(14)).foregroundStyle(p.muted)
                    } else if trakt.linked {
                        Label(trakt.user.map { "مربوط بحساب \($0)" } ?? "مربوط", systemImage: "checkmark.seal.fill")
                            .font(MawjFont.body(15)).foregroundStyle(p.accent)
                        Text("يُسجَّل ما يُشاهد وتقدّمه في Trakt تلقائياً.").font(MawjFont.body(13)).foregroundStyle(p.muted)
                        Button("فك الربط", role: .destructive) { trakt.unlink() }
                            .font(MawjFont.body(14)).frame(minHeight: 44).padding(.horizontal, 16).mawjGlassCapsule()
                    } else if let device {
                        Text("يُفتح الرابط ويُدخل الرمز:").font(MawjFont.body(14)).foregroundStyle(p.muted)
                        Text(device.user).font(.system(size: 30, weight: .bold, design: .monospaced)).foregroundStyle(p.accent).textSelection(.enabled)
                        HStack(spacing: 12) {
                            GoldButton(title: "فتح trakt.tv/activate", symbol: "safari") { if let u = URL(string: device.url) { openURL(u) } }
                            Button("نسخ الرمز") { UIPasteboard.general.string = device.user; model.show("نُسخ الرمز.") }
                                .font(MawjFont.body(14)).frame(minHeight: 48).padding(.horizontal, 16).mawjGlassCapsule()
                        }
                        Text("بانتظار الموافقة…").font(MawjFont.body(12)).foregroundStyle(p.muted)
                    } else {
                        GoldButton(title: "ربط Trakt", symbol: "link") { Task { device = await trakt.start(); if device == nil { model.show("تعذّر بدء الربط.") } } }
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).mawjGlass()
                .task(id: device) {
                    guard let d = device else { return }
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(Double(max(3, d.interval))))
                        switch await trakt.poll(d) {
                        case .some(true): device = nil; model.show("تم ربط Trakt."); return
                        case .none: device = nil; model.show("انتهت صلاحية الرمز."); return
                        default: continue
                        }
                    }
                }

                SectionTitle(text: "Real-Debrid")
                VStack(alignment: .leading, spacing: 12) {
                    Text("مع Real-Debrid تظهر مصادر التورنت في قائمة المصادر وتُشغَّل كروابط مباشرة حين تكون جاهزة في الخدمة.")
                        .font(MawjFont.body(13)).foregroundStyle(p.muted)
                    if RealDebrid.configured {
                        Label(rdUser.map { "مربوط بحساب \($0)" } ?? "المفتاح محفوظ", systemImage: "checkmark.seal.fill")
                            .font(MawjFont.body(15)).foregroundStyle(p.accent)
                        Button("إزالة المفتاح", role: .destructive) { RealDebrid.setKey(nil); rdUser = nil; rdKey = "" }
                            .font(MawjFont.body(14)).frame(minHeight: 44).padding(.horizontal, 16).mawjGlassCapsule()
                    } else {
                        SecureField("مفتاح API من real-debrid.com/apitoken", text: $rdKey)
                            .font(MawjFont.body(14)).padding(.horizontal, 14).frame(minHeight: 48).mawjGlass(radius: 14)
                        GoldButton(title: rdChecking ? "يجري التحقق…" : "حفظ المفتاح", symbol: "key.fill") {
                            rdChecking = true
                            RealDebrid.setKey(rdKey)
                            Task {
                                rdUser = await RealDebrid.check()
                                rdChecking = false
                                if rdUser == nil { RealDebrid.setKey(nil); model.show("المفتاح غير صحيح.") } else { model.show("تم ربط Real-Debrid.") }
                            }
                        }
                        .disabled(rdKey.count < 20)
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).mawjGlass()
                .task { if RealDebrid.configured { rdUser = await RealDebrid.check() } }

                SectionTitle(text: "TorBox")
                VStack(alignment: .leading, spacing: 12) {
                    Text("بديل لـReal-Debrid، أو احتياط له: إذا لم يكن المصدر جاهزاً في Real-Debrid يُجرَّب في TorBox.")
                        .font(MawjFont.body(13)).foregroundStyle(p.muted)
                    if TorBox.configured {
                        Label(tbPlan.map { $0 > 0 ? "مربوط · اشتراك مدفوع" : "مربوط · الخطة المجانية" } ?? "المفتاح محفوظ", systemImage: "checkmark.seal.fill")
                            .font(MawjFont.body(15)).foregroundStyle(p.accent)
                        Button("إزالة المفتاح", role: .destructive) { TorBox.setKey(nil); tbPlan = nil; tbKey = "" }
                            .font(MawjFont.body(14)).frame(minHeight: 44).padding(.horizontal, 16).mawjGlassCapsule()
                    } else {
                        SecureField("مفتاح API من torbox.app/settings", text: $tbKey)
                            .font(MawjFont.body(14)).padding(.horizontal, 14).frame(minHeight: 48).mawjGlass(radius: 14)
                        GoldButton(title: tbChecking ? "يجري التحقق…" : "حفظ المفتاح", symbol: "key.fill") {
                            tbChecking = true
                            TorBox.setKey(tbKey)
                            Task {
                                tbPlan = await TorBox.check()
                                tbChecking = false
                                if tbPlan == nil { TorBox.setKey(nil); model.show("المفتاح غير صحيح.") } else { model.show("تم ربط TorBox.") }
                            }
                        }
                        .disabled(tbKey.count < 20)
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).mawjGlass()
                .task { if TorBox.configured { tbPlan = await TorBox.check() } }
            }
            .padding(20)
        }
        .navigationTitle("الخدمات")
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

// MARK: - Downloads

struct DownloadsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var downloads = Downloads.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if downloads.items.isEmpty {
                    EmptyState(symbol: "arrow.down.circle", title: "لا توجد تحميلات",
                               detail: "يُحمَّل المصدر من قائمة المصادر بالضغط المطوّل عليه ← «تحميل».")
                }
                ForEach(downloads.items) { item in
                    row(item)
                }
                if !downloads.items.isEmpty {
                    Text("تظهر الملفات المكتملة في تطبيق «الملفات» ← على الـ iPhone ← Mawj ← Downloads.")
                        .font(MawjFont.body(12)).foregroundStyle(p.muted)
                }
            }
            .padding(20)
        }
        .navigationTitle("التحميلات")
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func row(_ item: DownloadItem) -> some View {
        HStack(spacing: 12) {
            RemoteImage(url: item.meta.background ?? item.meta.poster)
                .frame(width: 112, height: 63).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title).font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1)
                switch item.state {
                case .done:
                    Text("مكتمل · \(Addons.formatSize(item.total))").font(MawjFont.body(12)).foregroundStyle(p.accent)
                case .failed:
                    Text("تعذّر التحميل").font(MawjFont.body(12)).foregroundStyle(.red.opacity(0.8))
                default:
                    ProgressView(value: item.fraction).tint(p.accent)
                    Text("\(Addons.formatSize(item.received)) من \(item.total > 0 ? Addons.formatSize(item.total) : "…")\(item.state == .paused ? " · متوقف" : "")")
                        .font(MawjFont.body(11)).foregroundStyle(p.muted)
                }
            }
            Spacer()
            switch item.state {
            case .done:
                GlassIconButton(symbol: "play.fill", label: "تشغيل") { play(item) }
            case .running, .waiting:
                GlassIconButton(symbol: "pause.fill", label: "إيقاف مؤقت") { downloads.pause(item.id) }
            case .paused:
                GlassIconButton(symbol: "arrow.down", label: "متابعة التحميل") { downloads.resume(item.id) }
            case .failed:
                EmptyView()
            }
        }
        .padding(10)
        .mawjGlass(radius: 18)
        .contextMenu {
            Button("حذف", systemImage: "trash", role: .destructive) { downloads.remove(item.id) }
        }
    }

    private func play(_ item: DownloadItem) {
        guard let url = downloads.file(for: item.id) else { return }
        let s = Stream(addonName: "التحميلات", url: url.path, name: item.sourceName, title: item.fileName)
        model.playing = PlayRequest(meta: item.meta, videoId: item.id, episode: item.episode, stream: s, startMs: 0)
    }
}

// MARK: - «حسابي»

struct ProfileView: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(\.mawj) private var p

    private var genres: [(String, Int)] {
        var count: [String: Int] = [:]
        for m in store.library + store.progress.map(\.meta) { for g in m.genres { count[g, default: 0] += 1 } }
        return count.sorted { $0.value > $1.value }.prefix(6).map { ($0.key, $0.value) }
    }

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if store.feature(.profileCover) { ProfileCover().riseIn() }
                if store.feature(.membershipCard) {
                    MembershipCard().riseIn()
                } else {
                    // «موج Pass»: the card.
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("موج").font(MawjFont.logo(30)).foregroundStyle(p.onAccent)
                            Spacer()
                            Text("PASS").font(.system(size: 13, weight: .black, design: .monospaced)).foregroundStyle(p.onAccent.opacity(0.7))
                        }
                        Spacer()
                        Text(account.activeProfile?.name ?? account.email ?? "ضيف").font(MawjFont.heading(24)).foregroundStyle(p.onAccent)
                        Text(account.signedIn ? "حساب نوفيو" : "غير مسجّل الدخول").font(MawjFont.body(12)).foregroundStyle(p.onAccent.opacity(0.75))
                    }
                    .padding(22)
                    .frame(maxWidth: 460, minHeight: 200, alignment: .leading)
                    .background(LinearGradient(colors: [p.accentLight, p.accent, p.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .shadow(color: p.accent.opacity(0.35), radius: 20, y: 10)
                    .riseIn()
                }

                HStack(spacing: 12) {
                    stat("\(store.library.count)", "في قائمتي")
                    stat("\(store.progress.count)", "قيد المشاهدة")
                    stat("\(store.watchedCount)", "حلقة وفيلم مُشاهَد")
                }

                if !genres.isEmpty {
                    SectionTitle(text: "ذوقي")
                    VStack(spacing: 10) {
                        let top = genres.first?.1 ?? 1
                        ForEach(genres, id: \.0) { g in
                            HStack(spacing: 10) {
                                Text(g.0).font(MawjFont.body(13)).foregroundStyle(p.ink).frame(width: 90, alignment: .leading)
                                GeometryReader { geo in
                                    Capsule().fill(p.accent.opacity(0.85)).frame(width: geo.size.width * CGFloat(g.1) / CGFloat(top))
                                }
                                .frame(height: 10)
                                Text("\(g.1)").font(MawjFont.body(12)).foregroundStyle(p.muted)
                            }
                        }
                    }
                    .padding(16).mawjGlass()
                }

                if store.feature(.heatmap) && !store.history.isEmpty { WatchHeatmap() }
                if store.feature(.diary) && !store.history.isEmpty { WatchDiary() }

                ProfileIdeas()

                if store.feature(.privateMode) || store.feature(.kidsProfile) {
                SectionTitle(text: "الخصوصية والعائلة")
                VStack(spacing: 0) {
                    if store.feature(.privateMode) {
                        Toggle(isOn: $store.privateMode) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("الوضع الخاص").font(MawjFont.body(15))
                                Text("لا يُحفظ التقدم ولا يُرسل إلى الحساب أو Trakt.").font(MawjFont.body(12)).foregroundStyle(p.muted)
                            }
                        }
                        .tint(p.accent).padding(.vertical, 10)
                    }
                    if store.feature(.privateMode) && store.feature(.kidsProfile) { Divider() }
                    if store.feature(.kidsProfile) { KidsProfileToggle() }
                    if store.kidsMode && store.feature(.kidsProfile) && store.feature(.kidsTimeLimit) {
                        Stepper(value: $store.kidsLimit, in: 15...300, step: 15) {
                            Text("الحد اليومي: \(store.kidsLimit) دقيقة · شوهد اليوم \(store.watchedToday) د").font(MawjFont.body(13))
                        }
                        .padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, 16).mawjGlass()
                }
            }
            .padding(20)
        }
        .navigationTitle("حسابي")
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func stat(_ n: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(n).font(MawjFont.title(28)).foregroundStyle(p.accent)
            Text(label).font(MawjFont.body(11)).foregroundStyle(p.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 86)
        .mawjGlass(radius: 18)
    }
}

// MARK: - New version notice

/// Checks the «iphone-swift» release; when it holds a newer build, a notice offers to open it.
enum UpdateCheck {
    static func newer() async -> String? {
        let current = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
        guard current > 1,
              let o = await Http.getJSON("https://api.github.com/repos/halhudhli/mawj/releases/tags/iphone-swift", ttl: 1800, timeout: 10),
              let body = o.str("body"),
              let r = body.range(of: "1\\.0\\.(\\d+)", options: .regularExpression) else { return nil }
        let found = Int(body[r].split(separator: ".").last ?? "") ?? 0
        return found > current ? "1.0.\(found)" : nil
    }
}
