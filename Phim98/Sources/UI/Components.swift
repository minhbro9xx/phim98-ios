import SwiftUI

// MARK: - Nut bam giong web (.btn)

enum BtnKind { case normal, primary, gold, ghost, white }

struct WBtn: View {
    let title: String
    var kind: BtnKind = .normal
    var small = false
    var full = false
    var icon: String? = nil
    var enabled = true
    let action: () -> Void

    init(_ title: String, kind: BtnKind = .normal, small: Bool = false, full: Bool = false, icon: String? = nil, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title; self.kind = kind; self.small = small; self.full = full; self.icon = icon; self.enabled = enabled; self.action = action
    }

    var body: some View {
        Button(action: { if enabled { action() } }) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: small ? 12 : 14, weight: .bold)) }
                Text(title).font(.bv(small ? 13 : 15, .bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundColor(kind == .gold || kind == .white ? Color(hex: 0x241a05) : .white)
            .padding(.horizontal, small ? 12 : 18)
            .frame(maxWidth: full ? .infinity : nil, minHeight: small ? 34 : 46)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: small ? 10 : 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: small ? 10 : 13, style: .continuous).stroke(kind == .normal || kind == .ghost ? C.line : .clear, lineWidth: 1))
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var bg: some View {
        switch kind {
        case .primary: C.gradH
        case .gold: C.goldGrad
        case .white: Color.white
        case .ghost: Color.clear
        case .normal: C.surface2
        }
    }
}

struct Chip: View {
    let text: String
    var icon: String? = nil
    var on = false
    var tint: Color = C.accent
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 12, weight: .bold)) }
                Text(text).font(.bv(14, .semibold))
            }
            .foregroundColor(on ? .white : C.text.opacity(0.85))
            .padding(.horizontal, 14).frame(height: 34)
            .background(on ? tint.opacity(0.18) : C.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(on ? tint.opacity(0.6) : C.line, lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

struct Tag: View {
    let text: String
    var color: Color = C.accent
    var body: some View {
        Text(text).font(.bv(11, .bold)).foregroundColor(color)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(color.opacity(0.15)).clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct Coin: View {
    var size: CGFloat = 20
    var body: some View {
        ZStack {
            Circle().fill(C.goldGrad)
            Text("P").font(.bv(size * 0.55, .heavy)).foregroundColor(Color(hex: 0x7a5200))
        }.frame(width: size, height: size)
    }
}

struct WCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(C.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(C.line, lineWidth: 1))
    }
}

struct SectionHead: View {
    let title: String
    var more: String? = nil
    var onMore: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.bv(20, .bold)).foregroundColor(C.text)
            Spacer()
            if let more, let onMore {
                Button(action: onMore) {
                    HStack(spacing: 2) { Text(more).font(.bv(14, .medium)); Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)) }
                        .foregroundColor(C.muted)
                }.buttonStyle(.plain)
            }
        }
        .padding(.top, 22).padding(.bottom, 12)
    }
}

// MARK: - Anh bia

/// Anh bia phim; chua co anh thi ve nen chuyen mau + ten phim (giong web).
struct Cover: View {
    let series: Series
    var wide = false
    var width = 360
    var body: some View {
        let url = wide ? (series.thumbURL(width) ?? series.coverURL(width)) : (series.coverURL(width) ?? series.thumbURL(width))
        ZStack {
            placeholder
            if let url {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.15))) { phase in
                    if case .success(let img) = phase { img.resizable().scaledToFill() } else { Color.clear }
                }
            }
        }
        .clipped()
    }
    private var placeholder: some View {
        let palettes: [[UInt32]] = [[0xFF4D6D, 0x6A1B9A], [0xFF8A3D, 0xB0281A], [0x26C6DA, 0x14213D], [0x7C4DFF, 0x1A237E], [0x43A047, 0x0D3B2E]]
        let p = palettes[abs(series.id) % palettes.count]
        return LinearGradient(colors: [Color(hex: p[0]), Color(hex: p[1])], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(Text(series.title).font(.bv(13, .bold)).foregroundColor(.white.opacity(0.85)).multilineTextAlignment(.center).padding(8), alignment: .bottom)
    }
}

/// The poster doc 2:3 (luoi phim).
struct Poster: View {
    let s: Series
    var rank: Int? = nil
    var sub: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Cover(series: s)
                .aspectRatio(2 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if s.epCount > 0 {
                        Text(T.eps(s.epCount)).font(.bv(11, .bold)).foregroundColor(.white)
                            .padding(.horizontal, 7).padding(.vertical, 3).background(Color.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 6)).padding(7)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if let rank {
                        Text("\(rank)").font(.system(size: 40, weight: .black).italic()).foregroundColor(.white)
                            .shadow(color: .black.opacity(0.7), radius: 3).padding(.leading, 8).padding(.bottom, 2)
                    }
                }
            Text(s.title).font(.bv(14, .semibold)).foregroundColor(C.text).lineLimit(2)
            if let sub { Text(sub).font(.bv(12)).foregroundColor(C.muted).lineLimit(1) }
        }
    }
}

/// The phim ngang 16:9.
struct WideCard: View {
    let s: Series
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Cover(series: s, wide: true, width: 640)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if s.epCount > 0 {
                        Text(T.eps(s.epCount)).font(.bv(11, .bold)).foregroundColor(.white)
                            .padding(.horizontal, 7).padding(.vertical, 3).background(Color.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 6)).padding(7)
                    }
                }
            Text(s.title).font(.bv(14, .semibold)).foregroundColor(C.text).lineLimit(1)
            if !s.genreList.isEmpty { Text(s.genreList.prefix(2).joined(separator: " · ")).font(.bv(12)).foregroundColor(C.muted).lineLimit(1) }
        }
    }
}

// MARK: - Tai du lieu

/// Tai 1 API, hien khung cho / loi + nut thu lai.
@MainActor
final class Loader<V>: ObservableObject {
    @Published var value: V?
    @Published var error: String?
    @Published var loading = false
    private let fetch: () async throws -> V
    init(_ fetch: @escaping () async throws -> V) { self.fetch = fetch }
    func load(silent: Bool = false) async {
        if !silent { loading = true }
        error = nil
        do { value = try await fetch() } catch { if value == nil { self.error = (error as? ApiError)?.message ?? error.localizedDescription } }
        loading = false
    }
}

struct LoadView<V, Content: View>: View {
    @ObservedObject var loader: Loader<V>
    @ViewBuilder let content: (V) -> Content
    var body: some View {
        if let v = loader.value { content(v) }
        else if let e = loader.error { ErrorBox(text: e) { Task { await loader.load() } } }
        else { ProgressView().tint(C.accent).frame(maxWidth: .infinity, minHeight: 240) }
    }
}

struct ErrorBox: View {
    let text: String
    let retry: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark").font(.system(size: 34)).foregroundColor(C.muted)
            Text(text).font(.bv(14)).foregroundColor(C.muted).multilineTextAlignment(.center)
            WBtn(T.t("Thử lại", "Retry"), small: true, action: retry)
        }.frame(maxWidth: .infinity, minHeight: 260).padding(24)
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    var text: String = ""
    var btn: String? = nil
    var onBtn: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 38)).foregroundColor(C.muted)
            Text(title).font(.bv(17, .bold)).foregroundColor(C.text)
            if !text.isEmpty { Text(text).font(.bv(14)).foregroundColor(C.muted).multilineTextAlignment(.center) }
            if let btn, let onBtn { WBtn(btn, kind: .primary, small: true, action: onBtn).padding(.top, 4) }
        }.frame(maxWidth: .infinity).padding(.vertical, 40).padding(.horizontal, 24)
    }
}

// MARK: - Dau trang con

struct BackCircle: View {
    var action: (() -> Void)? = nil
    var body: some View {
        Button { if let action { action() } else { Router.shared.back() } } label: {
            Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                .frame(width: 38, height: 38).background(Color.black.opacity(0.45)).clipShape(Circle())
        }.buttonStyle(.plain)
    }
}

struct PageTitle: View {
    let title: String
    var sub: String? = nil
    var body: some View {
        HStack(spacing: 10) {
            BackCircle()
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.bv(20, .bold)).foregroundColor(C.text).lineLimit(1)
                if let sub { Text(sub).font(.bv(13)).foregroundColor(C.muted) }
            }
            Spacer()
        }.padding(.horizontal, 16).padding(.vertical, 8)
    }
}

/// Luoi deu n cot (dung trong ScrollView).
struct PGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    var cols = 3
    var spacing: CGFloat = 12
    @ViewBuilder let cell: (Int, Item) -> Cell
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: cols), spacing: 16) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, x in cell(i, x) }
        }
    }
}

/// So cot luoi poster theo do rong (iPad nhieu cot hon).
func gridCols(_ width: CGFloat, base: Int) -> Int {
    width > 900 ? base + 3 : width > 600 ? base + 1 : base
}

extension View {
    /// Bam khong hieu ung (giong tapNoRipple ben Android).
    func onTap(_ action: @escaping () -> Void) -> some View {
        contentShape(Rectangle()).onTapGesture(perform: action)
    }
}
