import AVFoundation
import SwiftUI
import UIKit

/// «بكرة الفيلم»: pictures of the moment under the finger while scrubbing. mpv has no second decoder here,
/// so the frames come from AVFoundation when it can open the stream (MP4, MOV, HLS); other containers
/// still get the time bubble, the 10-second ticks and fine scrubbing.
@MainActor
final class FilmReelThumbs {
    private var generator: AVAssetImageGenerator?
    private var cache: [Int: UIImage] = [:]
    private var failed = false
    private var running: Int?

    init(url: String, headers: [String: String]) {
        guard let u = URL(string: url) else { failed = true; return }
        let ext = u.pathExtension.lowercased()
        let web = u.scheme == "http" || u.scheme == "https"
        guard web || u.isFileURL, ["", "mp4", "m4v", "mov", "m3u8"].contains(ext) else { failed = true; return }
        let asset = AVURLAsset(url: u, options: headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let g = AVAssetImageGenerator(asset: asset)
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 320, height: 180)
        g.requestedTimeToleranceBefore = CMTime(seconds: 4, preferredTimescale: 600)
        g.requestedTimeToleranceAfter = CMTime(seconds: 4, preferredTimescale: 600)
        generator = g
    }

    /// The frame near this time (10-second steps), loaded once.
    func frame(atMs ms: Int64) async -> UIImage? {
        let bucket = Int(ms / 10_000)
        if let c = cache[bucket] { return c }
        guard !failed, let g = generator, running != bucket else { return nil }
        running = bucket
        defer { if running == bucket { running = nil } }
        let t = CMTime(seconds: Double(bucket) * 10 + 5, preferredTimescale: 600)
        do {
            let (cg, _) = try await g.image(at: t)
            let img = UIImage(cgImage: cg)
            cache[bucket] = img
            if cache.count > 120 { cache.removeValue(forKey: cache.keys.first ?? 0) }
            return img
        } catch {
            if cache.isEmpty { failed = true }
            return nil
        }
    }
}

/// The bubble above the finger: the frame (when there is one) and the time.
struct FilmReelBubble: View {
    let image: UIImage?
    let time: String
    let fine: String?
    let accent: Color

    var body: some View {
        VStack(spacing: 4) {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: 160, height: 90).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(accent.opacity(0.7), lineWidth: 1.5))
            }
            HStack(spacing: 6) {
                Text(time).font(.system(size: 14, weight: .bold)).monospacedDigit()
                if let fine { Text(fine).font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(.black.opacity(0.6), in: Capsule())
        }
        .allowsHitTesting(false)
    }
}
