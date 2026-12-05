import Foundation

// Giai ma JSON chiu loi: truong thieu / null / sai kieu -> gia tri mac dinh, khong lam hong ca man hinh.
protocol DefaultValue { associatedtype V: Decodable & Hashable; static var value: V { get } }
@propertyWrapper
struct Def<P: DefaultValue>: Decodable, Hashable {
    var wrappedValue: P.V
    init() { wrappedValue = P.value }
    init(wrappedValue: P.V) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(P.V.self) { wrappedValue = v; return }
        // So kieu Double (vd. 12.0) cho truong Int.
        if P.V.self == Int.self, let d = try? c.decode(Double.self), d.isFinite, let v = Int(d.rounded()) as? P.V { wrappedValue = v; return }
        wrappedValue = P.value
    }
}
extension KeyedDecodingContainer {
    func decode<P>(_ type: Def<P>.Type, forKey key: Key) throws -> Def<P> {
        (try? decodeIfPresent(type, forKey: key)) ?? Def()
    }
}
enum Str: DefaultValue { static var value: String { "" } }
enum Zero: DefaultValue { static var value: Int { 0 } }
enum One: DefaultValue { static var value: Int { 1 } }
enum Two: DefaultValue { static var value: Int { 2 } }
enum Ten: DefaultValue { static var value: Int { 10 } }
enum Fifteen: DefaultValue { static var value: Int { 15 } }
enum Thousand: DefaultValue { static var value: Int { 1000 } }
enum ZeroD: DefaultValue { static var value: Double { 0 } }
enum False: DefaultValue { static var value: Bool { false } }
enum True: DefaultValue { static var value: Bool { true } }
enum SiteName: DefaultValue { static var value: String { "Phim98" } }
enum MonthUnit: DefaultValue { static var value: String { "month" } }
enum Empty<X: Decodable & Hashable>: DefaultValue { static var value: [X] { [] } }

struct Series: Decodable, Hashable, Identifiable {
    let id: Int
    @Def<Str> var title: String
    var titleOrig: String?
    var cover: String?
    var genres: String?
    @Def<Zero> var freeEps: Int
    @Def<Zero> var epPrice: Int
    @Def<Zero> var views: Int
    var description: String?
    var orientation: String?
    @Def<Zero> var epCount: Int
    var thumb: String?
    var episodeId: Int?
    var epNumber: Int?
    var position: Double?
    var duration: Double?
    /// Thoi diem tap moi nhat (ms) — nhan "TAP MOI" neu trong 3 ngay.
    var lastEpAt: Double?
    var fresh: Bool { if let t = lastEpAt { return Date().timeIntervalSince1970 * 1000 - t < 3 * 86_400_000 }; return false }

    init(id: Int, title: String, cover: String? = nil, orientation: String? = nil) {
        self.id = id; self.title = title; self.cover = cover; self.orientation = orientation
    }

    var wide: Bool { orientation == "horizontal" }
    func coverURL(_ w: Int = 360) -> URL? {
        guard let c = cover, !c.isEmpty else { return nil }
        return c.hasPrefix("http") ? URL(string: c) : URL(string: "\(Api.base)/covers/\(c)?w=\(w)")
    }
    func thumbURL(_ w: Int = 480) -> URL? { Api.img(thumb, w) }
    var genreList: [String] { (genres ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
}

struct Home: Decodable {
    @Def<Empty<Series>> var featured: [Series]
    @Def<Empty<Series>> var hot: [Series]
    @Def<Empty<Series>> var fresh: [Series]
    @Def<Empty<Series>> var shorts: [Series]
    @Def<Empty<Series>> var wide: [Series]
    @Def<Empty<Series>> var wideHot: [Series]
    @Def<Empty<Series>> var newest: [Series]
    @Def<Empty<Series>> var discover: [Series]
    @Def<Empty<String>> var genres: [String]
    @Def<Empty<Series>> var `continue`: [Series]
}

struct Items<X: Decodable & Hashable>: Decodable { @Def<Empty<X>> var items: [X] }

struct Episode: Decodable, Hashable, Identifiable {
    let id: Int
    @Def<Zero> var number: Int
    var title: String?
    var description: String?
    var duration: Double?
    var thumb: String?
    var access: String?
    init(id: Int, number: Int, access: String?) { self.id = id; self.number = number; self.access = access }
    var locked: Bool { access == nil }
    var thumbURL: URL? { Api.img(thumb, 360) }
}

struct History: Decodable, Hashable { var episodeId: Int?; var position: Double? }

struct SeriesDetail: Decodable {
    let series: Series
    @Def<Empty<Episode>> var episodes: [Episode]
    @Def<False> var favorite: Bool
    var history: History?
}

struct SubTrack: Decodable, Hashable {
    @Def<Str> var lang: String; @Def<Str> var label: String; @Def<Str> var url: String
    init(lang: String, label: String, url: String) { self.lang = lang; self.label = label; self.url = url }
}

/// Ket qua /api/episodes/:id/play — ca khi duoc xem (src) va khi dang khoa (402).
struct PlayInfo: Decodable, Hashable {
    @Def<Zero> var id: Int
    @Def<Zero> var number: Int
    @Def<Zero> var seriesId: Int
    @Def<Str> var title: String
    @Def<Zero> var price: Int
    var access: String?
    var src: String?
    @Def<False> var hls: Bool
    @Def<False> var youtube: Bool
    @Def<Empty<SubTrack>> var subtitles: [SubTrack]
    @Def<False> var locked: Bool
    @Def<False> var needLogin: Bool
    @Def<False> var guest: Bool
    @Def<Zero> var credits: Int
    @Def<False> var guestCredit: Bool
    @Def<False> var guestAd: Bool
    @Def<False> var unlockByAd: Bool
    @Def<One> var adsPerUnlock: Int
    @Def<One> var adsRemaining: Int
    @Def<Zero> var adsLeft: Int
    var unlocksLeft: Int?
}

struct User: Decodable, Hashable {
    let id: Int
    @Def<Str> var email: String
    @Def<Str> var name: String
    @Def<Str> var role: String
    @Def<Zero> var credits: Int
    @Def<Zero> var vipUntil: Int
    @Def<False> var vip: Bool
}

struct GuestMe: Decodable, Hashable { @Def<Zero> var id: Int; @Def<Zero> var credits: Int; var token: String? }

struct Plan: Decodable, Hashable, Identifiable {
    let id: String
    @Def<Str> var name: String
    @Def<MonthUnit> var unit: String
    @Def<One> var count: Int
    @Def<Zero> var vnd: Int
    @Def<Zero> var credits: Int
    @Def<Zero> var days: Int
}

struct AdsCfg: Decodable, Hashable {
    @Def<False> var enabled: Bool
    @Def<Zero> var rewardCredits: Int
    @Def<Zero> var dailyLimit: Int
    @Def<Fifteen> var seconds: Int
    @Def<False> var unlockByAd: Bool
}

struct Site: Decodable {
    @Def<SiteName> var siteName: String
    @Def<Str> var tagline: String
    @Def<Str> var supportEmail: String
    @Def<Zero> var signupBonus: Int
    @Def<Str> var googleClientId: String
    @Def<Thousand> var creditVnd: Int
    @Def<Empty<Plan>> var vipPlans: [Plan]
    @Def<Ten> var defaultEpPrice: Int
    @Def<Two> var vipCheckinMultiplier: Int
    /// Admin bat: chi hoi vien VIP duoc tai phim xem offline.
    @Def<False> var downloadVipOnly: Bool
    var ads: AdsCfg?
    var user: User?
    @Def<False> var isGuest: Bool
    var me: GuestMe?
}

struct Tasks: Decodable {
    @Def<True> var guest: Bool
    @Def<False> var canEarn: Bool
    @Def<Zero> var credits: Int
    @Def<Zero> var signupBonus: Int
    @Def<False> var checkedIn: Bool
    @Def<Zero> var streak: Int
    @Def<Zero> var index: Int
    @Def<Zero> var done: Int
    @Def<Empty<Int>> var days: [Int]
    @Def<Zero> var checkinCredits: Int
    @Def<One> var vipMult: Int
    @Def<Zero> var adsLeft: Int
    @Def<Zero> var adsLimit: Int
    var ads: AdsCfg?
}

struct AdInfo: Decodable, Hashable { @Def<Str> var title: String; var link: String?; var src: String? }
struct AdStart: Decodable { let token: String; @Def<Fifteen> var seconds: Int; @Def<Zero> var reward: Int; var ad: AdInfo? }
struct AdFinish: Decodable { @Def<Zero> var remaining: Int; @Def<Zero> var reward: Int; @Def<Zero> var credits: Int; var unlocked: Int? }

struct Library: Decodable { @Def<Empty<Series>> var history: [Series]; @Def<Empty<Series>> var favorites: [Series] }

struct LedgerItem: Decodable, Hashable {
    @Def<Zero> var delta: Int
    @Def<Zero> var balance: Int
    @Def<Str> var kind: String
    @Def<Str> var note: String
    @Def<Zero> var createdAt: Int
}

struct AuthResult: Decodable { var user: User?; var token: String?; @Def<False> var created: Bool }
struct CheckinResult: Decodable { @Def<Zero> var amount: Int; @Def<Zero> var credits: Int; @Def<Zero> var day: Int }
struct VipResult: Decodable { @Def<Zero> var vipUntil: Int; @Def<Zero> var credits: Int }
struct UnlockResult: Decodable { @Def<Zero> var credits: Int }
struct FavResult: Decodable { @Def<False> var favorite: Bool }
