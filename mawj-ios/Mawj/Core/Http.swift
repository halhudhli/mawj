import Foundation

typealias JSON = [String: Any]

extension Dictionary where Key == String, Value == Any {
    /// A non-empty string (numbers are turned into text), or nil.
    func str(_ key: String) -> String? {
        switch self[key] {
        case let s as String:
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty || t == "null" ? nil : t
        case let n as NSNumber:
            return n.stringValue
        default:
            return nil
        }
    }

    func strList(_ key: String) -> [String]? {
        switch self[key] {
        case let a as [Any]: return a.compactMap { ($0 as? String) ?? ($0 as? NSNumber)?.stringValue }
        case let s as String: return [s]
        default: return nil
        }
    }

    func obj(_ key: String) -> JSON? { self[key] as? JSON }
    func arr(_ key: String) -> [JSON] { (self[key] as? [Any])?.compactMap { $0 as? JSON } ?? [] }
    func int(_ key: String) -> Int? { str(key).flatMap { Int($0) ?? Double($0).map { Int($0) } } }
    func int64(_ key: String) -> Int64 { str(key).flatMap { Int64($0) ?? Double($0).map { Int64($0) } } ?? 0 }
}

/// One shared session, and a small in-memory cache of JSON answers.
enum Http {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.timeoutIntervalForResource = 40
        c.httpMaximumConnectionsPerHost = 6
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpAdditionalHeaders = ["User-Agent": "Mawj-iOS/1.0"]
        return URLSession(configuration: c)
    }()

    private static let cache = JsonCache()

    static func getJSON(_ url: String, ttl: TimeInterval = 600, timeout: TimeInterval = 20) async -> JSON? {
        if let hit = await cache.get(url, ttl: ttl) { return hit }
        guard let u = URL(string: url) else { return nil }
        var req = URLRequest(url: u)
        req.timeoutInterval = timeout
        guard let result = try? await session.data(for: req) else { return nil }
        let (data, resp) = result
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let obj = try? JSONSerialization.jsonObject(with: data) as? JSON else { return nil }
        await cache.put(url, obj)
        return obj
    }

    /// A JSON request; returns the status code and the parsed body (object or array).
    static func send(_ url: String, method: String = "POST", headers: [String: String] = [:], body: Any? = nil) async -> (Int, Any?) {
        guard let u = URL(string: url) else { return (0, nil) }
        var req = URLRequest(url: u)
        req.httpMethod = method
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        guard let result = try? await session.data(for: req) else { return (0, nil) }
        let (data, resp) = result
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return (code, data.isEmpty ? nil : try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
    }

    static func enc(_ s: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}

actor JsonCache {
    private var store: [String: (Date, JSON)] = [:]

    func get(_ key: String, ttl: TimeInterval) -> JSON? {
        guard let entry = store[key], Date().timeIntervalSince(entry.0) < ttl else { return nil }
        return entry.1
    }

    func put(_ key: String, _ value: JSON) {
        if store.count > 300 { store.removeAll() }
        store[key] = (Date(), value)
    }
}
