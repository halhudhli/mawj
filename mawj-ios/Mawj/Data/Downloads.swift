import Foundation
import Observation

/// One saved film or episode.
struct DownloadItem: Codable, Identifiable, Hashable {
    let id: String // the video id
    let meta: MetaPreview
    let episode: Episode?
    let sourceName: String
    var fileName: String
    var state: State
    var received: Int64 = 0
    var total: Int64 = 0
    var addedAt: Date = Date()
    /// «تحميل متعدد الاتصالات»: the number of parts downloaded side by side (nil: one).
    var parts: Int?

    enum State: String, Codable { case waiting, running, paused, done, failed }

    var fraction: Double { total > 0 ? min(1, Double(received) / Double(total)) : 0 }
    var title: String { episode.map { "\(meta.name) · \($0.code)" } ?? meta.name }
}

/// التحميلات: films and episodes saved from direct links, in the background. They carry on when the
/// app is left, stop if it is swiped away (Apple's rule) and resume on return. Saved files also
/// show in the Files app (On My iPhone → Mawj → Downloads). A large file whose server allows ranges
/// is split into 8 parts downloaded together («تحميل متعدد الاتصالات»), then joined.
@MainActor
@Observable
final class Downloads {
    static let shared = Downloads()

    private(set) var items: [DownloadItem] = []
    @ObservationIgnored private let worker = DownloadWorker()
    @ObservationIgnored private var resumeData: [String: Data] = [:]
    @ObservationIgnored private var partBytes: [String: [Int: Int64]] = [:]
    @ObservationIgnored private var requests: [String: URLRequest] = [:]
    @ObservationIgnored var backgroundDone: (() -> Void)?
    /// Read by `start` (the store's switch is passed in by the app).
    @ObservationIgnored var multiConnection = true

    static let partCount = 8

    static var folder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let f = docs.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }

    static var partsFolder: URL {
        let f = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DownloadParts", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: "downloads"), let list = try? JSONDecoder().decode([DownloadItem].self, from: data) {
            items = list.map { var i = $0; if i.state == .running || i.state == .waiting { i.state = .paused }; return i }
        }
        worker.owner = self
        worker.restore()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: "downloads") }
    }

    func item(_ videoId: String) -> DownloadItem? { items.first { $0.id == videoId } }

    /// The saved file for a video, when it is complete.
    func file(for videoId: String) -> URL? {
        guard let i = item(videoId), i.state == .done else { return nil }
        let u = Self.folder.appendingPathComponent(i.fileName)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    func start(meta: MetaPreview, episode: Episode?, stream: Stream) {
        let videoId = episode?.id ?? meta.id
        guard let url = URL(string: stream.url), url.scheme?.hasPrefix("http") == true else { return }
        let ext = (stream.file as NSString?)?.pathExtension.lowercased()
        let safeExt = ["mkv", "mp4", "m4v", "avi", "ts", "mov"].contains(ext ?? "") ? ext! : "mkv"
        let base = (episode.map { "\(meta.name) S\(String(format: "%02d", $0.season))E\(String(format: "%02d", $0.number))" } ?? meta.name)
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: " ")
        items.removeAll { $0.id == videoId }
        items.insert(DownloadItem(id: videoId, meta: meta, episode: episode, sourceName: stream.addonName, fileName: "\(base).\(safeExt)", state: .running), at: 0)
        persist()
        var req = URLRequest(url: url)
        stream.headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        requests[videoId] = req
        Task {
            if multiConnection, let total = await Self.rangeLength(req), total > 40_000_000 {
                update(videoId) { $0.parts = Self.partCount; $0.total = total }
                partBytes[videoId] = [:]
                let size = total / Int64(Self.partCount)
                for k in 0..<Self.partCount {
                    let from = Int64(k) * size
                    let to = k == Self.partCount - 1 ? total - 1 : from + size - 1
                    var r = req
                    r.setValue("bytes=\(from)-\(to)", forHTTPHeaderField: "Range")
                    worker.start(r, id: "\(videoId)#\(k)")
                }
            } else {
                worker.start(req, id: videoId)
            }
        }
    }

    /// The file size when the server allows ranges (checked with a one-byte request).
    private static func rangeLength(_ req: URLRequest) async -> Int64? {
        var r = req
        r.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        r.timeoutInterval = 15
        guard let result = try? await Http.session.data(for: r), let http = result.1 as? HTTPURLResponse, http.statusCode == 206,
              let range = http.value(forHTTPHeaderField: "Content-Range"), let total = Int64(range.split(separator: "/").last ?? "") else { return nil }
        return total
    }

    private func taskIds(_ id: String) -> [String] {
        guard let n = item(id)?.parts else { return [id] }
        return (0..<n).map { "\(id)#\($0)" }
    }

    func pause(_ id: String) {
        for t in taskIds(id) {
            if FileManager.default.fileExists(atPath: Self.partFile(t).path) { continue }
            worker.pause(t) { [weak self] data in
                Task { @MainActor in
                    guard let self else { return }
                    if let data { self.resumeData[t] = data }
                    self.update(id) { $0.state = .paused }
                }
            }
        }
    }

    func resume(_ id: String) {
        var any = false
        for (k, t) in taskIds(id).enumerated() {
            if FileManager.default.fileExists(atPath: Self.partFile(t).path) { continue }
            if let data = resumeData[t] {
                resumeData[t] = nil
                worker.resume(data, id: t)
                any = true
            } else if let req = requests[id], let n = item(id)?.parts, let total = item(id).map(\.total), total > 0 {
                // A part with nothing to resume from starts again.
                let size = total / Int64(n)
                let from = Int64(k) * size
                let to = k == n - 1 ? total - 1 : from + size - 1
                var r = req
                r.setValue("bytes=\(from)-\(to)", forHTTPHeaderField: "Range")
                worker.start(r, id: t)
                any = true
            }
        }
        update(id) { $0.state = any ? .running : .failed }
    }

    func remove(_ id: String) {
        for t in taskIds(id) {
            worker.cancel(t)
            try? FileManager.default.removeItem(at: Self.partFile(t))
        }
        if let i = item(id) { try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(i.fileName)) }
        items.removeAll { $0.id == id }
        partBytes[id] = nil
        persist()
    }

    // Called by the worker (a task id is the video id, or "videoId#part").

    private func split(_ task: String) -> (String, Int?) {
        let bits = task.split(separator: "#")
        return bits.count == 2 ? (String(bits[0]), Int(bits[1])) : (task, nil)
    }

    static func partFile(_ task: String) -> URL {
        partsFolder.appendingPathComponent(task.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_"))
    }

    func progress(_ task: String, written: Int64, expected: Int64) {
        let (id, part) = split(task)
        if let part {
            partBytes[id, default: [:]][part] = written
            let sum = partBytes[id]?.values.reduce(0, +) ?? 0
            update(id) { $0.received = sum; $0.state = .running }
        } else {
            update(id) {
                $0.received = written
                if expected > 0 { $0.total = expected }
                $0.state = .running
            }
        }
    }

    func update(_ id: String, _ change: (inout DownloadItem) -> Void) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[i])
        if items[i].state != .running || Int.random(in: 0..<20) == 0 { persist() }
    }

    func finished(_ task: String, temp: URL) {
        let (id, part) = split(task)
        guard let i = items.first(where: { $0.id == id }) else { return }
        let dest = Self.folder.appendingPathComponent(i.fileName)
        if part != nil {
            let pf = Self.partFile(task)
            try? FileManager.default.removeItem(at: pf)
            try? FileManager.default.moveItem(at: temp, to: pf)
            let all = taskIds(id)
            guard all.allSatisfy({ FileManager.default.fileExists(atPath: Self.partFile($0).path) }) else { return }
            // Every part is in: they are joined in order into the final file.
            let files = all.map { Self.partFile($0) }
            Task.detached(priority: .utility) {
                let ok = Downloads.join(files, into: dest)
                await MainActor.run {
                    self.update(id) { $0.state = ok ? .done : .failed; if ok { $0.received = $0.total } }
                    self.persist()
                }
            }
            return
        }
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.moveItem(at: temp, to: dest)
            update(id) { $0.state = .done; if $0.total == 0 { $0.total = $0.received } }
        } catch {
            update(id) { $0.state = .failed }
        }
        persist()
    }

    nonisolated static func join(_ parts: [URL], into dest: URL) -> Bool {
        try? FileManager.default.removeItem(at: dest)
        guard FileManager.default.createFile(atPath: dest.path, contents: nil), let out = try? FileHandle(forWritingTo: dest) else { return false }
        defer { try? out.close() }
        for p in parts {
            guard let input = try? FileHandle(forReadingFrom: p) else { return false }
            while let chunk = try? input.read(upToCount: 8 << 20), !chunk.isEmpty { out.write(chunk) }
            try? input.close()
            try? FileManager.default.removeItem(at: p)
        }
        return true
    }

    func failed(_ task: String, resume: Data?) {
        let (id, _) = split(task)
        if let resume { resumeData[task] = resume; update(id) { $0.state = .paused } } else { update(id) { $0.state = .failed } }
        persist()
    }
}

/// The background URLSession and its delegate (off the main actor).
final class DownloadWorker: NSObject, URLSessionDownloadDelegate {
    weak var owner: Downloads?
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: "com.mawj.swift.downloads")
        c.sessionSendsLaunchEvents = true
        c.isDiscretionary = false
        c.allowsCellularAccess = true
        c.httpMaximumConnectionsPerHost = 10
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()
    private var tasks: [String: URLSessionDownloadTask] = [:]
    private let lock = NSLock()

    func restore() {
        session.getAllTasks { all in
            for t in all.compactMap({ $0 as? URLSessionDownloadTask }) {
                guard let id = t.taskDescription else { continue }
                self.lock.lock(); self.tasks[id] = t; self.lock.unlock()
                let video = String(id.split(separator: "#").first ?? "")
                Task { @MainActor in self.owner?.update(video) { $0.state = .running } }
            }
        }
    }

    func start(_ req: URLRequest, id: String) {
        let t = session.downloadTask(with: req)
        t.taskDescription = id
        lock.lock(); tasks[id] = t; lock.unlock()
        t.resume()
    }

    func resume(_ data: Data, id: String) {
        let t = session.downloadTask(withResumeData: data)
        t.taskDescription = id
        lock.lock(); tasks[id] = t; lock.unlock()
        t.resume()
    }

    func pause(_ id: String, done: @escaping (Data?) -> Void) {
        lock.lock(); let t = tasks[id]; lock.unlock()
        guard let t else { done(nil); return }
        t.cancel(byProducingResumeData: done)
    }

    func cancel(_ id: String) {
        lock.lock(); let t = tasks.removeValue(forKey: id); lock.unlock()
        t?.cancel()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
        Task { @MainActor in self.owner?.progress(id, written: totalBytesWritten, expected: totalBytesExpectedToWrite) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        if let code = (downloadTask.response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(code) {
            Task { @MainActor in self.owner?.failed(id, resume: nil) }
            return
        }
        // The file must be moved before this returns.
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent("dl-\(UUID().uuidString)")
        try? FileManager.default.moveItem(at: location, to: keep)
        Task { @MainActor in self.owner?.finished(id, temp: keep) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription else { return }
        lock.lock(); tasks[id] = nil; lock.unlock()
        guard let error else { return }
        let resume = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        if (error as NSError).code == NSURLErrorCancelled && resume == nil { return }
        Task { @MainActor in self.owner?.failed(id, resume: resume) }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in
            self.owner?.backgroundDone?()
            self.owner?.backgroundDone = nil
        }
    }
}
