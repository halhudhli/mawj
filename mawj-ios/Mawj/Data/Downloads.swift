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

    enum State: String, Codable { case waiting, running, paused, done, failed }

    var fraction: Double { total > 0 ? min(1, Double(received) / Double(total)) : 0 }
    var title: String { episode.map { "\(meta.name) · \($0.code)" } ?? meta.name }
}

/// التحميلات: films and episodes saved from direct links, in the background. They carry on when the
/// app is left, stop if it is swiped away (Apple's rule) and resume on return. Saved files also
/// show in the Files app (On My iPhone → Mawj → Downloads).
@MainActor
@Observable
final class Downloads {
    static let shared = Downloads()

    private(set) var items: [DownloadItem] = []
    @ObservationIgnored private let worker = DownloadWorker()
    @ObservationIgnored private var resumeData: [String: Data] = [:]
    @ObservationIgnored var backgroundDone: (() -> Void)?

    static var folder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let f = docs.appendingPathComponent("Downloads", isDirectory: true)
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
        worker.start(req, id: videoId)
    }

    func pause(_ id: String) {
        worker.pause(id) { [weak self] data in
            Task { @MainActor in
                guard let self else { return }
                if let data { self.resumeData[id] = data }
                self.update(id) { $0.state = .paused }
            }
        }
    }

    func resume(_ id: String) {
        if let data = resumeData[id] {
            resumeData[id] = nil
            update(id) { $0.state = .running }
            worker.resume(data, id: id)
        } else {
            update(id) { $0.state = .failed }
        }
    }

    func remove(_ id: String) {
        worker.cancel(id)
        if let i = item(id) { try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(i.fileName)) }
        items.removeAll { $0.id == id }
        persist()
    }

    // Called by the worker.

    func update(_ id: String, _ change: (inout DownloadItem) -> Void) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[i])
        if items[i].state != .running || Int.random(in: 0..<20) == 0 { persist() }
    }

    func finished(_ id: String, temp: URL) {
        guard let i = items.first(where: { $0.id == id }) else { return }
        let dest = Self.folder.appendingPathComponent(i.fileName)
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.moveItem(at: temp, to: dest)
            update(id) { $0.state = .done; if $0.total == 0 { $0.total = $0.received } }
        } catch {
            update(id) { $0.state = .failed }
        }
        persist()
    }

    func failed(_ id: String, resume: Data?) {
        if let resume { resumeData[id] = resume; update(id) { $0.state = .paused } } else { update(id) { $0.state = .failed } }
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
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()
    private var tasks: [String: URLSessionDownloadTask] = [:]
    private let lock = NSLock()

    func restore() {
        session.getAllTasks { all in
            for t in all.compactMap({ $0 as? URLSessionDownloadTask }) {
                guard let id = t.taskDescription else { continue }
                self.lock.lock(); self.tasks[id] = t; self.lock.unlock()
                Task { @MainActor in self.owner?.update(id) { $0.state = .running } }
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
        Task { @MainActor in
            self.owner?.update(id) {
                $0.received = totalBytesWritten
                if totalBytesExpectedToWrite > 0 { $0.total = totalBytesExpectedToWrite }
                $0.state = .running
            }
        }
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
