import SwiftUI
import AVFoundation
import WebKit

/// 1 dong phu de (WebVTT).
struct Cue { let start: Double; let end: Double; let text: String }

enum VTT {
    static func parse(_ s: String) -> [Cue] {
        var out: [Cue] = []
        let blocks = s.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n\n")
        for b in blocks {
            let lines = b.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            guard let i = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let parts = lines[i].components(separatedBy: "-->")
            guard parts.count == 2, let a = time(parts[0]), let e = time(parts[1].split(separator: " ").first.map(String.init) ?? parts[1]) else { continue }
            let text = lines[(i + 1)...].joined(separator: "\n")
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { out.append(Cue(start: a, end: e, text: text)) }
        }
        return out
    }
    private static func time(_ raw: String) -> Double? {
        let t = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let p = t.split(separator: ":").map { Double($0) ?? -1 }
        if p.contains(where: { $0 < 0 }) { return nil }
        switch p.count {
        case 3: return p[0] * 3600 + p[1] * 60 + p[2]
        case 2: return p[0] * 60 + p[1]
        default: return nil
        }
    }
}

/// Bo phat video dung chung cho phim doc / ngang / quang cao.
@MainActor
final class PlayerModel: ObservableObject {
    let player = AVPlayer()
    @Published var time: Double = 0
    @Published var duration: Double = 0
    @Published var playing = false
    @Published var ended = false
    @Published var failed = false
    @Published var buffering = false
    @Published var cues: [Cue] = []
    @Published var rate: Float = 1
    @Published var muted = Prefs.muted
    private var timeObs: Any?
    private var endObs: NSObjectProtocol?
    private var statusObs: NSKeyValueObservation?

    init() {
        player.isMuted = muted
        timeObs = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] t in
            Task { @MainActor in self?.tick(t) }
        }
    }

    deinit {
        if let o = timeObs { player.removeTimeObserver(o) }
        if let e = endObs { NotificationCenter.default.removeObserver(e) }
    }

    private func tick(_ t: CMTime) {
        time = t.seconds.isFinite ? t.seconds : 0
        if let d = player.currentItem?.duration.seconds, d.isFinite, d > 0 { duration = d }
        playing = player.timeControlStatus != .paused
        buffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate || (player.currentItem != nil && player.currentItem?.status == .unknown)
    }

    var cueText: String? {
        return cues.first { time >= $0.start && time <= $0.end }?.text
    }

    func load(_ url: URL, start: Double = 0, autoplay: Bool = true) {
        ended = false; failed = false; time = 0; duration = 0
        var headers: [String: String] = ["User-Agent": Api.ua]
        if url.host == Api.host, let t = Prefs.token { headers["Authorization"] = "Bearer \(t)"; headers["X-App"] = "1" }
        let asset = AVURLAsset(url: url, options: url.isFileURL ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        if let e = endObs { NotificationCenter.default.removeObserver(e) }
        endObs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.ended = true }
        }
        statusObs = item.observe(\.status) { [weak self] it, _ in
            let bad = it.status == .failed
            Task { @MainActor in if bad { self?.failed = true } }
        }
        player.replaceCurrentItem(with: item)
        if start > 3 { player.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
        if autoplay { player.playImmediately(atRate: rate) }
    }

    /// Nap phu de tu 1 file VTT (tren may hoac may chu); nil = tat.
    private var subURL: URL?
    func setSubs(_ url: URL?) {
        guard url != subURL || cues.isEmpty else { return }
        subURL = url; cues = []
        guard let u = url else { return }
        if u.isFileURL { if let s = try? String(contentsOf: u, encoding: .utf8) { cues = VTT.parse(s) }; return }
        Task {
            var r = URLRequest(url: u); Api.authorize(&r)
            if let (d, _) = try? await Api.session.data(for: r), let s = String(data: d, encoding: .utf8), self.subURL == u { self.cues = VTT.parse(s) }
        }
    }

    func toggle() {
        if player.timeControlStatus == .paused {
            if ended { seek(0); ended = false }
            player.playImmediately(atRate: rate)
        } else { player.pause() }
        playing = player.timeControlStatus != .paused
    }
    func seek(_ s: Double) { player.seek(to: CMTime(seconds: max(0, s), preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero); time = s }
    func setRate(_ r: Float) { rate = r; if player.timeControlStatus != .paused { player.rate = r } }
    func setMuted(_ m: Bool) { muted = m; player.isMuted = m; Prefs.muted = m }
    func stop() { player.pause(); player.replaceCurrentItem(with: nil); time = 0; duration = 0 }
}

/// Lop hien video (AVPlayerLayer) trong SwiftUI.
struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer
    var fill = false
    func makeUIView(context: Context) -> PlayerUIView { let v = PlayerUIView(); v.backgroundColor = .black; return v }
    func updateUIView(_ v: PlayerUIView, context: Context) {
        v.playerLayer.player = player
        v.playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }
}
final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

/// Tap tu YouTube: phat bang trinh nhung cua YouTube.
struct YoutubeView: UIViewRepresentable {
    let id: String
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false; w.backgroundColor = .black; w.scrollView.isScrollEnabled = false
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style></head><body>
        <iframe src="https://www.youtube.com/embed/\(id)?autoplay=1&playsinline=1&rel=0" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe>
        </body></html>
        """
        w.loadHTMLString(html, baseURL: URL(string: Api.base))
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {}
}

/// Thanh tua (keo duoc).
struct SeekBar: View {
    @ObservedObject var m: PlayerModel
    var thick: CGFloat = 3
    @State private var drag: Double? = nil
    var body: some View {
        GeometryReader { g in
            let d = max(m.duration, 0.01)
            let frac = min(1, max(0, (drag ?? m.time) / d))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25)).frame(height: drag == nil ? thick : thick + 3)
                Capsule().fill(C.accent).frame(width: g.size.width * frac, height: drag == nil ? thick : thick + 3)
                Circle().fill(Color.white).frame(width: drag == nil ? 11 : 16, height: drag == nil ? 11 : 16)
                    .offset(x: g.size.width * frac - (drag == nil ? 5.5 : 8))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in drag = Double(min(max(0, v.location.x / g.size.width), 1)) * d }
                .onEnded { _ in if let x = drag { m.seek(x) }; drag = nil })
        }
        .frame(height: 24)
    }
}
