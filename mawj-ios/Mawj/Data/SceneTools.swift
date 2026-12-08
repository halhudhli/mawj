import CoreImage
import ImageIO
import Photos
import SwiftUI
import UniformTypeIdentifiers

/// A subtitle line saved from the player («العبارات المحفوظة»).
struct SavedQuote: Codable, Identifiable, Hashable {
    var id: String { "\(videoId)|\(ms)" }
    let videoId: String
    let ms: Int64
    let text: String
    let code: String?
}

/// «شارك المشهد»، «مقطع متحرك»، «خلفية من المشهد» and the saved quotes.
@MainActor
enum SceneTools {
    // MARK: quotes

    static func quotes(_ metaId: String) -> [SavedQuote] {
        UserDefaults.standard.data(forKey: "quotes:\(metaId)").flatMap { try? JSONDecoder().decode([SavedQuote].self, from: $0) } ?? []
    }

    static func setQuotes(_ metaId: String, _ list: [SavedQuote]) {
        if list.isEmpty { UserDefaults.standard.removeObject(forKey: "quotes:\(metaId)") }
        else if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: "quotes:\(metaId)") }
    }

    static func addQuote(_ metaId: String, _ q: SavedQuote) {
        var list = quotes(metaId)
        list.removeAll { $0.id == q.id }
        list.append(q)
        setQuotes(metaId, list.sorted { ($0.videoId, $0.ms) < ($1.videoId, $1.ms) })
    }

    /// The subtitle line on screen now (mpv's «sub-text»).
    static func subtitleLine(_ model: PlayerModel) -> String? {
        let t = model.vc.property("sub-text")?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t?.isEmpty ?? true) ? nil : t
    }

    // MARK: cards

    /// The shared scene: the still, the subtitle line under it, and the title.
    static func sceneCard(_ still: UIImage, line: String?, title: String, palette: MawjPalette) -> UIImage? {
        let card = VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottom) {
                Image(uiImage: still).resizable().aspectRatio(contentMode: .fill).frame(width: 1080, height: 608).clipped()
                if let line {
                    Text(line).font(.system(size: 44, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.center)
                        .shadow(color: .black, radius: 4).padding(.horizontal, 60).padding(.bottom, 36)
                }
            }
            HStack {
                Text(title).font(MawjFont.title(44)).foregroundStyle(palette.ink).lineLimit(1)
                Spacer()
                Text("موج").font(MawjFont.logo(48)).foregroundStyle(palette.accent)
            }
            .padding(.horizontal, 48).frame(height: 140)
            .background(palette.background)
        }
        .frame(width: 1080)
        .environment(\.layoutDirection, .rightToLeft)
        let r = ImageRenderer(content: card)
        r.scale = 1
        return r.uiImage
    }

    // MARK: Photos

    static func saveImage(_ img: UIImage) async -> Bool {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized || PHPhotoLibrary.authorizationStatus(for: .addOnly) == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: img) }
            return true
        } catch { return false }
    }

    static func saveGif(_ data: Data) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            return true
        } catch { return false }
    }

    /// «مقطع متحرك»: four seconds of the playing video as a GIF (frames taken while it plays).
    static func recordGif(_ model: PlayerModel, seconds: Double = 4, fps: Double = 5) async -> Data? {
        var frames: [UIImage] = []
        let count = Int(seconds * fps)
        for _ in 0..<count {
            let started = Date()
            if let f = await model.screenshot() { frames.append(downscale(f, width: 480)) }
            let wait = max(0, 1 / fps - Date().timeIntervalSince(started))
            try? await Task.sleep(for: .seconds(wait))
        }
        guard frames.count >= 2 else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.gif.identifier as CFString, frames.count, nil) else { return nil }
        CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let delay = seconds / Double(frames.count)
        for f in frames {
            if let cg = f.cgImage {
                CGImageDestinationAddImage(dest, cg, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
            }
        }
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }

    private static func downscale(_ img: UIImage, width: CGFloat) -> UIImage {
        let scale = width / max(img.size.width, 1)
        let size = CGSize(width: width, height: img.size.height * scale)
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
    }
}

/// «العبارات المحفوظة» on the title page: each line with its episode and time, shareable as a card.
struct SavedQuotesSection: View {
    let meta: MetaPreview
    @Environment(\.mawj) private var p
    @State private var list: [SavedQuote] = []
    @State private var card: SharedImage?

    var body: some View {
        Group {
            if !list.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "العبارات المحفوظة")
                    ForEach(list) { q in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "quote.opening").foregroundStyle(p.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(q.text).font(MawjFont.body(15)).foregroundStyle(p.ink)
                                Text([q.code, Self.time(q.ms)].compactMap { $0 }.joined(separator: " · ")).font(MawjFont.body(11)).foregroundStyle(p.muted)
                            }
                            Spacer()
                            Button { share(q) } label: { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
                                .foregroundStyle(p.muted).accessibilityLabel("مشاركة العبارة")
                        }
                        .contextMenu {
                            Button("حذف", systemImage: "trash", role: .destructive) {
                                list.removeAll { $0.id == q.id }
                                SceneTools.setQuotes(meta.id, list)
                            }
                        }
                    }
                }
            }
        }
        .onAppear { list = SceneTools.quotes(meta.id) }
        .sheet(item: $card) { ShareSheet(items: [$0.image]) }
    }

    static func time(_ ms: Int64) -> String {
        let s = Int(ms / 1000)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    private func share(_ q: SavedQuote) {
        let v = VStack(alignment: .leading, spacing: 30) {
            Image(systemName: "quote.opening").font(.system(size: 60)).foregroundStyle(p.accent)
            Text(q.text).font(MawjFont.title(54)).foregroundStyle(p.ink)
            Text("— \(meta.name)\(q.code.map { " · \($0)" } ?? "")").font(MawjFont.body(30)).foregroundStyle(p.muted)
            Text("موج").font(MawjFont.logo(44)).foregroundStyle(p.accent)
        }
        .padding(80).frame(width: 1080, alignment: .leading).background(p.background)
        .environment(\.layoutDirection, .rightToLeft)
        let r = ImageRenderer(content: v)
        r.scale = 1
        if let img = r.uiImage { card = SharedImage(image: img) }
    }
}


extension SceneTools {
    /// The average colour of a still («إضاءة حول الفيديو»).
    static func averageColor(_ img: UIImage) -> Color? {
        guard let ci = CIImage(image: img) else { return nil }
        let f = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)])
        guard let out = f?.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        return Color(red: Double(px[0]) / 255, green: Double(px[1]) / 255, blue: Double(px[2]) / 255)
    }
}

/// «شاشة التوقف»: after a few idle minutes, the backdrops of the saved titles drift slowly under the
/// clock; any touch brings the app back.
struct MawjScreensaver: View {
    let items: [MetaPreview]
    let dismiss: () -> Void
    @Environment(\.mawj) private var p
    @State private var index = 0
    @State private var zoom = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.ignoresSafeArea()
            if !items.isEmpty {
                RemoteImage(url: items[index % items.count].background ?? items[index % items.count].poster)
                    .scaleEffect(zoom ? 1.15 : 1)
                    .ignoresSafeArea()
                    .id(index)
                    .transition(.opacity)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 6) {
                TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    Text(ctx.date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "ar"))))
                        .font(MawjFont.title(64)).foregroundStyle(.white)
                }
                if !items.isEmpty { Text(items[index % items.count].name).font(MawjFont.body(18)).foregroundStyle(.white.opacity(0.8)) }
                Text("موج").font(MawjFont.logo(30)).foregroundStyle(p.accent)
            }
            .padding(40)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: dismiss)
        .task {
            while !Task.isCancelled {
                zoom = false
                withAnimation(.linear(duration: 12)) { zoom = true }
                try? await Task.sleep(for: .seconds(12))
                withAnimation(.easeInOut(duration: 1.2)) { index += 1 }
            }
        }
    }
}
