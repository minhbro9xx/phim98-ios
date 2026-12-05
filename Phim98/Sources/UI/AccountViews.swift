import SwiftUI

// Giong AccountScreens.kt ben Android: Hoi vien, Nhan thuong, Danh sach, Toi, hop thoai trang Toi, Lich su credit.

private func unitWord(_ u: String) -> String {
    switch u { case "day": return T.t("ngày", "day"); case "week": return T.t("tuần", "week"); case "year": return T.t("năm", "year"); default: return T.t("tháng", "month") }
}
private func unitName(_ p: Plan) -> String {
    switch p.unit { case "day": return T.t("Hàng ngày", "Daily"); case "week": return T.t("Hàng tuần", "Weekly"); case "year": return T.t("Hàng năm", "Yearly"); default: return T.t("Hàng tháng", "Monthly") }
}

// MARK: - Hoi vien (.sub-page)

struct VipView: View {
    var canBack = false
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @State private var sel: String? = nil
    private let ink = Color(hex: 0x18181B)
    private let grey = Color(hex: 0x6B6B74)

    private var plans: [Plan] { (app.site?.vipPlans ?? []).filter { $0.credits > 0 } }
    private var selId: String? { sel ?? (plans.first { $0.unit == "week" } ?? plans.first)?.id }
    private var maxDay: Double { plans.map { $0.days > 0 ? Double($0.credits) / Double($0.days) : 0 }.max() ?? 0 }
    private var mult: Int { app.site?.vipCheckinMultiplier ?? 2 }
    private var subtitle: String {
        if let u = app.user, u.vip { return T.t("Đang là hội viên · hết hạn \(T.date(u.vipUntil))", "Member · expires \(T.date(u.vipUntil))") }
        return T.t("Mọi tập phim. Không chờ đợi. Không quảng cáo.", "Every episode. No waiting. No ads.")
    }
    private func note(_ p: Plan) -> String {
        let md = maxDay
        let save: Int = md > 0 && p.days > 0 ? Int(((1 - Double(p.credits) / Double(p.days) / md) * 100).rounded()) : 0
        return save >= 5 ? T.t("Tiết kiệm \(save)%", "Save \(save)%") : T.t("Gia hạn khi hết hạn", "Renew when it ends")
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        feats
                        if plans.isEmpty {
                            EmptyState(text: T.t("Hãy nhận credit miễn phí mỗi ngày.", "Earn free credits every day."), btn: T.t("Nhận thưởng", "Rewards")) { Router.shared.go(.rewards) }
                        }
                    }
                    .padding(.bottom, 140)
                }
                if let p = plans.first(where: { $0.id == selId }) { buyBar(p) }
            }
        }
        .background(Color.white.ignoresSafeArea())
        .task { if app.user != nil { await app.refresh() } }
    }

    /// Thanh tren: quay lai · "Hoi vien" · Khoi phuc (giong app mau).
    private var topBar: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(T.t("Hội viên", "Membership")).font(.bv(18, .heavy)).foregroundColor(ink)
                HStack {
                    if canBack {
                        Ico(Ic.back, 22, ink).frame(width: 40, height: 40).contentShape(Rectangle()).onTap { Router.shared.back() }
                    }
                    Spacer()
                    Text(T.t("Khôi phục", "Restore")).font(.bv(15, .semibold)).foregroundColor(grey)
                        .padding(.horizontal, 8).padding(.vertical, 8).contentShape(Rectangle()).onTap { restore() }
                }
            }
            .frame(height: 52).padding(.horizontal, 8)
            Rectangle().fill(Color(hex: 0xECECF0)).frame(height: 1)
        }
        .background(Color.white.ignoresSafeArea(edges: .top))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(T.t("Xem không giới hạn", "Watch Without Limits")).font(.bv(31, .heavy)).foregroundColor(Color(hex: 0x111111))
            Text(subtitle).font(.bv(15)).foregroundColor(grey).lineSpacing(4).padding(.top, 6).padding(.bottom, 14)
            ForEach(plans) { (p: Plan) in
                PlanCard(p: p, on: p.id == selId, note: note(p)).onTap { sel = p.id }.padding(.bottom, 10)
            }
        }
        .padding(16).padding(.top, 6).padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(hex: 0xF4F4F6), Color(hex: 0xECECF0)], startPoint: .top, endPoint: .bottom))
        .clipShape(UnevenRounded(bottom: 26))
    }

    private var feats: some View {
        let m = mult
        let dlVip = app.site?.downloadVipOnly ?? false
        let name = app.site?.siteName ?? "Phim98"
        return VStack(alignment: .leading, spacing: 16) {
            if dlVip { Feat(hot: true, text: T.t("Tải tập phim về xem không cần mạng", "Download episodes to watch offline"), icon: Ic.down) }
            Feat(hot: !dlVip, text: T.t("Mở khoá mọi tập của mọi phim \(name)", "Unlimited access to every \(name) series"), icon: Ic.crown)
            Feat(hot: false, text: T.t("Phim mới cập nhật mỗi tuần", "New episodes every week"))
            Feat(hot: false, text: T.t("Không cần xem quảng cáo để mở tập", "Never watch an ad to unlock an episode"))
            Feat(hot: false, text: T.t("Điểm danh nhận x\(m) credit", "x\(m) credits from check-in"))
        }.padding(.horizontal, 16).padding(.vertical, 18)
    }

    private func buyBar(_ p: Plan) -> some View {
        let dark = LinearGradient(colors: [Color(hex: 0x2B2B31), Color(hex: 0x3F3F47), Color(hex: 0x74747D), Color(hex: 0x3A3A41), Color(hex: 0x24242A)], startPoint: .topLeading, endPoint: .bottomTrailing)
        return VStack(spacing: 0) {
            Rectangle().fill(Color(hex: 0xECECF0)).frame(height: 1)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Text(T.t("Đổi", "Use")).font(.bv(18, .heavy)).foregroundColor(.white)
                    Coin(size: 22)
                    Text(T.t("\(T.num(p.credits)) credit", "\(T.num(p.credits)) credits")).font(.bv(18, .heavy)).foregroundColor(.white)
                }
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(dark).clipShape(Capsule())
                    .onTap { buy(p) }
                Text(T.t("Nhận credit miễn phí ở mục Nhận thưởng.", "Earn free credits in Rewards.")).font(.bv(12.5)).foregroundColor(grey).padding(.top, 8)
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 10)
        }
        .background(Color.white)
    }

    private func restore() {
        guard app.loggedIn else { ui.loginSheet = true; return }
        Task {
            await app.refresh()
            if let u = app.user, u.vip { toast(T.t("Đang là hội viên · hết hạn \(T.date(u.vipUntil))", "Member · expires \(T.date(u.vipUntil))")) }
            else { toast(T.t("Tài khoản chưa có gói hội viên đang hoạt động.", "No active membership on this account.")) }
        }
    }

    private func buy(_ p: Plan) {
        guard app.loggedIn else { ui.loginSheet = true; return }
        let nm = p.name.trimmingCharacters(in: .whitespaces).isEmpty ? unitName(p) : p.name
        ui.ask(T.t("Đổi credit lấy VIP", "Use credits for VIP"),
               T.t("Dùng \(T.num(p.credits)) credit để mua \(nm)? Bạn đang có \(T.num(app.credits)) credit.",
                   "Use \(T.num(p.credits)) credits for the \(unitName(p)) plan? You have \(T.num(app.credits)) credits."),
               T.t("Đổi ngay", "Confirm")) {
            Task {
                do {
                    let r: VipResult = try await Api.post("/api/vip/buy", ["plan_id": p.id])
                    app.credits = r.credits
                    if var u = app.user { u.vip = true; u.vipUntil = r.vipUntil; u.credits = r.credits; app.user = u }
                    app.version += 1
                    toast(T.t("Đã kích hoạt VIP!", "VIP activated!"))
                    await app.refresh()
                } catch let e as ApiError where e.status == 402 {
                    ui.ask(T.t("Không đủ credit", "Not enough credits"), T.t("Nhận thêm credit miễn phí bằng điểm danh và xem quảng cáo.", "Earn free credits with daily check-in and ads."),
                           T.t("Nhận credit", "Earn credits")) { Router.shared.go(.rewards) }
                } catch { toastErr(error) }
            }
        }
    }
}

/// Chi bo tron 2 goc duoi.
struct UnevenRounded: Shape {
    var bottom: CGFloat
    func path(in r: CGRect) -> Path {
        let b = min(bottom, r.height / 2, r.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.maxX - b, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - b), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

private struct PlanCard: View {
    let p: Plan
    let on: Bool
    let note: String
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text((T.en || p.name.trimmingCharacters(in: .whitespaces).isEmpty ? unitName(p) : p.name).uppercased())
                    .font(.bv(12.5, .bold)).kerning(2.2).foregroundColor(Color(hex: 0x55555E))
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Coin(size: on ? 28 : 24).alignmentGuide(.lastTextBaseline) { d in d[.bottom] - 3 }.padding(.trailing, 2)
                    Text(T.num(p.credits)).font(.bv(on ? 30 : 26, .heavy)).foregroundColor(Color(hex: on ? 0x2A2A31 : 0x3A3A42))
                    Text(" /" + (p.count > 1 ? "\(p.count) " : "") + unitWord(p.unit)).font(.bv(14)).foregroundColor(Color(hex: 0x6B6B74))
                }.padding(.vertical, 4)
                Text("≈ \(T.vnd(p.vnd)) · \(note)").font(.bv(13)).foregroundColor(Color(hex: 0x6B6B74))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(on ? T.t("Đã chọn", "Selected") : T.t("Chọn", "Choose")).font(.bv(14, .bold)).foregroundColor(on ? .white : Color(hex: 0x111111))
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(on ? Color(hex: 0x111111) : Color.clear).clipShape(Capsule())
                .overlay(Capsule().stroke(on ? Color.clear : Color(hex: 0x3A3A42), lineWidth: 1))
                .padding(.leading, 10)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(
            ZStack {
                on ? Color(hex: 0xFBFBFD) : Color.white
                if on {
                    GeometryReader { g in
                        RadialGradient(colors: [Color(hex: 0xFF5C8C, alpha: 0.16), .clear], center: .topLeading, startRadius: 0, endRadius: g.size.width * 0.7)
                        RadialGradient(colors: [Color(hex: 0x50BEFF, alpha: 0.16), .clear], center: .topTrailing, startRadius: 0, endRadius: g.size.width * 0.7)
                    }
                }
            }
        )
        .clipShape(shape)
        .overlay(shape.stroke(Color(hex: on ? 0x9A9AA3 : 0xDCDCE2), lineWidth: 1))
    }
}

private struct Feat: View {
    let hot: Bool
    let text: String
    var icon: IconDef = Ic.check
    var body: some View {
        HStack(spacing: 12) {
            Ico(hot ? icon : Ic.check, 15, hot ? .white : Color(hex: 0x333333)).frame(width: 26, height: 26).background(hot ? Color(hex: 0xFF3D4F) : Color(hex: 0xECECF0)).clipShape(Circle())
            Text(text).font(.bv(hot ? 16 : 15, hot ? .bold : .regular)).foregroundColor(Color(hex: hot ? 0x111111 : 0x222222))
        }
    }
}

// MARK: - Nhan thuong (.rewards)

struct RewardsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @StateObject private var l = Loader<Tasks>.api("/api/me/tasks")
    @State private var showAd = false
    @State private var busy = false

    var body: some View {
        LoadBox(l: l, skeleton: { SkelList() }) { d in
            ScrollView { content(d).padding(16).padding(.bottom, 16) }
                .refreshable { await l.load() }
        }
        .task(id: app.version) { await l.load() }
        .fullScreenCover(isPresented: $showAd) {
            AdView(purpose: "credit", episodeId: nil) { r in showAd = false; if r != nil { Task { await l.load() } } }
                .environmentObject(app)
        }
    }

    @ViewBuilder private func content(_ d: Tasks) -> some View {
        let movies = Route.browse(title: T.t("Phim ngang 16:9", "16:9 movies"), orientation: "horizontal")
        let mult = app.site?.vipCheckinMultiplier ?? 2
        VStack(alignment: .leading, spacing: 16) {
            // iOS khong co nut Back cung
            Button { Router.shared.back() } label: { Ico(Ic.back, 20).frame(width: 34, height: 30, alignment: .leading).contentShape(Rectangle()) }
                .buttonStyle(.plain).padding(.bottom, -8)
            // So du
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(T.t("Số dư của tôi", "My balance")).font(.bv(13.5)).foregroundColor(Color(hex: 0xE9D9C0))
                    Text(T.num(d.credits)).font(.bv(34, .heavy)).foregroundColor(C.text)
                    if app.loggedIn {
                        Text(T.t("Lịch sử credit ›", "Credit history ›")).font(.bv(13.5, .semibold)).foregroundColor(C.gold).onTap { Router.shared.go(.ledger) }
                    } else if d.guest && d.credits > 0 {
                        Text(T.t("Đăng ký để giữ credit trên mọi thiết bị", "Sign up to keep credits on every device")).font(.bv(13.5, .semibold)).foregroundColor(C.gold)
                    } else {
                        Text(T.t("Credit dùng để mở khoá tập phim", "Credits unlock episodes")).font(.bv(13.5, .semibold)).foregroundColor(C.gold)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    Coin(size: 30).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).offset(y: -6)
                    Coin(size: 62).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).offset(x: -6)
                    Coin(size: 24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }.frame(width: 96, height: 80)
            }
            .padding(20)
            .background(LinearGradient(colors: [Color(hex: 0x4A2A10), Color(hex: 0x2A1630), Color(hex: 0x1B1626)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(C.gold.opacity(0.25), lineWidth: 1))

            // Diem danh 7 ngay
            WCard {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(T.t("Điểm danh 7 ngày", "7-day check-in")).font(.bv(17, .bold)).foregroundColor(C.text)
                        Text(d.streak > 0 ? T.t("Đã điểm danh liên tiếp \(d.streak) ngày", "\(d.streak)-day streak") : T.t("Điểm danh mỗi ngày, ngày càng nhiều credit", "Check in daily for growing rewards"))
                            .font(.bv(13.5)).foregroundColor(C.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Ico(Ic.cal, 24, C.gold)
                }
                HStack(spacing: 6) {
                    ForEach(Array(d.days.enumerated()), id: \.offset) { i, amt in
                        let done = i < d.done
                        let today = i == d.index && !d.checkedIn
                        let last = i == d.days.count - 1
                        VStack(spacing: 0) {
                            Text(T.t("Ngày \(i + 1)", "Day \(i + 1)")).font(.bv(10)).foregroundColor(C.muted).lineLimit(1).minimumScaleFactor(0.8)
                            ZStack {
                                if done { Ico(Ic.check3, 14, .white).frame(width: 24, height: 24).background(C.ok).clipShape(Circle()) }
                                else { Coin(size: last ? 32 : 24) }
                            }.frame(height: 36)
                            Text("+\(T.num(amt))").font(.bv(12.5, .bold)).foregroundColor(C.text)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(last ? AnyView(LinearGradient(colors: [C.accent.opacity(0.28), C.accent.opacity(0.08)], startPoint: .top, endPoint: .bottom)) : AnyView(C.surface2))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(today ? C.gold : C.line, lineWidth: 1))
                        .opacity(done ? 0.55 : 1)
                    }
                }.padding(.vertical, 16)
                if d.canEarn {
                    WBtn(d.checkedIn ? T.t("✓ Đã điểm danh hôm nay", "✓ Checked in today") : T.t("Điểm danh ngay +\(T.num(d.checkinCredits))", "Check in now +\(T.num(d.checkinCredits))"),
                         kind: d.checkedIn ? .normal : .primary, size: .xl, full: true, enabled: !d.checkedIn && !busy) { checkin() }
                } else {
                    WBtn(T.t("Đăng nhập để điểm danh", "Sign in to check in"), kind: .primary, size: .xl, full: true) { ui.loginSheet = true }
                }
            }

            // Doi credit lay tap phim
            HStack(spacing: 0) {
                Coin(size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T.t("Đổi credit lấy tập phim", "Spend credits on episodes")).font(.bv(16, .bold)).foregroundColor(C.text)
                    Text(T.t("Mỗi tập khoá chỉ từ \(app.site?.defaultEpPrice ?? 10) credit · bấm “Mở khoá” ngay trong trang xem",
                             "Locked episodes from \(app.site?.defaultEpPrice ?? 10) credits · tap “Unlock” on the watch page")).font(.bv(13.5)).foregroundColor(C.muted)
                }.padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
                WBtn(T.t("Xem phim", "Browse"), kind: .primary, size: .sm) { Router.shared.go(movies) }
            }
            .padding(18)
            .background(LinearGradient(colors: [C.gold.opacity(0.12), C.surface], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(C.gold.opacity(0.3), lineWidth: 1))
            .onTap { Router.shared.go(movies) }

            Text(T.t("Cách nhận credit miễn phí", "Ways to earn free credits")).font(.bv(17, .bold)).foregroundColor(C.text).padding(.top, 6)
            WCard(h: 16, v: 4) {
                if d.guest {
                    EarnRow(icon: Ic.user, tint: C.accent, title: T.t("Đăng ký tài khoản", "Create an account"),
                            sub: T.t("Tặng ngay +\(T.num(d.signupBonus)) · giữ credit, lịch sử trên mọi máy", "Get +\(T.num(d.signupBonus)) now · keep credits & history everywhere"), coin: false) {
                        WBtn(T.t("Đăng ký", "Sign up"), kind: .primary, size: .sm) { Router.shared.go(.login(register: true)) }
                    }
                }
                if let a = d.ads, a.enabled {
                    if d.guest { Line() }
                    EarnRow(icon: Ic.tv, tint: C.accent, title: T.t("Xem quảng cáo (\(d.adsLimit - d.adsLeft)/\(d.adsLimit))", "Watch ads (\(d.adsLimit - d.adsLeft)/\(d.adsLimit))"),
                            sub: T.t("+\(T.num(a.rewardCredits)) mỗi lượt", "+\(T.num(a.rewardCredits)) each"), coin: true) {
                        if d.canEarn {
                            WBtn(d.adsLeft > 0 ? T.t("Xem", "Watch") : T.t("Hết lượt", "None left"), kind: .primary, size: .sm, enabled: d.adsLeft > 0) { showAd = true }
                        } else {
                            WBtn(T.t("Đăng nhập", "Sign in"), size: .sm) { ui.loginSheet = true }
                        }
                    }
                }
                if d.guest || d.ads?.enabled == true { Line() }
                EarnRow(icon: Ic.crown, tint: C.gold, title: T.t("Hội viên VIP", "VIP membership"),
                        sub: T.t("Điểm danh x\(mult) credit, xem tất cả phim", "x\(mult) check-in credits, watch everything"), coin: false) {
                    WBtn(T.t("Xem gói", "See plans"), kind: .gold, size: .sm) { Router.shared.toTab(1) }
                }
            }
        }
    }

    private func checkin() {
        busy = true
        Task {
            do {
                let r: CheckinResult = try await Api.post("/api/checkin")
                app.credits = r.credits
                toast(T.t("Điểm danh ngày \(r.day): +\(r.amount) credit", "Day \(r.day) check-in: +\(r.amount) credits"))
                await l.load()
            } catch { toastErr(error) }
            busy = false
        }
    }
}

private struct EarnRow<A: View>: View {
    let icon: IconDef
    let tint: Color
    let title: String
    let sub: String
    let coin: Bool
    @ViewBuilder let action: () -> A
    var body: some View {
        HStack(spacing: 0) {
            Ico(icon, 20, tint).frame(width: 44, height: 44).background(C.surface2).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.bv(15.5, .bold)).foregroundColor(C.text)
                HStack(spacing: 4) {
                    if coin { Coin(size: 15) }
                    Text(sub).font(.bv(13)).foregroundColor(C.muted)
                }
            }.padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
            action()
        }
        .padding(.vertical, 14)
    }
}

// MARK: - Danh sach (.mylist)

struct ListView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @ObservedObject private var dl = Downloads.shared
    @StateObject private var l = Loader<Library>.api("/api/library")

    var body: some View {
        LoadBox(l: l, skeleton: { SkelList() }) { lib in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHead(title: T.t("Lịch sử xem", "Watch history"), top: 16, right: {
                        if !lib.history.isEmpty {
                            HStack(spacing: 5) {
                                Ico(Ic.trash, 16, C.muted)
                                Text(T.t("Xoá", "Clear")).font(.bv(13.5, .semibold)).foregroundColor(C.muted)
                            }
                            .padding(6)
                            .onTap {
                                ui.ask(T.t("Xoá lịch sử xem?", "Clear watch history?"),
                                       T.t("Danh sách phim đã xem và vị trí đang xem dở sẽ bị xoá.", "Your watched titles and resume positions will be removed."), T.t("Xoá", "Clear")) {
                                    Task {
                                        do { _ = try await Api.request("POST", "/api/history/clear"); Api.clearCache(); await l.load() } catch { toastErr(error) }
                                    }
                                }
                            }
                        }
                    })
                    if lib.history.isEmpty {
                        Text(T.t("Chưa xem phim nào.", "Nothing watched yet.")).font(.bv(15)).foregroundColor(C.muted).padding(.top, 2).padding(.bottom, 10)
                    }
                    ForEach(lib.history) { s in HistoryRow(s: s) }

                    if !dl.items.isEmpty || !dl.active.isEmpty {
                        SectionHead(T.t("Đã tải về", "Downloads"))
                        DownloadsList()
                    }

                    SectionHead(T.t("Danh sách của tôi", "My list"))
                    if lib.favorites.isEmpty {
                        EmptyState(icon: Ic.bookmark, title: T.t("Danh sách trống", "Your list is empty"),
                                   text: T.t("Bấm \"♡ Yêu thích\" ở trang phim để lưu phim xem sau.", "Tap \"♡ Favorite\" on a title to save it for later."),
                                   btn: T.t("Khám phá phim", "Explore titles")) { Router.shared.toTab(0) }
                    } else {
                        RowsGrid(items: lib.favorites, cols: 3) { _, s in Poster(s: s) }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .refreshable { await l.load() }
        }
        .task(id: app.version) { await l.load() }
    }
}

private struct HistoryRow: View {
    let s: Series
    var body: some View {
        let d = s.duration ?? 0
        HStack(spacing: 0) {
            Cover(series: s).frame(width: 64, height: 86).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                Text(s.title).font(.bv(15, .bold)).foregroundColor(C.text).lineLimit(2)
                Text(T.ep(s.epNumber ?? 1) + (d > 0 ? " · \(T.time(s.position ?? 0)) / \(T.time(d))" : "")).font(.bv(12.5)).foregroundColor(C.muted)
                ProgressLine(p: d > 0 ? (s.position ?? 0) / d : 0).padding(.top, 8)
            }.padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
            Ico(Ic.play, 15, C.text).frame(width: 36, height: 36).background(C.surface2).clipShape(Circle())
        }
        .padding(.vertical, 7)
        .onTap {
            if let ep = s.episodeId { Router.shared.go(.player(seriesId: s.id, epId: ep)) } else { Router.shared.go(.series(s.id)) }
        }
    }
}

/// Thanh tien do 3pt bo tron.
struct ProgressLine: View {
    let p: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(C.surface2)
                Capsule().fill(C.gradH).frame(width: g.size.width * min(1, max(0, p)))
            }
        }.frame(height: 3)
    }
}

private struct DownloadsList: View {
    @ObservedObject private var dl = Downloads.shared
    @EnvironmentObject var ui: UIState
    var body: some View {
        ForEach(dl.queued) { m in row(m, progress: dl.active[m.epId] ?? 0, done: false) }
        ForEach(dl.items) { m in row(m, progress: 1, done: true) }
    }
    private func row(_ m: DlItem, progress: Double, done: Bool) -> some View {
        let s = Series(id: m.seriesId, title: m.seriesTitle, cover: m.cover, orientation: m.wide ? "horizontal" : "vertical")
        return HStack(spacing: 0) {
            Cover(series: s).frame(width: 64, height: 86).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                Text(m.seriesTitle).font(.bv(15, .bold)).foregroundColor(C.text).lineLimit(1)
                Text(T.ep(m.number) + " · " + (done ? T.t("Đã tải", "Downloaded") + " · " + String(format: "%.1f MB", Double(dl.bytes(m.epId)) / 1048576)
                                                : T.t("Đang tải", "Downloading") + " \(Int(progress * 100))%")).font(.bv(12.5)).foregroundColor(C.muted)
                if !done { ProgressLine(p: progress).padding(.top, 8) }
            }.padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
            if done {
                Ico(Ic.trash, 16, C.muted).frame(width: 36, height: 36).background(C.surface2).clipShape(Circle())
                    .onTap {
                        ui.ask(T.t("Xoá tập đã tải?", "Delete download?"), T.t("Tập này sẽ bị xoá khỏi máy.", "This episode will be removed from the device."), T.t("Xoá", "Delete")) {
                            dl.remove(m.epId)
                        }
                    }
            }
        }
        .padding(.vertical, 7)
        .onTap { if done { Router.shared.go(.player(seriesId: m.seriesId, epId: m.epId, offline: true)) } }
    }
}

// MARK: - Toi (.profile)

struct MeView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @ObservedObject private var dl = Downloads.shared

    var body: some View {
        let u = app.user
        let id = u?.id ?? app.site?.me?.id
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 0) {
                    ZStack {
                        if u?.vip == true { C.goldGrad } else { C.grad }
                        if let u { Text(u.name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?").font(.bv(26, .bold)).foregroundColor(.white) }
                        else { Ico(Ic.user, 28, .white) }
                    }.frame(width: 62, height: 62).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(u?.name ?? T.t("Khách", "Guest")).font(.bv(20, .bold)).foregroundColor(C.text).lineLimit(1)
                            if u?.vip == true { Tag(text: "VIP", bg: C.gold.opacity(0.2), fg: C.gold) }
                        }
                        Text((id != nil && id! > 0 ? "ID: " + String(format: "%06d", id!) : T.t("Chưa đăng nhập", "Not signed in")) + (u != nil ? " · \(u!.email)" : ""))
                            .font(.bv(13)).foregroundColor(C.muted).lineLimit(1)
                    }.padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
                    if u == nil { WBtn(T.t("Đăng nhập", "Sign in"), kind: .primary, size: .sm) { ui.loginSheet = true } }
                }
                .padding(.top, 6)

                HStack(spacing: 0) {
                    Stat(label: T.t("Credit", "Credits")) {
                        HStack(spacing: 5) { Coin(size: 16); Text(T.num(app.credits)).font(.bv(15, .bold)).foregroundColor(C.text) }
                    } action: { Router.shared.go(.rewards) }
                    Rectangle().fill(C.line).frame(width: 1)
                    Stat(label: T.t("Hội viên", "Membership")) {
                        Text(u?.vip == true ? T.t("Đang dùng", "Active") : T.t("Chưa có", "None")).font(.bv(15, .bold)).foregroundColor(C.text)
                    } action: { Router.shared.toTab(1) }
                    Rectangle().fill(C.line).frame(width: 1)
                    Stat(label: T.t("Danh sách", "My list")) { Ico(Ic.bookmark, 17) } action: { Router.shared.toTab(2) }
                }
                .frame(height: 70)
                .background(C.surface).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(C.line, lineWidth: 1))

                if u?.vip != true {
                    HStack(spacing: 0) {
                        Ico(Ic.crown, 20, C.gold).frame(width: 40, height: 40).background(C.gold.opacity(0.2)).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(T.t("Tham gia Hội viên", "Join membership")).font(.bv(15.5, .bold)).foregroundColor(C.gold)
                            Text(T.t("Xem toàn bộ phim, không quảng cáo", "Watch everything, no ads")).font(.bv(13)).foregroundColor(C.text.opacity(0.85))
                        }.padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
                        WBtn(T.t("Tham gia", "Join"), kind: .gold, size: .sm) { Router.shared.toTab(1) }
                    }
                    .padding(16)
                    .background(LinearGradient(colors: [C.gold.opacity(0.25), C.gold.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(C.gold.opacity(0.35), lineWidth: 1))
                    .onTap { Router.shared.toTab(1) }
                }

                VStack(spacing: 0) {
                    ForEach(Array(rows(u).enumerated()), id: \.offset) { i, r in
                        if i > 0 { Line() }
                        HStack(spacing: 0) {
                            Ico(r.icon, 20, C.muted)
                            Text(r.label).font(.bv(15.5, .semibold)).foregroundColor(C.text).padding(.leading, 14).frame(maxWidth: .infinity, alignment: .leading)
                            if let v = r.value { Text(v).font(.bv(14)).foregroundColor(C.muted).padding(.trailing, 6) }
                            Ico(Ic.chev, 16, C.muted)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 52)
                        .onTap(r.action)
                    }
                }
                .background(C.surface).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(C.line, lineWidth: 1))

                Text("\(app.site?.siteName ?? "Phim98") · \(T.t("Phiên bản", "Version")) \(Api.version)").font(.bv(13)).foregroundColor(C.muted)
                    .frame(maxWidth: .infinity).padding(.top, 4)
            }
            .padding(16).padding(.bottom, 10)
        }
        .task { await app.refresh() }
    }

    private struct Row { let icon: IconDef; let label: String; let value: String?; let action: () -> Void }

    private func rows(_ u: User?) -> [Row] {
        var r: [Row] = []
        r.append(Row(icon: Ic.gift, label: T.t("Nhận thưởng", "Rewards"), value: nil) { Router.shared.go(.rewards) })
        if u != nil { r.append(Row(icon: Ic.wallet, label: T.t("Lịch sử credit", "Credit history"), value: nil) { Router.shared.go(.ledger) }) }
        r.append(Row(icon: Ic.down, label: T.t("Phim đã tải", "Downloads"), value: dl.items.isEmpty ? nil : "\(dl.items.count)") { Router.shared.toTab(2) })
        r.append(Row(icon: Ic.globe, label: T.t("Ngôn ngữ", "Language"), value: T.en ? "English" : "Tiếng Việt") { ui.modal = "lang" })
        r.append(Row(icon: Ic.gear, label: T.t("Cài đặt", "Settings"), value: nil) { ui.modal = "settings" })
        if u != nil { r.append(Row(icon: Ic.user, label: T.t("Tài khoản", "Account"), value: nil) { ui.modal = "account" }) }
        r.append(Row(icon: Ic.help, label: T.t("Trợ giúp & phản hồi", "Help & feedback"), value: nil) { ui.modal = "help" })
        r.append(Row(icon: Ic.shield, label: T.t("Chính sách quyền riêng tư", "Privacy policy"), value: nil) { openWeb("/privacy") })
        if u != nil {
            r.append(Row(icon: Ic.out, label: T.t("Đăng xuất", "Sign out"), value: nil) {
                ui.ask(T.t("Đăng xuất?", "Sign out?"), T.t("Bạn có thể đăng nhập lại bất cứ lúc nào.", "You can sign in again any time."), T.t("Đăng xuất", "Sign out")) {
                    Task {
                        _ = try? await Api.request("POST", "/api/auth/logout")
                        app.signOut(); await app.refresh(); Router.shared.toTab(0)
                    }
                }
            })
        }
        return r
    }
}

private struct Stat<V: View>: View {
    let label: String
    @ViewBuilder let value: () -> V
    let action: () -> Void
    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) { value() }
            Text(label).font(.bv(12.5)).foregroundColor(C.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onTap(action)
    }
}

func openWeb(_ path: String) {
    if let u = URL(string: (Api.url(path)?.absoluteString ?? "") + (T.en ? "?lang=en" : "")) { UIApplication.shared.open(u) }
}

// MARK: - Hop thoai cua trang Toi

struct AccountModals: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    var body: some View {
        switch ui.modal {
        case "lang":
            WebModal(onDismiss: { ui.modal = nil }) {
                ModalTitle(T.t("Chọn ngôn ngữ", "Choose language"))
                ForEach([("vi", "Tiếng Việt", "Vietnamese"), ("en", "English", "Tiếng Anh")], id: \.0) { code, name, sub in
                    let on = (code == "en") == T.en
                    HStack {
                        Text(name).font(.bv(15, .semibold)).foregroundColor(C.text).frame(maxWidth: .infinity, alignment: .leading)
                        Text(sub).font(.bv(13)).foregroundColor(C.muted)
                    }
                    .padding(16).background(C.surface2).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(on ? C.accent : C.line, lineWidth: 1))
                    .padding(.bottom, 10)
                    .onTap { ui.modal = nil; if !on { app.setLang(code) } }
                }
            }
        case "settings": SettingsModal()
        case "help":
            WebModal(onDismiss: { ui.modal = nil }) {
                ModalTitle(T.t("Trợ giúp & phản hồi", "Help & feedback"))
                ForEach(helpItems, id: \.0) { q, a in
                    Text(q).font(.bv(15, .semibold)).foregroundColor(C.text).padding(.top, 6)
                    Text(a).font(.bv(14)).foregroundColor(C.muted).lineSpacing(3).padding(.bottom, 6)
                }
                if let mail = app.site?.supportEmail, !mail.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(T.t("Góp ý hoặc báo lỗi: ", "Feedback or bugs: ") + mail).font(.bv(14)).foregroundColor(C.accent).padding(.top, 8)
                        .onTap { if let u = URL(string: "mailto:\(mail)") { UIApplication.shared.open(u) } }
                }
                ModalActions { WBtn(T.t("Đóng", "Close"), kind: .primary) { ui.modal = nil } }
            }
        case "account": AccountModal()
        default: EmptyView()
        }
    }

    private var helpItems: [(String, String)] { [
        (T.t("Mở khoá tập phim thế nào?", "How do I unlock episodes?"),
         T.t("Xem quảng cáo, dùng credit (nhận miễn phí ở mục Nhận thưởng) hoặc trở thành Hội viên để xem tất cả.", "Watch an ad, spend credits (free in Rewards) or become a member to watch everything.")),
        (T.t("Không đăng nhập có mất tập đã mở không?", "Do I lose unlocked episodes without an account?"),
         T.t("Không. Tập đã mở và phim đang xem được lưu trên máy này. Đăng ký tài khoản để giữ lại trên mọi thiết bị.", "No. Unlocked episodes and progress are saved on this device. Sign up to keep them on every device.")),
        (T.t("Phụ đề", "Subtitles"),
         T.t("Bấm nút CC trong trình phát để bật / tắt hoặc đổi ngôn ngữ phụ đề.", "Tap CC in the player to turn subtitles on/off or change language.")),
        (T.t("Tải phim xem offline", "Offline downloads"),
         T.t("Trong trình phát phim ngang, bấm nút tải về. Tập đã tải nằm ở mục Danh sách.", "In the movie player tap download. Downloads are in My list.")),
    ] }
}

private struct SettingsModal: View {
    @EnvironmentObject var ui: UIState
    @State private var sub = Prefs.autoSub
    @State private var mute = Prefs.muted
    @State private var notif = Prefs.notifyNew
    var body: some View {
        WebModal(onDismiss: { ui.modal = nil }) {
            ModalTitle(T.t("Cài đặt", "Settings"))
            SwitchRow(label: T.t("Tự bật phụ đề tiếng Việt", "Turn on subtitles automatically"), on: $sub).onChange(of: sub) { Prefs.autoSub = $0 }
            SwitchRow(label: T.t("Tắt tiếng khi mở phim", "Start videos muted"), on: $mute).onChange(of: mute) { Prefs.muted = $0 }
            SwitchRow(label: T.t("Báo khi phim trong Danh sách có tập mới", "Notify me about new episodes"), on: $notif).onChange(of: notif) { v in
                Prefs.notifyNew = v; NewEps.schedule(); if v { NewEps.askPermission() }
            }
            ModalActions { WBtn(T.t("Xong", "Done"), kind: .primary) { ui.modal = nil } }
        }
    }
}

private struct SwitchRow: View {
    let label: String
    @Binding var on: Bool
    var body: some View {
        HStack {
            Text(label).font(.bv(15)).foregroundColor(C.text).frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: $on).labelsHidden().tint(C.accent)
        }
        .padding(.vertical, 10)
    }
}

private struct AccountModal: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @State private var name = AppState.shared.user?.name ?? ""
    @State private var cur = ""
    @State private var next = ""
    @State private var err = ""
    @State private var delOpen = false
    @State private var delPass = ""
    @State private var delErr = ""
    @State private var contentH: CGFloat = 0
    var body: some View {
        WebModal(onDismiss: { ui.modal = nil }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ModalTitle(T.t("Tài khoản", "Account"))
                    Field(label: T.t("Tên hiển thị", "Display name"), value: Binding(get: { name }, set: { name = String($0.prefix(40)) }))
                    WBtn(T.t("Lưu tên", "Save name"), size: .sm) {
                        Task {
                            do {
                                _ = try await Api.request("POST", "/api/me/profile", ["name": name.trimmingCharacters(in: .whitespaces)])
                                ui.modal = nil; toast(T.t("Đã lưu.", "Saved.")); await app.refresh()
                            } catch { toastErr(error) }
                        }
                    }
                    Line().padding(.vertical, 18)
                    Field(label: T.t("Mật khẩu hiện tại", "Current password"), value: $cur, password: true)
                    Field(label: T.t("Mật khẩu mới (≥ 8 ký tự, có chữ và số)", "New password (8+ chars, letters & numbers)"), value: $next, password: true)
                    if !err.isEmpty { Text(err).font(.bv(13.5)).foregroundColor(Color(hex: 0xFF8095)) }
                    ModalActions {
                        WBtn(T.t("Đóng", "Close")) { ui.modal = nil }
                        WBtn(T.t("Đổi mật khẩu", "Change password"), kind: .primary, enabled: !cur.isEmpty && !next.isEmpty) {
                            Task {
                                do { _ = try await Api.request("POST", "/api/me/password", ["current": cur, "next": next]); ui.modal = nil; toast(T.t("Đã đổi mật khẩu.", "Password changed.")) }
                                catch { err = (error as? ApiError)?.message ?? error.localizedDescription }
                            }
                        }
                    }
                    Line().padding(.vertical, 18)
                    Text((delOpen ? "▾ " : "▸ ") + T.t("Xoá tài khoản", "Delete account")).font(.bv(15)).foregroundColor(C.muted).onTap { delOpen.toggle() }
                    if delOpen {
                        Text(T.t("Xoá vĩnh viễn tài khoản, credit, VIP, lịch sử xem và các tập đã mở khoá. Không thể khôi phục.",
                                 "Permanently deletes your account, credits, VIP, history and unlocked episodes. This cannot be undone."))
                            .font(.bv(13.5)).foregroundColor(C.muted).padding(.vertical, 12)
                        Field(label: T.t("Nhập mật khẩu để xác nhận", "Enter your password to confirm"), value: $delPass, password: true)
                        if !delErr.isEmpty { Text(delErr).font(.bv(13.5)).foregroundColor(Color(hex: 0xFF8095)).padding(.bottom, 8) }
                        Text(T.t("Xoá vĩnh viễn tài khoản", "Delete account permanently")).font(.bv(13.5, .semibold)).foregroundColor(Color(hex: 0xFF8095))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(C.surface2).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(C.line, lineWidth: 1))
                            .opacity(delPass.isEmpty ? 0.5 : 1)
                            .onTap {
                                guard !delPass.isEmpty else { return }
                                ui.ask(T.t("Xoá tài khoản?", "Delete account?"), T.t("Toàn bộ credit, VIP và lịch sử sẽ mất vĩnh viễn.", "All credits, VIP and history will be lost forever."), T.t("Xoá vĩnh viễn", "Delete forever")) {
                                    Task {
                                        do {
                                            _ = try await Api.request("POST", "/api/me/delete", ["password": delPass])
                                            ui.modal = nil; toast(T.t("Đã xoá tài khoản.", "Account deleted."))
                                            app.signOut(); await app.refresh(); Router.shared.toTab(0)
                                        } catch { delErr = (error as? ApiError)?.message ?? error.localizedDescription }
                                    }
                                }
                            }
                    }
                }
                .background(GeometryReader { g in Color.clear.preference(key: ContentH.self, value: g.size.height) })
            }
            .frame(height: contentH > 0 ? min(contentH, 560) : nil)
            .onPreferenceChange(ContentH.self) { contentH = $0 }
        }
        .onAppear { if app.user == nil { ui.modal = nil } }
    }
}

// MARK: - Lich su credit (.balance + seg)

private func kindLabel(_ k: String) -> String {
    switch k {
    case "topup": return T.t("Nạp credit", "Top-up")
    case "unlock": return T.t("Mở khoá tập", "Episode unlock")
    case "ad": return T.t("Xem quảng cáo", "Ad reward")
    case "checkin": return T.t("Điểm danh", "Check-in")
    case "bonus": return T.t("Quà tặng", "Bonus")
    case "vip": return T.t("Mua VIP", "VIP purchase")
    case "admin": return T.t("Điều chỉnh", "Adjustment")
    default: return k
    }
}

struct LedgerView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var l = Loader<Items<LedgerItem>> { try await Api.get("/api/me/ledger") }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Button { Router.shared.back() } label: { Ico(Ic.back, 20).frame(width: 34, height: 30, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain).padding(.bottom, 8)
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(T.t("Số dư credit", "Credit balance")).font(.bv(15)).foregroundColor(C.muted)
                        HStack(spacing: 7) {
                            Coin(size: 24)
                            Text(T.num(app.credits)).font(.bv(26, .heavy)).foregroundColor(C.text)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    WBtn(T.t("✦ Nhận credit miễn phí", "✦ Earn free credits")) { Router.shared.go(.rewards) }.fixedSize()
                }
                .padding(18)
                .background(LinearGradient(colors: [Color(hex: 0x2B1530), Color(hex: 0x1B1626)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(C.line, lineWidth: 1))
                Text(T.t("Lịch sử credit", "Credit history")).font(.bv(14, .semibold)).foregroundColor(C.text)
                    .frame(maxWidth: .infinity).frame(height: 38).background(C.surface2).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .padding(4).background(C.surface).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(C.line, lineWidth: 1))
                    .padding(.top, 20).padding(.bottom, 16)
                LoadBox(l: l, skeleton: { SkelList() }) { d in
                    if d.items.isEmpty { EmptyState(text: T.t("Chưa có giao dịch nào.", "No transactions yet.")) }
                    else {
                        VStack(spacing: 0) {
                            ForEach(Array(d.items.enumerated()), id: \.offset) { i, x in
                                if i > 0 { Line() }
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(kindLabel(x.kind)).font(.bv(15)).foregroundColor(C.text)
                                        Text([x.note, T.date(x.createdAt)].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: " · "))
                                            .font(.bv(12.5)).foregroundColor(C.muted)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                    Text((x.delta >= 0 ? "+" : "") + T.num(x.delta)).font(.bv(15, .bold)).foregroundColor(x.delta >= 0 ? C.ok : Color(hex: 0xFF8095))
                                }
                                .padding(.horizontal, 16).padding(.vertical, 12)
                            }
                        }
                        .background(C.surface).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(C.line, lineWidth: 1))
                    }
                }
            }
            .padding(16)
        }
        .task { await l.load() }
    }
}

/// Chieu cao noi dung, de hop thoai chi cao vua du (toi da 560) giong Android.
private struct ContentH: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
