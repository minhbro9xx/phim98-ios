import SwiftUI

struct RootView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var router: Router
    @EnvironmentObject var ui: UIState

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            NavigationStack(path: $router.path) {
                VStack(spacing: 0) {
                    TopHeader()
                    ZStack {
                        switch router.tab {
                        case 1: VipView()
                        case 2: LibraryView()
                        case 3: MeView()
                        default: HomeView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .background(C.bg)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { r in
                    destination(r)
                        .background(C.bg.ignoresSafeArea())
                        .toolbar(.hidden, for: .navigationBar)
                }
            }
            .id(app.lang)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if showTabBar { TabBar() }
            }

            if let c = ui.confirm { ConfirmBox(c) }
            if let t = ui.toast {
                VStack { Spacer(); ToastView(t: t).padding(.bottom, showTabBar ? 90 : 40) }
                    .transition(.opacity).allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.2), value: ui.toast)
        .sheet(isPresented: $ui.loginSheet) { LoginSheet().presentationDetents([.medium, .large]) }
        .sheet(item: Binding(get: { ui.modal.map { ModalId(id: $0) } }, set: { ui.modal = $0?.id })) { m in
            AccountModal(kind: m.id).presentationDetents([.medium, .large])
        }
    }

    private var showTabBar: Bool {
        guard !ui.fullscreen else { return false }
        if case .player = router.path.last { return false }
        return true
    }

    @ViewBuilder private func destination(_ r: Route) -> some View {
        switch r {
        case .series(let id): SeriesView(id: id)
        case .player(let sid, let eid, let offline): PlayerView(seriesId: sid, epId: eid, offline: offline)
        case .search(let q): SearchView(initial: q)
        case .browse(let title, let o, let g, let s): BrowseView(title: title, orientation: o, genre: g, sort: s)
        case .ranking(let n): RankingView(newest: n)
        case .login(let reg): LoginView(register: reg)
        case .rewards: RewardsView()
        case .ledger: LedgerView()
        case .downloads: DownloadsView()
        }
    }
}

struct ModalId: Identifiable { let id: String }

/// Dau trang: logo, o tim kiem, nut qua (giong .topbar cua web).
struct TopHeader: View {
    @EnvironmentObject var router: Router
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image("Logo").resizable().frame(width: 30, height: 30).clipShape(RoundedRectangle(cornerRadius: 8))
                Brand(size: 19)
            }
            Button { router.go(.search("")) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(C.muted)
                    Text(T.t("Tìm phim…", "Search…")).font(.bv(14)).foregroundColor(C.muted)
                    Spacer()
                }
                .padding(.horizontal, 14).frame(height: 38)
                .background(C.surface).clipShape(Capsule())
            }.buttonStyle(.plain)
            Button { router.go(.rewards) } label: {
                Image(systemName: "gift").font(.system(size: 17, weight: .semibold)).foregroundColor(C.gold)
                    .frame(width: 38, height: 38).background(C.surface).clipShape(Circle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(C.line.opacity(0.6)).frame(height: 0.5) }
    }
}

struct Brand: View {
    var size: CGFloat
    var body: some View {
        (Text("Phim").foregroundColor(C.text) + Text("98").foregroundColor(C.accent)).font(.bv(size, .heavy))
    }
}

struct TabBar: View {
    @EnvironmentObject var router: Router
    var body: some View {
        let items: [(String, String, String)] = [
            ("house", "house.fill", T.t("Trang chủ", "Home")),
            ("sparkles", "sparkles", T.t("Hội viên", "VIP")),
            ("bookmark", "bookmark.fill", T.t("Danh sách", "My list")),
            ("person", "person.fill", T.t("Tôi", "Me")),
        ]
        HStack {
            ForEach(0..<items.count, id: \.self) { i in
                let on = router.path.isEmpty && router.tab == i
                Button { router.toTab(i) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: on ? items[i].1 : items[i].0).font(.system(size: 20, weight: on ? .semibold : .regular))
                        Text(items[i].2).font(.bv(11, on ? .bold : .medium))
                    }
                    .foregroundColor(on ? C.accent : C.muted)
                    .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 4)
                }.buttonStyle(.plain)
            }
        }
        .background(C.bg.opacity(0.97).ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(C.line.opacity(0.6)).frame(height: 0.5) }
    }
}

struct ToastView: View {
    let t: UIState.Toast
    var body: some View {
        Text(t.text).font(.bv(14, .medium)).foregroundColor(.white).multilineTextAlignment(.center)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(t.error ? Color(hex: 0x7A1F2B) : Color(hex: 0x2A2A38))
            .clipShape(RoundedRectangle(cornerRadius: 12)).shadow(radius: 8).padding(.horizontal, 30)
    }
}

struct ConfirmBox: View {
    let c: UIState.Confirm
    init(_ c: UIState.Confirm) { self.c = c }
    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { UIState.shared.confirm = nil }
            VStack(alignment: .leading, spacing: 12) {
                Text(c.title).font(.bv(18, .bold)).foregroundColor(C.text)
                Text(c.text).font(.bv(14)).foregroundColor(C.muted)
                HStack {
                    Spacer()
                    WBtn(T.t("Huỷ", "Cancel"), kind: .ghost, small: true) { UIState.shared.confirm = nil }
                    WBtn(c.ok, kind: .primary, small: true) { UIState.shared.confirm = nil; c.action() }
                }.padding(.top, 6)
            }
            .padding(20).frame(maxWidth: 400)
            .background(C.surface).clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(C.line, lineWidth: 1))
            .padding(24)
        }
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
