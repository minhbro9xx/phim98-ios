import SwiftUI

/// Sau khi dang nhap / dang ky thanh cong (giong afterLogin ben Android).
@MainActor private func afterLogin(_ r: AuthResult) {
    let app = AppState.shared
    app.signedIn(r)
    Task { await app.refresh() }
    let bonus = app.site?.signupBonus ?? 0
    toast(r.created && bonus > 0 ? T.t("Chào mừng! Bạn được tặng \(T.num(bonus)) credit.", "Welcome! You got \(T.num(bonus)) credits.") : T.t("Đã đăng nhập.", "Signed in."))
    UIState.shared.loginSheet = false
    if case .login = Router.shared.top { Router.shared.back() }
}

/// Bang dang nhap truot tu duoi len (.login-sheet).
/// iOS: khong co nut "Tiep tuc voi Google" (can SDK Google rieng cho iOS) — dang nhap bang email.
struct LoginSheet: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    var body: some View {
        let show = ui.loginSheet && !app.loggedIn
        let site = app.site
        ZStack(alignment: .bottom) {
            if show {
                Color(hex: 0, alpha: 0.6).ignoresSafeArea().onTapGesture { ui.loginSheet = false }.transition(.opacity)
                VStack(spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        Capsule().fill(Color.white.opacity(0.3)).frame(width: 44, height: 5).frame(maxWidth: .infinity)
                        Button { ui.loginSheet = false } label: {
                            Ico(Ic.close, 16, .white).frame(width: 36, height: 36).background(Color.white.opacity(0.12)).clipShape(Circle())
                        }.buttonStyle(.plain).padding(.top, 8)
                    }
                    Image("Logo").resizable().frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)).padding(.top, 14)
                    Text(T.t("Đăng nhập \(site?.siteName ?? "Phim98")", "Sign in to \(site?.siteName ?? "Phim98")")).font(.bv(26, .heavy)).foregroundColor(C.text)
                        .multilineTextAlignment(.center).padding(.top, 16)
                    Text(T.t("Credit, danh sách và tập đang xem — trên mọi thiết bị.", "Credits, your list and progress — on every device."))
                        .font(.bv(15)).foregroundColor(Color(hex: 0xC9C7D6)).multilineTextAlignment(.center).padding(.top, 8).padding(.bottom, 20)
                    HStack(spacing: 10) {
                        Ico(Ic.mail, 20, Color(hex: 0x111111))
                        Text(T.t("Tiếp tục với email", "Continue with email")).font(.bv(16, .bold)).foregroundColor(Color(hex: 0x111111))
                    }
                    .frame(maxWidth: .infinity).frame(height: 52).background(Color.white).clipShape(Capsule())
                    .onTap { ui.loginSheet = false; Router.shared.go(.login(register: false)) }
                    (Text(T.t("Chưa có tài khoản? ", "No account? ")).foregroundColor(Color(hex: 0xC9C7D6))
                     + Text(T.t("Đăng ký miễn phí · tặng \(T.num(site?.signupBonus ?? 0)) credit", "Sign up free · get \(T.num(site?.signupBonus ?? 0)) credits"))
                        .foregroundColor(.white).fontWeight(.bold).underline())
                        .font(.bv(14)).multilineTextAlignment(.center).padding(.top, 18)
                        .onTap { ui.loginSheet = false; Router.shared.go(.login(register: true)) }
                    (Text(T.t("Khi tiếp tục, bạn đồng ý với ", "By continuing you agree to the "))
                     + Text(T.t("Chính sách quyền riêng tư", "Privacy policy")).foregroundColor(Color(hex: 0xC9C7D6)).underline()
                     + Text("."))
                        .font(.bv(12.5)).foregroundColor(C.muted).multilineTextAlignment(.center).padding(.top, 14)
                        .onTap { openWeb("/privacy") }
                }
                .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 22)
                .frame(maxWidth: 520)
                .background(
                    LinearGradient(stops: [.init(color: Color(hex: 0x4A1A22), location: 0), .init(color: Color(hex: 0x24151A), location: 0.38), .init(color: Color(hex: 0x121216), location: 0.75)],
                                   startPoint: .top, endPoint: .bottom)
                        .clipShape(TopRounded(r: 26))
                        .ignoresSafeArea(edges: .bottom)
                )
                .onTapGesture {}
                .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.25), value: show)
    }
}

/// Bo tron 2 goc tren.
struct TopRounded: Shape {
    var r: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Trang dang nhap / dang ky bang email (#/login/email, #/register).
struct LoginView: View {
    let register: Bool
    @EnvironmentObject var app: AppState
    @State private var email = ""
    @State private var name = ""
    @State private var pass = ""
    @State private var busy = false
    @State private var err = ""

    var body: some View {
        let bonus = T.num(app.site?.signupBonus ?? 0)
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Button { Router.shared.back() } label: { Ico(Ic.back, 20).frame(width: 34, height: 34, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain)
                    Spacer()
                }.padding(.bottom, 6)
                WCard {
                    Text(register ? T.t("Tạo tài khoản", "Create account") : T.t("Đăng nhập", "Sign in")).font(.bv(24, .bold)).foregroundColor(C.text)
                    Text(register ? T.t("Đăng ký miễn phí — tặng ngay \(bonus) credit.", "Sign up free — get \(bonus) credits.") : T.t("Chào mừng bạn quay lại.", "Welcome back."))
                        .font(.bv(15)).foregroundColor(C.muted).padding(.top, 6).padding(.bottom, 18)
                    if register { Field(label: T.t("Tên hiển thị", "Display name"), value: Binding(get: { name }, set: { name = String($0.prefix(40)) })) }
                    Field(label: "Email", value: $email, email: true)
                    Field(label: T.t("Mật khẩu", "Password") + (register ? T.t(" (≥ 8 ký tự, có chữ và số)", " (8+ chars, letters & numbers)") : ""), value: $pass, password: true)
                    if !err.isEmpty { Text(err).font(.bv(13.5)).foregroundColor(Color(hex: 0xFF8095)).padding(.bottom, 10) }
                    WBtn(register ? T.t("Đăng ký", "Sign up") : T.t("Đăng nhập", "Sign in"), kind: .primary, full: true,
                         enabled: !busy && !email.trimmingCharacters(in: .whitespaces).isEmpty && !pass.isEmpty && (!register || !name.trimmingCharacters(in: .whitespaces).isEmpty)) { submit() }
                    if register {
                        (Text(T.t("Khi đăng ký, bạn đồng ý với ", "By signing up you agree to the ")) + Text(T.t("Chính sách quyền riêng tư", "Privacy policy")).underline() + Text("."))
                            .font(.bv(12.5)).foregroundColor(C.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 14)
                            .onTap { openWeb("/privacy") }
                    }
                    (Text(register ? T.t("Đã có tài khoản? ", "Have an account? ") : T.t("Chưa có tài khoản? ", "No account? "))
                     + Text(register ? T.t("Đăng nhập", "Sign in") : T.t("Đăng ký", "Sign up")).foregroundColor(C.accent))
                        .font(.bv(15)).foregroundColor(C.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 14)
                        .onTap { Router.shared.replace(.login(register: !register)) }
                    Text(T.t("Lịch sử xem, tập đã mở và credit của bạn trên máy này sẽ được chuyển vào tài khoản.",
                             "Your watch history, unlocked episodes and credits on this device move into your account."))
                        .font(.bv(12.5)).foregroundColor(C.muted).multilineTextAlignment(.center).lineSpacing(3).frame(maxWidth: .infinity).padding(.top, 12)
                }
                .frame(maxWidth: 420)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func submit() {
        busy = true; err = ""
        Task {
            do {
                let e = email.trimmingCharacters(in: .whitespaces)
                let r: AuthResult = register
                    ? try await Api.post("/api/auth/register", ["email": e, "name": name.trimmingCharacters(in: .whitespaces), "password": pass])
                    : try await Api.post("/api/auth/login", ["email": e, "password": pass])
                afterLogin(r)
            } catch { err = (error as? ApiError)?.message ?? error.localizedDescription }
            busy = false
        }
    }
}
