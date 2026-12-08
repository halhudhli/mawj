import CryptoKit
import Foundation

/// «ترجمة الترجمة للعربي»: an English (or other) subtitle translated to Arabic by Gemini with the
/// same timing, kept on the device for next time. Arabic subtitles are never sent.
enum SubTranslate {
    struct Failure: Error { let message: String }
    struct Cue { var start: String; var end: String; var text: String }

    static var folder: URL {
        let f = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("translated", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }

    static func cacheFile(_ sub: Subtitle) -> URL {
        let h = SHA256.hash(data: Data(sub.url.utf8)).prefix(10).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent("\(h).ar.srt")
    }

    static func isArabic(_ s: Subtitle) -> Bool {
        let l = s.lang.lowercased()
        return l.hasPrefix("ar") || l == "ara" || s.label.contains("عرب")
    }

    /// The subtitle to translate: English first, then any other non-Arabic one.
    static func source(_ list: [Subtitle]) -> Subtitle? {
        let other = list.filter { !isArabic($0) }
        return other.first { ["en", "eng", "english"].contains($0.lang.lowercased()) || $0.label.lowercased().contains("english") } ?? other.first
    }

    /// Text in UTF-8, or Arabic Windows-1256, or Latin-1.
    static func decode(_ d: Data) -> String? {
        if let s = String(data: d, encoding: .utf8) { return s }
        let cp1256 = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsArabic.rawValue))
        return String(data: d, encoding: String.Encoding(rawValue: cp1256)) ?? String(data: d, encoding: .isoLatin1)
    }

    /// SRT or WebVTT cues.
    static func parse(_ text: String) -> [Cue] {
        let blocks = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
        var out: [Cue] = []
        for b in blocks {
            let lines = b.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            guard let ti = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let parts = lines[ti].components(separatedBy: "-->")
            guard parts.count == 2 else { continue }
            let start = parts[0].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ".", with: ",")
            let end = (parts[1].trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? "").replacingOccurrences(of: ".", with: ",")
            let body = lines[(ti + 1)...].joined(separator: "\n")
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\{[^}]*\\}", with: "", options: .regularExpression)
            if !body.trimmingCharacters(in: .whitespaces).isEmpty { out.append(Cue(start: fix(start), end: fix(end), text: body)) }
        }
        return out
    }

    /// "01:02.500" → "00:01:02,500".
    private static func fix(_ t: String) -> String { t.split(separator: ":").count == 2 ? "00:" + t : t }

    static func srt(_ cues: [Cue]) -> String {
        cues.enumerated().map { "\($0.offset + 1)\n\($0.element.start) --> \($0.element.end)\n\($0.element.text)\n" }.joined(separator: "\n")
    }

    /// Translates (or returns the kept copy). `progress` goes from 0 to 1.
    static func translate(_ sub: Subtitle, title: String, progress: @escaping @MainActor (Double) -> Void) async -> Result<URL, Failure> {
        let file = cacheFile(sub)
        if FileManager.default.fileExists(atPath: file.path) { return .success(file) }
        guard !isArabic(sub) else { return .failure(Failure(message: "الترجمة عربية أصلاً.")) }
        guard let data = await LiveTv.fetchData(sub.url), let text = decode(data) else { return .failure(Failure(message: "تعذّر تنزيل ملف الترجمة.")) }
        var cues = parse(text)
        guard !cues.isEmpty else { return .failure(Failure(message: "ملف الترجمة غير مقروء.")) }
        let size = 70
        var done = 0
        for start in stride(from: 0, to: cues.count, by: size) {
            let end = min(cues.count, start + size)
            let lines = (start..<end).map { "#\($0 + 1): \(cues[$0].text.replacingOccurrences(of: "\n", with: " / "))" }.joined(separator: "\n")
            let prompt = """
            ترجم أسطر ترجمة «\(title)» التالية إلى العربية الفصحى المختصرة المناسبة للترجمة المرئية. \
            أعد كل سطر بالرقم نفسه وبالصيغة نفسها «#رقم: النص» سطراً لكل رقم، دون أي كلام آخر، \
            واحتفظ بالعلامة « / » حيث وُجدت للفصل بين السطرين.
            \(lines)
            """
            guard case .success(let answer) = await Gemini.ask(prompt, search: false) else { return .failure(Failure(message: "تعذّرت الترجمة الآن، تُعاد المحاولة لاحقاً.")) }
            for row in answer.split(separator: "\n") {
                let r = row.trimmingCharacters(in: .whitespaces)
                guard r.hasPrefix("#"), let colon = r.firstIndex(of: ":"), let n = Int(r[r.index(after: r.startIndex)..<colon].trimmingCharacters(in: .whitespaces)),
                      n >= 1, n <= cues.count else { continue }
                let t = r[r.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { cues[n - 1].text = t.replacingOccurrences(of: " / ", with: "\n") }
            }
            done = end
            let f = Double(done) / Double(cues.count)
            await progress(f)
        }
        guard (try? srt(cues).write(to: file, atomically: true, encoding: .utf8)) != nil else { return .failure(Failure(message: "تعذّر حفظ الترجمة.")) }
        return .success(file)
    }
}
