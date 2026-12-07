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
    /// Doi sang AVPlayer da tai truoc khi vuot toi tap ke tiep (xem adoptPre).
    @Published private(set) var player = AVPlayer()
    /// Tai truoc tap ke tiep (giong TikTok): 1 AVPlayer an, tat tieng, khong phat.
    private var prePlayer: AVPlayer?
    private(set) var preId: Int?
    var prePlay: PlayInfo?
    @Published var time: Double = 0
    @Published var duration: Double = 0
    @Published var playing = false
    @Published var ended = false
    @Published var failed = false
    @Published var buffering = false
    @Published var cues: [Cue] = []
    @Published var rate: Float = 1
    @Published var muted = Prefs.muted
    /// Dang phat tap YouTube (dieu khien qua IFrame API, giong YtVideo ben web).
    @Published var yt = false
    @Published var ytError: Int?
    private(set) lazy var web: WKWebView = makeWeb()
    private var timeObs: Any? { didSet { box.player = player; box.token = timeObs } }
    private var endObs: NSObjectProtocol? { didSet { box.end = endObs } }
    private var statusObs: NSKeyValueObservation?

    init() {
        player.isMuted = muted
        timeObs = addTimeObs(player)
        box.player = player; box.token = timeObs   // didSet khong chay trong init
    }

    private func addTimeObs(_ p: AVPlayer) -> Any {
        p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] t in
            Task { @MainActor in self?.tick(t) }
        }
    }

    /// Giu player + bo dem thoi gian de deinit (khong thuoc main actor) go ra duoc.
    private final class ObsBox: @unchecked Sendable { var player: AVPlayer?; var token: Any?; var end: NSObjectProtocol? }
    private nonisolated let box = ObsBox()

    deinit {
        if let p = box.player, let o = box.token { p.removeTimeObserver(o) }
        if let e = box.end { NotificationCenter.default.removeObserver(e) }
    }

    private func tick(_ t: CMTime) {
        guard !yt else { return }
        time = t.seconds.isFinite ? t.seconds : 0
        if let d = player.currentItem?.duration.seconds, d.isFinite, d > 0 { duration = d }
        playing = player.timeControlStatus != .paused
        buffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate || (player.currentItem != nil && player.currentItem?.status == .unknown)
    }

    var cueText: String? {
        return cues.first { time >= $0.start && time <= $0.end }?.text
    }

    private func makeItem(_ url: URL) -> AVPlayerItem {
        var headers: [String: String] = ["User-Agent": Api.ua]
        if url.host == Api.host, let t = Prefs.token { headers["Authorization"] = "Bearer \(t)"; headers["X-App"] = "1" }
        let asset = AVURLAsset(url: url, options: url.isFileURL ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers])
        return AVPlayerItem(asset: asset)
    }

    func load(_ url: URL, start: Double = 0, autoplay: Bool = true) {
        ended = false; failed = false; time = 0; duration = 0
        let item = makeItem(url)
        observe(item)
        player.replaceCurrentItem(with: item)
        if start > 3 { player.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
        if autoplay { player.playImmediately(atRate: rate) }
    }

    /// Nap truoc tap `id` tren AVPlayer an (dung bang thong it: ~8 giay dau).
    func preload(id: Int, url: URL, info: PlayInfo) {
        guard preId != id else { return }
        dropPre()
        let p = AVPlayer()
        p.isMuted = true
        let item = makeItem(url)
        item.preferredForwardBufferDuration = 8
        p.replaceCurrentItem(with: item)
        prePlayer = p; preId = id; prePlay = info
    }

    /// Tap dang xem da tai san du xa (>= 15 giay, hoac toi het tap).
    var bufferedEnough: Bool {
        guard playing, let it = player.currentItem else { return false }
        let now = it.currentTime().seconds
        let end = it.loadedTimeRanges.map { $0.timeRangeValue }.filter { $0.start.seconds <= now + 0.5 }.map { $0.end.seconds }.max() ?? 0
        let d = it.duration.seconds
        return end - now >= 15 || (d.isFinite && d > 0 && end >= d - 0.5)
    }

    func dropPre() {
        prePlayer?.replaceCurrentItem(with: nil)
        prePlayer = nil; preId = nil; prePlay = nil
    }

    /// Vuot toi tap da tai truoc: doi sang AVPlayer an (da co du lieu) thay vi tai lai tu dau.
    func adoptPre(id: Int, start: Double) -> Bool {
        guard preId == id, let p = prePlayer, let item = p.currentItem, item.status != .failed else { return false }
        prePlayer = nil; preId = nil; prePlay = nil
        if let o = timeObs { player.removeTimeObserver(o) }
        player.pause(); player.replaceCurrentItem(with: nil)
        ended = false; failed = false; time = 0; duration = 0
        p.isMuted = muted
        player = p
        timeObs = addTimeObs(p)
        observe(item)
        if start > 3 { p.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
        p.playImmediately(atRate: rate)
        return true
    }

    private func observe(_ item: AVPlayerItem) {
        if let e = endObs { NotificationCenter.default.removeObserver(e) }
        endObs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.ended = true }
        }
        statusObs = item.observe(\.status) { [weak self] it, _ in
            let bad = it.status == .failed
            Task { @MainActor in if bad { self?.failed = true } }
        }
    }

    /// Mo ta loi cua tap dang phat (de bao ve trang quan tri).
    var itemError: String { player.currentItem?.error.map { "\($0)" } ?? "unknown" }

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

    // MARK: YouTube

    private func makeWeb() -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.allowsPictureInPictureMediaPlayback = false
        c.mediaTypesRequiringUserActionForPlayback = []
        c.userContentController.add(YtBridge(self), name: "yt")
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false; w.backgroundColor = .black
        w.scrollView.isScrollEnabled = false; w.isUserInteractionEnabled = false
        return w
    }

    /// Phat tap YouTube: an nut cua YouTube (controls=0), app tu dieu khien (tat tieng, tua, toc do, tu chuyen tap).
    func loadYouTube(_ id: String, start: Double = 0) {
        player.pause(); player.replaceCurrentItem(with: nil)
        ended = false; failed = false; ytError = nil; time = start; duration = 0; playing = false; buffering = true
        yt = true
        let vid = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        let origin = Api.base
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}#p{position:absolute;left:0;top:0;width:100%;height:100%;border:0;pointer-events:none}</style></head>
        <body><div id="p"></div><script>
        var P=null,M=\(muted ? "true" : "false"),S=\(Int(max(0, start))),R=\(rate);
        function post(o){try{webkit.messageHandlers.yt.postMessage(o)}catch(e){}}
        window.onYouTubeIframeAPIReady=function(){
          P=new YT.Player('p',{videoId:'\(vid)',width:'100%',height:'100%',
            playerVars:{autoplay:1,controls:0,playsinline:1,rel:0,modestbranding:1,iv_load_policy:3,fs:0,disablekb:1,start:S,origin:'\(origin)'},
            events:{onReady:function(){if(M){P.mute()}else{P.unMute()};P.setPlaybackRate(R);P.playVideo();},
                    onStateChange:function(e){post({s:e.data})},onError:function(e){post({err:e.data})}}});
          setInterval(function(){if(P&&P.getCurrentTime){post({t:P.getCurrentTime(),d:P.getDuration(),s:P.getPlayerState()})}},250);
        };
        </script><script src="https://www.youtube.com/iframe_api"></script></body></html>
        """
        web.loadHTMLString(html, baseURL: URL(string: origin))
    }

    fileprivate func ytMessage(_ b: [String: Any]) {
        guard yt else { return }
        if let e = b["err"] as? Int { ytError = e; failed = true; buffering = false; return }
        if let t = b["t"] as? Double, t.isFinite { time = t }
        if let d = b["d"] as? Double, d.isFinite, d > 0 { duration = d }
        if let s = b["s"] as? Int {
            playing = s == 1 || s == 3
            buffering = s == 3 || s == -1
            if s == 0 && !ended { ended = true; playing = false }
            if s == 1 { ended = false }
        }
    }

    private func js(_ code: String) { web.evaluateJavaScript(code, completionHandler: nil) }

    func toggle() {
        if yt {
            if ended { js("P&&(P.seekTo(0,true),P.playVideo())"); ended = false; playing = true; return }
            js(playing ? "P&&P.pauseVideo()" : "P&&P.playVideo()"); playing.toggle(); return
        }
        if player.timeControlStatus == .paused {
            if ended { seek(0); ended = false }
            player.playImmediately(atRate: rate)
        } else { player.pause() }
        playing = player.timeControlStatus != .paused
    }
    func seek(_ s: Double) {
        if yt { js("P&&P.seekTo(\(max(0, s)),true)"); time = s; ended = false; return }
        player.seek(to: CMTime(seconds: max(0, s), preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero); time = s
    }
    func setRate(_ r: Float) { rate = r; if yt { js("P&&P.setPlaybackRate(\(r))"); return }; if player.timeControlStatus != .paused { player.rate = r } }
    func setMuted(_ m: Bool) { muted = m; player.isMuted = m; Prefs.muted = m; if yt { js(m ? "P&&P.mute()" : "P&&P.unMute()") } }
    func stop() {
        player.pause(); player.replaceCurrentItem(with: nil); time = 0; duration = 0
        if yt { yt = false; ytError = nil; playing = false; web.loadHTMLString("", baseURL: nil) }
    }
}

/// Nhan tin nhan tu trang YouTube (giu tham chieu yeu toi PlayerModel).
private final class YtBridge: NSObject, WKScriptMessageHandler {
    weak var m: PlayerModel?
    init(_ m: PlayerModel) { self.m = m }
    func userContentController(_ c: WKUserContentController, didReceive msg: WKScriptMessage) {
        guard let b = msg.body as? [String: Any] else { return }
        Task { @MainActor in self.m?.ytMessage(b) }
    }
}

/// Hien trang YouTube cua PlayerModel (khong nhan cham: app tu xu ly cham / vuot).
struct YtSurface: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> UIView { let v = UIView(); v.backgroundColor = .black; v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: UIView, context: Context) {
        if web.superview !== v {
            web.removeFromSuperview(); web.frame = v.bounds
            web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            v.addSubview(web)
        }
    }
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
