import SwiftUI

/// Khung app giong Root() ben Android: thanh dau (tru trinh phat), noi dung, thanh tab duoi, hop thoai, bang dang nhap, toast.
struct RootView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var router: Router
    @EnvironmentObject var ui: UIState

    private var isPlayer: Bool { if case .player = router.top { return true }; return false }
    private var active: Int {
        switch router.top {
        case nil: return router.tab
        case .rewards: return -1
        case .vip: return 1
        case .ledger, .login: return 3
        default: return 0
        }
    }
    private var vipPage: Bool { router.top == .vip || (router.top == nil && router.tab == 1) }
    private var showTabs: Bool { !(isPlayer && ui.fullscreen) }

    var body: some View {
        ZStack {
            (vipPage ? Color.white : C.bg).ignoresSafeArea()
            VStack(spacing: 0) {
                if !isPlayer && !vipPage && !(ui.headerHidden && router.top == nil && router.tab == 0) {
                    TopHeader(onRewards: router.top == .rewards).transition(.move(edge: .top).combined(with: .opacity))
                }
                NavigationStack(path: $router.path) {
                    tabContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(C.bg)
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: Route.self) { r in
                            destination(r)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(C.bg.ignoresSafeArea())
                                .toolbar(.hidden, for: .navigationBar)
                        }
                }
                if showTabs { TabBar(active: active, light: vipPage) }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)

            AccountModals()
            if let c = ui.confirm {
                WebModal(onDismiss: { ui.confirm = nil }) {
                    ModalTitle(c.title)
                    Text(c.text).font(.bv(15)).foregroundColor(C.muted)
                    ModalActions {
                        WBtn(T.t("Huỷ", "Cancel")) { ui.confirm = nil }
                        WBtn(c.ok, kind: .primary) { ui.confirm = nil; c.action() }
                    }
                }
            }
            LoginSheet()
            if let t = ui.toast {
                VStack { Spacer(); ToastView(t: t).padding(.bottom, (showTabs ? 58 : 0) + 16) }
                    .transition(.opacity.combined(with: .move(edge: .bottom))).allowsHitTesting(false)
            }
        }
        .id(app.lang)
        .preferredColorScheme(vipPage ? .light : .dark)
    }

    @ViewBuilder private var tabContent: some View {
        switch router.tab {
        case 1: VipView()
        case 2: ListView()
        case 3: MeView()
        default: HomeView()
        }
    }

    @ViewBuilder private func destination(_ r: Route) -> some View {
        switch r {
        case .series(let id): SeriesView(id: id)
        case .player(let sid, let eid, let offline): PlayerView(seriesId: sid, epId: eid, offline: offline)
        case .search(let q): SearchView(q: q)
        case .browse(let title, let o, let g, let s): BrowseView(title: title, orientation: o, genre: g, sort: s)
        case .ranking(let n): RankingView(newest: n)
        case .login(let reg): LoginView(register: reg)
        case .rewards: RewardsView()
        case .ledger: LedgerView()
        case .vip: VipView(canBack: true)
        }
    }
}

/// Thanh dau (#top): logo, o tim kiem, nut qua.
struct TopHeader: View {
    let onRewards: Bool
    @EnvironmentObject var router: Router
    @EnvironmentObject var ui: UIState
    @FocusState private var focus: Bool
    @State private var hint = -1
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                // Kieu app mau: chi icon logo, khong chu.
                Image("Logo").resizable().frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onTap { router.toTab(0) }
                HStack(spacing: 8) {
                    Ico(Ic.search, 17, C.muted)
                    ZStack(alignment: .leading) {
                        if ui.searchText.isEmpty {
                            Text(hint >= 0 && hint < ui.searchHints.count ? ui.searchHints[hint] : T.t("Tìm phim…", "Search…"))
                                .font(.bv(15)).foregroundColor(C.muted).lineLimit(1)
                        }
                        TextField("", text: $ui.searchText).font(.bv(15)).foregroundColor(C.text).tint(C.accent)
                            .submitLabel(.search).autocorrectionDisabled().focused($focus)
                            .onSubmit {
                                focus = false
                                let q = ui.searchText.trimmingCharacters(in: .whitespaces)
                                guard !q.isEmpty else { return }
                                if case .search = router.top { router.replace(.search(q)) } else { router.go(.search(q)) }
                            }
                    }
                }
                .padding(.horizontal, 12).frame(height: 36).background(C.surface2).clipShape(Capsule())
                Button { router.go(.rewards) } label: {
                    Ico(Ic.gift, 20, C.gold).frame(width: 36, height: 36).background(C.surface).clipShape(Circle())
                        .overlay(Circle().stroke(onRewards ? C.gold : C.line, lineWidth: 1))
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 14).frame(height: 54)
            Line()
        }
        .background(C.bg.opacity(0.96).ignoresSafeArea(edges: .top))
        // Goi y xoay vong ten phim moi 2,5 giay.
        .task(id: ui.searchHints) {
            hint = -1
            guard !ui.searchHints.isEmpty else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if Task.isCancelled { break }
                hint = (hint + 1) % max(ui.searchHints.count, 1)
            }
        }
    }
}

/// Ten "Phim" + "98" to mau chuyen sac.
struct Brand: View {
    var size: CGFloat
    @EnvironmentObject var app: AppState
    var body: some View {
        let name = app.site?.siteName ?? "Phim98"
        let digits = String(name.reversed().prefix { $0.isNumber }.reversed())
        HStack(spacing: 0) {
            Text(digits.isEmpty ? name : String(name.dropLast(digits.count))).font(.bv(size, .heavy)).kerning(-0.3).foregroundColor(C.text)
            if !digits.isEmpty {
                Text(digits).font(.bv(size, .heavy)).kerning(-0.3).foregroundColor(.clear)
                    .overlay(C.gradH.mask(Text(digits).font(.bv(size, .heavy)).kerning(-0.3)))
            }
        }.lineLimit(1).fixedSize()
    }
}

/// Thanh tab duoi (#tabs).
struct TabBar: View {
    let active: Int
    var light = false
    @EnvironmentObject var router: Router
    var body: some View {
        let items: [(String, [String])] = [
            (T.t("Trang chủ", "Home"), [Ic.HOME]),
            (T.t("Hội viên", "Membership"), [Ic.SPARK2, "M19 2.5v3M17.5 4h3"]),
            (T.t("Danh sách", "My list"), [Ic.BOOKMARK]),
            (T.t("Tôi", "Me"), [Ic.USER_C, Ic.USER_B]),
        ]
        VStack(spacing: 0) {
            if light { Rectangle().fill(Color(hex: 0xECECF0)).frame(height: 1) } else { Line() }
            HStack(spacing: 0) {
                ForEach(0..<items.count, id: \.self) { i in
                    let on = active == i
                    // Kieu app mau: chi icon, khong chu.
                    TabIcon(paths: items[i].1, on: on).scaleEffect(1.15)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .accessibilityLabel(items[i].0)
                        .onTap { router.toTab(i) }
                }
            }
            .frame(height: 54)
        }
        .background((light ? Color.white : C.bg.opacity(0.97)).ignoresSafeArea(edges: .bottom))
    }
}

struct ToastView: View {
    let t: UIState.Toast
    var body: some View {
        Text(t.text).font(.bv(15, .medium)).foregroundColor(C.text).multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 11)
            .background(t.error ? Color(hex: 0x5A1F2C) : Color(hex: 0x2A2A38))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxWidth: 360).padding(.horizontal, 16)
    }
}

// Cho phep vuot tu mep trai de quay lai du da an thanh dieu huong.
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
