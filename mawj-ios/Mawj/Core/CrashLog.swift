import Darwin
import Foundation
import MetricKit

/// «قارئ الأعطال»: keeps the last ten crash reports quietly, to read and copy later from
/// Settings → متقدم. Two sources: a signal/exception handler that writes a raw backtrace to a
/// file at the moment of the crash, and MetricKit's crash diagnostics delivered on a later launch.
final class CrashLog: NSObject, MXMetricManagerSubscriber {
    static let shared = CrashLog()

    struct Entry: Codable, Identifiable, Hashable {
        var id: Double { at.timeIntervalSince1970 }
        let at: Date
        let title: String
        let body: String
    }

    private let key = "crash_log_v1"
    private var pendingPath: String {
        (NSSearchPathForDirectoriesInDomains(.applicationSupportDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory())
            + "/crash_pending.log"
    }

    private(set) var entries: [Entry] = []

    func start(enabled: Bool) {
        entries = load()
        collectPending()
        guard enabled else { return }
        installHandlers()
        MXMetricManager.shared.add(self)
    }

    func clear() {
        entries = []
        UserDefaults.standard.removeObject(forKey: key)
    }

    // MARK: storage

    private func load() -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    private func add(_ e: Entry) {
        entries.insert(e, at: 0)
        if entries.count > 10 { entries.removeLast(entries.count - 10) }
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: key) }
    }

    private func collectPending() {
        guard let text = try? String(contentsOfFile: pendingPath, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let first = text.split(separator: "\n").first.map(String.init) ?? "عطل"
        let attrs = try? FileManager.default.attributesOfItem(atPath: pendingPath)
        let at = attrs?[.modificationDate] as? Date ?? Date()
        add(Entry(at: at, title: first, body: text))
        try? FileManager.default.removeItem(atPath: pendingPath)
    }

    // MARK: handlers

    private func installHandlers() {
        try? FileManager.default.createDirectory(atPath: (pendingPath as NSString).deletingLastPathComponent,
                                                 withIntermediateDirectories: true)
        crashFilePath = strdup(pendingPath)
        NSSetUncaughtExceptionHandler { exception in
            let text = "Exception: \(exception.name.rawValue)\n\(exception.reason ?? "")\n"
                + exception.callStackSymbols.joined(separator: "\n")
            try? text.write(toFile: CrashLog.shared.pendingPath, atomically: true, encoding: .utf8)
        }
        for sig in [SIGSEGV, SIGABRT, SIGBUS, SIGILL, SIGFPE, SIGTRAP] {
            signal(sig, crashSignalHandler)
        }
    }

    // MARK: MetricKit

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for p in payloads {
            for crash in p.crashDiagnostics ?? [] {
                let sig = crash.signal.map { "signal \($0)" } ?? ""
                let ex = crash.exceptionType.map { "exception \($0)" } ?? ""
                let title = ["تقرير عطل (MetricKit)", sig, ex].filter { !$0.isEmpty }.joined(separator: " · ")
                let body = String(data: crash.jsonRepresentation(), encoding: .utf8) ?? ""
                DispatchQueue.main.async { self.add(Entry(at: p.timeStampEnd, title: title, body: body)) }
            }
        }
    }
}

private var crashFilePath: UnsafeMutablePointer<CChar>? = nil

/// Runs at the moment of a crash: writes the signal and a raw backtrace with low-level calls only.
private func crashSignalHandler(_ sig: Int32) {
    guard let path = crashFilePath else { return }
    let fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
    if fd >= 0 {
        var header = "Signal \(sig)\n"
        header.withUTF8 { buf in _ = write(fd, buf.baseAddress, buf.count) }
        var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 64)
        let n = backtrace(&frames, 64)
        backtrace_symbols_fd(&frames, n, fd)
        close(fd)
    }
    signal(sig, SIG_DFL)
    raise(sig)
}
