import SwiftUI

/// Cac man hinh co the mo (ngan xep dieu huong giong Nav ben Android).
enum Route: Hashable {
    case series(Int)
    /// offline = phat tap da tai (khong can mang).
    case player(seriesId: Int, epId: Int, offline: Bool = false)
    case search(String)
    case browse(title: String, orientation: String? = nil, genre: String? = nil, sort: String? = nil)
    case ranking(newest: Bool)
    case login(register: Bool)
    case rewards
    case ledger
    /// Trang Hoi vien mo tu khung khoa tap (co nut quay lai).
    case vip
}

/// Trang thai dung chung: cau hinh site, nguoi dung, so credit.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()
    @Published var site: Site?
    @Published var user: User?
    @Published var credits = 0
    /// Tang len de cac man hinh tai lai du lieu (sau khi dang nhap / mo khoa).
    @Published var version = 0
    @Published var lang = Prefs.lang

    var loggedIn: Bool { user != nil }

    /// Tai lai cau hinh; mang cham thi thu lai vai lan (tranh trang Hoi vien trong).
    func refreshRetry(_ times: Int = 4) async {
        for i in 0..<times {
            if await refresh() { return }
            try? await Task.sleep(nanoseconds: UInt64(1_500_000_000 * (i + 1)))
        }
    }

    @discardableResult
    func refresh() async -> Bool {
        guard let s: Site = try? await Api.get("/api/site") else { return false }
        site = s
        user = s.user
        credits = s.user?.credits ?? s.me?.credits ?? 0
        if s.user == nil && Prefs.token != nil && !Prefs.guest {
            // Token thanh vien da het han: quay ve che do khach.
            Prefs.token = s.me?.token; Prefs.guest = true
        }
        if let t = s.me?.token, Prefs.guest { Prefs.token = t }
        if let m = ShotMode.mockUser { user = m; credits = m.credits }
        return true
    }

    func signedIn(_ r: AuthResult) {
        Api.clearCache()
        if let t = r.token { Prefs.token = t; Prefs.guest = false }
        user = r.user
        credits = r.user?.credits ?? credits
        version += 1
    }

    func signOut() {
        Api.clearCache()
        Prefs.token = nil; Prefs.guest = true
        user = nil; credits = 0
        version += 1
    }

    /// Doi ngon ngu: ve lai toan bo giao dien (giong recreate() ben Android).
    func setLang(_ code: String) {
        Prefs.lang = code
        lang = code
        version += 1
    }
}

@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab = 0
    @Published var path: [Route] = []
    var top: Route? { path.last }
    func go(_ r: Route) { path.append(r) }
    func back() { if !path.isEmpty { path.removeLast() } }
    func replace(_ r: Route) { if path.isEmpty { path.append(r) } else { path[path.count - 1] = r } }
    /// Bam tab duoi: ve man hinh tab do (bo cac trang con).
    func toTab(_ i: Int) { path = []; tab = i }
}

/// Thong bao nho, hop thoai xac nhan, bang dang nhap, hop thoai trang Toi.
@MainActor
final class UIState: ObservableObject {
    static let shared = UIState()
    struct Toast: Equatable { let text: String; let error: Bool; let id = UUID() }
    struct Confirm { let title: String; let text: String; let ok: String; let action: () -> Void }
    @Published var toast: Toast?
    @Published var confirm: Confirm?
    @Published var loginSheet = false
    /// lang | settings | help | account
    @Published var modal: String?
    @Published var searchText = ""
    /// Ten phim xoay vong trong o tim kiem.
    @Published var searchHints: [String] = []
    /// Thanh dau an khi cuon xuong o trang chu.
    @Published var headerHidden = false
    /// Trinh phat phim ngang dang toan man hinh (an thanh tab).
    @Published var fullscreen = false

    func show(_ text: String, error: Bool = false) {
        let t = Toast(text: text, error: error)
        withAnimation(.easeOut(duration: 0.2)) { toast = t }
        Task { try? await Task.sleep(nanoseconds: 2_800_000_000); if toast == t { withAnimation { toast = nil } } }
    }
    func ask(_ title: String, _ text: String, _ ok: String = T.t("Đồng ý", "OK"), _ action: @escaping () -> Void) {
        confirm = Confirm(title: title, text: text, ok: ok, action: action)
    }
}

@MainActor func toast(_ s: String) { UIState.shared.show(s) }
@MainActor func toastErr(_ s: String) { UIState.shared.show(s, error: true) }
@MainActor func toastErr(_ e: Error) { UIState.shared.show((e as? ApiError)?.message ?? e.localizedDescription, error: true) }

/// Khoa / mo xoay man hinh (chi xoay ngang khi xem phim ngang toan man hinh).
enum Orientation {
    static var mask: UIInterfaceOrientationMask = UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait
    static func set(landscape: Bool) {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        mask = landscape ? .landscape : (pad ? .all : .portrait)
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: landscape ? .landscapeRight : (pad ? .all : .portrait))) { _ in }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }
}

/// Mo san 1 man hinh khi chay voi tham so (chi dung de chup man hinh tu dong tren may ao): -shot home|vip|list|me|rewards|series:ID|...
enum ShotMode {
    static var arg: String? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-shot"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }
    /// Tai khoan gia chi de chup man hinh da dang nhap (-user vip|free); khong goi may chu.
    static var mockUser: User?
    @MainActor static func apply() {
        guard let s = arg else { return }
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-user"), i + 1 < a.count, a[i + 1] == "vip" || a[i + 1] == "free" {
            let vip = a[i + 1] == "vip"
            let json = "{\"id\":123,\"email\":\"demo@phim98.test\",\"name\":\"Demo\",\"role\":\"user\",\"credits\":150,\"vip_until\":\(vip ? 1798761600000 : 0),\"vip\":\(vip)}"
            mockUser = try? Api.decoder.decode(User.self, from: Data(json.utf8))
            AppState.shared.user = mockUser; AppState.shared.credits = 150
        }
        if let i = a.firstIndex(of: "-lang"), i + 1 < a.count { Prefs.lang = a[i + 1] } else { Prefs.lang = "vi" }
        Prefs.muted = true
        let r = Router.shared, ui = UIState.shared
        let parts = s.split(separator: ":").map(String.init)
        let id = parts.count > 1 ? Int(parts[1]) ?? 1 : 1
        switch parts[0] {
        case "vip": r.toTab(1)
        case "list": r.toTab(2)
        case "me": r.toTab(3)
        case "rewards": r.go(.rewards)
        case "ledger": r.go(.ledger)
        case "viproute": r.go(.vip)
        case "series": r.go(.series(id))
        case "player": r.go(.player(seriesId: id, epId: parts.count > 2 ? Int(parts[2]) ?? 1 : 1))
        case "ranking": r.go(.ranking(newest: false))
        case "newest": r.go(.ranking(newest: true))
        case "movies": r.go(.browse(title: T.t("Phim ngang 16:9", "16:9 movies"), orientation: "horizontal"))
        case "shorts": r.go(.browse(title: T.t("Phim ngắn dọc", "Vertical shorts"), orientation: "vertical"))
        case "search": r.go(.search(parts.count > 1 ? parts[1] : "a"))
        case "login": r.go(.login(register: false))
        case "register": r.go(.login(register: true))
        case "sheet": r.toTab(3); ui.loginSheet = true
        case "settings": r.toTab(3); ui.modal = "settings"
        case "help": r.toTab(3); ui.modal = "help"
        case "lang": r.toTab(3); ui.modal = "lang"
        case "account": r.toTab(3); ui.modal = "account"
        default: break
        }
    }
}
