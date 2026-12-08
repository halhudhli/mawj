import AVFoundation

/// «أصوات التنقل» and «بحر هادئ في الخلفية» (the tablet's CC0 sea recordings, see SOUNDS-CREDITS.md):
/// a short wave when a page opens, the water pulling back on the way back, a glint when something is
/// added; and a faint sea on the home page that stops while something plays.
@MainActor
enum MawjSounds {
    enum Cue: String { case open = "mawj_ui_open", back = "mawj_ui_back", success = "mawj_ui_success", error = "mawj_ui_error" }

    private static var players: [Cue: AVAudioPlayer] = [:]
    private static var sea: AVAudioPlayer?
    nonisolated(unsafe) static var uiOn = false
    nonisolated(unsafe) static var seaOn = false
    /// «مستوى الأصوات» (0…1), the tablet's mawjSoundVolume.
    nonisolated(unsafe) static var volume: Float = (UserDefaults.standard.object(forKey: "sounds.volume") as? Float) ?? 0.7 {
        didSet { players.values.forEach { $0.volume = 0.5 * volume }; sea?.volume = 0.25 * volume }
    }
    private static var opening: AVAudioPlayer?

    /// «صوت الافتتاح»: the sea when Mawj opens.
    static func playOpening() {
        guard let u = Bundle.main.url(forResource: "mawj_opening", withExtension: "m4a") else { return }
        opening = try? AVAudioPlayer(contentsOf: u)
        opening?.volume = 0.6 * volume
        opening?.play()
    }

    static func play(_ cue: Cue) {
        guard uiOn else { return }
        if players[cue] == nil, let u = Bundle.main.url(forResource: cue.rawValue, withExtension: "m4a") {
            players[cue] = try? AVAudioPlayer(contentsOf: u)
            players[cue]?.volume = 0.5 * volume
        }
        players[cue]?.currentTime = 0
        players[cue]?.play()
    }

    static func ambient(_ on: Bool) {
        guard on && seaOn else { sea?.pause(); return }
        if sea == nil, let u = Bundle.main.url(forResource: "mawj_ambient_sea", withExtension: "m4a") {
            sea = try? AVAudioPlayer(contentsOf: u)
            sea?.numberOfLoops = -1
            sea?.volume = 0.25 * volume
        }
        if sea?.isPlaying == false { sea?.play() }
    }
}
