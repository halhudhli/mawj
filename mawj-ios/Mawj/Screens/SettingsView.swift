import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(Account.self) private var account
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("الإعدادات").font(MawjFont.title(32)).foregroundStyle(p.ink)

                hall("الحساب", motion: "user-switch-swap", detail: account.email ?? "تسجيل الدخول بحساب نوفيو") { model.push(.account) }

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
                    HStack(spacing: 12) {
                        GoldButton(title: account.syncing ? "تجري المزامنة…" : "مزامنة الآن", symbol: "arrow.triangle.2.circlepath") {
                            Task { await account.syncNow() }
                        }
                        Button("تسجيل الخروج", role: .destructive) { account.signOut() }
                            .font(MawjFont.body(15)).frame(minHeight: 48).padding(.horizontal, 16)
                            .mawjGlassCapsule()
                    }
                } else {
                    Text("تُجلب الإضافات ومتابعة المشاهدة من حساب نوفيو، ويُحفظ التقدم فيه.")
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
                }
            }
            .padding(20)
        }
        .navigationTitle("الحساب")
        .toolbarBackground(.hidden, for: .navigationBar)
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

// MARK: - Addons

struct AddonsView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var newUrl = ""
    @State private var names: [String: Addon] = [:]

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
            Section("المثبّتة") {
                ForEach(store.addonUrls, id: \.self) { url in
                    HStack(spacing: 12) {
                        RemoteImage(url: names[url]?.logo, contentMode: .fit).frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(names[url]?.name ?? "…").font(MawjFont.body(15).weight(.semibold))
                            Text(url).font(.system(size: 10, design: .monospaced)).foregroundStyle(p.muted).lineLimit(1)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { idx in idx.map { store.addonUrls[$0] }.forEach(store.removeAddon) }
                .onMove { store.moveAddons(from: $0, to: $1) }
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
                        Toggle(isOn: store.binding(f)) {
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
                Text("يُفعَّل أو يُوقَف من التشغيل التالي للتطبيق. تُحفظ آخر عشرة تقارير.").font(MawjFont.body(12)).foregroundStyle(p.muted)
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
