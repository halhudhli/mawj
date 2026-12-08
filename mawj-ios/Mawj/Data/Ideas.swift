import EventKit
import Foundation
import SwiftUI
import UIKit
import UserNotifications

/// One finished film or episode, with its date.
struct WatchLog: Codable, Identifiable, Hashable {
    var id: String { videoId + "|" + String(date.timeIntervalSince1970) }
    let metaId: String
    let name: String
    let poster: String?
    let type: String
    let genres: [String]
    let videoId: String
    let season: Int
    let episode: Int
    let minutes: Int
    let date: Date

    init(meta: MetaPreview, videoId: String, season: Int, episode: Int, minutes: Int, date: Date = Date()) {
        metaId = meta.id
        name = meta.name
        poster = meta.poster
        type = meta.type
        genres = meta.genres
        self.videoId = videoId
        self.season = season
        self.episode = episode
        self.minutes = minutes
        self.date = date
    }

    var preview: MetaPreview { MetaPreview(id: metaId, type: type, name: name, poster: poster, genres: genres) }
}

/// A moment saved inside an episode («علامات داخل الحلقة»).
struct Bookmark: Codable, Hashable, Identifiable {
    var id: Int64 { ms }
    let ms: Int64
    var label: String
}

/// «ثيمات المواسم»: Ramadan, the two Eids, the National Day and the Founding Day.
enum SeasonTheme {
    static func current(_ now: Date = Date()) -> (name: String, hex: Int)? {
        let hijri = Calendar(identifier: .islamicUmmAlQura)
        let hm = hijri.component(.month, from: now), hd = hijri.component(.day, from: now)
        let g = Calendar(identifier: .gregorian)
        let m = g.component(.month, from: now), d = g.component(.day, from: now)
        if m == 9 && (22...24).contains(d) { return ("اليوم الوطني", 0x2E9E5B) }
        if m == 2 && (21...23).contains(d) { return ("يوم التأسيس", 0xB7895C) }
        if hm == 9 { return ("رمضان", 0xE0B65A) }
        if hm == 10 && hd <= 3 { return ("عيد الفطر", 0x7FD1B9) }
        if hm == 12 && (9...13).contains(hd) { return ("عيد الأضحى", 0x8FC8F0) }
        return nil
    }
}

/// The share sheet (save an image, send a card).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// An image picked to share, as a sheet item.
struct SharedImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

enum ImageLoader {
    static func load(_ url: String?) async -> UIImage? {
        guard let url, let u = URL(string: url) else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: u) else { return nil }
        return UIImage(data: data)
    }
}

/// «الإضافة إلى التقويم»: writes one event to the default calendar (write-only access).
enum MawjCalendar {
    static func add(title: String, notes: String?, at date: Date) async -> Bool {
        let store = EKEventStore()
        guard (try? await store.requestWriteOnlyAccessToEvents()) == true else { return false }
        let e = EKEvent(eventStore: store)
        e.title = title
        e.notes = notes
        e.startDate = date
        e.endDate = date.addingTimeInterval(3600)
        e.calendar = store.defaultCalendarForNewEvents
        e.addAlarm(EKAlarm(relativeOffset: -900))
        do { try store.save(e, span: .thisEvent); return true } catch { return false }
    }
}

/// Local notifications: new episodes, the evening pick and watch memories. Nothing leaves the device.
@MainActor
enum MawjAlerts {
    static let refreshTask = "com.mawj.swift.refresh"

    static func requestAuth() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func anyOn(_ store: Store) -> Bool {
        store.feature(.newEpisodeAlerts) || store.feature(.eveningPick) || store.feature(.memories)
            || store.feature(.seriesStatus) || (store.feature(.releaseReminders) && !store.followedPeople.isEmpty)
    }

    /// Rebuilds the scheduled notifications (called at launch, on return and in the background refresh).
    static func refresh(_ store: Store) async {
        await WidgetBridge.refresh(store)
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        // «نبهني لما ينزل» (mawj.release.) is asked for by hand, so it stays.
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("mawj.") && !$0.hasPrefix("mawj.release.") })
        guard anyOn(store) else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let cal = Calendar.current
        let now = Date()

        if store.feature(.eveningPick) {
            let pool = store.library + store.progress.map(\.meta)
            if let pick = pool.randomElement() {
                var when = cal.date(bySettingHour: store.eveningHour, minute: 0, second: 0, of: now) ?? now
                if when <= now { when = cal.date(byAdding: .day, value: 1, to: when) ?? when }
                schedule("mawj.evening", title: "اقتراح المساء", body: "«\(pick.name)» بانتظار المشاهدة الليلة.", at: when)
            }
        }

        if store.feature(.memories) {
            let today = cal.dateComponents([.month, .day, .year], from: now)
            let old = store.history.filter {
                let c = cal.dateComponents([.month, .day, .year], from: $0.date)
                return c.month == today.month && c.day == today.day && (c.year ?? 0) < (today.year ?? 0)
            }
            if let m = old.last, let when = cal.date(bySettingHour: 19, minute: 0, second: 0, of: now), when > now {
                let years = (today.year ?? 0) - cal.component(.year, from: m.date)
                schedule("mawj.memory", title: "ذكريات المشاهدة", body: "قبل \(years == 1 ? "سنة" : "\(years) سنوات") في مثل هذا اليوم شوهد «\(m.name)».", at: when)
            }
        }

        if store.feature(.newEpisodeAlerts) && Tmdb.available {
            for m in store.library.filter(\.isSeries).prefix(15) {
                guard let next = await Tmdb.nextEpisode(imdb: m.id) else { continue }
                guard next.airDate.timeIntervalSince(now) < 15 * 86400 else { continue }
                var when = cal.date(bySettingHour: 18, minute: 0, second: 0, of: next.airDate) ?? next.airDate
                if when <= now { continue }
                if when.timeIntervalSince(now) < 60 { when = now.addingTimeInterval(60) }
                schedule("mawj.ep.\(m.id).\(next.season).\(next.number)", title: m.name,
                         body: "نزلت الحلقة \(next.number) من الموسم \(next.season)\(next.name.isEmpty ? "" : ": \(next.name)").", at: when)
            }
        }
        await news(store, now: now)
    }

    /// «حالة المسلسلات» and the followed people: compared with what was seen last time; news goes out at once.
    private static func news(_ store: Store, now: Date) async {
        let d = UserDefaults.standard
        if store.feature(.seriesStatus) {
            var known = (d.dictionary(forKey: "seriesStatus") as? [String: String]) ?? [:]
            for m in store.library.filter(\.isSeries).prefix(20) {
                guard let st = await Tmdb.showStatus(imdb: m.id) else { continue }
                let before = known[m.id]
                known[m.id] = st.status
                if let before, before != st.status {
                    let line: String? = switch st.status {
                    case "Canceled": "أُعلن إلغاء المسلسل."
                    case "Ended": "انتهى المسلسل رسمياً."
                    case "Returning Series": "جُدِّد المسلسل لموسم جديد."
                    case "In Production": "المسلسل قيد التصوير الآن."
                    default: nil
                    }
                    if let line { schedule("mawj.status.\(m.id).\(st.status)", title: m.name, body: line, at: now.addingTimeInterval(5)) }
                }
                if let f = st.finale, f.airDate.timeIntervalSince(now) < 8 * 86400 {
                    let when = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: f.airDate.addingTimeInterval(-86400)) ?? f.airDate
                    if when > now {
                        schedule("mawj.finale.\(m.id).\(f.season)", title: m.name, body: "الحلقة الأخيرة من الموسم \(f.season) تُعرض غداً.", at: when)
                    }
                }
            }
            d.set(known, forKey: "seriesStatus")
        }
        if store.feature(.releaseReminders) && !store.followedPeople.isEmpty {
            var seen = (d.dictionary(forKey: "followedSeen") as? [String: [String]]) ?? [:]
            var delay: TimeInterval = 5
            for (pid, name) in store.followedPeople.prefix(15) {
                guard let id = Int(pid) else { continue }
                let works = await Tmdb.upcomingWorks(person: id)
                guard !works.isEmpty else { continue }
                if let before = seen[pid] {
                    for w in works.filter({ !before.contains($0.key) }).prefix(3) {
                        schedule("mawj.person.\(pid).\(w.key)", title: "عمل جديد لـ \(name)", body: w.name, at: now.addingTimeInterval(delay))
                        delay += 2
                    }
                }
                seen[pid] = Array(Set((seen[pid] ?? []) + works.map(\.key)).prefix(300))
            }
            d.set(seen, forKey: "followedSeen")
        }
    }

    /// «نبهني لما ينزل»: a film's release day at 10:00.
    static func remindRelease(_ m: MetaPreview, on date: Date) async -> Bool {
        guard await requestAuth() else { return false }
        let when = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: date) ?? date
        guard when > Date() else { return false }
        schedule("mawj.release.\(m.id)", title: m.name, body: "نزل اليوم. بانتظار المشاهدة.", at: when)
        UserDefaults.standard.set(true, forKey: "release:\(m.id)")
        return true
    }

    static func cancelRelease(_ m: MetaPreview) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["mawj.release.\(m.id)"])
        UserDefaults.standard.removeObject(forKey: "release:\(m.id)")
    }

    static func releaseSet(_ m: MetaPreview) -> Bool { UserDefaults.standard.bool(forKey: "release:\(m.id)") }

    /// «نبهني لما ينزل»: one alert for one episode.
    static func remind(_ m: MetaPreview, _ next: TmdbNextEpisode) async -> Bool {
        guard await requestAuth() else { return false }
        let when = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: next.airDate) ?? next.airDate
        guard when > Date() else { return false }
        schedule("mawj.ep.\(m.id).\(next.season).\(next.number)", title: m.name, body: "نزلت الحلقة \(next.number) من الموسم \(next.season).", at: when)
        return true
    }

    private static func schedule(_ id: String, title: String, body: String, at date: Date) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let soon = date.timeIntervalSinceNow
        let trigger: UNNotificationTrigger = soon < 120
            ? UNTimeIntervalNotificationTrigger(timeInterval: max(1, soon), repeats: false)
            : UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let req = UNNotificationRequest(identifier: id, content: c, trigger: trigger)
        UNUserNotificationCenter.current().add(req)
    }
}

/// «الأوسمة»: unlocked from what was watched.
struct MawjBadge: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
    let unlocked: Bool

    @MainActor static func all(_ store: Store) -> [MawjBadge] {
        let h = store.history
        let cal = Calendar.current
        let byDay = Dictionary(grouping: h) { cal.startOfDay(for: $0.date) }
        let late = h.filter { (0..<5).contains(cal.component(.hour, from: $0.date)) }.count
        let genres = Set(h.flatMap(\.genres))
        let series = Dictionary(grouping: h.filter { $0.season > 0 }, by: \.metaId)
        return [
            MawjBadge(id: "first", symbol: "sparkle", title: "أول موجة", detail: "أول مشاهدة مكتملة", unlocked: h.count >= 1),
            MawjBadge(id: "ten", symbol: "10.circle", title: "عشر", detail: "١٠ مشاهدات مكتملة", unlocked: h.count >= 10),
            MawjBadge(id: "hundred", symbol: "medal", title: "مئة", detail: "١٠٠ مشاهدة مكتملة", unlocked: h.count >= 100),
            MawjBadge(id: "marathon", symbol: "flame", title: "ماراثون", detail: "٥ مشاهدات في يوم واحد", unlocked: byDay.values.contains { $0.count >= 5 }),
            MawjBadge(id: "night", symbol: "moon.stars", title: "سهران", detail: "٥ مشاهدات بعد منتصف الليل", unlocked: late >= 5),
            MawjBadge(id: "variety", symbol: "circle.hexagongrid", title: "متنوّع", detail: "٨ أنواع مختلفة", unlocked: genres.count >= 8),
            MawjBadge(id: "loyal", symbol: "tv", title: "وفيّ", detail: "٢٠ حلقة من مسلسل واحد", unlocked: series.values.contains { $0.count >= 20 }),
            MawjBadge(id: "critic", symbol: "star.bubble", title: "ناقد", detail: "تقييم ١٠ أعمال", unlocked: store.ratings.count >= 10),
            MawjBadge(id: "curator", symbol: "list.star", title: "منظّم", detail: "٣ قوائم خاصة", unlocked: store.lists.count >= 3),
            MawjBadge(id: "tiers", symbol: "square.stack.3d.up", title: "حَكَم", detail: "١٠ أعمال في «ترتيبي الخاص»", unlocked: store.tiers.count >= 10),
        ]
    }
}
