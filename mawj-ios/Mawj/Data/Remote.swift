import Foundation
import Network
import Observation
import UIKit

/// A Mawj screen (the TV app, or the tablet acting as a screen) found in the local network.
struct RemoteDevice: Codable, Hashable, Identifiable {
    var id: String { host }
    let name: String
    let host: String
    let port: Int
}

/// What the screen is playing, in the shape the tablet's remote already reads.
struct RemoteState: Equatable {
    var title = ""
    var epTitle: String?
    var poster: String?
    var season: Int?
    var episode: Int?
    var posMs: Int64 = 0
    var durMs: Int64 = 0
    var playing = false
    var volume = -1
    var audio: [Track] = []
    var audioSel = -1
    var subs: [Track] = []
    var subSel = -1
    var subDelayMs = 0
    var speed: Double = 1
    var hasNext = false

    struct Track: Equatable, Identifiable { let id: Int; let label: String }

    var active: Bool { durMs > 0 || !title.isEmpty }

    init() {}

    init?(json: JSON) {
        guard !json.isEmpty else { return nil }
        title = json.str("title") ?? ""
        season = json.int("season")
        episode = json.int("episode")
        posMs = json.int64("pos")
        durMs = json.int64("dur")
        playing = json["playing"] as? Bool ?? false
        volume = json.int("vol") ?? -1
        if let r = json.obj("remote") {
            poster = r.str("poster")
            epTitle = r.str("epTitle")
            audio = r.arr("audio").compactMap { t in t.int("i").map { Track(id: $0, label: t.str("l") ?? "مسار \($0)") } }
            audioSel = r.int("audioSel") ?? -1
            subs = r.arr("subs").compactMap { t in t.int("i").map { Track(id: $0, label: t.str("l") ?? "ترجمة \($0)") } }
            subSel = r.int("subSel") ?? -1
            subDelayMs = r.int("subDelay") ?? 0
            speed = Double(r.str("speed") ?? "") ?? 1
            hasNext = r["next"] as? Bool ?? false
        }
    }
}

/// «التحكم عن بعد»: speaks the same protocol as the tablet's «ريموت موج» — TCP 47850 with a
/// 4-digit code («<code>|<json>» per line, answered «ok|<state>» or «denied»), discovery on UDP 47851
/// («MAWJ?» → «MAWJ!|name|port») and «PAIR|<name>» to make the screen show its code.
@MainActor
@Observable
final class MawjRemote {
    static let shared = MawjRemote()
    nonisolated static var port: Int { RemoteWire.port }
    nonisolated static var discoveryPort: UInt16 { RemoteWire.discovery }

    private(set) var found: [RemoteDevice] = []
    private(set) var scanning = false
    private(set) var paired: RemoteDevice?
    private(set) var state: RemoteState?
    private(set) var reachable = false
    @ObservationIgnored private var code: String

    private init() {
        code = UserDefaults.standard.string(forKey: "remote.code") ?? ""
        if let data = UserDefaults.standard.data(forKey: "remote.device") {
            paired = try? JSONDecoder().decode(RemoteDevice.self, from: data)
        }
    }

    // MARK: finding screens

    func scan() async {
        guard !scanning else { return }
        scanning = true
        defer { scanning = false }
        var all: [String: RemoteDevice] = [:]
        for d in await Self.broadcastDiscover(timeout: 2.0) { all[d.host] = d }
        // Broadcast needs an entitlement a sideloaded build may lack, so the local subnet is also swept.
        if all.isEmpty {
            for d in await Self.sweep() { all[d.host] = d }
        }
        found = all.values.sorted { $0.host < $1.host }
    }

    /// Adds a screen by its address (when it does not show up by itself).
    func manual(_ host: String) async -> RemoteDevice? {
        let h = host.trimmingCharacters(in: .whitespaces)
        guard !h.isEmpty else { return nil }
        guard let reply = await Self.exchange(host: h, port: Self.port, line: "0000|{\"t\":\"hello\"}", timeout: 3),
              reply.hasPrefix("ok") || reply.hasPrefix("denied") else { return nil }
        let d = RemoteDevice(name: "موج · الشاشة", host: h, port: Self.port)
        if !found.contains(d) { found.append(d) }
        return d
    }

    // MARK: pairing

    /// Asks the screen to show its code by itself.
    func askCode(_ d: RemoteDevice) async -> Bool {
        let name = UIDevice.current.name.replacingOccurrences(of: "|", with: " ")
        return await Self.exchange(host: d.host, port: d.port, line: "PAIR|\(name.prefix(40))", timeout: 3) == "pair"
    }

    /// Checks the code; on success the screen is kept for next time.
    func confirm(_ d: RemoteDevice, code c: String) async -> Bool {
        let digits = c.filter(\.isNumber)
        guard digits.count == 4,
              let reply = await Self.exchange(host: d.host, port: d.port, line: "\(digits)|{\"t\":\"ping\"}", timeout: 3),
              reply.hasPrefix("ok") else { return false }
        code = digits
        paired = d
        UserDefaults.standard.set(digits, forKey: "remote.code")
        if let data = try? JSONEncoder().encode(d) { UserDefaults.standard.set(data, forKey: "remote.device") }
        read(reply)
        return true
    }

    func forget() {
        paired = nil; state = nil; code = ""; reachable = false
        UserDefaults.standard.removeObject(forKey: "remote.code")
        UserDefaults.standard.removeObject(forKey: "remote.device")
    }

    // MARK: commands

    @discardableResult
    func send(_ payload: [String: Any]) async -> Bool {
        guard let d = paired, let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else { return false }
        let reply = await Self.exchange(host: d.host, port: d.port, line: "\(code)|\(text.replacingOccurrences(of: "\n", with: " "))", timeout: 3)
        reachable = reply?.hasPrefix("ok") == true
        if let reply { read(reply) }
        return reachable
    }

    func refresh() async { await send(["t": "ping"]) }

    private func read(_ reply: String) {
        guard reply.hasPrefix("ok|"), let data = String(reply.dropFirst(3)).data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? JSON else { return }
        state = RemoteState(json: o)
    }

    func key(_ k: String) async { await send(["t": "key", "k": k]) }

    /// Play/pause: the tablet understands «pp»; the TV app answers to its OK key, so that is
    /// pressed when the first did not change anything.
    func playPause() async {
        let before = state?.playing
        await send(["t": "pp"])
        try? await Task.sleep(for: .milliseconds(700))
        await refresh()
        if let before, state?.playing == before { await key("ok") }
    }

    func seek(by deltaMs: Int64) async {
        guard let s = state else { return }
        let target = max(0, min(s.durMs > 0 ? s.durMs : Int64.max, s.posMs + deltaMs))
        await send(["t": "seekTo", "ms": target])
    }

    func seek(to ms: Int64) async { await send(["t": "seekTo", "ms": max(0, ms)]) }

    func volume(_ op: String, _ value: Int = 0) async { await send(["t": "vol", "op": op, "v": value]) }

    /// «تشغيل على الشاشة».
    func play(meta: MetaPreview, episode: Episode?, videoId: String, stream: Stream, positionMs: Int64) async -> Bool {
        var o: [String: Any] = [
            "t": "play", "url": stream.url, "metaId": meta.id, "metaType": meta.isSeries ? "series" : "movie",
            "title": meta.name, "videoId": videoId, "headers": stream.headers, "provider": stream.addonName,
            "streamTitle": stream.name, "streamSubtitle": stream.title, "pos": max(0, positionMs), "subs": [[String: Any]](),
        ]
        if let v = meta.poster { o["poster"] = v }
        if let v = meta.background { o["background"] = v }
        if let v = meta.logo { o["logo"] = v }
        if let b = stream.bingeGroup { o["binge"] = b }
        if let f = stream.file { o["file"] = f }
        if let e = episode {
            o["season"] = e.season; o["episode"] = e.number; o["episodeTitle"] = e.title
            if let t = e.thumbnail { o["episodeThumb"] = t }
        }
        return await send(o)
    }

    // MARK: network

    /// One line out, one line back, then the connection closes (the protocol's own shape).
    nonisolated static func exchange(host: String, port: Int, line: String, timeout: Double) async -> String? {
        await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            guard let p = NWEndpoint.Port(rawValue: UInt16(port)) else { cont.resume(returning: nil); return }
            let tcp = NWProtocolTCP.Options()
            tcp.connectionTimeout = Int(ceil(timeout))
            let conn = NWConnection(host: NWEndpoint.Host(host), port: p, using: NWParameters(tls: nil, tcp: tcp))
            let box = ReplyBox(cont, conn)
            let queue = DispatchQueue(label: "mawj.remote.\(host)")
            conn.stateUpdateHandler = { st in
                switch st {
                case .ready:
                    conn.send(content: (line + "\n").data(using: .utf8), completion: .contentProcessed { err in
                        if err != nil { box.finish(nil); return }
                        box.receive()
                    })
                case .failed, .cancelled: box.finish(nil)
                case .waiting: box.finish(nil)
                default: break
                }
            }
            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) { box.finish(box.text) }
        }
    }

    /// «MAWJ?» broadcast on UDP 47851; every screen answers «MAWJ!|name|port».
    nonisolated static func broadcastDiscover(timeout: Double) async -> [RemoteDevice] {
        await Task.detached { () -> [RemoteDevice] in
            let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else { return [] }
            defer { close(fd) }
            var on: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))
            var tv = timeval(tv_sec: 0, tv_usec: 300_000)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
            var addr = sockaddr_in()
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = RemoteWire.discovery.bigEndian
            addr.sin_addr.s_addr = 0xFFFF_FFFF
            let ask = Array("MAWJ?".utf8)
            var found: [String: RemoteDevice] = [:]
            let end = Date().addingTimeInterval(timeout)
            var lastSend = Date.distantPast
            var buf = [UInt8](repeating: 0, count: 256)
            while Date() < end {
                if Date().timeIntervalSince(lastSend) > 0.7 {
                    _ = withUnsafePointer(to: &addr) { ptr in
                        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, ask, ask.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
                    }
                    lastSend = Date()
                }
                var from = sockaddr_in()
                var len = socklen_t(MemoryLayout<sockaddr_in>.size)
                let n = withUnsafeMutablePointer(to: &from) { ptr in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buf, buf.count, 0, $0, &len) }
                }
                guard n > 0 else { continue }
                let parts = String(decoding: buf[0..<n], as: UTF8.self).split(separator: "|").map(String.init)
                guard parts.count == 3, parts[0] == "MAWJ!" else { continue }
                var a = from.sin_addr
                var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                inet_ntop(AF_INET, &a, &text, socklen_t(INET_ADDRSTRLEN))
                let host = String(cString: text)
                found[host] = RemoteDevice(name: parts[1], host: host, port: Int(parts[2]) ?? RemoteWire.port)
            }
            return Array(found.values)
        }.value
    }

    /// The phone's own Wi-Fi address (en0), as four numbers.
    nonisolated static func localIPv4() -> [UInt8]? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var result: [UInt8]?
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = p.pointee
            guard let sa = i.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET), String(cString: i.ifa_name) == "en0" else { continue }
            let a = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            let v = UInt32(bigEndian: a)
            result = [UInt8(v >> 24 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)]
        }
        return result
    }

    /// Tries port 47850 on every address of the local /24, a few dozen at a time.
    nonisolated static func sweep() async -> [RemoteDevice] {
        guard let ip = localIPv4() else { return [] }
        let prefix = "\(ip[0]).\(ip[1]).\(ip[2])."
        let hosts = (1...254).filter { UInt8($0) != ip[3] }.map { prefix + String($0) }
        var found: [RemoteDevice] = []
        for chunk in stride(from: 0, to: hosts.count, by: 48).map({ Array(hosts[$0..<min($0 + 48, hosts.count)]) }) {
            await withTaskGroup(of: RemoteDevice?.self) { g in
                for h in chunk {
                    g.addTask {
                        let r = await MawjRemote.exchange(host: h, port: RemoteWire.port, line: "0000|{\"t\":\"hello\"}", timeout: 1.2)
                        return (r?.hasPrefix("ok") == true || r?.hasPrefix("denied") == true) ? RemoteDevice(name: "موج · الشاشة", host: h, port: RemoteWire.port) : nil
                    }
                }
                for await d in g { if let d { found.append(d) } }
            }
        }
        return found
    }
}

enum RemoteWire {
    static let port = 47850
    static let discovery: UInt16 = 47851
}

/// Collects the reply line and resumes the waiting call exactly once.
private final class ReplyBox: @unchecked Sendable {
    private let lock = NSLock()
    private var cont: CheckedContinuation<String?, Never>?
    private let conn: NWConnection
    private var buffer = Data()

    init(_ c: CheckedContinuation<String?, Never>, _ conn: NWConnection) { cont = c; self.conn = conn }

    var text: String? {
        lock.lock(); defer { lock.unlock() }
        guard !buffer.isEmpty else { return nil }
        return String(decoding: buffer, as: UTF8.self).components(separatedBy: "\n").first
    }

    func receive() {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, done, err in
            guard let self else { return }
            if let data {
                self.lock.lock(); self.buffer.append(data); let hasLine = self.buffer.contains(0x0A); self.lock.unlock()
                if hasLine { self.finish(self.text); return }
            }
            if done || err != nil { self.finish(self.text); return }
            self.receive()
        }
    }

    func finish(_ value: String?) {
        lock.lock()
        let c = cont
        cont = nil
        lock.unlock()
        guard let c else { return }
        conn.cancel()
        c.resume(returning: value)
    }
}
