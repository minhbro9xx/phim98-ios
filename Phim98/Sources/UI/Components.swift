import SwiftUI

// Thanh phan giao dien giong het Common.kt ben Android (.btn, .chip, .tag, .card ...).

enum BtnKind { case normal, primary, gold, ghost, white }
enum BtnSize { case sm, md, xl }

struct WBtn: View {
    let title: String
    var kind: BtnKind = .normal
    var size: BtnSize = .md
    var full = false
    var icon: IconDef? = nil
    var trailing: IconDef? = nil
    var enabled = true
    let action: () -> Void

    init(_ title: String, kind: BtnKind = .normal, size: BtnSize = .md, full: Bool = false, icon: IconDef? = nil, trailing: IconDef? = nil,
         enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title; self.kind = kind; self.size = size; self.full = full; self.icon = icon; self.trailing = trailing
        self.enabled = enabled; self.action = action
    }

    private var h: CGFloat { size == .sm ? 34 : size == .md ? 42 : 52 }
    private var r: CGFloat { size == .sm ? 9 : size == .md ? 11 : 14 }
    private var fs: CGFloat { size == .sm ? 13.5 : size == .md ? 15 : 16 }
    private var fg: Color {
        switch kind { case .primary: return .white; case .gold: return Color(hex: 0x2A1C00); case .white: return Color(hex: 0x111111); default: return C.text }
    }

    var body: some View {
        Button(action: { if enabled { action() } }) {
            HStack(spacing: 6) {
                if let icon { Ico(icon, fs * 1.1, fg) }
                Text(title).font(.bv(fs, size == .xl ? .bold : .semibold)).foregroundColor(fg).multilineTextAlignment(.center)
                if let trailing { Ico(trailing, fs * 1.1, fg) }
            }
            .padding(.horizontal, size == .sm ? 12 : 18).padding(.vertical, 6)
            .frame(maxWidth: full ? .infinity : nil, minHeight: h)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).stroke(kind == .normal || kind == .ghost ? C.line : .clear, lineWidth: 1))
            .opacity(enabled ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    @ViewBuilder private var bg: some View {
        switch kind {
        case .primary: C.grad
        case .gold: C.goldGrad
        case .white: Color.white
        case .ghost: Color.clear
        case .normal: C.surface2
        }
    }
}

struct Chip: View {
    let text: String
    var on = false
    var icon: IconDef? = nil
    var bg: Color = C.surface
    var border: Color = C.line
    var fg: Color = C.muted
    let action: () -> Void
    init(_ text: String, on: Bool = false, icon: IconDef? = nil, bg: Color = C.surface, border: Color = C.line, fg: Color = C.muted, action: @escaping () -> Void) {
        self.text = text; self.on = on; self.icon = icon; self.bg = bg; self.border = border; self.fg = fg; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Ico(icon, 15, fg) }
                Text(text).font(.bv(13.5, icon != nil ? .semibold : .medium)).foregroundColor(on ? C.text : fg).lineLimit(1)
            }
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(bg).clipShape(Capsule())
            .overlay(Capsule().stroke(on ? C.accent : border, lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

struct Tag: View {
    let text: String
    let bg: Color
    let fg: Color
    var body: some View {
        Text(text).font(.bv(11.5, .bold)).kerning(0.3).foregroundColor(fg)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(bg).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct Badge: View {
    let text: String
    var bg: Color = Color(hex: 0x000000, alpha: 0.65)
    var body: some View {
        Text(text).font(.bv(11.5, .semibold)).foregroundColor(.white)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(bg).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct WCard<Content: View>: View {
    var padding: EdgeInsets = EdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18)
    var radius: CGFloat = 14
    @ViewBuilder let content: Content
    init(padding: CGFloat = 18, radius: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.padding = EdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding); self.radius = radius; self.content = content()
    }
    init(h: CGFloat, v: CGFloat, @ViewBuilder content: () -> Content) {
        self.padding = EdgeInsets(top: v, leading: h, bottom: v, trailing: h); self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(C.surface)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(C.line, lineWidth: 1))
    }
}

struct SectionHead<Right: View>: View {
    let title: String
    var top: CGFloat = 32
    var more: String? = nil
    var onMore: (() -> Void)? = nil
    @ViewBuilder var right: Right
    var body: some View {
        HStack(spacing: 0) {
            Text(title).font(.bv(20, .bold)).foregroundColor(C.text).frame(maxWidth: .infinity, alignment: .leading)
            if let more, let onMore {
                Button(action: onMore) {
                    HStack(spacing: 0) { Text(more).font(.bv(13.5, .semibold)).foregroundColor(C.muted); Ico(Ic.chev, 16, C.muted) }
                }.buttonStyle(.plain)
            }
            right
        }
        .padding(.top, top).padding(.bottom, 14)
    }
}
extension SectionHead where Right == EmptyView {
    init(_ title: String, top: CGFloat = 32, more: String? = nil, onMore: (() -> Void)? = nil) {
        self.title = title; self.top = top; self.more = more; self.onMore = onMore; self.right = EmptyView()
    }
}

/// Dong xu credit (.coin): tron vang, chu P nghieng.
struct Coin: View {
    var size: CGFloat = 22
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(stops: [
                .init(color: Color(hex: 0xFFF3C4), location: 0), .init(color: Color(hex: 0xFFF3C4), location: 0.15),
                .init(color: Color(hex: 0xFFD659), location: 0.35), .init(color: Color(hex: 0xF0A92E), location: 0.72),
                .init(color: Color(hex: 0xC9801B), location: 1),
            ], center: UnitPoint(x: 0.35, y: 0.30), startRadius: 0, endRadius: size * 0.8))
            Text("P").font(.custom("BeVietnamPro-ExtraBold", size: size * 0.55)).slant().foregroundColor(Color(hex: 0x8A560B))
        }
        .frame(width: size, height: size)
    }
}

/// Anh bia (anh thu nho tu may chu); chua co anh thi nen chuyen sac + ten phim.
struct Cover: View {
    let series: Series
    var wide = false
    var big = false
    var body: some View {
        let url = wide ? (series.thumbURL(big ? 720 : 480) ?? series.coverURL(big ? 720 : 360)) : series.coverURL(big ? 720 : 360)
        ZStack {
            C.surface2
            if let url {
                Color.clear.overlay(
                    AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.15))) { phase in
                        if case .success(let img) = phase { img.resizable().scaledToFill() } else { Color.clear }
                    }
                ).clipped()
            } else {
                LinearGradient(colors: [Color(hex: 0x3A2148), Color(hex: 0x1A1A26)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(series.title).font(.bv(12, .bold)).foregroundColor(C.text).multilineTextAlignment(.center).padding(10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
}

/// Anh chiem het khung (cat vua), giu ti le khung.
struct Frame<Content: View>: View {
    let ratio: CGFloat
    var radius: CGFloat = 12
    @ViewBuilder let content: Content
    var body: some View {
        Color.clear.aspectRatio(ratio, contentMode: .fit)
            .overlay(content)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - Tai du lieu

/// Tai 1 API; co ban luu tren may thi hien ngay roi cap nhat (giong rememberApi ben Android).
@MainActor
final class Loader<V>: ObservableObject {
    @Published var value: V?
    @Published var error: String?
    @Published var loading = false
    private let fetch: () async throws -> V
    init(initial: V? = nil, _ fetch: @escaping () async throws -> V) { self.value = initial; self.fetch = fetch }
    func load() async {
        loading = true; error = nil
        do { value = try await fetch() } catch { if value == nil { self.error = (error as? ApiError)?.message ?? error.localizedDescription } }
        loading = false
    }
}

extension Loader where V: Decodable {
    /// API co ban luu tren may (hien ngay khi mo lai).
    static func api(_ path: String) -> Loader<V> {
        Loader(initial: Api.cached(path)) { try await Api.getCached(path) }
    }
}

struct LoadBox<V, Content: View, Skel: View>: View {
    @ObservedObject var l: Loader<V>
    @ViewBuilder var skeleton: Skel
    @ViewBuilder let content: (V) -> Content
    var body: some View {
        if let v = l.value { content(v) }
        else if let e = l.error { ErrorBox(msg: e) { Task { await l.load() } } }
        else { skeleton }
    }
}
extension LoadBox where Skel == Spinner {
    init(l: Loader<V>, @ViewBuilder content: @escaping (V) -> Content) { self.l = l; self.skeleton = Spinner(); self.content = content }
}

struct Spinner: View {
    var color: Color = C.accent
    var body: some View { ProgressView().tint(color).scaleEffect(1.2).frame(maxWidth: .infinity, maxHeight: .infinity) }
}

struct ErrorBox: View {
    let msg: String
    var retry: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 12) {
            Text(msg).font(.bv(15)).foregroundColor(C.muted).multilineTextAlignment(.center)
            if let retry { WBtn(T.t("Thử lại", "Retry"), kind: .primary, action: retry) }
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 50)
    }
}

/// Khung cho ma tai (.sk).
struct Skel: View {
    var body: some View { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(C.surface) }
}
struct SkelGrid: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Skel().frame(width: 180, height: 22)
            Spacer().frame(height: 16)
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 12) { ForEach(0..<3, id: \.self) { _ in Skel().aspectRatio(2 / 3, contentMode: .fit) } }.padding(.bottom, 14)
            }
            Spacer()
        }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
struct SkelList: View {
    var body: some View {
        VStack(spacing: 12) { ForEach(0..<6, id: \.self) { _ in Skel().frame(height: 86) }; Spacer() }
            .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Trang thai trong (.empty).
struct EmptyState: View {
    var icon: IconDef? = nil
    var title: String? = nil
    let text: String
    var btn: String? = nil
    var onBtn: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 6) {
            if let icon { Ico(icon, 42, C.muted) }
            if let title { Text(title).font(.bv(15, .bold)).foregroundColor(C.text) }
            Text(text).font(.bv(15)).foregroundColor(C.muted).multilineTextAlignment(.center).padding(.bottom, 8)
            if let btn, let onBtn { WBtn(btn, kind: .primary, action: onBtn) }
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 34)
    }
}

/// Nut tron quay lai (.reel-back / .back).
struct BackCircle: View {
    var action: (() -> Void)? = nil
    var body: some View {
        Button { if let action { action() } else { Router.shared.back() } } label: {
            Ico(Ic.back, 20, .white).frame(width: 40, height: 40).background(Color(hex: 0x14141C, alpha: 0.55)).clipShape(Circle())
        }.buttonStyle(.plain)
    }
}

/// Thanh tieu de trang con: nut quay lai + tieu de.
struct PageTitle<Right: View>: View {
    let title: String
    @ViewBuilder var right: Right
    var body: some View {
        HStack(spacing: 0) {
            Button { Router.shared.back() } label: { Ico(Ic.back, 20).frame(width: 40, height: 40).contentShape(Circle()) }.buttonStyle(.plain)
            Text(title).font(.bv(20, .bold)).foregroundColor(C.text).lineLimit(1).padding(.leading, 4).frame(maxWidth: .infinity, alignment: .leading)
            right
        }
        .padding(.leading, 8).padding(.trailing, 16).padding(.top, 8).padding(.bottom, 4)
    }
}
extension PageTitle where Right == EmptyView {
    init(_ title: String) { self.title = title; self.right = EmptyView() }
}

// MARK: - The phim

/// .ccard: anh 3:4, chu "N tap" goc duoi trai (+ thanh tien do khi xem tiep).
struct CCard: View {
    let s: Series
    let label: String
    var progress: Double? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Frame(ratio: 3 / 4) {
                ZStack(alignment: .bottomLeading) {
                    Cover(series: s)
                    LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: Color(hex: 0, alpha: 0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                    Text(label).font(.bv(12.5, .bold)).foregroundColor(.white).padding(.leading, 8).padding(.bottom, progress != nil ? 10 : 8)
                    if let progress {
                        Ico(Ic.play, 14, Color(hex: 0x111111)).frame(width: 28, height: 28).background(Color.white.opacity(0.92)).clipShape(Circle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(Color.white.opacity(0.25))
                                Rectangle().fill(C.gradH).frame(width: g.size.width * min(1, max(0, progress)))
                            }
                        }.frame(height: 3)
                    }
                }
            }
            Text(s.title).font(.bv(13.5, .semibold)).foregroundColor(C.text).lineLimit(1).padding(.top, 8)
        }
        .frame(width: 112)
        .contentShape(Rectangle())
    }
}

/// So hang nghieng co vien (giong Poster ben Android).
struct RankNum: View {
    let n: Int
    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { k in
                let a = Double(k) * .pi / 4
                Text("\(n)").font(.custom("BeVietnamPro-ExtraBold", size: 38)).slant().foregroundColor(Color(hex: 0, alpha: 0.6))
                    .offset(x: CGFloat(cos(a) * 1.6), y: CGFloat(sin(a) * 1.6))
            }
            Text("\(n)").font(.custom("BeVietnamPro-ExtraBold", size: 38)).slant().foregroundColor(.white)
        }
    }
}

/// .poster: anh 2:3, nhan so tap, so hang, ten 2 dong.
struct Poster: View {
    let s: Series
    var rank: Int? = nil
    var sub: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Frame(ratio: 2 / 3) {
                ZStack {
                    Cover(series: s)
                    VStack {
                        HStack(alignment: .top) {
                            Badge(text: T.eps(s.epCount)); Spacer()
                            if s.wide { Badge(text: "16:9", bg: Color(hex: 0x286EDC, alpha: 0.85)) }
                        }
                        Spacer()
                    }.padding(8)
                    if let rank { RankNum(n: rank).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.leading, 6).padding(.bottom, 2) }
                }
            }
            Text(s.title).font(.bv(14, .semibold)).foregroundColor(C.text).lineLimit(2).padding(.top, 9)
            if let sub { Text(sub).font(.bv(12.5)).foregroundColor(C.muted) }
        }
        .contentShape(Rectangle())
        .onTapGesture { Router.shared.go(.series(s.id)) }
    }
}

/// .wcard: anh 16:9 + ten + the loai.
struct WideCard: View {
    let s: Series
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Frame(ratio: 16 / 9) {
                ZStack(alignment: .topLeading) { Cover(series: s, wide: true); Badge(text: T.eps(s.epCount)).padding(8) }
            }
            Text(s.title).font(.bv(14.5, .semibold)).foregroundColor(C.text).lineLimit(1).padding(.top, 8)
            Text(s.genreList.isEmpty ? T.t("\(T.views(s.views)) lượt xem", "\(T.views(s.views)) views") : s.genreList.prefix(2).joined(separator: " · "))
                .font(.bv(12.5)).foregroundColor(C.muted).lineLimit(1)
        }
        .contentShape(Rectangle())
        .onTapGesture { Router.shared.go(.series(s.id)) }
    }
}

/// Nhan the loai nho (.dtags span).
struct MiniTags: View {
    let tags: [String]
    var body: some View {
        if !tags.isEmpty {
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { t in
                    Text(t).font(.bv(11.5)).foregroundColor(C.muted).lineLimit(1)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(C.surface2).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }.padding(.top, 6)
        }
    }
}

/// Luoi deu n cot (cac hang chia deu, o trong o cuoi giu cho).
struct RowsGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    var cols = 3
    var hSpacing: CGFloat = 12
    var vSpacing: CGFloat = 16
    @ViewBuilder let cell: (Int, Item) -> Cell
    var body: some View {
        let rows = stride(from: 0, to: items.count, by: max(1, cols)).map { Array(items[$0..<min($0 + cols, items.count)]) }
        VStack(spacing: vSpacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { r, row in
                HStack(alignment: .top, spacing: hSpacing) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { i, x in cell(r * cols + i, x).frame(maxWidth: .infinity) }
                    ForEach(0..<(cols - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
        }
    }
}

// MARK: - O nhap (.field)

struct Field: View {
    let label: String
    @Binding var value: String
    var password = false
    var email = false
    var hint: String? = nil
    var placeholder = ""
    @FocusState private var focus: Bool
    init(label: String, value: Binding<String>, password: Bool = false, email: Bool = false, hint: String? = nil, placeholder: String = "") {
        self.label = label; self._value = value; self.password = password; self.email = email; self.hint = hint; self.placeholder = placeholder
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.bv(13.5, .medium)).foregroundColor(C.muted).padding(.bottom, 6)
            ZStack(alignment: .leading) {
                if value.isEmpty && !placeholder.isEmpty { Text(placeholder).font(.bv(15)).foregroundColor(C.muted.opacity(0.7)) }
                Group {
                    if password { SecureField("", text: $value) } else { TextField("", text: $value) }
                }
                .font(.bv(15)).foregroundColor(C.text).tint(C.accent)
                .keyboardType(email ? .emailAddress : .default)
                .textInputAutocapitalization(email || password ? .never : .sentences)
                .autocorrectionDisabled(email || password)
                .focused($focus)
            }
            .padding(.horizontal, 14).frame(height: 46)
            .background(C.bg).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(focus ? C.accent : C.line, lineWidth: 1))
            if let hint { Text(hint).font(.bv(12.5)).foregroundColor(C.muted).padding(.top, 5) }
        }
        .padding(.bottom, 14)
    }
}

// MARK: - Hop thoai kieu web (.modal-box)

struct WebModal<Content: View>: View {
    let onDismiss: () -> Void
    @ViewBuilder let content: Content
    var body: some View {
        ZStack {
            Color(hex: 0, alpha: 0.7).ignoresSafeArea().onTapGesture(perform: onDismiss)
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(22)
                .frame(maxWidth: 440, alignment: .leading)
                .background(C.surface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(C.line, lineWidth: 1))
                .padding(16)
        }
    }
}

struct ModalTitle: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.bv(19, .bold)).foregroundColor(C.text).padding(.bottom, 10) }
}

struct ModalActions<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { HStack(spacing: 10) { Spacer(); content }.padding(.top, 18) }
}

/// Duong ke 1pt.
struct Line: View {
    var body: some View { Rectangle().fill(C.line).frame(height: 1) }
}

extension View {
    /// Bam khong hieu ung (giong tapNoRipple ben Android).
    func onTap(_ action: @escaping () -> Void) -> some View {
        contentShape(Rectangle()).onTapGesture(perform: action)
    }
}

extension View {
    /// Chu nghieng gia (font Be Vietnam Pro khong co ban Italic; Android tu nghieng nhu vay).
    func slant(_ k: CGFloat = 0.2) -> some View {
        transformEffect(CGAffineTransform(a: 1, b: 0, c: -k, d: 1, tx: k * 10, ty: 0))
    }
}
