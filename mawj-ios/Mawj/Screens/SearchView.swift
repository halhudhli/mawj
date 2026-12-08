import SwiftUI

struct SearchView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @State private var query = ""
    @State private var results: [MetaPreview] = []
    @State private var searching = false
    @State private var recent: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []
    @FocusState private var focused: Bool
    @State private var suggestions: [TmdbTitle] = []

    @State private var describing = false

    private func byDescription() async {
        describing = true
        defer { describing = false }
        let prompt = "حدّد الفيلم أو المسلسل الذي يطابق هذا الوصف، وأعد اسمه الإنجليزي الرسمي فقط في سطر واحد دون أي كلام آخر. الوصف: \(query)"
        switch await Gemini.ask(prompt) {
        case .success(let t):
            let name = t.split(separator: "\n").first.map(String.init)?.trimmingCharacters(in: CharacterSet(charactersIn: " \"«»*")) ?? ""
            if !name.isEmpty { query = name; remember() }
        case .failure(let f): model.show(Gemini.describe(f))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageTitle(text: "البحث").padding(.horizontal, 20)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(p.accent)
                    TextField("اسم فيلم أو مسلسل", text: $query)
                        .font(MawjFont.body(16))
                        .foregroundStyle(p.ink)
                        .submitLabel(.search)
                        .focused($focused)
                        .autocorrectionDisabled()
                        .onSubmit { remember() }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(p.muted) }
                            .accessibilityLabel("مسح")
                            .frame(width: 44, height: 44)
                    }
                    if store.feature(.describeSearch) && Gemini.available && query.split(separator: " ").count >= 3 {
                        // «البحث بالوصف»: a description becomes the title's name.
                        Button { Task { await byDescription() } } label: {
                            if describing { ProgressView().tint(p.accent) } else { Image(systemName: "sparkles").foregroundStyle(p.accent) }
                        }
                        .accessibilityLabel("البحث بالوصف")
                        .frame(width: 44, height: 44)
                        .disabled(describing)
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .mawjGlass(radius: 18)
                .padding(.horizontal, 16)

                if store.feature(.searchSuggestions) && !suggestions.isEmpty && focused {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions) { t in
                            Button { query = t.name; remember(); focused = false } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: t.mediaType == "tv" ? "tv" : "film").font(.system(size: 13)).foregroundStyle(p.accent).frame(width: 22)
                                    Text(t.name).font(MawjFont.body(15)).foregroundStyle(p.ink).lineLimit(1)
                                    if let y = t.year { Text(y).font(MawjFont.body(12)).foregroundStyle(p.muted) }
                                    Spacer()
                                    Image(systemName: "arrow.up.left").font(.system(size: 12)).foregroundStyle(p.muted)
                                }
                                .frame(minHeight: 46)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if t.id != suggestions.last?.id { Divider().overlay(p.line) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .mawjGlass(radius: 18)
                    .padding(.horizontal, 16)
                }
                if query.isEmpty && !recent.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            SectionTitle(text: "عمليات بحث سابقة")
                            Spacer()
                            Button("مسح") { recent = []; UserDefaults.standard.removeObject(forKey: "recentSearches") }
                                .font(MawjFont.body(13)).foregroundStyle(p.muted).frame(minHeight: 44)
                        }
                        FlowChips(items: recent) { query = $0 }
                    }
                    .padding(.horizontal, 20)
                }
                if searching { ProgressView().tint(p.accent).frame(maxWidth: .infinity).padding() }
                if !searching && query.count >= 2 && results.isEmpty {
                    EmptyState(symbol: "sparkle.magnifyingglass", title: "لا نتائج", detail: "يُقترح البحث بكلمة أقصر أو بالاسم الإنجليزي.")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                    ForEach(results) { m in
                        Button { remember(); model.push(.detail(m)) } label: { PosterCard(meta: m, width: 108) }
                            .buttonStyle(PressStyle())
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.immediately)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: query) {
            guard store.feature(.searchSuggestions), Tmdb.available else { suggestions = []; return }
            let q = query.trimmingCharacters(in: .whitespaces)
            guard q.count >= 2 else { suggestions = []; return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let got = await Tmdb.suggest(q)
            guard !Task.isCancelled else { return }
            suggestions = got.filter { $0.name.caseInsensitiveCompare(q) != .orderedSame }
        }
        .task(id: query) {
            let q = query
            guard q.trimmingCharacters(in: .whitespaces).count >= 2 else { results = []; return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            searching = true
            let found = await Addons.search(q, urls: store.activeAddonUrls)
            guard !Task.isCancelled else { return }
            results = found
            searching = false
        }
    }

    private func remember() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return }
        recent.removeAll { $0 == q }
        recent.insert(q, at: 0)
        recent = Array(recent.prefix(10))
        UserDefaults.standard.set(recent, forKey: "recentSearches")
    }
}

struct FlowChips: View {
    let items: [String]
    let tap: (String) -> Void
    @Environment(\.mawj) private var p

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { s in
                    Button { tap(s) } label: {
                        Text(s).font(MawjFont.body(13)).foregroundStyle(p.ink)
                            .padding(.horizontal, 14).frame(minHeight: 40)
                            .mawjGlassCapsule()
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// المكتبة: «قائمتي» and what is being watched.
struct LibraryView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageTitle(text: "المكتبة").padding(.horizontal, 20)
                IdeasShortcuts()
                if !store.progress.isEmpty { ContinueRow() }
                if store.feature(.userLists) { UserListsSection() }
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(text: "قائمتي").padding(.horizontal, 20)
                    if store.library.isEmpty {
                        EmptyState(symbol: "bookmark", title: "القائمة فارغة", detail: "يُضاف العمل إلى القائمة من صفحته بزر الحفظ.")
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                            ForEach(store.library) { m in
                                Button { model.push(.detail(m)) } label: { PosterCard(meta: m, width: 108) }
                                    .buttonStyle(PressStyle())
                                    .contextMenu {
                                        Button("إزالة", systemImage: "bookmark.slash", role: .destructive) { store.toggleLibrary(m) }
                                    }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
