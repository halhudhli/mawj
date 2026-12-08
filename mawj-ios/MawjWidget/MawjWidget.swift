import UIKit
import SwiftUI
import WidgetKit

/// «الحلقة القادمة»: the nearest upcoming episode of the saved series (and the next few on the larger sizes).
struct NextEntry: TimelineEntry {
    let date: Date
    let on: Bool
    let items: [WidgetEpisode]
    let art: [String: Data]
}

struct NextProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextEntry {
        NextEntry(date: Date(), on: true, items: [WidgetEpisode(id: "", type: "series", title: "موج", season: 1, episode: 1, name: "",
                                                               date: Date().addingTimeInterval(86400), poster: nil, backdrop: nil)], art: [:])
    }

    func getSnapshot(in context: Context, completion: @escaping (NextEntry) -> Void) {
        Task { completion(await entry(context.family)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextEntry>) -> Void) {
        Task {
            let e = await entry(context.family)
            // Again after six hours, or right after the first episode airs.
            var next = Date().addingTimeInterval(6 * 3600)
            if let first = e.items.first?.date, first > Date(), first < next { next = first.addingTimeInterval(60) }
            completion(Timeline(entries: [e], policy: .after(next)))
        }
    }

    private func entry(_ family: WidgetFamily) async -> NextEntry {
        let p = WidgetShared.read()
        let items = (p?.items ?? []).filter { $0.date > Date().addingTimeInterval(-86400) }
        var art: [String: Data] = [:]
        let count = family == .systemSmall ? 1 : (family == .systemMedium ? 1 : 3)
        for it in items.prefix(count) {
            let u = (family == .systemSmall ? it.poster : (it.backdrop ?? it.poster)) ?? ""
            guard let url = URL(string: u) else { continue }
            if let r = try? await URLSession.shared.data(from: url), r.0.count < 2_000_000 { art[it.id] = r.0 }
        }
        return NextEntry(date: Date(), on: p?.on ?? false, items: items, art: art)
    }
}

private let sea = Color(red: 0.03, green: 0.09, blue: 0.16)
private let foam = Color(red: 0.55, green: 0.84, blue: 0.93)

struct NextWidgetView: View {
    let entry: NextEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if !entry.on {
                message("الأداة متوقفة من «ميزات موج».")
            } else if let first = entry.items.first {
                switch family {
                case .systemLarge: large(first)
                default: single(first)
                }
            } else {
                message("لا حلقات قادمة لمسلسلات القائمة.")
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .containerBackground(for: .widget) {
            ZStack {
                sea
                if let first = entry.items.first, let data = entry.art[first.id], let img = UIImage(data: data) {
                    Image(uiImage: img).resizable().scaledToFill().opacity(0.55)
                    LinearGradient(colors: [sea.opacity(0.1), sea.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                }
            }
        }
        .widgetURL(entry.items.first.flatMap(link))
    }

    private func link(_ e: WidgetEpisode) -> URL? {
        var c = URLComponents()
        c.scheme = "mawj"
        c.host = "title"
        c.queryItems = [.init(name: "id", value: e.id), .init(name: "type", value: e.type), .init(name: "name", value: e.title),
                        .init(name: "poster", value: e.poster)]
        return c.url
    }

    private func message(_ t: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("موج").font(.headline).foregroundStyle(foam)
            Text(t).font(.caption).foregroundStyle(.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }

    private func when(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "اليوم" }
        if cal.isDateInTomorrow(d) { return "غداً" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: d)).day ?? 0
        if days < 0 { return "نزلت" }
        if days <= 10 { return days == 2 ? "بعد يومين" : "بعد \(days) أيام" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar")
        f.dateFormat = "d MMMM"
        return f.string(from: d)
    }

    private func single(_ e: WidgetEpisode) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("الحلقة القادمة").font(.caption2.weight(.semibold)).foregroundStyle(foam)
            Spacer(minLength: 0)
            Text(e.title).font(.headline).foregroundStyle(.white).lineLimit(2)
            Text("الموسم \(e.season) · الحلقة \(e.episode)").font(.caption).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
            Text(when(e.date)).font(.caption.weight(.bold)).foregroundStyle(foam)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func large(_ first: WidgetEpisode) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            single(first).frame(maxHeight: 150)
            Divider().overlay(foam.opacity(0.3))
            ForEach(entry.items.dropFirst().prefix(4), id: \.self) { e in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                        Text("الموسم \(e.season) · الحلقة \(e.episode)").font(.caption2).foregroundStyle(.white.opacity(0.7))
                    }
                    Spacer()
                    Text(when(e.date)).font(.caption.weight(.bold)).foregroundStyle(foam)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct NextEpisodeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MawjNextEpisode", provider: NextProvider()) { e in
            NextWidgetView(entry: e)
        }
        .configurationDisplayName("الحلقة القادمة")
        .description("أقرب حلقة قادمة من مسلسلات «قائمتي» في موج.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct MawjWidgets: WidgetBundle {
    var body: some Widget { NextEpisodeWidget() }
}
