import SwiftUI

// MARK: - Hoi vien (VIP)

struct VipView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @State private var sel: String? = nil
    @State private var busy = false

    var body: some View {
        let plans = app.site?.vipPlans ?? []
        let cur = plans.first { $0.id == sel } ?? plans.first { $0.unit == "year" } ?? plans.first
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(T.t("Hội viên \(app.site?.siteName ?? "Phim98")", "\(app.site?.siteName ?? "Phim98") VIP")).font(.bv(24, .heavy)).foregroundColor(C.text)
                    if app.isVip, let u = app.user {
                        Text(T.t("Bạn đang là VIP đến \(T.date(u.vipUntil))", "You're VIP until \(T.date(u.vipUntil))")).font(.bv(14, .semibold)).foregroundColor(C.gold)
                    } else {
                        Text(T.t("Xem toàn bộ phim, không quảng cáo.", "Watch everything, no ads.")).font(.bv(14)).foregroundColor(C.muted)
                    }
                }
                ForEach(plans) { p in
                    PlanCard(p: p, on: p.id == cur?.id).onTap { sel = p.id }
                }
                WCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Feat(T.t("Mở khoá toàn bộ tập phim", "Unlock every episode"))
                        Feat(T.t("Không quảng cáo", "No ads"))
                        Feat(T.t("Điểm danh nhận x\(app.site?.vipCheckinMultiplier ?? 2) credit", "x\(app.site?.vipCheckinMultiplier ?? 2) check-in credits"))
                        Feat(T.t("Tải phim xem offline", "Download to watch offline"))
                    }
                }
                Text(T.t("Credit nhận miễn phí bằng điểm danh mỗi ngày và xem quảng cáo.", "Credits are free: daily check-in and ads."))
                    .font(.bv(12.5)).foregroundColor(C.muted)
                WBtn(T.t("Nhận credit miễn phí", "Earn free credits"), icon: "gift") { Router.shared.go(.rewards) }
            }
            .padding(16).padding(.bottom, 90)
        }
        .safeAreaInset(edge: .bottom) {
            if let p = cur {
                VStack(spacing: 4) {
                    WBtn(T.t("Đổi \(CR) \(T.num(p.credits)) credit", "Use \(CR) \(T.num(p.credits)) credits"), kind: .white, full: true, enabled: !busy) { buy(p) }
                    Text(T.t("Bạn có \(CR) \(T.num(app.credits))", "You have \(CR) \(T.num(app.credits))")).font(.bv(12)).foregroundColor(C.muted)
                }.padding(.horizontal, 16).padding(.vertical, 10).background(C.bg.opacity(0.96))
            }
        }
    }

    private func buy(_ p: Plan) {
        guard app.loggedIn else { ui.loginSheet = true; return }
        ui.ask(T.t("Đổi credit lấy VIP?", "Use credits for VIP?"),
               T.t("Dùng \(T.num(p.credits)) credit để mua gói \(p.name) (\(T.unit(p.unit, p.count))).", "Spend \(T.num(p.credits)) credits on \(p.name) (\(T.unit(p.unit, p.count))))."),
               T.t("Đổi ngay", "Confirm")) {
            busy = true
            Task {
                do {
                    let r: VipResult = try await Api.post("/api/vip/buy", ["plan_id": p.id])
                    app.credits = r.credits
                    await app.refresh(); app.version += 1
                    toast(T.t("Đã lên VIP đến \(T.date(r.vipUntil))", "VIP until \(T.date(r.vipUntil))"))
                } catch let e as ApiError where e.status == 402 {
                    ui.ask(T.t("Không đủ credit", "Not enough credits"), T.t("Nhận thêm credit miễn phí bằng điểm danh và xem quảng cáo.", "Earn free credits with daily check-in and ads."), T.t("Nhận credit", "Earn credits")) { Router.shared.go(.rewards) }
                } catch { toastErr(error) }
                busy = false
            }
        }
    }
}

private struct PlanCard: View {
    let p: Plan
    let on: Bool
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(p.name).font(.bv(17, .bold)).foregroundColor(C.text)
                    if p.unit == "year" { Tag(text: T.t("TIẾT KIỆM", "BEST VALUE"), color: C.gold) }
                }
                Text("≈ \(T.vnd(p.vnd)) / \(T.unit(p.unit, p.count).lowercased())").font(.bv(13)).foregroundColor(C.muted)
            }
            Spacer()
            HStack(spacing: 4) { Coin(size: 18); Text(T.num(p.credits)).font(.bv(20, .heavy)).foregroundColor(C.gold) }
        }
        .padding(16)
        .background(on ? C.gold.opacity(0.10) : C.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? C.gold : C.line, lineWidth: on ? 1.5 : 1))
    }
}

private struct Feat: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundColor(C.gold)
            Text(t).font(.bv(14.5)).foregroundColor(C.text)
        }
    }
}

// MARK: - Nhan thuong

struct RewardsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @StateObject private var l = Loader<Tasks> { try await Api.get("/api/me/tasks") }
    @State private var showAd = false
    @State private var busy = false

    var body: some View {
        VStack(spacing: 0) {
            PageTitle(title: T.t("Nhận thưởng", "Rewards"))
            ScrollView {
                LoadView(loader: l) { t in content(t) }
            }.refreshable { await l.load(silent: true) }
        }
        .task(id: app.version) { await l.load(silent: l.value != nil) }
        .fullScreenCover(isPresented: $showAd) {
            AdView(purpose: "credit", episodeId: nil) { _ in showAd = false; Task { await l.load(silent: true) } }
        }
    }

    @ViewBuilder private func content(_ t: Tasks) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(T.t("Số dư của bạn", "Your balance")).font(.bv(13)).foregroundColor(.white.opacity(0.8))
                    HStack(spacing: 6) { Coin(size: 26); Text(T.num(app.credits)).font(.bv(30, .heavy)).foregroundColor(.white) }
                }
                Spacer()
                WBtn(T.t("Lịch sử", "History"), kind: .ghost, small: true) { if app.loggedIn { Router.shared.go(.ledger) } else { ui.loginSheet = true } }
            }
            .padding(18).background(C.grad).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            WCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(T.t("Điểm danh 7 ngày", "7-day check-in")).font(.bv(17, .bold)).foregroundColor(C.text)
                        Spacer()
                        if t.vipMult > 1 { Tag(text: "VIP x\(t.vipMult)", color: C.gold) }
                    }
                    HStack(spacing: 6) {
                        ForEach(Array(t.days.enumerated()), id: \.offset) { i, c in
                            let done = i < t.done || (t.checkedIn && i == t.index)
                            let today = i == t.index
                            VStack(spacing: 4) {
                                Text("+\(c)").font(.bv(13, .bold)).foregroundColor(done ? .white : C.gold)
                                Text(T.t("N\(i + 1)", "D\(i + 1)")).font(.bv(10.5)).foregroundColor(done ? .white.opacity(0.85) : C.muted)
                            }
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(done ? AnyView(C.gradH) : AnyView(C.surface2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(today && !t.checkedIn ? C.gold : .clear, lineWidth: 1.5))
                        }
                    }
                    WBtn(t.checkedIn ? T.t("Hôm nay đã điểm danh", "Checked in today") : T.t("Điểm danh nhận +\(t.checkinCredits)", "Check in for +\(t.checkinCredits)"),
                         kind: .primary, full: true, enabled: !t.checkedIn && !busy && t.canEarn) { checkin() }
                }
            }

            WCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(T.t("Nhiệm vụ", "Tasks")).font(.bv(17, .bold)).foregroundColor(C.text)
                    if let a = t.ads, a.enabled {
                        EarnRow(icon: "play.rectangle.fill", title: T.t("Xem quảng cáo", "Watch an ad"),
                                sub: T.t("Còn \(t.adsLeft)/\(t.adsLimit) lượt hôm nay", "\(t.adsLeft)/\(t.adsLimit) left today"), reward: "+\(a.rewardCredits)",
                                btn: T.t("Xem", "Watch"), enabled: t.adsLeft > 0 && t.canEarn) { showAd = true }
                    }
                    if !app.loggedIn {
                        EarnRow(icon: "person.badge.plus", title: T.t("Đăng ký tài khoản", "Create an account"),
                                sub: T.t("Tặng \(t.signupBonus) credit, giữ credit khi đổi máy", "Get \(t.signupBonus) credits, keep them across devices"), reward: nil,
                                btn: T.t("Đăng ký", "Sign up"), enabled: true) { Router.shared.go(.login(register: true)) }
                    }
                }
            }
        }.padding(16).padding(.bottom, 20)
    }

    private func checkin() {
        busy = true
        Task {
            do {
                let r: CheckinResult = try await Api.post("/api/checkin")
                app.credits = r.credits
                toast(T.t("+\(r.amount) credit điểm danh", "+\(r.amount) check-in credits"))
                await l.load(silent: true)
            } catch { toastErr(error) }
            busy = false
        }
    }
}

private struct EarnRow: View {
    let icon: String
    let title: String
    let sub: String
    let reward: String?
    let btn: String
    let enabled: Bool
    let action: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 18)).foregroundColor(C.accent).frame(width: 40, height: 40).background(C.accent.opacity(0.14)).clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.bv(15, .semibold)).foregroundColor(C.text)
                    if let reward { HStack(spacing: 2) { Coin(size: 14); Text(reward).font(.bv(13, .bold)).foregroundColor(C.gold) } }
                }
                Text(sub).font(.bv(12.5)).foregroundColor(C.muted)
            }
            Spacer()
            WBtn(btn, kind: .primary, small: true, enabled: enabled, action: action)
        }
    }
}

// MARK: - Danh sach (lich su, da tai, yeu thich)

struct LibraryView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var router: Router
    @EnvironmentObject var ui: UIState
    @ObservedObject private var dl = Downloads.shared
    @StateObject private var l = Loader<Library> { try await Api.get("/api/library") }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    LoadView(loader: l) { lib in
                        VStack(alignment: .leading, spacing: 0) {
                            if !lib.history.isEmpty {
                                HStack {
                                    SectionHead(title: T.t("Đang xem", "Watching"))
                                    Button(T.t("Xoá", "Clear")) {
                                        ui.ask(T.t("Xoá lịch sử xem?", "Clear watch history?"), T.t("Danh sách đang xem sẽ trống.", "Your watching list will be emptied."), T.t("Xoá", "Clear")) {
                                            Task { _ = try? await Api.request("POST", "/api/history/clear"); await l.load(silent: true) }
                                        }
                                    }.font(.bv(13)).foregroundColor(C.muted).padding(.top, 14)
                                }
                                ForEach(lib.history) { s in
                                    HStack(spacing: 12) {
                                        Cover(series: s, width: 200).frame(width: 60, height: 84).clipShape(RoundedRectangle(cornerRadius: 9))
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(s.title).font(.bv(15, .semibold)).foregroundColor(C.text).lineLimit(1)
                                            if let n = s.epNumber { Text(T.t("Đang xem tập \(n)/\(s.epCount)", "Watching EP. \(n)/\(s.epCount)")).font(.bv(12.5)).foregroundColor(C.muted) }
                                        }
                                        Spacer()
                                        Image(systemName: "play.circle.fill").font(.system(size: 28)).foregroundColor(C.accent)
                                    }
                                    .padding(.vertical, 6)
                                    .onTap { if let ep = s.episodeId { router.go(.player(seriesId: s.id, epId: ep)) } else { router.go(.series(s.id)) } }
                                }
                            }
                            if !dl.items.isEmpty {
                                SectionHead(title: T.t("Đã tải về", "Downloaded"), more: T.t("Quản lý", "Manage")) { router.go(.downloads) }
                                Text(T.t("\(dl.items.count) tập · xem được khi không có mạng", "\(dl.items.count) episodes · play offline")).font(.bv(13)).foregroundColor(C.muted)
                            }
                            SectionHead(title: T.t("Yêu thích", "Favorites"))
                            if lib.favorites.isEmpty {
                                EmptyState(icon: "bookmark", title: T.t("Danh sách trống", "Your list is empty"),
                                           text: T.t("Bấm ♡ Yêu thích ở trang phim để lưu lại.", "Tap ♡ Save on a series to keep it here."),
                                           btn: T.t("Khám phá phim", "Explore")) { router.toTab(0) }
                            } else {
                                PGrid(items: lib.favorites, cols: gridCols(geo.size.width, base: 3)) { _, s in Poster(s: s).onTap { router.go(.series(s.id)) } }
                            }
                        }
                    }
                }.padding(.horizontal, 16).padding(.bottom, 24)
            }.refreshable { await l.load(silent: true) }
        }
        .task(id: app.version) { await l.load(silent: l.value != nil) }
    }
}

struct DownloadsView: View {
    @ObservedObject private var dl = Downloads.shared
    @EnvironmentObject var router: Router
    @EnvironmentObject var ui: UIState
    var body: some View {
        VStack(spacing: 0) {
            PageTitle(title: T.t("Phim đã tải", "Downloads"), sub: dl.sizeText)
            if dl.items.isEmpty && dl.active.isEmpty {
                EmptyState(icon: "arrow.down.circle", title: T.t("Chưa tải phim nào", "No downloads yet"), text: T.t("Mở trang phim rồi bấm \"Tải các tập mở\".", "Open a series and tap \"Download open\"."))
                Spacer()
            } else {
                List {
                    ForEach(dl.active.sorted(by: { $0.key < $1.key }), id: \.key) { id, p in
                        HStack {
                            Text(dl.titles[id] ?? "…").font(.bv(14)).foregroundColor(C.text)
                            Spacer()
                            ProgressView(value: p).frame(width: 90).tint(C.accent)
                        }.listRowBackground(C.surface)
                    }
                    ForEach(dl.items) { m in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(m.seriesTitle).font(.bv(15, .semibold)).foregroundColor(C.text)
                                Text(T.ep(m.number)).font(.bv(12.5)).foregroundColor(C.muted)
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.system(size: 26)).foregroundColor(C.accent)
                        }
                        .listRowBackground(C.surface)
                        .onTap { router.go(.player(seriesId: m.seriesId, epId: m.epId, offline: true)) }
                    }
                    .onDelete { idx in for i in idx { dl.remove(dl.items[i].epId) } }
                }
                .scrollContentBackground(.hidden)
            }
        }
    }
}

// MARK: - Toi

struct MeView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var router: Router
    @EnvironmentObject var ui: UIState
    @ObservedObject private var dl = Downloads.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "person.fill").font(.system(size: 30)).foregroundColor(.white)
                        .frame(width: 62, height: 62).background(C.grad).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.user?.name ?? T.t("Khách", "Guest")).font(.bv(20, .bold)).foregroundColor(C.text)
                        Text(app.user?.email ?? T.t("Chưa đăng nhập", "Not signed in")).font(.bv(13)).foregroundColor(C.muted)
                    }
                    Spacer()
                    if !app.loggedIn { WBtn(T.t("Đăng nhập", "Sign in"), kind: .primary, small: true) { ui.loginSheet = true } }
                }
                HStack(spacing: 0) {
                    Stat(top: AnyView(HStack(spacing: 4) { Coin(size: 16); Text(T.num(app.credits)).font(.bv(17, .bold)).foregroundColor(C.text) }), label: "Credit") { router.go(.rewards) }
                    Divider().frame(height: 34).background(C.line)
                    Stat(top: AnyView(Text(app.isVip ? "VIP" : T.t("Chưa có", "None")).font(.bv(17, .bold)).foregroundColor(app.isVip ? C.gold : C.text)), label: T.t("Hội viên", "VIP")) { router.toTab(1) }
                    Divider().frame(height: 34).background(C.line)
                    Stat(top: AnyView(Image(systemName: "bookmark").font(.system(size: 17)).foregroundColor(C.text)), label: T.t("Danh sách", "My list")) { router.toTab(2) }
                }
                .padding(.vertical, 12).background(C.surface).clipShape(RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(C.line, lineWidth: 1))

                if !app.loggedIn {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(T.t("Đăng ký nhận \(app.site?.signupBonus ?? 0) credit", "Sign up for \(app.site?.signupBonus ?? 0) credits")).font(.bv(15, .bold)).foregroundColor(Color(hex: 0x241a05))
                            Text(T.t("Lưu phim, giữ credit khi đổi máy", "Save titles, keep credits across devices")).font(.bv(12.5)).foregroundColor(Color(hex: 0x4a3a10))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundColor(Color(hex: 0x241a05))
                    }
                    .padding(16).background(C.goldGrad).clipShape(RoundedRectangle(cornerRadius: 16))
                    .onTap { router.go(.login(register: true)) }
                }

                VStack(spacing: 0) {
                    MenuRow(icon: "gift", text: T.t("Nhận thưởng", "Rewards")) { router.go(.rewards) }
                    MenuRow(icon: "list.bullet.rectangle", text: T.t("Lịch sử credit", "Credit history")) { if app.loggedIn { router.go(.ledger) } else { ui.loginSheet = true } }
                    MenuRow(icon: "arrow.down.circle", text: T.t("Phim đã tải", "Downloads"), value: dl.items.isEmpty ? nil : "\(dl.items.count)") { router.go(.downloads) }
                    MenuRow(icon: "globe", text: T.t("Ngôn ngữ", "Language"), value: app.lang == "en" ? "English" : "Tiếng Việt") { ui.modal = "lang" }
                    MenuRow(icon: "gearshape", text: T.t("Cài đặt", "Settings")) { ui.modal = "settings" }
                    if app.loggedIn { MenuRow(icon: "person.crop.circle", text: T.t("Tài khoản", "Account")) { ui.modal = "account" } }
                    MenuRow(icon: "questionmark.circle", text: T.t("Trợ giúp", "Help")) { ui.modal = "help" }
                    MenuRow(icon: "shield", text: T.t("Chính sách quyền riêng tư", "Privacy policy")) { openWeb("/privacy") }
                    MenuRow(icon: "c.circle", text: T.t("Bản quyền & báo cáo vi phạm", "Copyright & reports")) { openWeb("/copyright") }
                    if app.loggedIn {
                        MenuRow(icon: "rectangle.portrait.and.arrow.right", text: T.t("Đăng xuất", "Sign out"), danger: true) {
                            ui.ask(T.t("Đăng xuất?", "Sign out?"), T.t("Bạn có thể đăng nhập lại bất cứ lúc nào.", "You can sign in again any time."), T.t("Đăng xuất", "Sign out")) {
                                Task { _ = try? await Api.request("POST", "/api/auth/logout"); app.signOut(); await app.refresh() }
                            }
                        }
                    }
                }
                .background(C.surface).clipShape(RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(C.line, lineWidth: 1))

                Text("\(app.site?.siteName ?? "Phim98") · \(T.t("Phiên bản", "Version")) \(Api.version) (iOS)").font(.bv(12.5)).foregroundColor(C.muted).frame(maxWidth: .infinity)
            }.padding(16).padding(.bottom, 20)
        }
    }
}

private struct Stat: View {
    let top: AnyView
    let label: String
    let action: () -> Void
    var body: some View {
        VStack(spacing: 4) { top; Text(label).font(.bv(12.5)).foregroundColor(C.muted) }.frame(maxWidth: .infinity).onTap(action)
    }
}

struct MenuRow: View {
    let icon: String
    let text: String
    var value: String? = nil
    var danger = false
    let action: () -> Void
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 17)).foregroundColor(danger ? C.accent : C.muted).frame(width: 24)
            Text(text).font(.bv(15, .medium)).foregroundColor(danger ? C.accent : C.text)
            Spacer()
            if let value { Text(value).font(.bv(13)).foregroundColor(C.muted) }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(C.muted.opacity(0.7))
        }
        .padding(.horizontal, 16).frame(minHeight: 52).onTap(action)
    }
}

func openWeb(_ path: String) {
    if let u = Api.url(path) { UIApplication.shared.open(u) }
}

// MARK: - Hop thoai: ngon ngu, cai dat, tro giup, tai khoan

struct AccountModal: View {
    let kind: String
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    @State private var sub = Prefs.autoSub
    @State private var mute = Prefs.muted
    @State private var notif = Prefs.notifyNew
    @State private var name = ""
    @State private var cur = ""
    @State private var next = ""
    @State private var delPass = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch kind {
                case "lang":
                    Title(T.t("Ngôn ngữ", "Language"))
                    ForEach([("vi", "Tiếng Việt"), ("en", "English")], id: \.0) { code, label in
                        HStack { Text(label).font(.bv(16, .medium)); Spacer(); if app.lang == code { Image(systemName: "checkmark").foregroundColor(C.accent) } }
                            .padding(14).background(C.surface2).clipShape(RoundedRectangle(cornerRadius: 12))
                            .onTap { ui.modal = nil; app.setLang(code) }
                    }
                case "settings":
                    Title(T.t("Cài đặt", "Settings"))
                    Toggle(T.t("Tự bật phụ đề tiếng Việt", "Turn on subtitles automatically"), isOn: $sub).onChange(of: sub) { Prefs.autoSub = $0 }
                    Toggle(T.t("Tắt tiếng khi mở phim", "Start videos muted"), isOn: $mute).onChange(of: mute) { Prefs.muted = $0 }
                    Toggle(T.t("Báo khi phim trong Danh sách có tập mới", "Notify me about new episodes"), isOn: $notif).onChange(of: notif) { v in
                        Prefs.notifyNew = v; if v { NewEps.askPermission() }; NewEps.schedule()
                    }
                case "help":
                    Title(T.t("Trợ giúp", "Help"))
                    QA(T.t("Credit là gì?", "What are credits?"), T.t("Credit dùng để mở khoá tập phim và đổi lấy VIP. Nhận miễn phí bằng điểm danh mỗi ngày và xem quảng cáo.", "Credits unlock episodes and can be exchanged for VIP. Earn them free with daily check-in and ads."))
                    QA(T.t("VIP được gì?", "What does VIP include?"), T.t("Xem toàn bộ tập phim, không quảng cáo, điểm danh nhận nhiều credit hơn.", "Every episode, no ads, more check-in credits."))
                    QA(T.t("Xem phim không cần mạng?", "Watch offline?"), T.t("Mở trang phim, bấm \"Tải các tập mở\". Phim đã tải nằm ở Tôi → Phim đã tải.", "Open a series and tap \"Download open\". Find them in Me → Downloads."))
                    if let m = app.site?.supportEmail, !m.isEmpty {
                        Text(T.t("Liên hệ: \(m)", "Contact: \(m)")).font(.bv(14)).foregroundColor(C.accent).onTap { if let u = URL(string: "mailto:\(m)") { UIApplication.shared.open(u) } }
                    }
                case "account":
                    Title(T.t("Tài khoản", "Account"))
                    Field(label: T.t("Tên hiển thị", "Display name"), text: $name)
                    WBtn(T.t("Lưu tên", "Save name"), small: true) {
                        Task { do { _ = try await Api.request("POST", "/api/me/profile", ["name": name.trimmingCharacters(in: .whitespaces)]); toast(T.t("Đã lưu.", "Saved.")); await app.refresh() } catch { toastErr(error) } }
                    }
                    Divider().background(C.line)
                    Field(label: T.t("Mật khẩu hiện tại", "Current password"), text: $cur, secure: true)
                    Field(label: T.t("Mật khẩu mới", "New password"), text: $next, secure: true)
                    WBtn(T.t("Đổi mật khẩu", "Change password"), small: true) {
                        Task { do { _ = try await Api.request("POST", "/api/me/password", ["current": cur, "next": next]); ui.modal = nil; toast(T.t("Đã đổi mật khẩu.", "Password changed.")) } catch { toastErr(error) } }
                    }
                    Divider().background(C.line)
                    Text(T.t("Xoá tài khoản", "Delete account")).font(.bv(16, .bold)).foregroundColor(C.accent)
                    Text(T.t("Xoá vĩnh viễn tài khoản, credit, VIP, lịch sử xem. Không thể khôi phục.", "Permanently deletes your account, credits, VIP and history. This can't be undone.")).font(.bv(13)).foregroundColor(C.muted)
                    Field(label: T.t("Nhập mật khẩu để xác nhận", "Enter your password to confirm"), text: $delPass, secure: true)
                    WBtn(T.t("Xoá vĩnh viễn tài khoản", "Delete my account"), small: true) {
                        Task {
                            do { _ = try await Api.request("POST", "/api/me/delete", ["password": delPass]); ui.modal = nil; app.signOut(); await app.refresh(); toast(T.t("Đã xoá tài khoản.", "Account deleted.")) }
                            catch { toastErr(error) }
                        }
                    }
                default: EmptyView()
                }
            }
            .padding(20)
            .tint(C.accent)
            .font(.bv(15)).foregroundColor(C.text)
        }
        .background(C.surface.ignoresSafeArea())
        .onAppear { name = app.user?.name ?? "" }
    }
}

private struct Title: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.bv(22, .bold)).foregroundColor(C.text).padding(.bottom, 4) }
}

private struct QA: View {
    let q: String
    let a: String
    init(_ q: String, _ a: String) { self.q = q; self.a = a }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(q).font(.bv(15, .bold)).foregroundColor(C.text)
            Text(a).font(.bv(14)).foregroundColor(C.muted)
        }
    }
}

struct Field: View {
    let label: String
    @Binding var text: String
    var secure = false
    var email = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.bv(13, .medium)).foregroundColor(C.muted)
            Group {
                if secure { SecureField("", text: $text) } else { TextField("", text: $text) }
            }
            .font(.bv(15)).foregroundColor(C.text)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .keyboardType(email ? .emailAddress : .default)
            .padding(.horizontal, 14).frame(height: 46)
            .background(C.surface2).clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(C.line, lineWidth: 1))
        }
    }
}

// MARK: - Lich su credit

struct LedgerView: View {
    @StateObject private var l = Loader<Items<LedgerItem>> { try await Api.get("/api/me/ledger") }
    var body: some View {
        VStack(spacing: 0) {
            PageTitle(title: T.t("Lịch sử credit", "Credit history"))
            ScrollView {
                LoadView(loader: l) { d in
                    if d.items.isEmpty { EmptyState(icon: "list.bullet", title: T.t("Chưa có giao dịch", "No transactions yet")) }
                    LazyVStack(spacing: 0) {
                        ForEach(Array(d.items.enumerated()), id: \.offset) { _, x in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(x.note.isEmpty ? kindLabel(x.kind) : x.note).font(.bv(14.5, .medium)).foregroundColor(C.text)
                                    Text(T.dateTime(x.createdAt)).font(.bv(12)).foregroundColor(C.muted)
                                }
                                Spacer()
                                Text((x.delta > 0 ? "+" : "") + T.num(x.delta)).font(.bv(16, .bold)).foregroundColor(x.delta > 0 ? C.ok : C.accent)
                            }
                            .padding(.vertical, 12)
                            .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 0.5) }
                        }
                    }.padding(.horizontal, 16)
                }
            }
        }
        .task { await l.load() }
    }
    private func kindLabel(_ k: String) -> String {
        switch k {
        case "checkin": return T.t("Điểm danh", "Check-in")
        case "ad": return T.t("Xem quảng cáo", "Ad reward")
        case "unlock": return T.t("Mở khoá tập", "Episode unlock")
        case "vip": return T.t("Mua VIP", "VIP purchase")
        case "bonus": return T.t("Quà tặng", "Bonus")
        default: return k
        }
    }
}
