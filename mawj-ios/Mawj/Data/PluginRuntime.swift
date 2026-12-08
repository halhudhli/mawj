import CommonCrypto
import Foundation
import JavaScriptCore

/// Runs a plugin scraper (the tablet's JavaScript plugins) in JavaScriptCore with the same shims as the
/// tablet's QuickJS runtime: fetch, timers, URL, atob/btoa, crypto.subtle / CryptoJS (native digests),
/// TextEncoder, require('cheerio') (the real cheerio, bundled) and module.exports.getStreams.
final class PluginRuntime: @unchecked Sendable {
    static let timeout: TimeInterval = 60

    /// The plugin's console: kept quiet in release builds (it can carry addresses and tokens).
    static func note(_ s: String) {
        #if DEBUG
        print(s)
        #endif
    }

    private let queue = DispatchQueue(label: "mawj.plugin.\(UUID().uuidString.prefix(6))")
    private var context: JSContext?
    private var finished = false
    private var continuation: CheckedContinuation<String, Never>?
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 25
        return URLSession(configuration: c, delegate: NoRedirect(), delegateQueue: nil)
    }()

    private static let polyfill: String = {
        let dir = Bundle.main.resourceURL?.appendingPathComponent("Plugins")
        let cheerio = (try? String(contentsOf: dir!.appendingPathComponent("cheerio.min.js"), encoding: .utf8)) ?? ""
        let shims = (try? String(contentsOf: dir!.appendingPathComponent("plugin-polyfill.js"), encoding: .utf8)) ?? ""
        return cheerio + "\n;\n" + shims
    }()

    /// The scraper's results as JSON objects (title, name, url, quality, size, headers…).
    static func streams(code: String, scraperId: String, settings: String, tmdbKey: String,
                        tmdbId: String, mediaType: String, season: Int?, episode: Int?) async -> [JSON] {
        let r = PluginRuntime()
        let raw = await r.run(code: code, scraperId: scraperId, settings: settings, tmdbKey: tmdbKey,
                              tmdbId: tmdbId, mediaType: mediaType, season: season, episode: episode)
        guard let data = raw.data(using: .utf8), let arr = try? JSONSerialization.jsonObject(with: data) as? [JSON] else { return [] }
        return arr
    }

    private func run(code: String, scraperId: String, settings: String, tmdbKey: String,
                     tmdbId: String, mediaType: String, season: Int?, episode: Int?) async -> String {
        await withCheckedContinuation { (c: CheckedContinuation<String, Never>) in
            queue.async {
                self.continuation = c
                self.queue.asyncAfter(deadline: .now() + Self.timeout) { self.finish("[]") }
                self.start(code: code, scraperId: scraperId, settings: settings, tmdbKey: tmdbKey,
                           args: Self.callArgs(tmdbId: tmdbId, mediaType: mediaType, season: season, episode: episode))
            }
        }
    }

    private static func callArgs(tmdbId: String, mediaType: String, season: Int?, episode: Int?) -> String {
        var o: [String: Any] = ["tmdbId": tmdbId, "mediaType": mediaType]
        o["season"] = season ?? NSNull()
        o["episode"] = episode ?? NSNull()
        let data = (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    private func finish(_ result: String) {
        guard !finished else { return }
        finished = true
        continuation?.resume(returning: result)
        continuation = nil
        context = nil
        session.invalidateAndCancel()
    }

    private func start(code: String, scraperId: String, settings: String, tmdbKey: String, args: String) {
        guard let ctx = JSContext() else { finish("[]"); return }
        context = ctx
        ctx.exceptionHandler = { _, e in PluginRuntime.note("plugin \(scraperId): \(e?.toString() ?? "")") }
        let q = queue

        func define<T>(_ name: String, _ block: T) { ctx.setObject(unsafeBitCast(block, to: AnyObject.self), forKeyedSubscript: name as NSString) }

        define("__get_scraper_id", { scraperId } as @convention(block) () -> String)
        define("__get_scraper_settings", { settings } as @convention(block) () -> String)
        define("__get_tmdb_api_key", { tmdbKey } as @convention(block) () -> String)
        define("__get_call_args", { args } as @convention(block) () -> String)
        define("__capture_result", { [weak self] (v: JSValue) in
            let s = v.isString ? v.toString() ?? "[]" : "[]"
            q.async { self?.finish(s) }
        } as @convention(block) (JSValue) -> Void)

        let log: @convention(block) () -> Void = {
            let parts = (JSContext.currentArguments() as? [JSValue] ?? []).map { $0.toString() ?? "" }
            PluginRuntime.note("plugin \(scraperId): " + parts.joined(separator: " "))
        }
        let console = JSValue(newObjectIn: ctx)
        for n in ["log", "error", "warn", "info", "debug"] { console?.setObject(unsafeBitCast(log, to: AnyObject.self), forKeyedSubscript: n as NSString) }
        ctx.setObject(console, forKeyedSubscript: "console" as NSString)

        define("__plugin_sleep", { (ms: Double) -> JSValue in
            let c = JSContext.current()!
            return JSValue(newPromiseIn: c) { resolve, _ in
                let d = min(max(0, ms.isFinite ? ms : 0), 60_000)
                q.asyncAfter(deadline: .now() + d / 1000) { _ = resolve?.call(withArguments: []) }
            }
        } as @convention(block) (Double) -> JSValue)

        define("__native_fetch", { [weak self] (url: String, method: String, headersJson: String, kind: String, body: String, follow: Bool) -> JSValue in
            let c = JSContext.current()!
            return JSValue(newPromiseIn: c) { resolve, _ in
                guard let self else { return }
                self.fetch(url: url, method: method, headersJson: headersJson, kind: kind, body: body, follow: follow) { json in
                    q.async { _ = resolve?.call(withArguments: [json]) }
                }
            }
        } as @convention(block) (String, String, String, String, String, Bool) -> JSValue)

        define("__parse_url", { (u: String) -> String in Self.parseUrl(u) } as @convention(block) (String) -> String)
        PluginCrypto.install(in: ctx)

        ctx.evaluateScript(Self.polyfill)
        ctx.evaluateScript("var module = { exports: {} }; var exports = module.exports; (function() {\n" + code + "\n})();")
        ctx.evaluateScript("""
        (async function() {
            try {
                var getStreams = module.exports.getStreams || globalThis.getStreams;
                if (!getStreams) { __capture_result(JSON.stringify([])); return; }
                var args = JSON.parse(__get_call_args());
                var season = args.season == null ? undefined : args.season;
                var episode = args.episode == null ? undefined : args.episode;
                var result = await getStreams(args.tmdbId, args.mediaType, season, episode);
                __capture_result(JSON.stringify(result || []));
            } catch (e) {
                console.error("getStreams error:", e && e.message ? e.message : e);
                __capture_result(JSON.stringify([]));
            }
        })();
        """)
    }

    // MARK: fetch

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        var follow: [Int: Bool] = [:]
        let lock = NSLock()
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            lock.lock(); let f = follow[task.taskIdentifier] ?? true; lock.unlock()
            completionHandler(f ? request : nil)
        }
    }

    private func fetch(url: String, method: String, headersJson: String, kind: String, body: String, follow: Bool,
                       done: @escaping (String) -> Void) {
        func fail(_ message: String) {
            done(Self.json(["ok": false, "status": 0, "statusText": message, "url": url, "body": "", "bodyBase64": "", "headers": [String: String]()]))
        }
        guard let u = URL(string: url) else { fail("Bad URL"); return }
        var req = URLRequest(url: u)
        req.httpMethod = method
        let headers = (try? JSONSerialization.jsonObject(with: Data(headersJson.utf8))) as? [String: Any] ?? [:]
        for (k, v) in headers { req.setValue("\(v)", forHTTPHeaderField: k) }
        if req.value(forHTTPHeaderField: "User-Agent") == nil {
            req.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36", forHTTPHeaderField: "User-Agent")
        }
        if kind == "text" { req.httpBody = Data(body.utf8) } else if kind == "base64" { req.httpBody = Data(base64Encoded: body) }
        let task = session.dataTask(with: req) { data, response, error in
            guard let http = response as? HTTPURLResponse else { fail(error?.localizedDescription ?? "Fetch failed"); return }
            let bytes = data ?? Data()
            var h: [String: String] = [:]
            for (k, v) in http.allHeaderFields { h["\(k)".lowercased()] = String("\(v)".prefix(8192)) }
            let text = String(data: bytes, encoding: .utf8) ?? String(decoding: bytes, as: UTF8.self)
            done(Self.json(["ok": (200..<300).contains(http.statusCode), "status": http.statusCode,
                            "statusText": HTTPURLResponse.localizedString(forStatusCode: http.statusCode),
                            "url": http.url?.absoluteString ?? url, "body": text, "bodyBase64": bytes.base64EncodedString(), "headers": h]))
        }
        if let d = session.delegate as? NoRedirect { d.lock.lock(); d.follow[task.taskIdentifier] = follow; d.lock.unlock() }
        task.resume()
    }

    private static func json(_ o: [String: Any]) -> String {
        String(decoding: (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8), as: UTF8.self)
    }

    private static func parseUrl(_ s: String) -> String {
        guard let c = URLComponents(string: s), let scheme = c.scheme else {
            return json(["protocol": "", "host": "", "hostname": "", "port": "", "pathname": "/", "search": "", "hash": ""])
        }
        let host = c.host ?? ""
        let port = c.port.map(String.init) ?? ""
        return json(["protocol": scheme + ":", "host": port.isEmpty ? host : "\(host):\(port)", "hostname": host, "port": port,
                     "pathname": c.percentEncodedPath.isEmpty ? "/" : c.percentEncodedPath,
                     "search": c.percentEncodedQuery.map { "?" + $0 } ?? "", "hash": c.percentEncodedFragment.map { "#" + $0 } ?? ""])
    }
}

/// The tablet's native crypto bridge (hex in, hex out) with CommonCrypto.
enum PluginCrypto {
    static func install(in ctx: JSContext) {
        func define<T>(_ name: String, _ block: T) { ctx.setObject(unsafeBitCast(block, to: AnyObject.self), forKeyedSubscript: name as NSString) }
        define("__crypto_get_random_values_hex", { (n: Double) -> String in
            var b = [UInt8](repeating: 0, count: max(0, min(Int(n.isFinite ? n : 0), 65536)))
            _ = SecRandomCopyBytes(kSecRandomDefault, b.count, &b)
            return hex(Data(b))
        } as @convention(block) (Double) -> String)
        define("__crypto_digest_hex_raw", { (alg: String, h: String) -> String in hex(digest(alg, bytes(h))) } as @convention(block) (String, String) -> String)
        define("__crypto_hmac_hex_raw", { (alg: String, k: String, d: String) -> String in hex(hmac(alg, bytes(k), bytes(d))) } as @convention(block) (String, String, String) -> String)
        define("__crypto_pbkdf2_hex", { (p: String, s: String, it: Double, bits: Double, alg: String) -> String in
            hex(pbkdf2(bytes(p), bytes(s), max(1, Int(it.isFinite ? it : 1000)), max(8, Int(bits.isFinite ? bits : 256)) / 8, alg))
        } as @convention(block) (String, String, Double, Double, String) -> String)
        define("__crypto_digest_hex", { (alg: String, s: String) -> String in hex(digest(alg, Data(s.utf8))) } as @convention(block) (String, String) -> String)
        define("__crypto_hmac_hex", { (alg: String, k: String, s: String) -> String in hex(hmac(alg, Data(k.utf8), Data(s.utf8))) } as @convention(block) (String, String, String) -> String)
        define("__crypto_base64_encode", { (s: String) -> String in Data(s.utf8).base64EncodedString() } as @convention(block) (String) -> String)
        define("__crypto_base64_decode", { (s: String) -> String in Data(base64Encoded: s).map { String(decoding: $0, as: UTF8.self) } ?? "" } as @convention(block) (String) -> String)
        define("__crypto_utf8_to_hex", { (s: String) -> String in hex(Data(s.utf8)) } as @convention(block) (String) -> String)
        define("__crypto_hex_to_utf8", { (h: String) -> String in String(decoding: bytes(h), as: UTF8.self) } as @convention(block) (String) -> String)
        // As in the tablet's iOS build: asymmetric signing is not available natively.
        let unsupported: @convention(block) () -> Void = {
            JSContext.current()?.exception = JSValue(newErrorFromMessage: "Asymmetric signing is not available on iOS", in: JSContext.current())
        }
        define("__crypto_sign_hex", unsupported)
        define("__crypto_verify_hex", unsupported)
    }

    static func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

    static func bytes(_ h: String) -> Data {
        var out = Data(capacity: h.count / 2)
        var it = h.utf8.makeIterator()
        func nib(_ c: UInt8) -> UInt8? {
            switch c {
            case 48...57: c - 48
            case 97...102: c - 87
            case 65...70: c - 55
            default: nil
            }
        }
        while let a = it.next(), let b = it.next() {
            guard let x = nib(a), let y = nib(b) else { break }
            out.append(x << 4 | y)
        }
        return out
    }

    private static func name(_ a: String) -> String { a.uppercased().filter { $0.isLetter || $0.isNumber } }

    static func digest(_ alg: String, _ d: Data) -> Data {
        let kind = name(alg)
        let len: Int = switch kind {
        case "MD5": Int(CC_MD5_DIGEST_LENGTH)
        case "SHA1": Int(CC_SHA1_DIGEST_LENGTH)
        case "SHA384": Int(CC_SHA384_DIGEST_LENGTH)
        case "SHA512": Int(CC_SHA512_DIGEST_LENGTH)
        default: Int(CC_SHA256_DIGEST_LENGTH)
        }
        var out = [UInt8](repeating: 0, count: len)
        d.withUnsafeBytes { p in
            let n = CC_LONG(d.count)
            switch kind {
            case "MD5": _ = CC_MD5(p.baseAddress, n, &out)
            case "SHA1": _ = CC_SHA1(p.baseAddress, n, &out)
            case "SHA384": _ = CC_SHA384(p.baseAddress, n, &out)
            case "SHA512": _ = CC_SHA512(p.baseAddress, n, &out)
            default: _ = CC_SHA256(p.baseAddress, n, &out)
            }
        }
        return Data(out)
    }

    private static func hmacAlg(_ alg: String) -> (CCHmacAlgorithm, Int) {
        switch name(alg) {
        case "MD5": (CCHmacAlgorithm(kCCHmacAlgMD5), Int(CC_MD5_DIGEST_LENGTH))
        case "SHA1": (CCHmacAlgorithm(kCCHmacAlgSHA1), Int(CC_SHA1_DIGEST_LENGTH))
        case "SHA384": (CCHmacAlgorithm(kCCHmacAlgSHA384), Int(CC_SHA384_DIGEST_LENGTH))
        case "SHA512": (CCHmacAlgorithm(kCCHmacAlgSHA512), Int(CC_SHA512_DIGEST_LENGTH))
        default: (CCHmacAlgorithm(kCCHmacAlgSHA256), Int(CC_SHA256_DIGEST_LENGTH))
        }
    }

    static func hmac(_ alg: String, _ key: Data, _ d: Data) -> Data {
        let (a, len) = hmacAlg(alg)
        var out = [UInt8](repeating: 0, count: len)
        key.withUnsafeBytes { k in d.withUnsafeBytes { p in CCHmac(a, k.baseAddress, key.count, p.baseAddress, d.count, &out) } }
        return Data(out)
    }

    static func pbkdf2(_ password: Data, _ salt: Data, _ rounds: Int, _ length: Int, _ alg: String) -> Data {
        let prf: CCPseudoRandomAlgorithm = switch name(alg) {
        case "SHA1": CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1)
        case "SHA384": CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA384)
        case "SHA512": CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512)
        default: CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256)
        }
        var out = [UInt8](repeating: 0, count: length)
        let pw = [Int8](password.map { Int8(bitPattern: $0) })
        let s = [UInt8](salt)
        _ = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pw, pw.count, s, s.count, prf, UInt32(rounds), &out, length)
        return Data(out)
    }
}
