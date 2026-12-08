import Foundation
import UIKit

/// «رفيق موج»: Gemini through the key carried in the build (as on the tablet). It tries the tablet's
/// models in order, with Google Search when the key allows it, and answers in Arabic.
enum Gemini {
    static var available: Bool { !Config.geminiKey.isEmpty }
    private static let models = ["gemini-3.5-flash-lite", "gemini-flash-lite-latest", "gemini-flash-latest", "gemini-2.5-flash-lite"]

    enum Failure: Error { case noKey, busy, empty, message(String) }

    /// The answer text, or why there is none (in Arabic).
    static func ask(_ prompt: String, image: UIImage? = nil, search: Bool = true) async -> Result<String, Failure> {
        guard available else { return .failure(.noKey) }
        var parts: [[String: Any]] = []
        if let image, let data = image.jpegData(compressionQuality: 0.8) {
            parts.append(["inline_data": ["mime_type": "image/jpeg", "data": data.base64EncodedString()]])
        }
        parts.append(["text": prompt])
        var lastError: Failure = .empty
        for model in models {
            var useSearch = search
            for attempt in 0..<3 {
                var body: [String: Any] = ["contents": [["parts": parts]]]
                if useSearch { body["tools"] = [["google_search": [String: Any]()]] }
                // New AI Studio keys only work in the x-goog-api-key header.
                let (code, json) = await Http.send("https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent",
                                                   headers: ["Content-Type": "application/json", "x-goog-api-key": Config.geminiKey.trimmingCharacters(in: .whitespaces)],
                                                   body: body)
                let root = json as? JSON
                let error = root?.obj("error")?.str("message")
                if (200..<300).contains(code), error == nil {
                    let text = root?.arr("candidates").first?.obj("content")?.arr("parts").compactMap { $0.str("text") }.joined()
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if let text, !text.isEmpty { return .success(text) }
                    lastError = .empty
                    break
                }
                lastError = error.map { .message($0) } ?? .busy
                if code == 400 && useSearch { useSearch = false; continue }
                if [429, 500, 502, 503, 504].contains(code) && attempt < 2 {
                    try? await Task.sleep(for: .milliseconds(1500 * (attempt + 1)))
                    continue
                }
                break
            }
        }
        return .failure(lastError)
    }

    static func describe(_ f: Failure) -> String {
        switch f {
        case .noKey: "رفيق موج غير متاح في هذه النسخة."
        case .busy: "الرفيق مشغول الآن، تُعاد المحاولة بعد قليل."
        case .empty: "لم يصل رد."
        case .message(let m): "تعذّر الرد: \(m)"
        }
    }
}
