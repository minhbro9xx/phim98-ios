import SwiftUI
import AVFoundation

/// Quang cao co thuong: xem het video (hoac du so giay may chu yeu cau) roi tu nhan thuong.
/// purpose = "unlock" (mo tap episodeId) hoac "credit" (nhan credit). Can xem nhieu quang cao thi tu chay tiep.
struct AdView: View {
    let purpose: String
    let episodeId: Int?
    let onClose: (AdFinish?) -> Void
    @EnvironmentObject var app: AppState
    @StateObject private var m = PlayerModel()
    @State private var start: AdStart?
    @State private var left = -1
    @State private var claiming = false
    @State private var round = 0
    @State private var done = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let s = start {
                if s.ad?.src != nil {
                    VideoSurface(player: m.player).ignoresSafeArea()
                } else {
                    VStack(spacing: 10) {
                        Text("✦").font(.system(size: 56)).foregroundColor(C.gold)
                        Text(T.t("Nâng cấp VIP \(app.site?.siteName ?? "Phim98")", "Upgrade to \(app.site?.siteName ?? "Phim98") VIP")).font(.bv(24, .heavy)).foregroundColor(.white).multilineTextAlignment(.center)
                        Text(T.t("Xem toàn bộ phim, không quảng cáo, điểm danh nhận x\(app.site?.vipCheckinMultiplier ?? 2) credit.", "Watch everything, no ads, x\(app.site?.vipCheckinMultiplier ?? 2) check-in credits."))
                            .font(.bv(15)).foregroundColor(C.muted).multilineTextAlignment(.center)
                    }.padding(30)
                }
                VStack {
                    HStack {
                        Group {
                            if claiming { Text(T.t("Đang nhận thưởng…", "Claiming reward…")) }
                            else { Text(T.t("Quảng cáo · ", "Ad · ")) + Text("\(max(left, 0))").bold() + Text("s") }
                        }
                        .font(.bv(13.5)).foregroundColor(.white)
                        .padding(.horizontal, 14).padding(.vertical, 7).background(Color.black.opacity(0.6)).clipShape(Capsule())
                        Spacer()
                        if !claiming { WBtn(T.t("Bỏ qua", "Skip"), small: true) { close(nil) } }
                    }.padding(14)
                    Spacer()
                    if s.ad?.src != nil, let link = s.ad?.link, !link.isEmpty, let u = URL(string: link) {
                        WBtn("\(s.ad?.title ?? "") ›", kind: .primary) {
                            Task { _ = try? await Api.request("POST", "/api/ads/click", ["token": s.token]) }
                            UIApplication.shared.open(u)
                        }.padding(.bottom, 28)
                    }
                }
            } else {
                ProgressView().tint(C.accent)
            }
        }
        .task(id: round) { await run() }
        .onDisappear { m.stop() }
    }

    private func close(_ r: AdFinish?) {
        guard !done else { return }
        done = true; m.stop(); onClose(r)
    }

    private func run() async {
        start = nil; left = -1; claiming = false
        var req: [String: Any] = ["purpose": purpose]
        if let e = episodeId { req["episode_id"] = e }
        let s: AdStart
        do { s = try await Api.post("/api/ads/start", req) } catch { toastErr(error); close(nil); return }
        start = s
        let hasVideo = s.ad?.src != nil
        if let u = Api.url(s.ad?.src) { m.load(u) }
        let t0 = Date()
        while !Task.isCancelled && !done {
            let wall = Date().timeIntervalSince(t0)
            var l: Int
            if hasVideo && !m.failed && m.duration > 0 { l = m.ended ? 0 : Int((m.duration - m.time).rounded(.up)) }
            else { l = Int((Double(s.seconds) - wall).rounded(.up)) }
            // May chu tinh tu luc bat dau: cho du so giay may chu yeu cau truoc khi bao xong.
            if l <= 0 && wall < Double(s.seconds) - 1 { l = Int((Double(s.seconds) - 1 - wall).rounded(.up)) }
            left = max(0, l)
            if left == 0 { break }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        guard !done, !Task.isCancelled else { return }
        claiming = true
        do {
            let r: AdFinish = try await Api.post("/api/ads/finish", ["token": s.token])
            app.credits = r.credits
            if r.remaining > 0 {
                toast(T.t("Còn \(r.remaining) quảng cáo nữa để mở tập này", "\(r.remaining) more ad(s) to unlock this episode"))
                m.stop(); round += 1
                return
            }
            toast(r.reward > 0 ? T.t("+\(r.reward) credit từ quảng cáo", "+\(r.reward) credits from the ad") : T.t("Đã mở khoá tập phim", "Episode unlocked"))
            close(r)
        } catch { toastErr(error); close(nil) }
    }
}
