import SwiftUI
import UIKit
import CoreImage

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageTitle(text: "الإعدادات")

                hall("الحساب", motion: "user-switch-swap", detail: account.email ?? "تسجيل الدخول بحساب نوفيو") { model.push(.account) }
                hall("حسابي", motion: "podium-rise", detail: "ذوق المشاهدة والأرقام") { model.push(.profile) }

                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(text: "العالم")
                    WorldPicker()
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "تخطيط الواجهة")
                    LayoutPicker()
                    Text("«تلقائي» يختار حسب عرض الشاشة؛ ويمكن فرض شكل الآيفون أو الآيباد.")
                        .font(MawjFont.body(12)).foregroundStyle(p.muted)
                }

                VStack(spacing: 10) {
                    hall("الإضافات", motion: "puzzle-plug", detail: "\(store.addonUrls.count) إضافة") { model.push(.addons) }
                    hall("الخدمات", motion: "link-connect", detail: "Trakt وReal-Debrid وTorBox") { model.push(.services) }
                    hall("المجموعات", motion: "book-open-turn", detail: store.collections.isEmpty ? "مجلدات من القوائم تظهر في «الجزر»" : "\(store.collections.count) مجموعة") { model.push(.collections) }
                    hall("البث المباشر", motion: "radio-tower-broadcast", detail: store.liveTvHasSource ? "القوائم وحساب Xtream ودليل البرامج" : "إضافة قائمة M3U أو حساب Xtream") { model.push(.liveSources) }
                    hall("الشريط", motion: "sliders-move", detail: "التبويبات الظاهرة والإخفاء أثناء التمرير") { model.push(.navSettings) }
                    hall("التشغيل", motion: "film-advance", detail: "المشغّل والترجمة والتشغيل التلقائي") { model.push(.settingsPage("playback")) }
                    hall("متابعة المشاهدة", motion: "film-advance", detail: "الظهور ونمط البطاقات") { model.push(.settingsPage("continue")) }
                    hall("الرئيسية", motion: "home-write", detail: "القسم المميز وترتيب الكتالوجات وإخفاؤها") { model.push(.settingsPage("home")) }
                    hall("الأصوات والتوهج", motion: "sparkles-spark", detail: "مستوى الأصوات وصوت الافتتاح وشدة التوهج") { model.push(.settingsPage("sounds")) }
                    hall("صفحة العمل", motion: "sparkles-spark", detail: "إظهار أقسام صفحة العمل وإخفاؤها") { model.push(.settingsPage("title")) }
                    if store.feature(.smartSource) {
                        hall("المصدر الذكي", motion: "film-advance", detail: StreamRules.shared.smart.enabled ? "مفعّل" : "قواعد ترتيب المصادر والتشغيل المباشر") { model.push(.settingsPage("smart")) }
                    }
                    hall("شارات المصادر", motion: "sparkles-spark", detail: StreamRules.shared.packs.isEmpty ? "استيراد حزمة شارات" : "\(StreamRules.shared.packs.count) حزمة") { model.push(.settingsPage("badges")) }
                    hall("البطاقات", motion: "sparkles-spark", detail: "عرض البطاقة وزواياها والتسميات") { model.push(.settingsPage("posters")) }
                    hall("الخطوط", motion: "sparkles-spark", detail: "خط النصوص وإضافة خط من الجهاز") { model.push(.settingsPage("fonts")) }
                    hall("شاشة الافتتاحية", motion: "sparkles-spark", detail: AppSettings.shared.splash ? "مفعّلة" : "متوقفة") { model.push(.settingsPage("splash")) }
                    hall("الإضافات البرمجية", motion: "link-connect", detail: Plugins.shared.repos.isEmpty ? "مستودعات أدوات المصادر" : "\(Plugins.shared.scrapers.filter(\.enabled).count) أداة مفعّلة") { model.push(.plugins) }
                    hall("خوادم الوسائط", motion: "link-connect", detail: MediaServers.shared.servers.isEmpty ? "Jellyfin وEmby" : "\(MediaServers.shared.servers.count) خادم") { model.push(.mediaServers) }
                    if store.feature(.remote) {
                        hall("التحكم عن بعد", motion: "tv-channel", detail: MawjRemote.shared.paired?.name ?? "موج على التلفاز أو التابلت") { model.push(.remote) }
                    }
                    if store.feature(.themeStudio) {
                        hall("استوديو الألوان", motion: "sparkles-spark", detail: store.customAccent > 0 ? "لون مخصص" : "لون العالم") { model.push(.theme) }
                    }
                    hall("النسخة الاحتياطية", motion: "download-absorb", detail: "حفظ الإعدادات والمكتبة في ملف واستعادتها") { model.push(.backup) }
                    hall("التحميلات", motion: "download-absorb", detail: "الحلقات والأفلام المحفوظة على الجهاز") { model.push(.downloads) }
                    hall("التنبيهات", motion: "sparkles-spark", detail: "الحلقات الجديدة واقتراح المساء والذكريات") { model.push(.notifications) }
                    hall("ميزات موج", motion: "sparkles-spark", detail: "تشغيل كل ميزة وإيقافها") { model.push(.features) }
                    hall("متقدم", motion: "sliders-move", detail: "قارئ الأعطال ومعلومات النسخة") { model.push(.advanced) }
                }

                Text("موج ✦ للآيفون والآيباد · \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(MawjFont.body(12)).foregroundStyle(p.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            }
            .padding(20)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func hall(_ title: String, motion: String, detail: String, action: @escaping () -> Void) -> some View {
        HallRow(title: title, motion: motion, detail: detail, action: action)
    }
}

struct HallRow: View {
    let title: String
    let motion: String
    let detail: String
    let action: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var tick = 0

    var body: some View {
        Button {
            Haptic.tap(store)
            tick += 1
            action()
        } label: {
            HStack(spacing: 14) {
                MotionIcon(name: motion, tint: p.accent, size: 26, playKey: tick, playOnAppear: true, delay: 0.1)
                    .frame(width: 44, height: 44)
                    .background(p.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(MawjFont.body(16).weight(.semibold)).foregroundStyle(p.ink)
                    Text(detail).font(MawjFont.body(12)).foregroundStyle(p.muted).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.left").font(.footnote.weight(.semibold)).foregroundStyle(p.muted)
            }
            .padding(12)
            .frame(minHeight: 64)
            .mawjGlass(radius: 20, interactive: true)
        }
        .buttonStyle(PressStyle())
    }
}

/// The seven worlds as live little scenes.
struct WorldPicker: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(MawjWorld.allCases) { w in
                    let on = store.world == w
                    Button {
                        Haptic.tap(store)
                        withAnimation(.easeInOut(duration: 0.5)) { store.world = w }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            ZStack(alignment: .bottomLeading) {
                                MawjWorldScene(world: w, moving: on)
                                    .frame(width: 150, height: 96)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                Circle().fill(w.palette.accent).frame(width: 14, height: 14).padding(8)
                            }
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(on ? p.accent : p.line, lineWidth: on ? 2 : 0.7))
                            Text(w.title).font(MawjFont.body(14).weight(on ? .bold : .regular)).foregroundStyle(on ? p.accent : p.ink)
                            Text(w.blurb).font(MawjFont.body(11)).foregroundStyle(p.muted).lineLimit(2).frame(width: 150, alignment: .leading)
                        }
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(w.title)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }
}

struct LayoutPicker: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(LayoutMode.allCases) { mode in
                let on = store.layout == mode
                Button {
                    Haptic.tap(store)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { store.layout = mode }
                } label: {
                    Text(mode.title).font(MawjFont.body(14).weight(on ? .bold : .regular))
                        .foregroundStyle(on ? p.onAccent : p.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if on { Capsule().fill(p.accent).matchedGeometryEffect(id: "layout", in: ns) }
                        }
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(4)
        .mawjGlassCapsule(interactive: false)
    }
}

// MARK: - Account

struct AccountView: View {
    @Environment(Account.self) private var account
    @Environment(\.mawj) private var p
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var message: String?
    @State private var qr: Account.QrLogin?
    @State private var qrState = ""
    @State private var pinFor: NuvioProfile?
    @State private var pin = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if account.signedIn {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("مسجّل الدخول").font(MawjFont.body(13)).foregroundStyle(p.muted)
                        Text(account.email ?? "").font(MawjFont.heading(20)).foregroundStyle(p.ink)
                        if let last = account.lastSync {
                            Text("آخر مزامنة: \(last.formatted(date: .omitted, time: .shortened))").font(MawjFont.body(12)).foregroundStyle(p.muted)
                        }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).mawjGlass()
                    if !account.profiles.isEmpty {
                        SectionTitle(text: "الملفات الشخصية")
                        ProfileStrip(onPick: pick)
                    }
                    if let message { Text(message).font(MawjFont.body(13)).foregroundStyle(.red.opacity(0.85)) }
                    HStack(spacing: 12) {
                        GoldButton(title: account.syncing ? "تجري المزامنة…" : "مزامنة الآن", symbol: "arrow.triangle.2.circlepath") {
                            Task { await account.syncNow() }
                        }
                        Button("تسجيل الخروج", role: .destructive) { account.signOut() }
                            .font(MawjFont.body(15)).frame(minHeight: 48).padding(.horizontal, 16)
                            .mawjGlassCapsule()
                    }
                } else {
                    Text("تُجلب الإضافات والمكتبة ومتابعة المشاهدة من حساب نوفيو، ويُحفظ التقدم فيه.")
                        .font(MawjFont.body(14)).foregroundStyle(p.muted)
                    field("البريد الإلكتروني", text: $email, secure: false)
                    field("كلمة المرور", text: $password, secure: true)
                    if let message { Text(message).font(MawjFont.body(13)).foregroundStyle(.red.opacity(0.85)) }
                    GoldButton(title: busy ? "يجري الدخول…" : "تسجيل الدخول", symbol: "person.crop.circle") {
                        guard !busy else { return }
                        busy = true
                        Task {
                            message = await account.signIn(email: email, password: password)
                            busy = false
                        }
                    }
                    .disabled(email.isEmpty || password.isEmpty)
                    SectionTitle(text: "أو برمز QR")
                    qrBox
                }
            }
            .padding(20)
        }
        .navigationTitle("الحساب")
        .toolbarBackground(.hidden, for: .navigationBar)
        .alert("الرمز السري", isPresented: Binding(get: { pinFor != nil }, set: { if !$0 { pinFor = nil } })) {
            SecureField("الرمز", text: $pin).keyboardType(.numberPad)
            Button("دخول") { if let p = pinFor { Task { message = await account.selectProfile(p, pin: pin); pin = "" } } }
            Button("إلغاء", role: .cancel) { pin = "" }
        } message: { Text(pinFor.map { "ملف «\($0.name)» محمي برمز." } ?? "") }
    }

    private func pick(_ profile: NuvioProfile) {
        if profile.pinEnabled { pinFor = profile } else { Task { message = await account.selectProfile(profile) } }
    }

    @ViewBuilder private var qrBox: some View {
        VStack(spacing: 12) {
            if let qr {
                QRImage(text: qr.url).frame(width: 200, height: 200).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 16))
                Text("يُمسح الرمز من جهاز مسجّل الدخول، أو يُفتح الرابط ويُدخل الرمز:").font(MawjFont.body(13)).foregroundStyle(p.muted).multilineTextAlignment(.center)
                Text(qr.code).font(.system(size: 28, weight: .bold, design: .monospaced)).foregroundStyle(p.accent).textSelection(.enabled)
                Text(qrState).font(MawjFont.body(12)).foregroundStyle(p.muted)
            } else {
                Button("إظهار رمز QR") { Task { await startQr() } }
                    .font(MawjFont.body(15)).frame(minHeight: 48).padding(.horizontal, 20).mawjGlassCapsule()
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: qr) {
            guard let q = qr else { return }
            qrState = "بانتظار الموافقة…"
            for _ in 0..<200 {
                try? await Task.sleep(for: .seconds(Double(max(2, q.interval))))
                if Task.isCancelled { return }
                switch await account.pollQr(q) {
                case "approved": qrState = "تم الدخول."; qr = nil; return
                case "expired": qrState = "انتهت صلاحية الرمز."; qr = nil; return
                default: continue
                }
            }
        }
    }

    private func startQr() async {
        qr = await account.startQr()
        if qr == nil { message = "تعذّر إنشاء رمز الدخول." }
    }

    private func field(_ title: String, text: Binding<String>, secure: Bool) -> some View {
        Group {
            if secure { SecureField(title, text: text).textContentType(.password) }
            else {
                TextField(title, text: text).textContentType(.username).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            }
        }
        .font(MawjFont.body(16))
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .mawjGlass(radius: 16)
    }
}

/// The account's profiles as round avatars; the one in use is ringed in gold.
struct ProfileStrip: View {
    let onPick: (NuvioProfile) -> Void
    @Environment(Account.self) private var account
    @Environment(\.mawj) private var p

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 16) {
                ForEach(account.profiles) { prof in
                    let on = prof.index == account.profileIndex
                    Button { onPick(prof) } label: {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle().fill(Color(hexString: prof.color))
                                if let url = prof.avatarUrl { RemoteImage(url: url).clipShape(Circle()) }
                                else { Text(String(prof.name.prefix(1))).font(MawjFont.heading(26)).foregroundStyle(.white) }
                                if prof.pinEnabled {
                                    Image(systemName: "lock.fill").font(.caption2).padding(5).background(.black.opacity(0.6), in: Circle())
                                        .offset(x: 26, y: 26)
                                }
                            }
                            .frame(width: 72, height: 72)
                            .overlay(Circle().strokeBorder(on ? p.accent : .clear, lineWidth: 3).padding(-4))
                            Text(prof.name).font(MawjFont.body(13)).foregroundStyle(on ? p.accent : p.ink).lineLimit(1)
                        }
                        .frame(width: 88)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(prof.name)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
    }
}

/// Asked once when the account has several profiles.
struct ProfilePickSheet: View {
    @Environment(Account.self) private var account
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var pinFor: NuvioProfile?
    @State private var pin = ""
    @State private var message: String?

    var body: some View {
        VStack(spacing: 22) {
            Text("من يشاهد؟").font(MawjFont.title(30)).foregroundStyle(p.ink)
            ProfileStrip { prof in
                if prof.pinEnabled { pinFor = prof }
                else { Task { message = await account.selectProfile(prof); if message == nil { dismiss() } } }
            }
            if let message { Text(message).font(MawjFont.body(13)).foregroundStyle(.red.opacity(0.85)) }
        }
        .padding(30)
        .alert("الرمز السري", isPresented: Binding(get: { pinFor != nil }, set: { if !$0 { pinFor = nil } })) {
            SecureField("الرمز", text: $pin).keyboardType(.numberPad)
            Button("دخول") { if let prof = pinFor { Task { message = await account.selectProfile(prof, pin: pin); pin = ""; if message == nil { dismiss() } } } }
            Button("إلغاء", role: .cancel) { pin = "" }
        }
    }
}

/// A QR code drawn with Core Image.
struct QRImage: View {
    let text: String
    var body: some View {
        if let img = Self.make(text) {
            Image(uiImage: img).interpolation(.none).resizable().scaledToFit().accessibilityLabel("رمز QR للدخول")
        } else {
            Color.white
        }
    }

    static func make(_ s: String) -> UIImage? {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(s.utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

extension Color {
    init(hexString: String) {
        let h = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        self.init(hex: UInt32(h, radix: 16) ?? 0x1E88E5)
    }
}

// MARK: - Addons

struct AddonsView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var newUrl = ""
    @State private var names: [String: Addon] = [:]
    @State private var health: [String: (Bool, Int)] = [:]
    @State private var checking = false

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("رابط الإضافة (manifest.json)", text: $newUrl)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        .font(MawjFont.body(14))
                    Button("إضافة") {
                        if store.addAddon(newUrl) { newUrl = ""; model.show("أُضيفت الإضافة.") }
                        else { model.show("الرابط غير صالح أو مضاف مسبقاً.") }
                    }
                    .disabled(newUrl.isEmpty)
                }
            }
            .listRowBackground(Color.clear.background(.ultraThinMaterial))
            Section {
                ForEach(store.addonUrls, id: \.self) { url in
                    HStack(spacing: 12) {
                        RemoteImage(url: names[url]?.logo, contentMode: .fit).frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(names[url]?.name ?? "…").font(MawjFont.body(15).weight(.semibold))
                                if let h = health[url] {
                                    Circle().fill(h.0 ? Color.green : Color.red).frame(width: 8, height: 8)
                                    Text(h.0 ? "\(h.1) م.ث" : "لا يستجيب").font(MawjFont.body(11)).foregroundStyle(p.muted)
                                }
                            }
                            Text(url).font(.system(size: 10, design: .monospaced)).foregroundStyle(p.muted).lineLimit(1)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(get: { !store.disabledAddons.contains(url) }, set: { store.setAddon(url, enabled: $0) }))
                            .labelsHidden().tint(p.accent)
                            .accessibilityLabel("تفعيل \(names[url]?.name ?? "الإضافة")")
                    }
                    .padding(.vertical, 4)
                    .opacity(store.disabledAddons.contains(url) ? 0.55 : 1)
                }
                .onDelete { idx in idx.map { store.addonUrls[$0] }.forEach(store.removeAddon) }
                .onMove { store.moveAddons(from: $0, to: $1) }
            } header: {
                HStack {
                    Text("المثبّتة")
                    Spacer()
                    Button(checking ? "يجري الفحص…" : "فحص الآن") { Task { await check() } }.disabled(checking)
                }
            }
            .listRowBackground(Color.clear.background(.ultraThinMaterial))
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("الإضافات")
        .toolbar { EditButton() }
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: store.addonUrls) {
            for a in await Addons.installed(store.addonUrls) { names[a.manifestUrl] = a }
        }
    }

    /// «صحة الإضافات»: each manifest fetched fresh, with the time it took.
    private func check() async {
        checking = true
        health = [:]
        await withTaskGroup(of: (String, Bool, Int).self) { group in
            for url in store.addonUrls {
                group.addTask {
                    let start = Date()
                    let fresh = url.contains("?") ? url + "&t=\(Int(start.timeIntervalSince1970))" : url + "?t=\(Int(start.timeIntervalSince1970))"
                    let ok = await Http.getJSON(fresh, ttl: 0, timeout: 12) != nil
                    return (url, ok, Int(Date().timeIntervalSince(start) * 1000))
                }
            }
            for await (url, ok, ms) in group { health[url] = (ok, ms) }
        }
        checking = false
    }
}

// MARK: - Features

struct FeaturesView: View {
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p

    var body: some View {
        List {
            ForEach(Feature.Section.allCases, id: \.self) { section in
                Section(section.rawValue) {
                    ForEach(Feature.allCases.filter { $0.section == section }) { f in
                        Toggle(isOn: f.section == .alerts ? Binding(get: { store.feature(f) }, set: { on in
                            store.setFeature(f, on)
                            Task { if on { _ = await MawjAlerts.requestAuth() }; await MawjAlerts.refresh(store) }
                        }) : store.binding(f)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.title).font(MawjFont.body(15))
                                Text(f.detail).font(MawjFont.body(12)).foregroundStyle(p.muted)
                            }
                        }
                        .tint(p.accent)
                    }
                }
                .listRowBackground(Color.clear.background(.ultraThinMaterial))
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("ميزات موج")
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

// MARK: - Advanced

struct AdvancedView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var entries = CrashLog.shared.entries
    @State private var open: CrashLog.Entry?

    var body: some View {
        List {
            Section {
                Toggle("قارئ الأعطال", isOn: store.binding(.crashReader)).tint(p.accent)
                Text("يسري التغيير من التشغيل التالي للتطبيق، وتُحفظ آخر عشرة تقارير.").font(MawjFont.body(12)).foregroundStyle(p.muted)
            }
            .listRowBackground(Color.clear.background(.ultraThinMaterial))
            Section("التقارير") {
                if entries.isEmpty {
                    Text("لا توجد تقارير.").foregroundStyle(p.muted)
                }
                ForEach(entries) { e in
                    Button { open = e } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.title).font(MawjFont.body(14)).foregroundStyle(p.ink).lineLimit(1)
                            Text(e.at.formatted(date: .abbreviated, time: .shortened)).font(MawjFont.body(11)).foregroundStyle(p.muted)
                        }
                    }
                }
                if !entries.isEmpty {
                    Button("مسح السجل", role: .destructive) { CrashLog.shared.clear(); entries = [] }
                }
            }
            .listRowBackground(Color.clear.background(.ultraThinMaterial))
            Section("النسخة") {
                LabeledContent("الإصدار", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                LabeledContent("خدمة الحساب", value: Config.supaURL.isEmpty ? "غير مهيأة" : "مهيأة (\(Config.supaKey.count) حرفاً)")
            }
            .listRowBackground(Color.clear.background(.ultraThinMaterial))
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("متقدم")
        .toolbarBackground(.hidden, for: .navigationBar)
        .sheet(item: $open) { e in
            NavigationStack {
                ScrollView {
                    Text(e.body).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .navigationTitle(e.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("نسخ") { UIPasteboard.general.string = e.body; model.show("نُسخ التقرير.") }
                    }
                }
            }
        }
    }
}


/// «الشريط»: which tabs show, and hiding the bar while scrolling (as on the tablet).
struct NavSettingsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Section("التبويبات") {
                Toggle("أفلام", isOn: $store.navShowMovies)
                Toggle("مسلسلات", isOn: $store.navShowSeries)
                Toggle("أنمي", isOn: store.binding(.animeSection))
                Toggle("قوائمي", isOn: $store.navShowLists)
                Toggle("البث المباشر", isOn: $store.liveTvInNav)
            }
            Section {
                Toggle("إخفاء الشريط أثناء التمرير", isOn: $store.navHideOnScroll)
            } footer: {
                Text("يختفي الشريط عند النزول في الصفحة ويعود عند الصعود.")
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("الشريط")
    }
}
