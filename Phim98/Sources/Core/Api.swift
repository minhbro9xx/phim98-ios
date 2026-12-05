import Foundation

/// Luu tren may: token phien (thanh vien hoac khach), ngon ngu, cai dat.
enum Prefs {
    private static let d = UserDefaults.standard
    static var token: String? {
        get { d.string(forKey: "token") }
        set { d.set(newValue, forKey: "token") }
    }
    /// true = token hien tai la phien khach (chua dang nhap).
    static var guest: Bool {
        get { d.object(forKey: "guest") as? Bool ?? true }
        set { d.set(newValue, forKey: "guest") }
    }
    static var lang: String {
        get { d.string(forKey: "lang") ?? ((Locale.preferredLanguages.first ?? "vi").hasPrefix("vi") ? "vi" : "en") }
        set { d.set(newValue, forKey: "lang") }
    }
    static var muted: Bool {
        get { d.bool(forKey: "muted") }
        set { d.set(newValue, forKey: "muted") }
    }
    static var autoSub: Bool {
        get { d.object(forKey: "sub") as? Bool ?? false }
        set { d.set(newValue, forKey: "sub") }
    }
    static var notifyNew: Bool {
        get { d.object(forKey: "notifyNew") as? Bool ?? true }
        set { d.set(newValue, forKey: "notifyNew") }
    }
    /// Phim da bam tim (chi luu tren may, nhu web).
    static func liked(_ id: Int) -> Bool { (d.array(forKey: "likes") as? [Int] ?? []).contains(id) }
    static func setLiked(_ id: Int, _ on: Bool) {
        var a = (d.array(forKey: "likes") as? [Int] ?? []).filter { $0 != id }
        if on { a.append(id) }
        d.set(Array(a.suffix(500)), forKey: "likes")
    }
    /// So tap cua tung phim yeu thich o lan kiem tra truoc.
    static var epCounts: [String: Int] {
        get { d.dictionary(forKey: "epCounts") as? [String: Int] ?? [:] }
        set { d.set(newValue, forKey: "epCounts") }
    }
}

struct ApiError: LocalizedError {
    let status: Int
    let message: String
    var data: Data? = nil
    var errorDescription: String? { message }
}

enum Api {
    static let base = "https://phim.au98.top"
    static var host: String { URL(string: base)?.host ?? "" }
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    static let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    /// "Phim98App" de may chu biet day la app (vd. khong ban goi bang tien trong app).
    static let ua = "Phim98App/\(version) Phim98Code/\(build) Phim98Native iOS"

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    static func url(_ path: String?) -> URL? {
        guard let p = path, !p.isEmpty else { return nil }
        if p.hasPrefix("http") { return URL(string: p) }
        return URL(string: base + (p.hasPrefix("/") ? p : "/" + p))
    }

    /// Anh tren may chu (/thumbs, /covers) kem kich thuoc thu nho; anh ngoai (YouTube) giu nguyen.
    static func img(_ path: String?, _ w: Int) -> URL? {
        guard let p = path, !p.isEmpty else { return nil }
        if p.hasPrefix("/thumbs/") || p.hasPrefix("/covers/") { return URL(string: "\(base)\(p)?w=\(w)") }
        return url(p)
    }

    /// Gan header dung chung (token, ngon ngu) cho moi yeu cau toi may chu.
    static func authorize(_ req: inout URLRequest) {
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        guard req.url?.host == host else { return }
        req.setValue("1", forHTTPHeaderField: "X-App")
        req.setValue(Prefs.lang, forHTTPHeaderField: "Accept-Language")
        if let t = Prefs.token { req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
    }

    @discardableResult
    static func request(_ method: String, _ path: String, _ body: [String: Any]? = nil) async throws -> Data {
        guard let u = url(path) else { throw ApiError(status: 0, message: "URL") }
        var req = URLRequest(url: u)
        req.httpMethod = method
        authorize(&req)
        if method != "GET" {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body ?? [:])
        }
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await session.data(for: req)
        } catch {
            throw ApiError(status: 0, message: T.t("Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.", "Can't reach the server. Check your connection and try again."))
        }
        guard let http = resp as? HTTPURLResponse else { throw ApiError(status: 0, message: "?") }
        // May chu vua tao phien khach cho thiet bi nay -> giu lai de lan sau van la nguoi do.
        if let t = http.value(forHTTPHeaderField: "X-Guest-Token"), Prefs.guest || Prefs.token == nil {
            Prefs.token = t; Prefs.guest = true
        }
        guard (200..<300).contains(http.statusCode) else {
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let msg = obj?["error"] as? String ?? T.t("Có lỗi xảy ra (\(http.statusCode)).", "Something went wrong (\(http.statusCode)).")
            throw ApiError(status: http.statusCode, message: T.err(msg), data: data)
        }
        return data
    }

    static func get<R: Decodable>(_ path: String) async throws -> R {
        try decoder.decode(R.self, from: try await request("GET", path))
    }

    static func post<R: Decodable>(_ path: String, _ body: [String: Any]? = nil) async throws -> R {
        try decoder.decode(R.self, from: try await request("POST", path, body))
    }

    static func json(_ method: String, _ path: String, _ body: [String: Any]? = nil) async throws -> [String: Any] {
        let d = try await request(method, path, body)
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    }

    // Ban luu tren may cua cac trang (hien ngay khi mo lai, ke ca khi mat mang) — giong rememberApi ben Android.
    private static var cacheDir: URL {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("api", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static func cacheFile(_ path: String) -> URL {
        var h: UInt64 = 1469598103934665603
        for b in path.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return cacheDir.appendingPathComponent(String(h, radix: 16) + ".json")
    }
    static func cached<R: Decodable>(_ path: String) -> R? {
        guard let d = try? Data(contentsOf: cacheFile(path)) else { return nil }
        return try? decoder.decode(R.self, from: d)
    }
    static func getCached<R: Decodable>(_ path: String) async throws -> R {
        let d = try await request("GET", path)
        let r = try decoder.decode(R.self, from: d)
        try? d.write(to: cacheFile(path))
        return r
    }
    static func clearCache() {
        for f in (try? FileManager.default.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) }
    }
}

/// Song ngu: chu tieng Viet va tieng Anh dat canh nhau ngay trong ma.
enum T {
    static var en: Bool { Prefs.lang == "en" }
    static func t(_ vi: String, _ en: String) -> String { self.en ? en : vi }
    static var locale: Locale { en ? Locale(identifier: "en_US") : Locale(identifier: "vi_VN") }
    static func num(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = locale
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
    static func vnd(_ n: Int) -> String { num(n) + " đ" }
    static func date(_ ms: Int) -> String {
        let f = DateFormatter(); f.locale = locale; f.dateFormat = en ? "MMM d, yyyy" : "dd/MM/yyyy"
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
    static func dateTime(_ ms: Int) -> String {
        let f = DateFormatter(); f.locale = locale; f.dateFormat = en ? "MMM d, HH:mm" : "dd/MM HH:mm"
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
    static func views(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1e6) }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1e3) }
        return "\(n)"
    }
    static func time(_ sec: Double) -> String {
        let s = max(0, Int(sec.isFinite ? sec : 0))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
    static func ep(_ n: Int) -> String { t("Tập \(n)", "EP. \(n)") }
    static func eps(_ n: Int) -> String { n > 1 ? t("\(n) tập", "\(n) episodes") : t("Phim lẻ", "Movie") }
    static func unit(_ unit: String, _ count: Int) -> String {
        switch unit {
        case "week": return count == 1 ? t("Tuần", "Weekly") : t("\(count) tuần", "\(count) weeks")
        case "year": return count == 1 ? t("Năm", "Yearly") : t("\(count) năm", "\(count) years")
        case "day": return t("\(count) ngày", "\(count) days")
        default: return count == 1 ? t("Tháng", "Monthly") : t("\(count) tháng", "\(count) months")
        }
    }

    private static let ERR: [String: String] = [
        "Email hoặc mật khẩu không đúng.": "Wrong email or password.",
        "Email không hợp lệ.": "Invalid email address.",
        "Email này đã được đăng ký.": "This email is already registered.",
        "Tên hiển thị cần ít nhất 2 ký tự.": "Display name needs at least 2 characters.",
        "Mật khẩu cần ít nhất 8 ký tự, gồm cả chữ và số.": "Password needs at least 8 characters with letters and numbers.",
        "Sai quá nhiều lần. Vui lòng thử lại sau 15 phút.": "Too many attempts. Try again in 15 minutes.",
        "Không đủ credit.": "Not enough credits.",
        "Bạn cần đăng nhập.": "Please sign in.",
        "Bạn cần đăng nhập để nhận credit.": "Sign in to earn credits.",
        "Hôm nay bạn đã điểm danh rồi.": "You've already checked in today.",
        "Bạn đã xem hết lượt quảng cáo hôm nay. Quay lại vào ngày mai nhé!": "You've used all of today's ads. Come back tomorrow!",
        "Bạn chưa xem hết quảng cáo.": "You haven't finished the ad.",
        "Tính năng quảng cáo đang tắt.": "Ads are turned off.",
        "Hãy đăng nhập để mở khoá tập này.": "Sign in to unlock this episode.",
        "Tập này đã được mở.": "This episode is already unlocked.",
        "Không tìm thấy phim.": "Series not found.",
        "Không tìm thấy tập phim.": "Episode not found.",
        "Chưa bật đăng nhập Google.": "Google sign-in is not enabled.",
        "Đăng nhập Google không hợp lệ.": "Google sign-in failed.",
        "Mật khẩu không đúng.": "Wrong password.",
    ]
    static func err(_ msg: String) -> String { en ? (ERR[msg] ?? msg) : msg }
}
