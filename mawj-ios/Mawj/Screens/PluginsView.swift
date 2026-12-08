import SwiftUI

/// «الإضافات البرمجية»: plugin repositories (JavaScript scrapers), as on the tablet.
struct PluginsView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var plugins = Plugins.shared
    @State private var link = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                Toggle("مصادر من الإضافات البرمجية في قائمة المصادر", isOn: store.binding(.plugins))
            } footer: {
                Text("تعمل أدوات المستودعات (JavaScript) داخل الجهاز بالطريقة نفسها التي تعمل بها في نسخة التابلت، وتظهر نتائجها مع مصادر الإضافات.")
            }
            ForEach(plugins.repos) { r in
                Section {
                    ForEach(plugins.scrapers.filter { $0.repo == r.url }) { s in
                        Toggle(isOn: Binding(get: { s.enabled }, set: { plugins.setEnabled(s.id, $0) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.name).foregroundStyle(p.ink)
                                Text(([s.version.isEmpty ? nil : "v\(s.version)", s.types.joined(separator: "، ")] + [s.languages.isEmpty ? nil : s.languages.joined(separator: "، ")])
                                    .compactMap { $0 }.joined(separator: " · "))
                                    .font(MawjFont.body(11)).foregroundStyle(p.muted)
                            }
                        }
                        .tint(p.accent)
                    }
                    if let e = r.error { Text(e).font(MawjFont.body(12)).foregroundStyle(.orange) }
                    HStack {
                        Button {
                            Task { await plugins.refresh(r.url) }
                        } label: {
                            if plugins.refreshing.contains(r.url) { MawjLoader() } else { Label("تحديث", systemImage: "arrow.clockwise") }
                        }
                        Spacer()
                        Button("إزالة", role: .destructive) { plugins.remove(r.url) }
                    }
                    .buttonStyle(.borderless)
                } header: {
                    Text(r.name + (r.version.map { " · v\($0)" } ?? ""))
                } footer: {
                    Text(r.url).font(.system(size: 10, design: .monospaced))
                }
            }
            Section {
                TextField("رابط المستودع (manifest.json)", text: $link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button {
                    busy = true
                    Task {
                        message = await plugins.add(link)
                        busy = false
                        if message == nil { link = ""; model.show("أُضيف المستودع.") }
                    }
                } label: { if busy { MawjLoader() } else { Text("إضافة") } }
                .disabled(busy || link.isEmpty)
                if let message { Text(message).font(MawjFont.body(12)).foregroundStyle(.orange) }
            } header: { Text("إضافة مستودع") } footer: {
                Text("تُحدَّث المستودعات كل ست ساعات. التوقيع غير المتماثل (RSA / ECDSA) غير متاح على iOS، كما في نسخة آيفون السابقة.")
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("الإضافات البرمجية")
    }
}
