import Combine
import Foundation
import OSLog
import UIKit

// Small Swift stand-ins for the pieces the ported player used to get from the Kotlin app.

/// Remote commands (lock screen, Control Center, headphones) go through this first; returning true
/// means the app handled it itself (so progress saving runs the same way as a tap in the player).
protocol PlayerSystemControlHandler: AnyObject {
    func handleSetPlaying(playing: Bool) -> Bool
    func handleSeekTo(positionMs: Int64) -> Bool
    func handleSeekBy(offsetMs: Int64) -> Bool
}

/// The player's log: written to the system log (and the last lines kept for «متقدم»).
final class InAppLogBridge {
    static let shared = InAppLogBridge()
    private let log = Logger(subsystem: "com.mawj.swift", category: "player")
    private let lock = NSLock()
    private(set) var recent: [String] = []

    private func keep(_ line: String) {
        lock.lock()
        recent.append(line)
        if recent.count > 300 { recent.removeFirst(recent.count - 300) }
        lock.unlock()
    }

    func info(tag: String, message: String) { log.info("[\(tag, privacy: .public)] \(message, privacy: .public)"); keep("I \(tag): \(message)") }
    func warn(tag: String, message: String) { log.warning("[\(tag, privacy: .public)] \(message, privacy: .public)"); keep("W \(tag): \(message)") }
    func error(tag: String, message: String) { log.error("[\(tag, privacy: .public)] \(message, privacy: .public)"); keep("E \(tag): \(message)") }
    func mpv(platform: String, prefix: String, level: String, message: String) {
        log.debug("[mpv/\(prefix, privacy: .public)] \(message, privacy: .public)")
        if level == "error" || level == "fatal" || level == "warn" { keep("mpv \(level) \(prefix): \(message)") }
    }
}

let nuvioPlayerImmersiveSystemUIVisibilityDidChange = Notification.Name("MawjPlayerImmersiveSystemUIVisibilityDidChange")
let nuvioPlayerImmersiveSystemUIVisibleKey = "isVisible"

/// Hides the status bar and home indicator while the player is on screen.
@MainActor
final class SystemUI: ObservableObject {
    static let shared = SystemUI()
    private init() {}

    private(set) weak var activePlayer: UIViewController?
    @Published private(set) var isPlayerImmersive = false
    @Published private(set) var pictureInPictureMessage: String?

    func playerDidBecomeVisible(_ player: UIViewController) {
        guard activePlayer !== player else { return }
        activePlayer = player
        pictureInPictureMessage = nil
        isPlayerImmersive = true
        refresh()
    }

    func playerDidBecomeHidden(_ player: UIViewController) {
        guard activePlayer === player || activePlayer == nil else { return }
        activePlayer = nil
        isPlayerImmersive = false
        pictureInPictureMessage = nil
        refresh()
    }

    func setPictureInPicturePlaceholder(_ player: UIViewController, visible: Bool) {
        guard activePlayer === player else { return }
        pictureInPictureMessage = visible ? "يُعرض الفيديو في النافذة الصغيرة" : nil
    }

    func refresh() {
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for window in ws.windows {
                guard let root = window.rootViewController else { continue }
                mark(root)
            }
        }
    }

    private func mark(_ c: UIViewController) {
        c.setNeedsUpdateOfHomeIndicatorAutoHidden()
        c.setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        c.setNeedsStatusBarAppearanceUpdate()
        c.children.forEach(mark)
        if let presented = c.presentedViewController { mark(presented) }
    }
}

/// The Kotlin app could "park" the player to browse while picture in picture plays. The Swift app
/// keeps picture in picture with the player open for now, so nothing is ever parked.
@MainActor
final class PlayerPictureInPictureParking {
    static let shared = PlayerPictureInPictureParking()
    private init() {}

    var hasParkedPlayer: Bool { false }
    func isParked(player: MPVPlayerViewController) -> Bool { false }
    @discardableResult func park(player: MPVPlayerViewController) -> Bool { false }
    func restore(player: MPVPlayerViewController, completion: @escaping (Bool) -> Void) -> Bool { false }
    func closeParked() {}
}
