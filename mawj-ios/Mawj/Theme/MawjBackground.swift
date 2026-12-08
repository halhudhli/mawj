import AVFoundation
import SwiftUI
import UIKit

/// What sits behind every page: the world's filmed video (when it has one and «خلفية فيديو» is on),
/// otherwise its drawn scene, under a soft veil so the text stays readable.
/// It rests (pauses and frees the video) while the player or a picture page is open.
struct MawjBackground: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.mawj) private var palette
    var veil: Double = 0.35

    /// The player and the picture pages (a title, a catalog) cover the world, so it rests there.
    private var resting: Bool {
        if model.playing != nil || model.picking != nil { return true }
        // As on the tablet: the sea rests only under pages with their own picture (a title, a
        // company or network); settings and list pages keep it moving.
        switch model.topRoute {
        case .detail?, .studio?, .person?: return true
        default: return false
        }
    }

    var body: some View {
        let world = currentWorld(store)
        ZStack {
            palette.background
            if resting {
                EmptyView()
            } else if store.feature(.worldVideo), let video = world.videoName {
                LoopingVideo(name: video, still: world.stillName)
            } else if store.feature(.mawjWorlds) {
                MawjWorldScene(world: world, moving: !store.feature(.worldStill))
            }
            LinearGradient(stops: [
                .init(color: palette.background.opacity(veil * 0.6), location: 0),
                .init(color: palette.background.opacity(veil * 0.8), location: 0.55),
                .init(color: palette.background.opacity(min(1, veil + 0.25)), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            if store.feature(.filmGrain) && !resting { FilmGrain() }
            if store.feature(.timeTint) { TimeTint() }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// A muted, looping, cropped video (AVQueuePlayer + AVPlayerLooper), with its first frame shown
/// as a still until it draws. It pauses when the app goes to the background.
struct LoopingVideo: UIViewRepresentable {
    let name: String
    let still: String?

    func makeUIView(context: Context) -> LoopingVideoView {
        LoopingVideoView(name: name, still: still)
    }

    func updateUIView(_ uiView: LoopingVideoView, context: Context) {}

    static func dismantleUIView(_ uiView: LoopingVideoView, coordinator: ()) {
        uiView.stop()
    }
}

final class LoopingVideoView: UIView {
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private let stillView = UIImageView()
    private var observers: [NSObjectProtocol] = []
    private var readyObservation: NSKeyValueObservation?

    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    init(name: String, still: String?) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.player = player
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false

        if let still, let url = Bundle.main.url(forResource: still, withExtension: "webp"),
           let image = UIImage(contentsOfFile: url.path) {
            stillView.image = image
        }
        stillView.contentMode = .scaleAspectFill
        stillView.clipsToBounds = true
        stillView.frame = bounds
        stillView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(stillView)

        if let url = Bundle.main.url(forResource: name, withExtension: "mp4") {
            let item = AVPlayerItem(url: url)
            looper = AVPlayerLooper(player: player, templateItem: item)
            readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] layer, _ in
                guard layer.isReadyForDisplay else { return }
                DispatchQueue.main.async {
                    UIView.animate(withDuration: 0.6) { self?.stillView.alpha = 0 }
                }
            }
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            player.play()
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.player.pause()
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.player.play()
        })
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func stop() {
        player.pause()
        player.removeAllItems()
        looper?.disableLooping()
        looper = nil
        readyObservation = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
    }
}
