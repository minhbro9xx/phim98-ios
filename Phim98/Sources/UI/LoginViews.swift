import SwiftUI

/// Bang dang nhap tu duoi len (giong .login-sheet cua web).
struct LoginSheet: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var ui: UIState
    var body: some View {
        VStack(spacing: 14) {
            Image("Logo").resizable().frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.top, 26)
            Text(T.t("Đăng nhập \(app.site?.siteName ?? "Phim98")", "Sign in to \(app.site?.siteName ?? "Phim98")")).font(.bv(22, .heavy)).foregroundColor(C.text)
            Text(T.t("Lưu phim yêu thích, giữ credit và VIP trên mọi thiết bị.", "Save favorites, keep credits and VIP on every device."))
                .font(.bv(14)).foregroundColor(C.muted).multilineTextAlignment(.center).padding(.horizontal, 20)
            WBtn(T.t("Tiếp tục với email", "Continue with email"), kind: .primary, full: true, icon: "envelope.fill") {
                ui.loginSheet = false; Router.shared.go(.login(register: false))
            }.padding(.horizontal, 24).padding(.top, 6)
            HStack(spacing: 4) {
                Text(T.t("Chưa có tài khoản?", "No account?")).foregroundColor(C.muted)
                Text(T.t("Đăng ký — tặng \(app.site?.signupBonus ?? 0) credit", "Sign up — get \(app.site?.signupBonus ?? 0) credits")).foregroundColor(C.accent).fontWeight(.semibold)
                    .onTap { ui.loginSheet = false; Router.shared.go(.login(register: true)) }
            }.font(.bv(14))
            Spacer()
            Text(T.t("Khi tiếp tục, bạn đồng ý với Chính sách quyền riêng tư.", "By continuing you agree to the Privacy policy."))
                .font(.bv(12)).foregroundColor(C.muted).onTap { openWeb("/privacy") }.padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(hex: 0x2A0F1C), C.surface], startPoint: .top, endPoint: .center).ignoresSafeArea())
    }
}

/// Dang nhap / dang ky bang email.
struct LoginView: View {
    @State var register: Bool
    @EnvironmentObject var app: AppState
    @State private var email = ""
    @State private var name = ""
    @State private var pass = ""
    @State private var busy = false

    var body: some View {
        VStack(spacing: 0) {
            PageTitle(title: register ? T.t("Đăng ký", "Sign up") : T.t("Đăng nhập", "Sign in"))
            ScrollView {
                WCard(padding: 20) {
                    VStack(alignment: .leading, spacing: 14) {
                        if register {
                            Text(T.t("Tặng \(app.site?.signupBonus ?? 0) credit khi đăng ký", "Get \(app.site?.signupBonus ?? 0) credits when you sign up")).font(.bv(14, .semibold)).foregroundColor(C.gold)
                            Field(label: T.t("Tên hiển thị", "Display name"), text: $name)
                        }
                        Field(label: "Email", text: $email, email: true)
                        Field(label: T.t("Mật khẩu", "Password"), text: $pass, secure: true)
                        if register { Text(T.t("Ít nhất 8 ký tự, gồm cả chữ và số.", "At least 8 characters with letters and numbers.")).font(.bv(12)).foregroundColor(C.muted) }
                        WBtn(register ? T.t("Tạo tài khoản", "Create account") : T.t("Đăng nhập", "Sign in"), kind: .primary, full: true, enabled: !busy) { submit() }
                        HStack {
                            Spacer()
                            Text(register ? T.t("Đã có tài khoản? Đăng nhập", "Have an account? Sign in") : T.t("Chưa có tài khoản? Đăng ký", "No account? Sign up"))
                                .font(.bv(14, .semibold)).foregroundColor(C.accent).onTap { register.toggle() }
                            Spacer()
                        }
                    }
                }.padding(16)
            }
        }
    }

    private func submit() {
        busy = true
        Task {
            do {
                let r: AuthResult = register
                    ? try await Api.post("/api/auth/register", ["email": email.trimmingCharacters(in: .whitespaces), "name": name.trimmingCharacters(in: .whitespaces), "password": pass])
                    : try await Api.post("/api/auth/login", ["email": email.trimmingCharacters(in: .whitespaces), "password": pass])
                app.signedIn(r)
                await app.refresh()
                toast(T.t("Xin chào \(r.user?.name ?? "")!", "Welcome \(r.user?.name ?? "")!"))
                Router.shared.back()
            } catch { toastErr(error) }
            busy = false
        }
    }
}
