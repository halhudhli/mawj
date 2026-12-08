import Foundation
import WidgetKit

/// «أداة الحلقة القادمة»: the saved series' next episodes, written where the widget reads them.
@MainActor
enum WidgetBridge {
    static func refresh(_ store: Store) async {
        let on = store.feature(.widgetNext)
        var items: [WidgetEpisode] = []
        if on && Tmdb.available {
            let now = Date().addingTimeInterval(-86400)
            for m in store.library.filter(\.isSeries).prefix(15) {
                guard let n = await Tmdb.nextEpisode(imdb: m.id), n.airDate >= now else { continue }
                items.append(WidgetEpisode(id: m.id, type: m.type, title: m.name, season: n.season, episode: n.number, name: n.name,
                                           date: n.airDate, poster: m.poster, backdrop: m.background))
            }
            items.sort { $0.date < $1.date }
        }
        if WidgetShared.write(WidgetPayload(on: on, items: Array(items.prefix(6)), updated: Date())) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
