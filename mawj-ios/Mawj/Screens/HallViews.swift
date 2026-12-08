import SwiftUI
import WebKit

// MARK: - «يوتيوب» inside Mawj

/// YouTube's own site inside the app. With «حجب إعلانات يوتيوب» the ad requests are blocked by a
/// WebKit content rule list, ad cards are hidden and a playing ad is skipped.
struct YouTubeHallView: View {
    @Environment(Store.self) private var store

    var body: some View {
        YouTubeWeb(block: store.feature(.youtubeAdBlock))
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("يوتيوب")
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct YouTubeWeb: UIViewRepresentable {
    let block: Bool

    private static let rules = """
    [
     {"trigger":{"url-filter":"doubleclick\\\\.net"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"googleadservices\\\\.com"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"googlesyndication\\\\.com"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"youtube\\\\.com/api/stats/ads"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"youtube\\\\.com/pagead/"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"youtube\\\\.com/ptracking"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"youtube\\\\.com/get_midroll_"},"action":{"type":"block"}},
     {"trigger":{"url-filter":".*"},"action":{"type":"css-display-none","selector":"ytm-promoted-sparkles-web-renderer, ytm-companion-ad-renderer, ad-slot-renderer, ytm-promoted-video-renderer, .ytp-ad-overlay-container, ytd-ad-slot-renderer"}}
    ]
    """

    /// Skips a playing ad (jumps to its end and presses «تخطي»).
    private static let skipper = """
    setInterval(function(){
      var p=document.querySelector('.ad-showing video, .ad-interrupting video');
      if(p&&isFinite(p.duration)){p.currentTime=p.duration;}
      var b=document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button');
      if(b){b.click();}
    },500);
    """

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.allowsPictureInPictureMediaPlayback = true
        let v = WKWebView(frame: .zero, configuration: c)
        v.allowsBackForwardNavigationGestures = true
        if block {
            c.userContentController.addUserScript(WKUserScript(source: Self.skipper, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
            WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "mawj-yt", encodedContentRuleList: Self.rules) { list, _ in
                DispatchQueue.main.async {
                    if let list { v.configuration.userContentController.add(list) }
                    v.load(URLRequest(url: URL(string: "https://m.youtube.com")!))
                }
            }
        } else {
            v.load(URLRequest(url: URL(string: "https://m.youtube.com")!))
        }
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {}
}

// MARK: - «قاعة العرض» for a company

/// The top of a company page as a cinema hall: curtains on both sides, the screen showing its best
/// known title, and a film strip of its decades.
struct CompanyHallHeader: View {
    let company: TmdbCompany
    let items: [TmdbTitle]
    @Binding var decade: Int?
    @Environment(\.mawj) private var p

    private var decades: [Int] {
        Array(Set(items.compactMap { $0.year.flatMap(Int.init).map { $0 / 10 * 10 } })).sorted()
    }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                // The screen.
                ZStack(alignment: .bottom) {
                    Color.black
                    if let b = items.first(where: { $0.backdrop != nil })?.backdrop { RemoteImage(url: b).opacity(0.85) }
                    LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                    VStack(spacing: 6) {
                        if let logo = company.logo {
                            RemoteImage(url: logo, contentMode: .fit).frame(height: 46).padding(8)
                                .background(.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 10))
                        }
                        Text(company.name).font(MawjFont.title(28)).foregroundStyle(.white)
                    }
                    .padding(.bottom, 16)
                }
                .aspectRatio(2.1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .padding(.horizontal, 30)
                // The curtains.
                HStack {
                    curtain
                    Spacer()
                    curtain.scaleEffect(x: -1)
                }
            }
            .padding(.vertical, 10)
            .background(LinearGradient(colors: [Color(hex: 0x2A0A0E), Color(hex: 0x0A0608)], startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            if decades.count > 1 {
                // The film strip of decades.
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        frame("الكل", on: decade == nil) { decade = nil }
                        ForEach(decades, id: \.self) { d in frame("\(d)s", on: decade == d) { decade = d } }
                    }
                    .padding(.vertical, 8)
                    .background(Color.black)
                    .overlay(alignment: .top) { holes }
                    .overlay(alignment: .bottom) { holes }
                }
                .scrollIndicators(.hidden)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var curtain: some View {
        LinearGradient(colors: [Color(hex: 0x8E1B24), Color(hex: 0x4A0A10), Color(hex: 0x8E1B24), Color(hex: 0x3A060B)],
                       startPoint: .leading, endPoint: .trailing)
            .frame(width: 34)
            .mask(UnevenRoundedRectangle(bottomTrailingRadius: 30))
    }

    private var holes: some View {
        HStack(spacing: 10) { ForEach(0..<40, id: \.self) { _ in RoundedRectangle(cornerRadius: 1).fill(.white.opacity(0.25)).frame(width: 8, height: 5) } }
            .padding(.vertical, 2)
    }

    private func frame(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(MawjFont.body(14).weight(.bold)).foregroundStyle(on ? p.accent : .white.opacity(0.8))
                .frame(width: 84, height: 44)
                .background(on ? p.accent.opacity(0.18) : .clear)
                .overlay(Rectangle().stroke(.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .padding(.vertical, 8)
    }
}
