import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// «نسخة احتياطية»: settings, addons, library, lists and positions in one JSON file.
/// Sign-ins and service keys are never written into it.
enum Backup {
    static func make() -> Data {
        let d = UserDefaults.standard
        var values: [String: Any] = [:]
        for key in Store.backupKeys {
            guard let v = d.object(forKey: key) else { continue }
            if let data = v as? Data { values[key] = ["$data": data.base64EncodedString()] } else { values[key] = v }
        }
        let root: [String: Any] = ["app": "mawj-ios", "version": 1, "created": ISO8601DateFormatter().string(from: Date()), "values": values]
        return (try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }

    /// Writes a backup back; returns how many entries were restored, or nil for a file that is not a Mawj backup.
    @MainActor
    static func restore(_ data: Data, into store: Store) -> Int? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["app"] as? String == "mawj-ios", let values = root["values"] as? [String: Any] else { return nil }
        let d = UserDefaults.standard
        var count = 0
        for key in Store.backupKeys {
            guard let v = values[key] else { continue }
            if let wrapped = v as? [String: Any], let b64 = wrapped["$data"] as? String, let data = Data(base64Encoded: b64) {
                d.set(data, forKey: key)
            } else {
                d.set(v, forKey: key)
            }
            count += 1
        }
        store.reloadFromDefaults()
        return count
    }

    static var fileName: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return "mawj-backup-\(f.string(from: Date()))"
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
