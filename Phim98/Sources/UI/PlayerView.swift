import SwiftUI
import AVFoundation

/// Man hinh xem phim. Phim doc = reel (vuot len/xuong doi tap); phim ngang = khung 16:9 + danh sach tap ben duoi.
struct PlayerView: View {
    let seriesId: Int
    let offline: Bool
    @State private var cur: Int
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @ObservedObject private var dl = Downloads.shared
    @StateObject private var m = PlayerModel()
    @State private var detail: SeriesDetail?
    @State private var info: PlayInfo?
    @State private var lockInfo: PlayInfo?
    @State private var loadErr: String?
    @State private var busy = false
    @State private var fav = false
    @State private var panel: String?        // "eps" | "speed" | "subs"
    @State private var adFor: Int?
    @State private var controls = true
    @State private var fullscreen = false
    @State private var dragY: CGFloat = 0
    @State private var reload = 0
    @State private var tab = 0
    private let saveTimer = Timer.publish(every: 10, on: .main, in: .common).autoconnect()

    init(seriesId: Int, epId: Int, offline: Bool) {
        self.seriesId = seriesId; self.offline = offline
        _cur = State(initialValue: epId)
    }

    private var series: Series? { detail?.series }
    private var episodes: [Episode] { detail?.episodes ?? [] }
    private var wide: Bool { series?.wide ?? (dl.item(cur)?.wide ?? false) }
    private var curEp: Episode? { episodes.first { $0.id == cur } }
    private var title: String { series?.title ?? dl.item(cur)?.seriesTitle ?? "" }
    private var number: Int { curEp?.number ?? info?.number ?? dl.item(cur)?.number ?? 0 }

    var body: some View {
        Group {
            if wide { wideLayout } else { reelLayout }
        }
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden(fullscreen || !wide)
        .task { await loadDetail() }
        .task(id: "\(cur)-\(reload)-\(app.version)") { await loadEpisode() }
        .onChange(of: m.ended) { e in if e { next() } }
        .onDisappear { saveHistory(); m.stop(); if fullscreen { setFullscreen(false) } }
        .onReceive(saveTimer) { _ in if m.playing { saveHistory() } }
        .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
            PlayerPanel(kind: panel ?? "", episodes: episodes, cur: cur, m: m) { e in panel = nil; go(e.id) }
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(item: Binding(get: { adFor.map { AdTarget(id: $0) } }, set: { adFor = $0?.id })) { t in
            AdView(purpose: "unlock", episodeId: t.id) { r in adFor = nil; if r != nil { reload += 1 } }
        }
    }

    // MARK: Phim doc (reel)

    private var reelLayout: some View {
        GeometryReader { g in
            ZStack {
                Color.black
                videoArea(fill: true)
                    .offset(y: dragY)
                    .gesture(DragGesture(minimumDistance: 20)
                        .onChanged { v in if abs(v.translation.height) > abs(v.translation.width) { dragY = v.translation.height * 0.5 } }
                        .onEnded { v in
                            let h = v.translation.height
                            withAnimation(.easeOut(duration: 0.2)) { dragY = 0 }
                            if h < -90 { next() } else if h > 90 { prev() }
                        })
                if lockInfo == nil && info?.youtube != true {
                    // Lop phu: ten phim, phu de, nut ben phai, thanh tua
                    VStack {
                        HStack { BackCircle(); Spacer() }.padding(.horizontal, 12).padding(.top, 6)
                        Spacer()
                        if let t = m.cueText { SubText(t: t).padding(.bottom, 8) }
                        HStack(alignment: .bottom) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(title).font(.bv(16, .bold)).foregroundColor(.white).lineLimit(1)
                                Text(T.ep(number) + (episodes.isEmpty ? "" : " / \(episodes.count)")).font(.bv(13)).foregroundColor(.white.opacity(0.8))
                            }
                            Spacer()
                            VStack(spacing: 18) {
                                SideBtn(icon: fav ? "heart.fill" : "heart", label: T.t("Yêu thích", "Save"), tint: fav ? C.accent : .white) { toggleFav() }
                                SideBtn(icon: "list.bullet", label: T.t("Tập", "Eps")) { panel = "eps" }
                                SideBtn(icon: m.subOn ? "captions.bubble.fill" : "captions.bubble", label: "CC") { m.subOn.toggle() }
                                SideBtn(icon: m.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", label: m.muted ? T.t("Bật tiếng", "Unmute") : T.t("Tắt tiếng", "Mute")) { m.setMuted(!m.muted) }
                                if !offline, let e = curEp, let s = series {
                                    SideBtn(icon: dl.isDone(e.id) ? "checkmark.circle.fill" : "arrow.down.circle", label: T.t("Tải", "Save")) {
                                        if dl.isDone(e.id) { toast(T.t("Tập này đã tải về.", "Already downloaded.")) } else { dl.start(series: s, ep: e); toast(T.t("Đang tải tập \(e.number)…", "Downloading EP. \(e.number)…")) }
                                    }
                                }
                            }
                        }.padding(.horizontal, 14)
                        SeekBar(m: m).padding(.horizontal, 14).padding(.bottom, 8)
                    }
                    if !m.playing && info != nil && !m.ended {
                        Image(systemName: "play.fill").font(.system(size: 44)).foregroundColor(.white.opacity(0.85)).allowsHitTesting(false)
                    }
                }
                if lockInfo == nil && info?.youtube == true { VStack { HStack { BackCircle(); Spacer() }.padding(12); Spacer() } }
                if let p = lockInfo { LockOverlay(series: series, p: p, busy: busy, onCredit: { unlockCredit(p) }, onAd: { adFor = p.id }) }
                if let e = loadErr { ErrorBox(text: e) { reload += 1 }.background(Color.black) }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: Phim ngang

    private var wideLayout: some View {
        GeometryReader { g in
            if fullscreen {
                playerBox.frame(width: g.size.width, height: g.size.height).ignoresSafeArea()
            } else {
                VStack(spacing: 0) {
                    playerBox.frame(width: g.size.width, height: g.size.width * 9 / 16)
                    WideBelow(title: title, episodes: episodes, cur: cur, fav: fav, tab: $tab, series: series,
                              onFav: toggleFav, onShare: share, onEp: { go($0.id) })
                        .background(C.bg)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
    }

    private var playerBox: some View {
        ZStack {
            Color.black
            videoArea(fill: false).onTap { withAnimation(.easeOut(duration: 0.15)) { controls.toggle() } }
            if let t = m.cueText { VStack { Spacer(); SubText(t: t).padding(.bottom, controls ? 52 : 14) }.allowsHitTesting(false) }
            if controls && lockInfo == nil && info?.youtube != true { wideControls }
            if info?.youtube == true { VStack { HStack { BackCircle(action: backAction); Spacer() }.padding(8); Spacer() } }
            if let p = lockInfo { LockOverlay(series: series, p: p, busy: busy, compact: !fullscreen, onCredit: { unlockCredit(p) }, onAd: { adFor = p.id }) }
            if let e = loadErr { ErrorBox(text: e) { reload += 1 }.background(Color.black) }
        }
        .clipped()
        .task(id: "\(controls)-\(m.playing)-\(panel ?? "")") {
            // Tu an thanh dieu khien sau 3,5 giay khi dang phat.
            guard controls, m.playing, panel == nil else { return }
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if !Task.isCancelled { withAnimation { controls = false } }
        }
    }

    private var wideControls: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.65), .clear, .clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    BackCircle(action: backAction)
                    Text("\(title) · \(T.ep(number))").font(.bv(15, .semibold)).foregroundColor(.white).lineLimit(1)
                    Spacer()
                    Button { panel = "speed" } label: { Image(systemName: "gearshape.fill").foregroundColor(.white).font(.system(size: 18)) }
                }.padding(.horizontal, 10).padding(.top, fullscreen ? 14 : 8)
                Spacer()
                HStack(spacing: 46) {
                    Button { prev() } label: { Image(systemName: "backward.end.fill").font(.system(size: 22)) }
                    Button { m.toggle() } label: { Image(systemName: m.playing ? "pause.fill" : "play.fill").font(.system(size: 38)) }
                    Button { next() } label: { Image(systemName: "forward.end.fill").font(.system(size: 22)) }
                }.foregroundColor(.white)
                Spacer()
                VStack(spacing: 2) {
                    SeekBar(m: m)
                    HStack(spacing: 14) {
                        Text("\(T.time(m.time)) / \(T.time(m.duration))").font(.bv(12, .medium)).foregroundColor(.white.opacity(0.9))
                        Spacer()
                        Button { m.subOn.toggle() } label: { Image(systemName: m.subOn ? "captions.bubble.fill" : "captions.bubble") }
                        Button { m.setMuted(!m.muted) } label: { Image(systemName: m.muted ? "speaker.slash.fill" : "speaker.wave.2.fill") }
                        if fullscreen { Button { panel = "eps" } label: { Image(systemName: "list.bullet") } }
                        Button { setFullscreen(!fullscreen) } label: { Image(systemName: fullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
                    }.font(.system(size: 17)).foregroundColor(.white)
                }.padding(.horizontal, fullscreen ? 24 : 12).padding(.bottom, fullscreen ? 16 : 8)
            }
        }
    }

    @ViewBuilder private func videoArea(fill: Bool) -> some View {
        if info?.youtube == true, let id = info?.src { YoutubeView(id: id).id(id) }
        else {
            if wide { VideoSurface(player: m.player, fill: fill) }
            else { VideoSurface(player: m.player, fill: fill).onTap { m.toggle() } }
        }
    }

    private func backAction() { if fullscreen { setFullscreen(false) } else { Router.shared.back() } }

    private func setFullscreen(_ on: Bool) {
        fullscreen = on
        ui.fullscreen = on
        Orientation.set(landscape: on)
    }

    // MARK: Du lieu

    private func loadDetail() async {
        guard !offline || detail == nil else { return }
        if offline { return }
        if let d: SeriesDetail = try? await Api.get("/api/series/\(seriesId)") { detail = d; fav = d.favorite }
    }

    private func loadEpisode() async {
        loadErr = nil; lockInfo = nil
        // Tap da tai ve: phat file tren may (khong can mang).
        if offline, let item = dl.item(cur), FileManager.default.fileExists(atPath: Downloads.file(cur).path) {
            info = PlayInfoLocal.make(item)
            m.load(Downloads.file(cur))
            m.loadSubs([], offlineFile: item.subs["vi"].map { Downloads.dir.appendingPathComponent($0) } ?? item.subs.values.first.map { Downloads.dir.appendingPathComponent($0) })
            return
        }
        do {
            let p: PlayInfo = try await Api.get("/api/episodes/\(cur)/play")
            info = p
            if p.youtube { m.stop(); m.cues = []; return }
            // Da tai ve roi thi phat ban tren may cho nhanh.
            if let item = dl.item(cur) {
                m.load(Downloads.file(cur), start: detail?.history?.episodeId == cur ? (detail?.history?.position ?? 0) : 0)
                m.loadSubs([], offlineFile: item.subs.values.first.map { Downloads.dir.appendingPathComponent($0) })
            } else if let u = Api.url(p.src) {
                m.load(u, start: detail?.history?.episodeId == cur ? (detail?.history?.position ?? 0) : 0)
                m.loadSubs(p.subtitles)
            }
        } catch let e as ApiError where e.status == 402 {
            m.stop()
            if let d = e.data, let p = try? Api.decoder.decode(PlayInfo.self, from: d) { lockInfo = p; info = nil }
        } catch let e as ApiError where e.status == 0 {
            // Mat mang: con ban da tai thi phat ban do.
            if let item = dl.item(cur) {
                info = PlayInfoLocal.make(item)
                m.load(Downloads.file(cur))
                m.loadSubs([], offlineFile: item.subs.values.first.map { Downloads.dir.appendingPathComponent($0) })
            } else { loadErr = e.message }
        } catch { loadErr = (error as? ApiError)?.message ?? error.localizedDescription }
    }

    private func saveHistory() {
        guard !offline, info != nil, m.time > 1 else { return }
        let ep = cur, pos = m.time
        Task { _ = try? await Api.request("POST", "/api/history", ["episode_id": ep, "position": pos]) }
    }

    private func go(_ id: Int) { guard id != cur else { return }; saveHistory(); cur = id }
    private func next() {
        if offline {
            let list = dl.items.filter { $0.seriesId == seriesId }.sorted { $0.number < $1.number }
            if let i = list.firstIndex(where: { $0.epId == cur }), i + 1 < list.count { go(list[i + 1].epId) }
            return
        }
        if let i = episodes.firstIndex(where: { $0.id == cur }), i + 1 < episodes.count { go(episodes[i + 1].id) }
        else if !episodes.isEmpty { toast(T.t("Đây là tập cuối.", "This is the last episode.")) }
    }
    private func prev() {
        if offline {
            let list = dl.items.filter { $0.seriesId == seriesId }.sorted { $0.number < $1.number }
            if let i = list.firstIndex(where: { $0.epId == cur }), i > 0 { go(list[i - 1].epId) }
            return
        }
        if let i = episodes.firstIndex(where: { $0.id == cur }), i > 0 { go(episodes[i - 1].id) }
    }

    private func unlockCredit(_ p: PlayInfo) {
        busy = true
        Task {
            do {
                let r: UnlockResult = try await Api.post("/api/episodes/\(p.id)/unlock")
                app.credits = r.credits
                toast(T.t("Đã mở khoá tập \(p.number)", "EP. \(p.number) unlocked"))
                reload += 1
                if let d: SeriesDetail = try? await Api.get("/api/series/\(seriesId)") { detail = d }
            } catch let e as ApiError where e.status == 402 {
                ui.ask(T.t("Không đủ credit", "Not enough credits"), T.t("Nhận thêm credit miễn phí bằng điểm danh và xem quảng cáo.", "Earn free credits with daily check-in and ads."), T.t("Nhận credit", "Earn credits")) { Router.shared.go(.rewards) }
            } catch { toastErr(error) }
            busy = false
        }
    }

    private func toggleFav() {
        Task {
            do {
                let r: FavResult = try await Api.post("/api/favorites/\(seriesId)")
                fav = r.favorite
                if r.favorite { NewEps.askPermission() }
                toast(r.favorite ? T.t("Đã lưu vào Danh sách", "Saved to My list") : T.t("Đã bỏ khỏi Danh sách", "Removed from My list"))
            } catch { toastErr(error) }
        }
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

/// Tao PlayInfo cho tap da tai (phat offline).
enum PlayInfoLocal {
    static func make(_ m: DlItem) -> PlayInfo? {
        let json = "{\"id\":\(m.epId),\"number\":\(m.number),\"series_id\":\(m.seriesId),\"title\":\"\",\"access\":\"offline\"}"
        return try? Api.decoder.decode(PlayInfo.self, from: Data(json.utf8))
    }
}

private struct SubText: View {
    let t: String
    var body: some View {
        Text(t).font(.bv(16, .semibold)).foregroundColor(.white).multilineTextAlignment(.center)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Color.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 6))
            .padding(.horizontal, 24)
    }
}

private struct SideBtn: View {
    let icon: String
    let label: String
    var tint: Color = .white
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 26)).foregroundColor(tint).shadow(color: .black.opacity(0.5), radius: 3)
                Text(label).font(.bv(11, .semibold)).foregroundColor(.white).shadow(color: .black.opacity(0.6), radius: 2)
            }
        }.buttonStyle(.plain)
    }
}

/// Phan duoi trinh phat phim ngang: ten, nut, tab Danh sach tap / Gioi thieu.
private struct WideBelow: View {
    let title: String
    let episodes: [Episode]
    let cur: Int
    let fav: Bool
    @Binding var tab: Int
    let series: Series?
    let onFav: () -> Void
    let onShare: () -> Void
    let onEp: (Episode) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Text(title.uppercased()).font(.bv(18, .heavy)).foregroundColor(C.text).lineLimit(2)
                    Spacer()
                    Button(action: onFav) { Image(systemName: fav ? "bookmark.fill" : "bookmark").frame(width: 40, height: 40).background(C.surface2).clipShape(Circle()) }
                    Button(action: onShare) { Image(systemName: "square.and.arrow.up").frame(width: 40, height: 40).background(C.surface2).clipShape(Circle()) }
                }.foregroundColor(C.text)
                Picker("", selection: $tab) {
                    Text(T.t("Danh sách tập", "Episodes")).tag(0)
                    Text(T.t("Giới thiệu", "About")).tag(1)
                }.pickerStyle(.segmented)
                if tab == 0 {
                    LazyVStack(spacing: 10) {
                        ForEach(episodes) { e in
                            HStack(spacing: 12) {
                                ZStack {
                                    if let u = e.thumbURL { AsyncImage(url: u) { i in i.resizable().scaledToFill() } placeholder: { C.surface2 } } else { C.surface2 }
                                    if e.locked { Image(systemName: "lock.fill").foregroundColor(.white).padding(6).background(Color.black.opacity(0.5)).clipShape(Circle()) }
                                }
                                .frame(width: 128, height: 72).clipShape(RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(e.id == cur ? C.accent : .clear, lineWidth: 2))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(T.ep(e.number) + ((e.title ?? "").isEmpty ? "" : " · \(e.title ?? "")")).font(.bv(14.5, .semibold)).foregroundColor(e.id == cur ? C.accent : C.text).lineLimit(2)
                                    if e.access == "free" { Text(T.t("Miễn phí", "Free")).font(.bv(12, .semibold)).foregroundColor(C.ok) }
                                    else if e.locked { Text(T.t("Cần mở khoá", "Locked")).font(.bv(12)).foregroundColor(C.muted) }
                                }
                                Spacer()
                            }.onTap { onEp(e) }
                        }
                    }
                } else {
                    Text(series?.description ?? "").font(.bv(14)).foregroundColor(C.text.opacity(0.85)).lineSpacing(4)
                    if let s = series { FlowChips(items: s.genreList) }
                }
            }.padding(16)
        }
    }
}

/// Bang chon: danh sach tap / toc do / phu de.
private struct PlayerPanel: View {
    let kind: String
    let episodes: [Episode]
    let cur: Int
    @ObservedObject var m: PlayerModel
    let onEp: (Episode) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if kind == "eps" {
                    Text(T.t("Danh sách tập", "Episodes")).font(.bv(19, .bold))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 8)], spacing: 8) {
                        ForEach(episodes) { e in
                            ZStack(alignment: .topTrailing) {
                                Text("\(e.number)").font(.bv(15, .bold)).foregroundColor(.white).frame(maxWidth: .infinity, minHeight: 44)
                                    .background(e.id == cur ? AnyView(C.gradH) : AnyView(C.surface2)).clipShape(RoundedRectangle(cornerRadius: 10))
                                if e.locked { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundColor(C.muted).padding(5) }
                            }.onTap { onEp(e) }
                        }
                    }
                } else {
                    Text(T.t("Tốc độ phát", "Playback speed")).font(.bv(19, .bold))
                    HStack(spacing: 8) {
                        ForEach([Float(0.75), 1, 1.25, 1.5, 2], id: \.self) { r in
                            Text(r == 1 ? T.t("Thường", "Normal") : String(format: "%gx", r)).font(.bv(14, .semibold))
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(m.rate == r ? AnyView(C.gradH) : AnyView(C.surface2)).clipShape(RoundedRectangle(cornerRadius: 10))
                                .onTap { m.setRate(r) }
                        }
                    }
                    Toggle(T.t("Phụ đề tiếng Việt", "Subtitles"), isOn: $m.subOn).tint(C.accent)
                }
            }.padding(20).foregroundColor(C.text)
        }.background(C.surface.ignoresSafeArea())
    }
}

/// Lop khoa tap: mo bang credit / xem quang cao / VIP / dang nhap (giong lockHtml cua web).
private struct LockOverlay: View {
    let series: Series?
    let p: PlayInfo
    let busy: Bool
    var compact = false
    let onCredit: () -> Void
    let onAd: () -> Void
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState

    var body: some View {
        let bonus = T.num(app.site?.signupBonus ?? 0)
        let n = p.adsRemaining > 0 ? p.adsRemaining : p.adsPerUnlock
        let adLabel = n > 1 ? T.t("Xem \(n) quảng cáo để mở", "Watch \(n) ads to unlock") : T.t("Xem quảng cáo để mở", "Watch an ad to unlock")
        ZStack {
            if let s = series { Cover(series: s, wide: s.wide).blur(radius: 6) }
            Color(hex: 0x08080C, alpha: 0.85)
            ScrollView {
                VStack(spacing: compact ? 7 : 11) {
                    Image(systemName: "lock.fill").font(.system(size: compact ? 26 : 38)).foregroundColor(.white)
                    Text(T.t("Tập \(p.number) đang khoá", "EP. \(p.number) is locked")).font(.bv(19, .bold)).foregroundColor(.white)
                    if p.needLogin {
                        let canAd = p.guestAd && p.adsLeft > 0 && (p.unlocksLeft == nil || (p.unlocksLeft ?? 0) > 0)
                        if canAd {
                            Text(T.t("Không cần đăng nhập: xem quảng cáo là mở được ngay", "No sign-in needed: watch an ad to unlock now") + (p.unlocksLeft.map { T.t(" (còn \($0) tập hôm nay)", " (\($0) left today)") } ?? "") + ".")
                                .font(.bv(14)).foregroundColor(C.muted).multilineTextAlignment(.center)
                            WBtn(adLabel, kind: .primary, icon: "play.fill", enabled: !busy, action: onAd).frame(width: 260)
                            if p.guestCredit && p.credits >= p.price {
                                WBtn(T.t("Mở khoá — \(T.num(p.price)) credit (có \(T.num(p.credits)))", "Unlock — \(T.num(p.price)) credits (have \(T.num(p.credits)))"), enabled: !busy, action: onCredit).frame(width: 260)
                            }
                            Text(T.t("hoặc đăng nhập để dùng credit / VIP", "or sign in to use credits / VIP")).font(.bv(12.5)).foregroundColor(C.muted)
                            HStack(spacing: 8) {
                                WBtn(T.t("Đăng nhập", "Sign in"), small: true) { ui.loginSheet = true }
                                WBtn(T.t("Đăng ký — tặng \(bonus) credit", "Sign up — get \(bonus) credits"), small: true) { Router.shared.go(.login(register: true)) }
                            }
                        } else {
                            let pre = p.guestAd && p.unlocksLeft == 0 ? T.t("Hôm nay bạn đã mở hết số tập dành cho khách. ", "You've used today's guest unlocks. ")
                                : (p.guestAd && p.adsLeft <= 0 ? T.t("Bạn đã xem hết lượt quảng cáo hôm nay. ", "You've used all of today's ads. ") : "")
                            Text(pre + T.t("Đăng nhập để mở khoá và xem tiếp.", "Sign in to unlock and keep watching.")).font(.bv(14)).foregroundColor(C.muted).multilineTextAlignment(.center)
                            WBtn(T.t("Đăng nhập", "Sign in"), kind: .primary) { ui.loginSheet = true }.frame(width: 260)
                            WBtn(T.t("Đăng ký — tặng \(bonus) credit", "Sign up — get \(bonus) credits")) { Router.shared.go(.login(register: true)) }.frame(width: 260)
                        }
                    } else {
                        Text(T.t("Bạn đang có \(T.num(p.credits)) credit", "You have \(T.num(p.credits)) credits")).font(.bv(14)).foregroundColor(C.muted)
                        WBtn(T.t("Mở khoá — \(T.num(p.price)) credit", "Unlock — \(T.num(p.price)) credits"), kind: .primary, enabled: !busy, action: onCredit).frame(width: 260)
                        if p.unlockByAd && p.adsLeft > 0 {
                            WBtn(adLabel + T.t(" (còn \(p.adsLeft) lượt)", " (\(p.adsLeft) left)"), icon: "play.fill", enabled: !busy, action: onAd).frame(width: 260)
                        }
                        WBtn(T.t("Đổi credit lấy VIP", "Use credits for VIP"), kind: .gold) { Router.shared.toTab(1) }.frame(width: 260)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.vertical, compact ? 14 : 70)
            }
            VStack { HStack { BackCircle(); Spacer() }.padding(12); Spacer() }
        }
    }
}
