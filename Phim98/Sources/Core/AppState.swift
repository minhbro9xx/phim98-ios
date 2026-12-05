import SwiftUI

/// Cac man hinh co the mo (ngan xep dieu huong rieng, giong app Android).
enum Route: Hashable {
    case series(Int)
    case player(seriesId: Int, epId: Int, offline: Bool = false)
    case search(String)
    case browse(title: String, orientation: String? = nil, genre: String? = nil, sort: String? = nil)
    case ranking(newest: Bool)
    case login(register: Bool)
    case rewards
    case ledger
    case downloads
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
    var isVip: Bool { (user?.vipUntil ?? 0) > Int(Date().timeIntervalSince1970 * 1000) }

    func refresh() async {
        guard let s: Site = try? await Api.get("/api/site") else { return }
        site = s
        user = s.user
        credits = s.user?.credits ?? s.me?.credits ?? 0
        if s.user == nil && Prefs.token != nil && !Prefs.guest {
            // Token thanh vien da het han: quay ve che do khach.
            Prefs.token = s.me?.token; Prefs.guest = true
        }
        if let t = s.me?.token, Prefs.guest { Prefs.token = t }
    }

    func signedIn(_ r: AuthResult) {
        if let t = r.token { Prefs.token = t; Prefs.guest = false }
        user = r.user
        credits = r.user?.credits ?? credits
        version += 1
    }

    func signOut() {
        Prefs.token = nil; Prefs.guest = true
        user = nil; credits = 0
        version += 1
    }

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
    func go(_ r: Route) { path.append(r) }
    func back() { if !path.isEmpty { path.removeLast() } }
    /// Bam tab duoi: ve man hinh tab do (bo cac trang con).
    func toTab(_ i: Int) { path = []; tab = i }
}

/// Thong bao nho, hop thoai xac nhan, bang dang nhap.
@MainActor
final class UIState: ObservableObject {
    static let shared = UIState()
    struct Toast: Equatable { let text: String; let error: Bool; let id = UUID() }
    struct Confirm { let title: String; let text: String; let ok: String; let action: () -> Void }
    @Published var toast: Toast?
    @Published var confirm: Confirm?
    @Published var loginSheet = false
    @Published var modal: String?
    /// Trinh phat dang o che do toan man hinh ngang (an thanh tab).
    @Published var fullscreen = false

    func show(_ text: String, error: Bool = false) {
        let t = Toast(text: text, error: error)
        toast = t
        Task { try? await Task.sleep(nanoseconds: 2_600_000_000); if toast == t { toast = nil } }
    }
    func ask(_ title: String, _ text: String, _ ok: String, _ action: @escaping () -> Void) {
        confirm = Confirm(title: title, text: text, ok: ok, action: action)
    }
}

@MainActor func toast(_ s: String) { UIState.shared.show(s) }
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
