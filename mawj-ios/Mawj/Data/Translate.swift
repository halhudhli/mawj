import Foundation

/// «القصة والسيرة بالعربية»: non-Arabic stories and biographies in Arabic (Gemini), kept on the device.
@MainActor
enum MawjTranslate {
    private static let key = "translate.cache"
    private static var cache: [String: String] = (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
    private static var running: [String: Task<String?, Never>] = [:]

    static func hasArabic(_ s: String) -> Bool { s.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) } }

    static func needs(_ s: String) -> Bool { !s.isEmpty && !hasArabic(s) && s.contains { $0.isLetter } }

    private static func id(_ s: String) -> String {
        var h: UInt64 = 1469598103934665603
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return "\(s.count):\(h)"
    }

    static func cached(_ s: String) -> String? { cache[id(s)] }

    static func arabic(_ s: String) async -> String? {
        guard needs(s), Gemini.available else { return nil }
        let k = id(s)
        if let c = cache[k] { return c }
        if let t = running[k] { return await t.value }
        let t = Task<String?, Never> {
            let prompt = "ترجم النص الآتي إلى العربية الفصحى بأسلوب سلس، مع كتابة أسماء الأشخاص والأماكن بالحروف العربية. أعد الترجمة وحدها بلا مقدمة وبلا Markdown.\n\n" + s
            if case .success(let text) = await Gemini.ask(prompt, search: false) { return text }
            return nil
        }
        running[k] = t
        let out = await t.value
        running[k] = nil
        if let out {
            cache[k] = out
            if cache.count > 1500 { cache.removeValue(forKey: cache.keys.first ?? "") }
            UserDefaults.standard.set(cache, forKey: key)
        }
        return out
    }
}
