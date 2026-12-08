import Foundation

/// What the app hands the home-screen widget: the nearest upcoming episodes of the saved series.
struct WidgetEpisode: Codable, Hashable {
    let id: String
    let type: String
    let title: String
    let season: Int
    let episode: Int
    let name: String
    let date: Date
    let poster: String?
    let backdrop: String?
}

struct WidgetPayload: Codable {
    var on: Bool
    var items: [WidgetEpisode]
    var updated: Date
}

/// The shared folder between the app and its widget. Sideloading tools rename the bundle and the
/// group (adding the team id), so the group is tried by the app's own bundle id first.
enum WidgetShared {
    static let file = "widget-next.json"

    static func appBundleId() -> String {
        let id = Bundle.main.bundleIdentifier ?? "com.mawj.swift"
        return Bundle.main.bundlePath.hasSuffix(".appex") ? (id.components(separatedBy: ".").dropLast().joined(separator: ".")) : id
    }

    static var groups: [String] {
        let primary = "group." + appBundleId()
        return primary == "group.com.mawj.swift" ? [primary] : [primary, "group.com.mawj.swift"]
    }

    static func folder() -> URL? {
        for g in groups {
            if let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) { return u }
        }
        return nil
    }

    static func read() -> WidgetPayload? {
        guard let u = folder()?.appendingPathComponent(file), let data = try? Data(contentsOf: u) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        return try? dec.decode(WidgetPayload.self, from: data)
    }

    @discardableResult
    static func write(_ p: WidgetPayload) -> Bool {
        guard let u = folder()?.appendingPathComponent(file) else { return false }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        guard let data = try? enc.encode(p) else { return false }
        return (try? data.write(to: u, options: .atomic)) != nil
    }
}
