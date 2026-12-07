import SwiftUI
import AVFoundation

/// Man hinh xem phim — giong PlayerScreen.kt ben Android.
/// Phim doc = reel (vuot len/xuong doi tap); phim ngang = khung 16:9 + danh sach tap ben duoi, co che do toan man hinh.
struct PlayerView: View {
    let seriesId: Int
    let offline: Bool
    @State private var cur: Int
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @ObservedObject private var dl = Downloads.shared
    @StateObject private var m = PlayerModel()

    @State private var reloadTick = 0
    @State private var detail: SeriesDetail?
    @State private var play: PlayInfo?
    @State private var locked: PlayInfo?
    @State private var offItem: DlItem?
    @State private var error: String?
    @State private var loaded = false
    @State private var fullscreen = false
    @State private var controls = true
    @State private var panel: String?          // eps | subs | speed | settings
    @State private var brightness: CGFloat = -1
    @State private var origBrightness: CGFloat = UIScreen.main.brightness
    @State private var speed: Float = 1
    @State private var subLang: String? = Prefs.autoSub ? "" : nil   // "" = track dau tien, nil = tat
    @State private var autoNext = true
    @State private var seeking: Double?
    @State private var adFor: Int?
    @State private var busy = false
    @State private var fav = false
    @State private var tab = 0
    @State private var dragY: CGFloat = 0     // reel: dang vuot len / xuong
    private let saveTimer = Timer.publish(every: 10, on: .main, in: .common).autoconnect()

    init(seriesId: Int, epId: Int, offline: Bool) {
        self.seriesId = seriesId; self.offline = offline
        _cur = State(initialValue: epId)
    }

    // MARK: Du lieu suy ra

    private var offlineEps: [DlItem] { dl.items.filter { $0.seriesId == seriesId }.sorted { $0.number < $1.number } }
    private var series: Series? { detail?.series }
    private var wide: Bool { series?.wide ?? offlineEps.first { $0.epId == cur }?.wide ?? false }
    private var episodes: [Episode] { detail?.episodes ?? offlineEps.map { Episode(id: $0.epId, number: $0.number, access: "offline") } }
    private var epIndex: Int { episodes.firstIndex { $0.id == cur } ?? -1 }
    private var prevEp: Episode? { epIndex > 0 ? episodes[epIndex - 1] : nil }
    private var nextEp: Episode? { epIndex >= 0 && epIndex + 1 < episodes.count ? episodes[epIndex + 1] : nil }
    private var number: Int { epIndex >= 0 ? episodes[epIndex].number : (play?.number ?? locked?.number ?? 0) }
    private var title: String { series?.title ?? offlineEps.first?.seriesTitle ?? "" }
    private var tracks: [SubTrack] {
        if let p = play { return p.subtitles }
        if let o = offItem { return o.subs.keys.sorted().map { k in SubTrack(lang: k, label: k, url: o.subs[k] ?? "") } }
        return []
    }
    private var subOn: Bool { subLang != nil && !tracks.isEmpty }
    private var curTrack: SubTrack? { subOn ? (tracks.first { $0.lang == subLang } ?? tracks.first) : nil }
    private var subName: String { curTrack.map { $0.label.isEmpty ? $0.lang : $0.label } ?? T.t("Tắt", "Off") }
    private var playable: Bool { play != nil || offItem != nil }

    // MARK: Giao dien

    var body: some View {
        GeometryReader { g in
            let land = g.size.width > g.size.height
            ZStack {
                Color.black.ignoresSafeArea()
                if !wide { reel(g) } else { wideLayout(g) }
                if let which = panel { panelView(which, land: land, maxH: g.size.height) }
            }
        }
        .statusBarHidden(fullscreen && wide)
        .persistentSystemOverlays(fullscreen && wide ? .hidden : .automatic)
        .task(id: "\(reloadTick)-\(app.version)") { await loadDetail() }
        .task(id: "\(cur)-\(reloadTick)") { await loadEpisode() }
        .task(id: cur) { await preloadNext() }
        .onChange(of: locked?.id) { id in if id != nil { Ev.send("lock_view") } }
        .onChange(of: m.failed) { f in
            // Bao ve trang quan tri "Loi app" de biet tap nao hong / link het han.
            guard f, let p = play, !p.youtube else { return }
            SoftError.report("Không phát được video (tập \(p.id))",
                             "\(m.itemError)\nepisode=\(p.id) src=\((p.src ?? "").components(separatedBy: "?")[0].prefix(200))")
        }
        .onChange(of: m.ended) { e in
            guard e else { return }
            Ev.send("ep_end")
            saveHistory()
            if let n = nextEp, autoNext { cur = n.id }
        }
        .onChange(of: m.muted) { Prefs.muted = $0 }
        .onChange(of: speed) { m.setRate($0) }
        .onChange(of: subLang) { _ in applySubs() }
        .onChange(of: brightness) { b in if b >= 0 { UIScreen.main.brightness = min(1, max(0.02, b)) } }
        .onReceive(saveTimer) { _ in if m.playing { saveHistory() } }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            origBrightness = UIScreen.main.brightness
        }
        .onDisappear {
            saveHistory(); m.stop(); m.dropPre()
            UIApplication.shared.isIdleTimerDisabled = false
            if brightness >= 0 { UIScreen.main.brightness = origBrightness }
            if fullscreen { setFullscreen(false) }
            ui.fullscreen = false
        }
        .task(id: "\(controls)-\(m.playing)-\(panel ?? "")-\(seeking == nil)") {
            // Phim ngang: tu an thanh dieu khien sau 3,5 giay khi dang phat.
            guard wide, controls, m.playing, panel == nil, seeking == nil else { return }
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { controls = false } }
        }
        .fullScreenCover(item: Binding(get: { adFor.map { AdTarget(id: $0) } }, set: { adFor = $0?.id })) { t in
            AdView(purpose: "unlock", episodeId: t.id) { r in adFor = nil; if r != nil { reloadTick += 1 } }
                .environmentObject(app)
        }
    }

    /// Phan video (YouTube hoac AVPlayer) + phu de + vong xoay khi dang tai.
    @ViewBuilder private func video(zoom: Bool, subBottom: CGFloat, h: CGFloat) -> some View {
        ZStack {
            if locked == nil && error == nil {
                if play?.youtube == true { YtSurface(web: m.web).allowsHitTesting(false) }
                else { VideoSurface(player: m.player, fill: zoom) }
                if let t = m.cueText, subOn {
                    VStack { Spacer(); SubText(t: t, size: zoom ? 17 : max(13, h * 0.065)).padding(.horizontal, 16).padding(.bottom, h * subBottom) }
                        .allowsHitTesting(false)
                }
            }
            if !loaded || (m.buffering && playable) { ProgressView().tint(.white).scaleEffect(1.3).allowsHitTesting(false) }
            if play?.youtube == true, m.ytError != nil, let id = play?.src {
                WBtn(T.t("Không phát được? Mở trên YouTube ›", "Can't play? Open on YouTube ›"), size: .sm) {
                    if let u = URL(string: "https://www.youtube.com/watch?v=\(id)") { UIApplication.shared.open(u) }
                }
            }
        }
    }

    /// Anh tap ke tiep / truoc hien khi dang vuot (giong slide ben web).
    private func epPreview(_ e: Episode) -> some View {
        ZStack {
            Color.black
            Color.clear.overlay(
                AsyncImage(url: e.thumbURL ?? series?.coverURL(720)) { ph in
                    if case .success(let i) = ph { i.resizable().scaledToFill() } else { Color.clear }
                }
            ).clipped().opacity(0.55)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.bv(17, .bold)).foregroundColor(.white).lineLimit(2)
                Text(T.t("Tập \(e.number)", "EP. \(e.number)") + (episodes.isEmpty ? "" : " / \(episodes.count)")).font(.bv(13.5)).foregroundColor(Color.white.opacity(0.85))
            }
            .padding(.leading, 16).padding(.trailing, 86).padding(.bottom, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .allowsHitTesting(false)
    }

    /// Vuot xong: truot han sang tap moi roi doi tap.
    private func slide(to id: Int, dir: CGFloat, h: CGFloat) {
        Ev.send(dir < 0 ? "swipe_next" : "swipe_prev")
        withAnimation(.easeOut(duration: 0.22)) { dragY = dir * h }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.23) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { cur = id; dragY = 0 }
        }
    }

    // ================= Phim doc: kieu reel =================
    private func reel(_ g: GeometryProxy) -> some View {
        let h = g.size.height + g.safeAreaInsets.top
        let w = g.size.width
        return ZStack {
            if dragY != 0, let p = prevEp { epPreview(p).offset(y: dragY - h) }
            if dragY != 0, let n = nextEp { epPreview(n).offset(y: dragY + h) }
            reelPage(g).offset(y: dragY)
        }
        .frame(width: w, height: h)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { loc in
            guard playable else { return }
            if loc.x < w / 3 { m.seek(max(0, m.time - 10)); toast(T.t("« 10 giây", "« 10 s")) }
            else if loc.x > w * 2 / 3 { m.seek(m.time + 10); toast(T.t("10 giây »", "10 s »")) }
            else { m.toggle() }
        }
        .onTapGesture { if playable { m.toggle() } }
        .gesture(DragGesture(minimumDistance: 14)
            .onChanged { v in
                guard panel == nil, abs(v.translation.height) > abs(v.translation.width) else { return }
                var dy = v.translation.height
                if (dy < 0 && nextEp == nil) || (dy > 0 && prevEp == nil) { dy *= 0.25 }
                dragY = dy
            }
            .onEnded { v in
                let dy = v.translation.height, pdy = v.predictedEndTranslation.height
                if abs(dy) > abs(v.translation.width) {
                    if (dy < -h * 0.18 || pdy < -h * 0.45), let n = nextEp { slide(to: n.id, dir: -1, h: h); return }
                    if (dy > h * 0.18 || pdy > h * 0.45), let p = prevEp { slide(to: p.id, dir: 1, h: h); return }
                    if dy < -h * 0.18 && nextEp == nil && !episodes.isEmpty { toast(T.t("Bạn đã xem hết các tập hiện có.", "You've reached the latest episode.")) }
                }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { dragY = 0 }
            })
        .ignoresSafeArea(edges: .top)
    }

    private func reelPage(_ g: GeometryProxy) -> some View {
        let top = g.safeAreaInsets.top
        return ZStack {
            Color.black
            if play == nil && offItem == nil {
                if epIndex >= 0, episodes[epIndex].thumb != nil { epPreview(episodes[epIndex]) }
                else if let s = series { Cover(series: s, big: true).opacity(0.45) }
            }
            video(zoom: true, subBottom: 0.21, h: g.size.height + top)
            LinearGradient(stops: [.init(color: Color(hex: 0, alpha: 0.4), location: 0), .init(color: .clear, location: 0.18),
                                   .init(color: .clear, location: 0.6), .init(color: Color(hex: 0, alpha: 0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            if playable && !m.playing && !m.buffering && loaded {
                Ico(Ic.play, 34, .white).offset(x: 2).frame(width: 68, height: 68).background(Color(hex: 0, alpha: 0.45)).clipShape(Circle()).allowsHitTesting(false)
            }
            // Thong tin goc duoi trai
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.bv(17, .bold)).foregroundColor(.white).lineLimit(2)
                Text(T.t("Tập \(number)", "EP. \(number)") + (episodes.isEmpty ? "" : " / \(episodes.count)")).font(.bv(13.5)).foregroundColor(Color.white.opacity(0.85))
            }
            .padding(.leading, 16).padding(.trailing, 86).padding(.bottom, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            // Cot nut ben phai
            VStack(spacing: 14) {
                if !offline { SideBtn(label: nil, action: toggleFav) { Ico(fav ? Ic.heart : Ic.heartO, 22, fav ? C.accent : .white) } }
                SideBtn(label: T.t("Tập", "Eps"), action: { panel = "eps" }) { Text("☰").font(.system(size: 20)).foregroundColor(.white) }
                SideBtn(label: nil, action: { panel = "subs" }) { Text("CC").font(.bv(15, .bold)).foregroundColor(subOn ? .white : Color.white.opacity(0.55)) }
                SideBtn(label: nil, action: { m.setMuted(!m.muted) }) { Ico(m.muted ? Ic.volOff : Ic.vol, 22, .white) }
                if play != nil && !offline { SideBtn(label: T.t("Tải", "Save"), action: download) { DlIcon(epId: play?.id) } }
            }
            .padding(.trailing, 12).padding(.bottom, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            // Thanh tien do
            if playable {
                SeekRail(pos: m.time, dur: m.duration, seeking: $seeking, thick: 3, knob: !m.playing || seeking != nil) { m.seek($0) }
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            BackCircle().padding(.top, top).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if let p = locked { LockOverlay(series: series, p: p, busy: busy, topInset: top, onCredit: { unlockCredit(p) }, onAd: { adFor = p.id }) }
            if let e = error { ZStack { Color(hex: 0x08080C, alpha: 0.8); ErrorBox(msg: e) { reloadTick += 1 } } }
        }
    }

    // ================= Phim ngang =================
    @ViewBuilder private func wideLayout(_ g: GeometryProxy) -> some View {
        if fullscreen {
            playerBox(w: g.size.width + g.safeAreaInsets.leading + g.safeAreaInsets.trailing, h: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom)
                .ignoresSafeArea()
        } else {
            VStack(spacing: 0) {
                playerBox(w: g.size.width, h: g.size.width * 9 / 16).frame(height: g.size.width * 9 / 16)
                WideBelow(series: series, title: title, episodes: episodes, cur: cur, fav: fav, tab: $tab, onFav: toggleFav, onShare: share, onEp: { cur = $0.id },
                          canDownload: play != nil && !offline, dlDone: play.map { dl.isDone($0.id) } ?? false,
                          dlBusy: play.map { dl.active[$0.id] != nil } ?? false,
                          vipOnly: app.site?.downloadVipOnly == true && app.user?.vip != true, onDownload: download)
            }
            .background(C.bg)
        }
    }

    private func playerBox(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            Color.black
            if let s = series, play == nil && offItem == nil { Cover(series: s, wide: true, big: true).opacity(0.45) }
            video(zoom: false, subBottom: 0.06, h: h)
            WideControls(visible: (controls || !m.playing) && playable, fullscreen: fullscreen, title: "\(title) \(T.ep(number))",
                         playing: m.playing, pos: m.time, dur: m.duration, seeking: $seeking, muted: m.muted, subOn: subOn,
                         hasNext: nextEp != nil, hasPrev: prevEp != nil, speed: speed, autoNext: autoNext,
                         onBack: { if fullscreen { setFullscreen(false) } else { Router.shared.back() } },
                         onPlay: { m.toggle(); controls = true },
                         onPrev: { if let p = prevEp { cur = p.id } }, onNext: { if let n = nextEp { cur = n.id } },
                         onMute: { m.setMuted(!m.muted) }, onSubs: { panel = "subs" }, onEps: { panel = "eps" }, onGear: { panel = "settings" },
                         onSpeed: { panel = "speed" },
                         onAuto: { autoNext.toggle(); toast(autoNext ? T.t("Tự chuyển tập: bật", "Autoplay: on") : T.t("Tự chuyển tập: tắt", "Autoplay: off")) },
                         onFs: { setFullscreen(!fullscreen) },
                         onSeekDone: { m.seek($0) }, onTouch: { controls = true })
            if !playable && loaded {
                BackCircle { if fullscreen { setFullscreen(false) } else { Router.shared.back() } }
                    .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            if fullscreen && controls && playable {
                BrightnessBar(value: Binding(get: { brightness < 0 ? UIScreen.main.brightness : brightness }, set: { brightness = $0; controls = true }))
                    .frame(width: 40, height: min(200, h * 0.5))
                    .padding(.leading, 24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            if let p = locked { LockOverlay(series: series, p: p, busy: busy, compact: !fullscreen, onCredit: { unlockCredit(p) }, onAd: { adFor = p.id }) }
            if let e = error { ZStack { Color(hex: 0x08080C, alpha: 0.8); ErrorBox(msg: e) { reloadTick += 1 } } }
        }
        .frame(width: w, height: h)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { loc in
            guard playable else { return }
            if loc.x < w / 3 { m.seek(max(0, m.time - 10)) }
            else if loc.x > w * 2 / 3 { m.seek(m.time + 10) }
            else { m.toggle() }
        }
        .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { controls.toggle() } }
    }

    // ---------------- Bang chon (tap / phu de / toc do / cai dat) ----------------
    @ViewBuilder private func panelView(_ which: String, land: Bool, maxH: CGFloat) -> some View {
        ZStack(alignment: land ? .trailing : .bottom) {
            Color(hex: 0, alpha: 0.5).ignoresSafeArea().onTapGesture { panel = nil }
            VStack(alignment: .leading, spacing: 0) {
                switch which {
                case "eps":
                    SheetTitle(t: T.t("Danh sách tập (\(episodes.count))", "Episodes (\(episodes.count))")) { panel = nil }
                    ScrollView { EpGrid(eps: episodes, current: cur) { e in cur = e.id; panel = nil } }
                case "subs":
                    SheetTitle(t: T.t("Phụ đề", "Subtitles")) { panel = nil }
                    ScrollView {
                        VStack(spacing: 0) {
                            SheetOpt(text: T.t("Tắt", "Off"), on: !subOn) { subLang = nil; panel = nil }
                            if tracks.isEmpty { Text(T.t("Tập này chưa có phụ đề.", "No subtitles for this episode.")).font(.bv(15)).foregroundColor(C.muted).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading) }
                            ForEach(Array(tracks.enumerated()), id: \.offset) { i, t in
                                SheetOpt(text: t.label.isEmpty ? t.lang : t.label, on: subOn && (subLang == t.lang || (subLang == "" && i == 0))) { subLang = t.lang; panel = nil }
                            }
                        }
                    }
                case "speed":
                    SheetTitle(t: T.t("Tốc độ phát", "Playback speed")) { panel = nil }
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach([Float(0.5), 0.75, 1, 1.25, 1.5, 2], id: \.self) { v in SheetOpt(text: spd(v), on: speed == v) { speed = v; panel = nil } }
                        }
                    }
                default:
                    SheetTitle(t: T.t("Cài đặt", "Settings")) { panel = nil }
                    SheetRow(icon: Ic.speed, text: T.t("Tốc độ phát", "Playback speed"), value: spd(speed)) { panel = "speed" }
                    SheetRow(icon: Ic.cc, text: T.t("Phụ đề", "Subtitles"), value: subName) { panel = "subs" }
                    SheetRow(icon: Ic.list, text: T.t("Tự chuyển tập", "Autoplay next"), value: autoNext ? T.t("Bật", "On") : T.t("Tắt", "Off")) { autoNext.toggle() }
                    if play != nil && series != nil && !offline {
                        SheetRow(icon: Ic.down, text: T.t("Tải về xem offline", "Download for offline"), value: dlLabel(play?.id)) { download(); panel = nil }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: land ? 360 : .infinity, maxHeight: land ? .infinity : maxH * 0.62, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: !land)
            .background(Color(hex: 0x16161E).clipShape(land ? AnyShape(LeftRounded(r: 18)) : AnyShape(TopRounded(r: 18))).ignoresSafeArea())
            .onTapGesture {}
        }
        .transition(.opacity)
    }

    private func dlLabel(_ epId: Int?) -> String {
        guard let id = epId else { return "" }
        if dl.isDone(id) { return T.t("Đã tải", "Downloaded") }
        if dl.active[id] != nil { return T.t("Đang tải", "Downloading") }
        return ""
    }

    // MARK: Hanh dong

    private func setFullscreen(_ on: Bool) {
        fullscreen = on
        ui.fullscreen = on && wide
        Orientation.set(landscape: on && wide)
    }

    private func loadDetail() async {
        guard !offline else { return }
        if let d: SeriesDetail = try? await Api.get("/api/series/\(seriesId)") { detail = d; fav = d.favorite }
    }

    private func loadEpisode() async {
        saveHistory()
        m.stop()
        play = nil; locked = nil; offItem = nil; error = nil; loaded = false
        let local = dl.item(cur)
        if offline, let it = local {
            offItem = it
        } else if m.preId == cur, let pp = m.prePlay {
            // Tap da tai truoc: dung luon, chi bao may chu tinh luot xem.
            play = pp
            let id = cur
            Task { _ = try? await Api.request("POST", "/api/episodes/\(id)/view", [:]) }
        } else {
            m.dropPre()
            do {
                play = try await Api.get("/api/episodes/\(cur)/play")
            } catch let e as ApiError {
                if e.status == 402, let d = e.data, let p = try? Api.decoder.decode(PlayInfo.self, from: d) { locked = p }
                else if let it = local { offItem = it }          // mat mang: phat ban da tai
                else { error = e.message }
            } catch {
                if let it = local { offItem = it } else { self.error = error.localizedDescription }
            }
        }
        loaded = true
        // Chua co danh sach tap (vd. mo tu link): doi lay de biet vi tri xem do.
        if detail == nil && !offline { for _ in 0..<20 where detail == nil { try? await Task.sleep(nanoseconds: 100_000_000) } }
        let h = detail?.history
        let start = h?.episodeId == cur ? (h?.position ?? 0) : 0
        if let it = offItem {
            m.load(Downloads.file(it.epId), start: start)
        } else if let p = play, p.youtube, let src = p.src {
            m.loadYouTube(src, start: start)
        } else if let p = play, !p.youtube, let src = p.src {
            // Da tai ve roi thi phat ban tren may cho nhanh.
            if let it = local, FileManager.default.fileExists(atPath: Downloads.file(it.epId).path) { m.load(Downloads.file(it.epId), start: start) }
            else if let u = Api.url(src) { if !m.adoptPre(id: cur, start: start) { m.load(u, start: start) } }
        }
        m.setRate(speed)
        applySubs()
        controls = true
    }

    /// Tap dang phat duoc roi thi tai truoc tap ke tiep (chi tap da mo / mien phi, khong tinh luot xem).
    private func preloadNext() async {
        for _ in 0..<100 where !m.playing { try? await Task.sleep(nanoseconds: 300_000_000); if Task.isCancelled { return } }
        guard m.playing else { return }
        // Chi tai truoc khi tap dang xem da co san >= 15 giay (hoac da tai het): khong tranh bang thong gay giat.
        while !m.bufferedEnough { try? await Task.sleep(nanoseconds: 1_000_000_000); if Task.isCancelled { return } }
        guard !Task.isCancelled, !offline, let n = nextEp, n.access != nil, dl.item(n.id) == nil else { return }
        guard let info: PlayInfo = try? await Api.get("/api/episodes/\(n.id)/play?prefetch=1"), !Task.isCancelled,
              !info.youtube, !info.hls, let src = info.src, let u = Api.url(src) else { return }
        m.preload(id: n.id, url: u, info: info)
    }

    private func applySubs() {
        guard let t = curTrack else { m.setSubs(nil); return }
        if offItem != nil { m.setSubs(Downloads.dir.appendingPathComponent(t.url)) }
        else { m.setSubs(Api.url(t.url)) }
    }

    private func saveHistory() {
        guard let p = play, !p.youtube, m.time > 1 else { return }
        let ep = p.id, pos = m.time
        Task { _ = try? await Api.request("POST", "/api/history", ["episode_id": ep, "position": pos]) }
    }

    private func unlockCredit(_ p: PlayInfo) {
        busy = true
        Task {
            do {
                let r: UnlockResult = try await Api.post("/api/episodes/\(p.id)/unlock")
                app.credits = r.credits
                toast(T.t("Đã mở khoá tập \(p.number)", "EP. \(p.number) unlocked"))
                reloadTick += 1
            } catch let e as ApiError where e.status == 402 {
                ui.ask(T.t("Không đủ credit", "Not enough credits"), T.t("Nhận thêm credit miễn phí bằng điểm danh và xem quảng cáo.", "Earn free credits with daily check-in and ads."),
                       T.t("Nhận credit", "Earn credits")) { Router.shared.go(.rewards) }
            } catch { toastErr(error) }
            busy = false
        }
    }

    private func toggleFav() {
        Task {
            do {
                let r: FavResult = try await Api.post("/api/favorites/\(seriesId)")
                fav = r.favorite
                toast(r.favorite ? T.t("Đã lưu vào Danh sách", "Saved to My list") : T.t("Đã bỏ khỏi Danh sách", "Removed from My list"))
            } catch { toastErr(error) }
        }
    }

    private func download() {
        guard let p = play, let s = series else { return }
        if dl.isDone(p.id) { toast(T.t("Tập này đã được tải", "Already downloaded")); return }
        if dl.active[p.id] != nil { toast(T.t("Đang tải…", "Downloading…")); return }
        if p.youtube { toast(T.t("Tập YouTube không tải về được.", "YouTube episodes can't be downloaded.")); return }
        if app.site?.downloadVipOnly == true && app.user?.vip != true {
            ui.ask(T.t("Tải phim dành cho hội viên", "Downloads are for members"),
                   T.t("Chỉ hội viên VIP mới tải được phim để xem offline.", "Only VIP members can download episodes to watch offline."),
                   T.t("Xem gói VIP", "See VIP plans")) {
                if app.user == nil { ui.loginSheet = true } else { Router.shared.toTab(1) }
            }
            return
        }
        NewEps.askPermission()
        dl.start(series: s, ep: Episode(id: p.id, number: p.number, access: p.access))
        toast(T.t("Đang tải tập \(p.number)…", "Downloading EP. \(p.number)…"))
    }

    private func share() {
        guard let u = Api.url("/s/\(seriesId)") else { return }
        let vc = UIActivityViewController(activityItems: ["\(title) — \(u.absoluteString)"], applicationActivities: nil)
        guard let root = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.rootViewController else { return }
        var top = root
        while let p = top.presentedViewController { top = p }
        vc.popoverPresentationController?.sourceView = top.view
        vc.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(vc, animated: true)
    }
}

struct AdTarget: Identifiable { let id: Int }

private func spd(_ v: Float) -> String { (v == v.rounded() ? "\(Int(v))" : "\(v)") + "x" }

/// Phu de: chu trang dam, vien den (giong CaptionStyle EDGE_TYPE_OUTLINE).
private struct SubText: View {
    let t: String
    var size: CGFloat = 17
    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { k in
                let a = Double(k) * .pi / 4
                Text(t).font(.system(size: size, weight: .bold)).foregroundColor(.black).multilineTextAlignment(.center)
                    .offset(x: CGFloat(cos(a) * 1.4), y: CGFloat(sin(a) * 1.4))
            }
            Text(t).font(.system(size: size, weight: .bold)).foregroundColor(.white).multilineTextAlignment(.center)
        }
    }
}

/// Nut tron ben phai cua reel (.side button).
private struct SideBtn<Content: View>: View {
    let label: String?
    let action: () -> Void
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 3) {
            content().frame(width: 46, height: 46).background(Color(hex: 0x14141C, alpha: 0.6)).clipShape(Circle()).onTap(action)
            if let label { Text(label).font(.bv(11.5, .semibold)).foregroundColor(.white) }
        }
    }
}

private struct DlIcon: View {
    let epId: Int?
    @ObservedObject private var dl = Downloads.shared
    var body: some View {
        if let id = epId, dl.isDone(id) { Ico(Ic.check, 22, C.ok) }
        else if let id = epId, dl.active[id] != nil { ProgressView().tint(.white) }
        else { Ico(Ic.down, 22, .white) }
    }
}

/// Thanh tua: ray mau chuyen sac + num khi dang dung / dang keo; meo thoi gian khi keo.
private struct SeekRail: View {
    let pos: Double
    let dur: Double
    @Binding var seeking: Double?
    var thick: CGFloat = 3
    var knob = true
    var showTip = true
    var onTouch: (() -> Void)? = nil
    let onSeekDone: (Double) -> Void
    var body: some View {
        let shown = seeking ?? pos
        let frac = dur > 0 ? min(1, max(0, shown / dur)) : 0
        VStack(spacing: 0) {
            if let s = seeking, showTip {
                Text("\(T.time(s)) / \(T.time(dur))").font(.bv(13, .semibold)).foregroundColor(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(Color(hex: 0, alpha: 0.6)).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.bottom, 4)
            }
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .bottomLeading) {
                    Rectangle().fill(Color.white.opacity(0.25)).frame(height: thick)
                    Rectangle().fill(C.gradH).frame(width: w * frac, height: thick)
                    if knob { Circle().fill(Color.white).frame(width: 12, height: 12).offset(x: max(0, w * frac - 6), y: 6 - thick / 2) }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in guard dur > 0 else { return }; seeking = min(dur, max(0, Double(v.location.x / w) * dur)); onTouch?() }
                    .onEnded { _ in if let s = seeking { onSeekDone(s) }; seeking = nil })
            }
            .frame(height: 22)
        }
    }
}

/// Thanh dieu khien phim ngang (top: ‹ ten ⚙; giua: play; duoi: ray + nut; toan man hinh: hang nut vien).
private struct WideControls: View {
    let visible: Bool
    let fullscreen: Bool
    let title: String
    let playing: Bool
    let pos: Double
    let dur: Double
    @Binding var seeking: Double?
    let muted: Bool
    let subOn: Bool
    let hasNext: Bool
    let hasPrev: Bool
    let speed: Float
    let autoNext: Bool
    let onBack: () -> Void, onPlay: () -> Void, onPrev: () -> Void, onNext: () -> Void, onMute: () -> Void, onSubs: () -> Void, onEps: () -> Void
    let onGear: () -> Void, onSpeed: () -> Void, onAuto: () -> Void, onFs: () -> Void
    let onSeekDone: (Double) -> Void
    let onTouch: () -> Void
    var body: some View {
        ZStack {
            if visible {
                ZStack {
                    LinearGradient(stops: [.init(color: Color(hex: 0, alpha: 0.65), location: 0), .init(color: .clear, location: 0.3),
                                           .init(color: .clear, location: 0.62), .init(color: Color(hex: 0, alpha: 0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                        .allowsHitTesting(false)
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            CtlBtn(action: onBack) { Text("‹").font(.system(size: 30)).foregroundColor(.white).offset(y: -2) }
                            Text(title).font(.bv(15, .semibold)).foregroundColor(.white).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            CtlBtn(action: onGear) { Ico(Ic.gear, 21, .white) }
                        }
                        .padding(.horizontal, 6).padding(.vertical, 4)
                        Spacer()
                        VStack(spacing: 0) {
                            SeekRail(pos: pos, dur: dur, seeking: $seeking, thick: 4, knob: true, showTip: false, onTouch: onTouch, onSeekDone: onSeekDone).padding(.horizontal, 4)
                            HStack(spacing: 0) {
                                CtlBtn(action: onPlay) { Ico(playing ? Ic.pause : Ic.play, 20, .white) }
                                if fullscreen || hasPrev { CtlBtn(enabled: hasPrev, action: onPrev) { Ico(Ic.prev, 20, .white) } }
                                CtlBtn(enabled: hasNext, action: onNext) { Ico(Ic.next, 20, .white) }
                                CtlBtn(action: onMute) { Ico(muted ? Ic.volOff : Ic.vol, 20, .white) }
                                Text("\(T.time(seeking ?? pos)) / \(T.time(dur))").font(.bv(12.5)).foregroundColor(.white).lineLimit(1).padding(.leading, 4)
                                Spacer(minLength: 4)
                                CtlBtn(action: onSubs) { Ico(Ic.cc, 21, subOn ? .white : Color.white.opacity(0.55)) }
                                if !fullscreen {
                                    Text(T.t("☰ Tập", "☰ Eps")).font(.bv(13, .semibold)).foregroundColor(.white).padding(.horizontal, 8).padding(.vertical, 6).onTap(onEps)
                                }
                                CtlBtn(action: onFs) { Ico(fullscreen ? Ic.fsExit : Ic.fs, 20, .white) }
                            }
                            .frame(height: 40)
                            if fullscreen {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        FsPill(text: "\(T.t("Tốc độ", "Speed")) (\(spd(speed)))", action: onSpeed)
                                        FsPill(text: T.t("Danh sách tập", "Episodes"), action: onEps)
                                        FsPill(text: T.t("Phụ đề", "Subtitles"), action: onSubs)
                                        FsPill(text: autoNext ? T.t("Tự động ✓", "Autoplay ✓") : T.t("Tự động", "Autoplay"), action: onAuto)
                                        if hasNext { FsPill(text: T.t("Tập tiếp ›", "Next ›"), action: onNext) }
                                    }.frame(maxWidth: .infinity)
                                }.padding(.bottom, 6)
                            }
                        }
                        .padding(.horizontal, 10)
                    }
                    .padding(fullscreen ? EdgeInsets(top: 8, leading: 34, bottom: 10, trailing: 34) : EdgeInsets())
                    Ico(playing ? Ic.pause : Ic.play, fullscreen ? 30 : 26, .white).offset(x: playing ? 0 : 2)
                        .frame(width: fullscreen ? 66 : 56, height: fullscreen ? 66 : 56).background(Color(hex: 0, alpha: 0.4)).clipShape(Circle())
                        .onTap(onPlay)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: visible)
    }
}

private struct CtlBtn<Content: View>: View {
    var enabled = true
    let action: () -> Void
    @ViewBuilder let content: () -> Content
    var body: some View {
        content().frame(width: 38, height: 38).opacity(enabled ? 1 : 0.35).contentShape(Circle())
            .onTapGesture { if enabled { action() } }
    }
}

private struct FsPill: View {
    let text: String
    let action: () -> Void
    var body: some View {
        Text(text).font(.bv(13, .semibold)).foregroundColor(.white).lineLimit(1)
            .padding(.horizontal, 14).padding(.vertical, 7).background(Color.white.opacity(0.2)).clipShape(Capsule())
            .onTap(action)
    }
}

/// Thanh do sang (toan man hinh, ben trai).
private struct BrightnessBar: View {
    @Binding var value: CGFloat
    var body: some View {
        VStack(spacing: 6) {
            Ico(Ic.sun, 16, .white)
            GeometryReader { g in
                ZStack(alignment: .bottom) {
                    Capsule().fill(Color.white.opacity(0.33)).frame(width: 4)
                    Capsule().fill(Color.white).frame(width: 4, height: g.size.height * value)
                    Circle().fill(Color.white).frame(width: 14, height: 14).offset(y: -(g.size.height * value) + 7)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in value = min(1, max(0, 1 - v.location.y / g.size.height)) })
            }
        }
        .padding(.vertical, 10)
        .background(Color(hex: 0, alpha: 0.55)).clipShape(Capsule())
    }
}

/// Phan duoi trinh phat phim ngang: tieu de, nut luu/chia se, tab Danh sach tap / Gioi thieu.
private struct WideBelow: View {
    let series: Series?
    let title: String
    let episodes: [Episode]
    let cur: Int
    let fav: Bool
    @Binding var tab: Int
    let onFav: () -> Void
    let onShare: () -> Void
    let onEp: (Episode) -> Void
    var canDownload = false
    var dlDone = false
    var dlBusy = false
    var vipOnly = false
    var onDownload: () -> Void = {}
    @State private var liked: Bool? = nil
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // Kieu app mau: ten phim ben trai, 4 nut tron: tai ve, tim, luu, chia se.
                HStack(alignment: .center, spacing: 7) {
                    Text(title.uppercased()).font(.bv(19, .heavy)).foregroundColor(C.text).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 4)
                    if let s = series {
                        let isLiked = liked ?? Prefs.liked(s.id)
                        RoundBtn(action: { if canDownload { onDownload() } else { toast(T.t("Tập này chưa tải về được.", "This episode can't be downloaded.")) } }) {
                            Group {
                                if dlDone { Ico(Ic.check, 19, C.ok) }
                                else if dlBusy { ProgressView().tint(C.text).scaleEffect(0.8) }
                                else { Ico(Ic.down, 19) }
                            }.opacity(vipOnly || !canDownload ? 0.5 : 1)
                        }
                        RoundBtn(action: { liked = !isLiked; Prefs.setLiked(s.id, !isLiked) }) {
                            Ico(isLiked ? Ic.heart : Ic.heartO, 19, isLiked ? C.accent : C.text)
                        }
                        RoundBtn(action: onFav) { Ico(fav ? Ic.bookmarkFill : Ic.bookmark, 19, fav ? C.accent : C.text) }
                        RoundBtn(action: onShare) { Ico(Ic.link, 19) }
                    }
                }
                .padding(.leading, 16).padding(.trailing, 12).padding(.top, 16)
                HStack(spacing: 22) {
                    ForEach(0..<2, id: \.self) { i in
                        VStack(spacing: 0) {
                            Text(i == 0 ? T.t("Danh sách tập", "Episodes") + " \(episodes.count)" : T.t("Giới thiệu", "About"))
                                .font(.bv(15, tab == i ? .bold : .semibold)).foregroundColor(tab == i ? C.text : C.muted).padding(.vertical, 8)
                            Capsule().fill(tab == i ? AnyShapeStyle(C.gradH) : AnyShapeStyle(Color.clear)).frame(width: 28, height: 3)
                        }
                        .onTap { tab = i }
                    }
                }
                .padding(.horizontal, 16).padding(.top, 14)
                Line()
                if tab == 0 {
                    ForEach(episodes) { e in WideEpRow(s: series, e: e, current: e.id == cur).onTap { onEp(e) } }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        let d = (series?.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        Text(d.isEmpty ? T.t("Chưa có giới thiệu.", "No description yet.") : d).font(.bv(15)).foregroundColor(Color(hex: 0xC9C7D6)).lineSpacing(6)
                        if let s = series, !s.genreList.isEmpty {
                            FlowLayout(spacing: 8) {
                                ForEach(s.genreList, id: \.self) { g in Chip(g) { Router.shared.go(.browse(title: T.t("Thể loại: \(g)", "Genre: \(g)"), genre: g)) } }
                            }.padding(.top, 14)
                        }
                    }.padding(16)
                }
            }
            .padding(.bottom, 24)
        }
    }
}

private struct RoundBtn<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: () -> Content
    var body: some View {
        content().frame(width: 40, height: 40).background(C.surface2).clipShape(Circle()).onTap(action)
    }
}

/// Dong tap phim ngang: anh 42% + so tap + mo ta.
private struct WideEpRow: View {
    let s: Series?
    let e: Episode
    let current: Bool
    var body: some View {
        GeometryReader { g in
            HStack(alignment: .top, spacing: 0) {
                ZStack {
                    C.surface2
                    if let u = e.thumbURL ?? s?.thumbURL(360) ?? s?.coverURL(360) {
                        AsyncImage(url: u) { ph in if case .success(let i) = ph { i.resizable().scaledToFill() } else { Color.clear } }
                    }
                    // Kieu app mau: o khoa trang giua anh, vach nhay o tap dang xem, thoi luong "08:02".
                    if current { EqBars().scaleEffect(1.6) }
                    else if e.access == nil { Ico(Ic.lock, 24, .white).shadow(color: .black.opacity(0.7), radius: 3) }
                    VStack {
                        Spacer()
                        HStack { Spacer(); if let d = e.duration, d > 0 { let t = T.time(d); Badge(text: t.count == 4 ? "0" + t : t) } }
                    }.padding(6)
                }
                .frame(width: g.size.width * 0.42, height: g.size.width * 0.42 * 9 / 16)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(T.ep(e.number) + ((e.title ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? "" : " · \(e.title!)"))
                            .font(.bv(14.5, .semibold)).foregroundColor(current ? Color(hex: 0xFF7A93) : C.text).lineLimit(2)
                    }
                    if let d = e.description, !d.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(d).font(.bv(13)).foregroundColor(Color(hex: 0xB9B7C6)).lineLimit(2).padding(.top, 3)
                    }
                    if e.access == "free" { Text(T.t("Miễn phí", "Free")).font(.bv(12, .semibold)).foregroundColor(C.ok) }
                }
                .padding(.leading, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: (UIScreen.main.bounds.width - 32) * 0.42 * 9 / 16)
        .padding(.horizontal, 16).padding(.vertical, 9)
        .background(current ? AnyView(LinearGradient(colors: [C.accent.opacity(0.14), .clear], startPoint: .leading, endPoint: .trailing)) : AnyView(Color.clear))
    }
}

/// Ba vach nhay (dang phat).
private struct EqBars: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.18)) { ctx in
            let t = Int(ctx.date.timeIntervalSinceReferenceDate / 0.18)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach([0, 2, 1], id: \.self) { k in
                    let h: CGFloat = [0.35, 0.9, 0.6, 1, 0.5][(t + k) % 5]
                    RoundedRectangle(cornerRadius: 1).fill(Color(hex: 0xFF7A93)).frame(width: 3, height: 12 * h)
                }
            }.frame(height: 12, alignment: .bottom)
        }
    }
}

private struct SheetTitle: View {
    let t: String
    let onClose: () -> Void
    var body: some View {
        HStack {
            Text(t).font(.bv(17, .bold)).foregroundColor(C.text).frame(maxWidth: .infinity, alignment: .leading)
            Ico(Ic.close, 14).frame(width: 32, height: 32).background(C.surface2).clipShape(Circle()).onTap(onClose)
        }
        .padding(.bottom, 12)
    }
}

/// Lua chon trong bang (.ss-opt) co dau ✓.
private struct SheetOpt: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        HStack {
            Text(text).font(.bv(15, on ? .semibold : .regular)).foregroundColor(on ? C.accent : C.text).frame(maxWidth: .infinity, alignment: .leading)
            if on { Ico(Ic.check, 18, C.accent) }
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .background(on ? C.surface2 : Color.clear).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onTap(action)
    }
}

/// Dong trong bang cai dat (.ss-list).
private struct SheetRow: View {
    let icon: IconDef
    let text: String
    let value: String
    let action: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            Ico(icon, 20, C.muted)
            Text(text).font(.bv(15)).foregroundColor(C.text).padding(.leading, 12).frame(maxWidth: .infinity, alignment: .leading)
            Text(value).font(.bv(14)).foregroundColor(C.muted)
            Ico(Ic.chev, 16, C.muted)
        }
        .padding(.horizontal, 6).padding(.vertical, 13)
        .onTap(action)
    }
}

/// Bo tron 2 goc trai (bang ben phai khi xoay ngang).
struct LeftRounded: Shape {
    var r: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + r), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.maxY), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Tap dang khoa: noi dung giong het lockHtml cua web.
private struct LockOverlay: View {
    let series: Series?
    let p: PlayInfo
    let busy: Bool
    var compact = false
    var topInset: CGFloat = 0
    let onCredit: () -> Void
    let onAd: () -> Void
    @EnvironmentObject var app: AppState
    private func msg2(guest: Bool, canAd: Bool) -> String {
        if canAd || !guest { return T.t("Vui lòng mở khoá trước.", "Please unlock first.") }
        if p.guestAd && p.unlocksLeft == 0 { return T.t("Hôm nay bạn đã mở hết số tập dành cho khách.", "You've used today's guest unlocks.") }
        if p.guestAd && p.adsLeft <= 0 { return T.t("Bạn đã xem hết lượt quảng cáo hôm nay.", "You've used all of today's ads.") }
        return T.t("Đăng nhập để mở khoá và xem tiếp.", "Sign in to unlock and keep watching.")
    }
    private func note(guest: Bool) -> String {
        let n = p.adsRemaining > 0 ? p.adsRemaining : max(1, p.adsPerUnlock)
        var left = T.t("Cần xem \(n) quảng cáo · còn \(p.adsLeft) lượt hôm nay.", "Needs \(n) ad(s) · \(p.adsLeft) left today.")
        if guest, let k = p.unlocksLeft { left = T.t("Tính là 1 trong \(k) tập còn được mở bằng quảng cáo hôm nay.", "Counts as 1 of the \(k) ad unlocks left today.") }
        var s = T.t("Mở tập \(p.number)", "Unlocks episode \(p.number)") + (guest ? T.t(", không cần đăng nhập", ", no sign-in needed") : "") + ". " + left
        if !compact { s += "\n" + T.t("Xem hết quảng cáo để mở tập (nút “Bỏ qua” ở góc trên bên phải sẽ huỷ lượt mở).", "Watch the whole ad to unlock (Skip at the top right cancels the unlock).") }
        return s
    }
    var body: some View {
        // Giong lockHtml web (2026-12-05): "Tap nay la noi dung tra phi", nut do xem quang cao + ghi chu,
        // link nho mo bang credit, nut bac "Mo khoa tat ca tap" luon sang trang Hoi vien (ca khach).
        let guest = p.needLogin
        let canAd = guest ? (p.guestAd && p.adsLeft > 0 && (p.unlocksLeft == nil || p.unlocksLeft! > 0)) : (p.unlockByAd && p.adsLeft > 0)
        let canCredit = guest ? (p.guestCredit && p.credits >= p.price) : true
        ZStack(alignment: .topLeading) {
            if let s = series { Cover(series: s, wide: s.wide) }
            Color(hex: 0x08080C, alpha: 0.88)
            GeometryReader { g in ScrollView {
                VStack(spacing: compact ? 6 : 11) {
                    VStack(spacing: 2) {
                        Text(T.t("Tập này là nội dung trả phí.", "This episode is premium content.")).font(.bv(compact ? 14.5 : 18, .heavy)).foregroundColor(.white)
                        Text(msg2(guest: guest, canAd: canAd)).font(.bv(compact ? 12.5 : 14.5)).foregroundColor(Color.white.opacity(0.78))
                    }.multilineTextAlignment(.center).padding(.bottom, compact ? 0 : 6)
                    if canAd {
                        LockPill(text: T.t("Xem quảng cáo để mở tập \(p.number)", "Watch Ad To Unlock Episode \(p.number)"), kind: 0, compact: compact, enabled: !busy, action: onAd)
                    } else if guest {
                        LockPill(text: T.t("Đăng nhập để mở khoá", "Sign in to unlock"), kind: 0, compact: compact) { UIState.shared.loginSheet = true }
                    }
                    if canCredit {
                        HStack(spacing: 4) {
                            Text(T.t("hoặc mở bằng", "or unlock with")).underline()
                            Coin(size: 13)
                            Text(T.t("\(T.num(p.price)) credit", "\(T.num(p.price)) credits")).underline()
                        }
                        .font(.bv(13, .semibold)).foregroundColor(Color.white.opacity(0.8))
                        .padding(.horizontal, 8).padding(.vertical, 2).contentShape(Rectangle())
                        .onTap { if !busy { onCredit() } }
                    }
                    LockPill(text: T.t("Mở khoá tất cả tập", "Unlock all episodes"), kind: 1, compact: compact) { UIState.shared.fullscreen = false; Router.shared.go(.vip) }
                }
                .padding(.horizontal, 18).padding(.vertical, compact ? 10 : 56).padding(.top, compact ? 24 : 0)
                .frame(width: g.size.width)
                .frame(minHeight: g.size.height)
            }.scrollDisabled(!compact) }
            BackCircle().padding(.top, compact ? 0 : topInset).padding(compact ? 6 : 12)
            // Vi credit: so credit + nut "+" (mo trang Nhan thuong)
            if !p.needLogin || p.guestCredit {
                HStack {
                    Spacer()
                    HStack(spacing: 5) {
                        Coin(size: 16)
                        Text(T.num(p.credits)).font(.bv(13, .bold)).foregroundColor(.white)
                        Text("+").font(.bv(14, .bold)).foregroundColor(Color(hex: 0x111111)).frame(width: 19, height: 19).background(Color.white).clipShape(Circle())
                    }
                    .padding(.leading, 10).padding(.trailing, 5).padding(.vertical, 4)
                    .background(Color.white.opacity(0.12)).clipShape(Capsule())
                    .onTap { Router.shared.go(.rewards) }
                }
                .padding(.top, compact ? 0 : topInset).padding(compact ? 10 : 14)
            }
        }
    }
}

/// Nut vien tron cua khung khoa tap: 0 = do, 1 = bac, 2 = mo.
private struct LockPill: View {
    let text: String
    let kind: Int
    var compact = false
    var enabled = true
    let action: () -> Void
    var body: some View {
        let bg: AnyShapeStyle = kind == 0 ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFF4A5C), Color(hex: 0xE81F3A)], startPoint: .leading, endPoint: .trailing))
            : kind == 1 ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xBFC0C7), Color(hex: 0xFFFFFF), Color(hex: 0xA9AAB3), Color(hex: 0xE6E6EB)], startPoint: .leading, endPoint: .trailing))
            : AnyShapeStyle(Color.white.opacity(0.12))
        Text(text).font(.bv(compact ? 13.5 : 15, kind == 2 ? .semibold : .bold)).foregroundColor(kind == 1 ? Color(hex: 0x1A1A1F) : .white)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 14).padding(.vertical, kind == 2 ? (compact ? 6 : 9) : (compact ? 8 : 12))
            .frame(width: min(320, UIScreen.main.bounds.width * (compact ? 0.78 : 0.84)))
            .background(bg).clipShape(Capsule())
            .opacity(enabled ? 1 : 0.6)
            .onTap { if enabled { action() } }
    }
}
