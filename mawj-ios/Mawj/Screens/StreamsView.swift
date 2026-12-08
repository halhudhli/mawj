import SwiftUI
import UIKit

/// المصادر: every addon is asked by itself and its answers appear as they come, best first.
struct StreamsView: View {
    let pick: StreamPick
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [String: [Stream]] = [:]
    @State private var order: [String] = []
    @State private var pending: Set<String> = []
    @State private var failed: Set<String> = []
    @State private var filter: String? = nil
    @State private var resolving: String?
    private let debrid = Debrid.configured
    @State private var remote = MawjRemote.shared
    /// «المصدر الذكي»: the countdown before the best source plays by itself.
    @State private var autoPick: Int?
    @State private var autoCancelled = false

    private var all: [Stream] {
        let list = sortedAll
        // «المصدر الذكي»: the chosen rules decide the order.
        return store.feature(.smartSource) && StreamRules.shared.smart.enabled ? StreamRules.shared.rank(list) : list
    }

    private var sortedAll: [Stream] {
        order.flatMap { groups[$0] ?? [] }
            .filter { s in filter.map { s.addonName == $0 } ?? true }
            .sorted { a, b in
                // «ترتيب المصادر حسب الجودة»: off keeps each addon's own order.
                guard store.feature(.streamRanking) else { return false }
                if a.cached != b.cached { return a.cached }
                if a.quality != b.quality { return a.quality > b.quality }
                if (a.dolbyVision || a.hdr) != (b.dolbyVision || b.hdr) { return a.dolbyVision || a.hdr }
                return a.sizeBytes > b.sizeBytes
            }
            .filter { !store.feature(.hideCamReleases) || !["CAM", "TS", "TELESYNC", "HDCAM"].contains(($0.source ?? "").uppercased()) }
            .filter { debrid || !$0.isTorrent }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if let local = Downloads.shared.file(for: pick.videoId) {
                        Button {
                            let st = Stream(addonName: "التحميلات", url: local.path, name: "ملف محفوظ", title: local.lastPathComponent)
                            startPlaying(st)
                        } label: {
                            Label("تشغيل من التحميلات", systemImage: "arrow.down.circle.fill")
                                .font(MawjFont.body(15).weight(.semibold)).foregroundStyle(p.onAccent)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(p.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(PressStyle())
                    }
                    if !Debrid.configured && groups.values.contains(where: { $0.contains(where: \.isTorrent) }) {
                        Text("بعض المصادر تورنت وتحتاج ربط Real-Debrid أو TorBox من الإعدادات ← الخدمات.")
                            .font(MawjFont.body(12)).foregroundStyle(p.muted)
                    }
                    if let autoPick, let first = all.first {
                        HStack(spacing: 10) {
                            Image(systemName: "scope").foregroundStyle(p.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("المصدر الذكي: يبدأ التشغيل خلال \(autoPick) ث").font(MawjFont.body(14).weight(.semibold)).foregroundStyle(p.ink)
                                Text(first.releaseLine).font(MawjFont.body(11)).foregroundStyle(p.muted).lineLimit(1)
                            }
                            Spacer()
                            Button("إلغاء") { autoCancelled = true; self.autoPick = nil }.frame(minHeight: 44)
                        }
                        .padding(12).mawjGlass(radius: 16, tint: p.accent)
                    }
                    if order.count > 1 { addonFilter }
                    let list = all
                    if list.isEmpty && pending.isEmpty {
                        EmptyState(symbol: "antenna.radiowaves.left.and.right.slash", title: "لا توجد مصادر",
                                   detail: failed.isEmpty ? "لم تُرجع الإضافات أي رابط مباشر لهذا العمل." : "تعذّر الوصول إلى بعض الإضافات.")
                    }
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        Button { autoCancelled = true; autoPick = nil; play(s) } label: { row(s, best: i == 0 && store.feature(.bestSource) && filter == nil) }
                            .buttonStyle(PressStyle())
                            .contextMenu {
                                if !s.isTorrent {
                                    Button("تحميل", systemImage: "arrow.down.circle") {
                                        Downloads.shared.multiConnection = store.feature(.fastDownload)
                                        Downloads.shared.start(meta: pick.meta, episode: pick.episode, stream: s)
                                        model.show("بدأ التحميل. يُتابع من الإعدادات ← التحميلات.")
                                    }
                                }
                                Button("نسخ الرابط", systemImage: "doc.on.doc") { UIPasteboard.general.string = s.url }
                                if store.feature(.remote) && remote.paired != nil && !s.isTorrent {
                                    Button("تشغيل على الشاشة", systemImage: "tv") { sendToScreen(s) }
                                }
                            }
                            .riseIn(delay: min(0.25, Double(i) * 0.02))
                    }
                    if !pending.isEmpty {
                        HStack(spacing: 10) {
                            MawjLoader()
                            Text("يُبحث في \(pending.count) من الإضافات…").font(MawjFont.body(13)).foregroundStyle(p.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                    }
                }
                .padding(16)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("إغلاق")
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .task {
            await load()
            await smartPick()
        }
    }

    /// Plays the best source after a short, cancellable wait (only when every addon has answered).
    private func smartPick() async {
        guard store.feature(.smartSource), StreamRules.shared.smart.enabled, !autoCancelled else { return }
        while !pending.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
        guard all.first(where: { !$0.isTorrent || debrid }) != nil else { return }
        for n in stride(from: 2, through: 1, by: -1) {
            if autoCancelled { autoPick = nil; return }
            autoPick = n
            try? await Task.sleep(for: .seconds(1))
        }
        autoPick = nil
        if !autoCancelled, let best = all.first { play(best) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("المصادر").font(MawjFont.title(26)).foregroundStyle(p.ink)
            Text(pick.episode.map { "\(pick.meta.name) · \($0.code)" } ?? pick.meta.name)
                .font(MawjFont.body(14)).foregroundStyle(p.muted).lineLimit(1)
        }
    }

    private var addonFilter: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                filterChip(nil, "الكل")
                ForEach(order, id: \.self) { filterChip($0, $0) }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func filterChip(_ value: String?, _ title: String) -> some View {
        let on = filter == value
        return Button { withAnimation(.spring(response: 0.3)) { filter = value } } label: {
            Text(title).font(MawjFont.body(13)).foregroundStyle(on ? p.onAccent : p.ink)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(on ? AnyShapeStyle(p.accent) : AnyShapeStyle(p.ink.opacity(0.07)), in: Capsule())
        }
        .buttonStyle(PressStyle())
    }

    private func row(_ s: Stream, best: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if resolving == s.id { MawjLoader().controlSize(.small) }
                if best { Chip(text: "✦ الأفضل", strong: true) }
                if s.isTorrent { Chip(text: Debrid.label) }
                if let q = s.qualityLabel { Chip(text: q, strong: !best && s.quality >= 2160) }
                if let h = s.hdrLabel { Chip(text: h) }
                if s.cached { Chip(text: "⚡ فوري") }
                if StreamRules.shared.showSizeBadge, !store.feature(.compactStreamInfo), let size = s.sizeLabel { Chip(text: size) }
                Spacer()
                Text(s.addonName).font(MawjFont.body(11)).foregroundStyle(p.muted).lineLimit(1)
            }
            let badges = StreamRules.shared.badges(for: s)
            if !badges.isEmpty {
                ScrollView(.horizontal) { HStack(spacing: 5) { ForEach(badges, id: \.self) { BadgeChip(badge: $0) } } }
                    .scrollIndicators(.hidden)
            }
            if store.feature(.compactStreamInfo) {
                // «عرض مختصر لبيانات المصدر»: four lines (resolution, picture, sound, size).
                VStack(alignment: .leading, spacing: 3) {
                    infoLine("الدقة", [s.qualityLabel, s.hdrLabel].compactMap { $0 }.joined(separator: " · "))
                    infoLine("الصورة", [s.source, s.codec, s.tenBit ? "10-bit" : nil].compactMap { $0 }.joined(separator: " · "))
                    infoLine("الصوت", s.audio ?? "")
                    infoLine("الحجم", [s.sizeLabel, s.seeders.map { "\($0) مُرسل" }].compactMap { $0 }.joined(separator: " · "))
                }
                if [s.qualityLabel, s.source, s.codec, s.audio, s.sizeLabel].allSatisfy({ $0 == nil }) {
                    Text(s.releaseLine).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.ink).lineLimit(2)
                }
            } else {
                Text(s.title.isEmpty ? s.name : s.title).font(MawjFont.body(13)).foregroundStyle(p.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let f = s.file { Text(f).font(.system(size: 10, design: .monospaced)).foregroundStyle(p.muted.opacity(0.8)).lineLimit(1) }
        }
        .padding(14)
        .mawjGlass(radius: 18, tint: best ? p.accent : nil)
        .environment(\.layoutDirection, .rightToLeft)
    }

    @ViewBuilder private func infoLine(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(label).font(MawjFont.body(11)).foregroundStyle(p.muted).frame(width: 46, alignment: .leading)
                Text(value).font(MawjFont.body(13).weight(.semibold)).foregroundStyle(p.ink).lineLimit(1)
            }
        }
    }

    private func load() async {
        // «خوادم الوسائط»: the title on a Jellyfin or Emby server comes first.
        if store.feature(.mediaServers) && !MediaServers.shared.servers.isEmpty {
            Task {
                let found = await MediaServers.shared.streams(imdb: pick.meta.id, episode: pick.episode)
                guard !found.isEmpty else { return }
                withAnimation(.spring(response: 0.4)) {
                    for s in found {
                        groups[s.addonName, default: []].append(s)
                        if !order.contains(s.addonName) { order.insert(s.addonName, at: 0) }
                    }
                }
            }
        }
        // «الإضافات البرمجية»: each scraper's results arrive as their own group.
        if store.feature(.plugins) && !Plugins.shared.scrapers.isEmpty {
            Task {
                await Plugins.shared.streams(meta: pick.meta, episode: pick.episode) { name, list in
                    withAnimation(.spring(response: 0.4)) {
                        groups[name] = list
                        if !order.contains(name) { order.append(name) }
                    }
                }
            }
        }
        let addons = await Addons.streamAddons(type: pick.meta.type, videoId: pick.videoId, urls: store.activeAddonUrls)
        pending = Set(addons.map(\.name))
        await withTaskGroup(of: Void.self) { group in
            for a in addons {
                group.addTask {
                    let got = await Addons.streams(from: a, type: pick.meta.type, videoId: pick.videoId)
                    await MainActor.run {
                        pending.remove(a.name)
                        if let got, !got.isEmpty {
                            withAnimation(.spring(response: 0.4)) {
                                groups[a.name] = got
                                if !order.contains(a.name) { order.append(a.name) }
                            }
                        } else if got == nil {
                            failed.insert(a.name)
                        }
                    }
                }
            }
        }
    }

    private func play(_ s: Stream) {
        Haptic.tap(store)
        if s.isTorrent {
            guard resolving == nil else { return }
            resolving = s.id
            Task {
                let r = await Debrid.resolve(magnet: s.url, fileIdx: s.fileIdx)
                resolving = nil
                switch r {
                case .success(let direct):
                    var d = s
                    d = Stream(addonName: s.addonName, url: direct, name: s.name, title: s.title, headers: [:], quality: s.quality, hdr: s.hdr,
                               dolbyVision: s.dolbyVision, sizeLabel: s.sizeLabel, sizeBytes: s.sizeBytes, bingeGroup: s.bingeGroup, source: s.source,
                               codec: s.codec, tenBit: s.tenBit, hdrLabel: s.hdrLabel, audio: s.audio, cached: true, seeders: s.seeders, file: s.file)
                    startPlaying(d)
                case .failure(.notReady): model.show("هذا المصدر غير جاهز في \(Debrid.name) بعد.")
                case .failure(.noKey): model.show("يلزم ربط خدمة من الإعدادات ← الخدمات.")
                case .failure: model.show("تعذّر تجهيز المصدر من \(Debrid.name).")
                }
            }
            return
        }
        startPlaying(s)
    }

    /// «تشغيل على الشاشة»: the stream goes to the paired TV or tablet, from the saved position.
    private func sendToScreen(_ s: Stream) {
        Task {
            let ok = await remote.play(meta: pick.meta, episode: pick.episode, videoId: pick.videoId, stream: s,
                                       positionMs: store.position(for: pick.videoId))
            model.show(ok ? "أُرسل إلى \(remote.paired?.name ?? "الشاشة")." : "تعذّر الوصول إلى الشاشة.")
            if ok { dismiss() }
        }
    }

    private func startPlaying(_ s: Stream) {
        store.rememberSource(pick.meta.id, s)
        // «مشغّل خارجي»: an installed player takes web links.
        let ext = AppSettings.shared.externalPlayer
        if !ext.isEmpty, s.url.hasPrefix("http"), let u = ExternalPlayer.url(ext, stream: s.url), UIApplication.shared.canOpenURL(u) {
            dismiss()
            UIApplication.shared.open(u)
            return
        }
        let start = store.position(for: pick.videoId)
        let req = PlayRequest(meta: pick.meta, videoId: pick.videoId, episode: pick.episode, stream: s, startMs: start, next: pick.next)
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.playing = req }
    }
}
