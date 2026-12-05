import SwiftUI

/// Trang chu — giong HomeScreen.kt ben Android (giao dien theo app mau 12/2026).
struct HomeView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var l = Loader<Home>.api("/api/home")
    var body: some View {
        LoadBox(l: l, skeleton: { SkelGrid() }) { h in HomeBody(h: h) }
            .task(id: app.version) { await l.load() }
            .onDisappear { UIState.shared.headerHidden = false }
    }
}

private let PAD: CGFloat = 16

private struct ScrollY: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// O trong luoi Kham pha: phim, hoac the thong tin (Moi / Xep hang / the loai).
private enum Cell: Identifiable {
    case s(Series)
    case info(kind: String, title: String, list: [Series], tone: Int, route: Route)
    var id: String {
        switch self {
        case .s(let x): return "s" + String(x.id)
        case .info(let kind, let title, _, _, _): return kind + ":" + title
        }
    }
}

private let GENRE_TONES: [[Color]] = [
    [Color(hex: 0x23407A), Color(hex: 0x101D3A)], [Color(hex: 0x4A2F86), Color(hex: 0x1D1440)], [Color(hex: 0x116A68), Color(hex: 0x083230)],
    [Color(hex: 0x7A2A69), Color(hex: 0x34122E)], [Color(hex: 0x5B6A1F), Color(hex: 0x29300E)],
]

private struct HomeBody: View {
    let h: Home
    @State private var lastY: CGFloat = 0
    var body: some View {
        let disc = h.discover.isEmpty ? h.fresh : h.discover
        let rank = Array(h.hot.prefix(3))
        let newest = Array((h.newest.isEmpty ? h.fresh : h.newest).prefix(3))
        let cells: [Cell] = {
            var genreCards: [Cell] = []
            for (i, g) in h.genres.enumerated() {
                let list = disc.filter { $0.genreList.contains(g) }.sorted { $0.views > $1.views }
                if !list.isEmpty {
                    genreCards.append(.info(kind: "genre", title: g, list: list, tone: i % GENRE_TONES.count,
                                            route: .browse(title: T.t("Thể loại: ", "Genre: ") + g, genre: g)))
                }
            }
            var cards: [Cell] = []
            if !newest.isEmpty { cards.append(.info(kind: "new", title: T.t("Mới", "New"), list: newest, tone: 0, route: .ranking(newest: true))) }
            if let g = genreCards.first { cards.append(g) }
            if !rank.isEmpty { cards.append(.info(kind: "rank", title: T.t("Xếp hạng", "Ranking"), list: rank, tone: 0, route: .ranking(newest: false))) }
            cards.append(contentsOf: genreCards.dropFirst())
            var out: [Cell] = []
            for (i, s) in disc.enumerated() {
                out.append(.s(s))
                if i % 3 == 0 && !cards.isEmpty { out.append(cards.removeFirst()) }
            }
            out.append(contentsOf: cards)
            return out
        }()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                GeometryReader { g in Color.clear.preference(key: ScrollY.self, value: g.frame(in: .named("homeScroll")).minY) }.frame(height: 0)
                if h.featured.isEmpty && h.hot.isEmpty {
                    EmptyState(text: T.t("Chưa có phim nào được đăng.", "No titles have been published yet.")).padding(.horizontal, PAD)
                }
                if !h.continue.isEmpty {
                    SectionHead(T.t("Xem tiếp", "Continue Watching"), top: 14).padding(.horizontal, PAD)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(h.continue) { s in
                                VStack(alignment: .leading, spacing: 6) {
                                    ArtCover(s: s, small: true).aspectRatio(3 / 4, contentMode: .fit)
                                    Text(T.ep(s.epNumber ?? 1)).font(.bv(13, .semibold)).foregroundColor(C.muted)
                                }
                                .frame(width: 112)
                                .onTap {
                                    if let ep = s.episodeId { Router.shared.go(.player(seriesId: s.id, epId: ep)) } else { Router.shared.go(.series(s.id)) }
                                }
                            }
                        }.padding(.horizontal, PAD)
                    }
                }
                if !disc.isEmpty {
                    SectionHead(T.t("Phim độc quyền", "Original Series"), top: h.continue.isEmpty ? 14 : 28).padding(.horizontal, PAD)
                    RowsGrid(items: Array(disc.prefix(12)), cols: 3, hSpacing: 8, vSpacing: 10) { _, s in Tile(s: s) }.padding(.horizontal, PAD)
                }
                if !cells.isEmpty {
                    SectionHead(T.t("Khám phá", "Discover"), top: 24).padding(.horizontal, PAD)
                    Masonry(cells: cells).padding(.horizontal, PAD)
                }
            }
            .padding(.top, 4).padding(.bottom, 28)
        }
        .coordinateSpace(name: "homeScroll")
        .onPreferenceChange(ScrollY.self) { y in
            // Cuon xuong: an thanh dau; cuon len: hien lai (nhu app mau).
            let d = y - lastY
            if y > -60 { if UIState.shared.headerHidden { withAnimation(.easeOut(duration: 0.2)) { UIState.shared.headerHidden = false } } }
            else if d < -8 { if !UIState.shared.headerHidden { withAnimation(.easeOut(duration: 0.2)) { UIState.shared.headerHidden = true } } }
            else if d > 8 { if UIState.shared.headerHidden { withAnimation(.easeOut(duration: 0.2)) { UIState.shared.headerHidden = false } } }
            if abs(d) > 8 { lastY = y }
        }
        .onAppear { UIState.shared.searchHints = disc.map { $0.title } }
        .refreshable { AppState.shared.version += 1 }
    }
}

/// Anh bia doc co ten phim in o chan anh (anh bia cua minh khong co chu).
private struct ArtCover: View {
    let s: Series
    var small = false
    var bottomPad: CGFloat = 9
    var body: some View {
        ZStack(alignment: .bottom) {
            Cover(series: s)
            if s.coverURL() != nil {
                Text(s.title.uppercased()).font(.bv(small ? 12 : 13, .heavy)).foregroundColor(.white).multilineTextAlignment(.center).lineLimit(3)
                    .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 6).padding(.top, 22).padding(.bottom, bottomPad)
                    .background(LinearGradient(colors: [.clear, Color.black.opacity(0.78)], startPoint: .top, endPoint: .bottom))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: small ? 10 : 12, style: .continuous))
    }
}

/// O luoi 3 cot "Phim doc quyen": anh 3:4 + nhan do "TAP MOI".
private struct Tile: View {
    let s: Series
    var body: some View {
        ZStack(alignment: .bottom) {
            ArtCover(s: s, small: true, bottomPad: s.fresh ? 34 : 9)
            if s.fresh {
                Text(T.t("TẬP MỚI", "NEW EPISODE")).font(.bv(11, .heavy)).foregroundColor(.white)
                    .padding(.horizontal, 8).padding(.vertical, 2).background(Color(hex: 0xE8233A))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)).padding(.bottom, 8)
            }
        }
        .aspectRatio(3 / 4, contentMode: .fit)
        .onTap { Router.shared.go(.series(s.id)) }
    }
}

/// Luoi 2 cot so le: moi o dat vao cot dang thap hon.
private struct Masonry: View {
    let cells: [Cell]
    var body: some View {
        let cols: [[Cell]] = {
            var c: [[Cell]] = [[], []]
            var hgt: [Double] = [0, 0]
            for x in cells {
                var h = 4.0 / 3 + 0.3
                if case .info(_, _, let list, _, _) = x { h = 0.55 + 0.55 * Double(min(list.count, 3)) + 0.4 }
                let k = hgt[0] <= hgt[1] ? 0 : 1
                c[k].append(x); hgt[k] += h
            }
            return c
        }()
        HStack(alignment: .top, spacing: 10) {
            ForEach(0..<2, id: \.self) { k in
                VStack(spacing: 14) {
                    ForEach(cols[k]) { c in cell(c) }
                }.frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }
    @ViewBuilder private func cell(_ c: Cell) -> some View {
        switch c {
        case .s(let s): DCard(s: s)
        case .info(let kind, let title, let list, let tone, let route): InfoCard(kind: kind, title: title, list: list, tone: tone, route: route)
        }
    }
}

private struct DCard: View {
    let s: Series
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ArtCover(s: s).aspectRatio(3 / 4, contentMode: .fit)
            let tags = Array(s.genreList.prefix(2))
            if !tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(tags, id: \.self) { t in
                        Text(t).font(.bv(11.5)).foregroundColor(Color(hex: 0xC9C9D3)).lineLimit(1)
                            .padding(.horizontal, 8).padding(.vertical, 2).background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onTap { Router.shared.go(.series(s.id)) }
    }
}

/// The mau trong luoi Kham pha: tieu de nghieng, 3 phim (anh + ten + luot xem), nut "Xem them".
private struct InfoCard: View {
    let kind: String
    let title: String
    let list: [Series]
    let tone: Int
    let route: Route
    var body: some View {
        let isRank = kind == "rank"
        let bg: [Color] = kind == "new" ? [Color(hex: 0x6B3FD6), Color(hex: 0x2A1A63)]
            : isRank ? [Color(hex: 0x7A1F2B), Color(hex: 0x330D14)] : GENRE_TONES[tone]
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if isRank { Text("❨ ").font(.bv(18)).foregroundColor(Color(hex: 0xFFB36B)) }
                Text(title).font(.bv(19, .heavy)).slant().foregroundColor(.white).lineLimit(1)
                if isRank { Text(" ❩").font(.bv(18)).foregroundColor(Color(hex: 0xFFB36B)) }
            }
            .frame(maxWidth: .infinity).padding(.bottom, 12)
            ForEach(Array(list.prefix(3).enumerated()), id: \.element.id) { i, s in
                HStack(spacing: 9) {
                    ZStack(alignment: .bottomLeading) {
                        Frame(ratio: 3 / 4, radius: 7) { Cover(series: s) }
                        if isRank { Text(String(i + 1)).font(.custom("BeVietnamPro-ExtraBold", size: 25)).slant().foregroundColor(.white).shadow(color: .black.opacity(0.8), radius: 2).padding(.leading, 2).offset(y: 3) }
                    }.frame(width: 50)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.title).font(.bv(13.5, .bold)).foregroundColor(.white).lineLimit(2)
                        HStack(spacing: 3) {
                            Ico(Ic.fire, 12, isRank ? Color(hex: 0xFF4D4D) : Color(hex: 0xFF8A3D))
                            Text(T.views(s.views)).font(.bv(12)).foregroundColor(isRank ? Color(hex: 0xFF7A7A) : Color.white.opacity(0.7))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 10)
                .onTap { Router.shared.go(.series(s.id)) }
            }
            Text(T.t("Xem thêm", "Explore More")).font(.bv(14, .bold)).foregroundColor(.white)
                .frame(maxWidth: .infinity).frame(height: 38)
                .background(isRank ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFF3B4E), Color(hex: 0xE0202F)], startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(Color.white.opacity(0.14)))
                .clipShape(Capsule())
                .padding(.top, 2)
                .onTap { Router.shared.go(route) }
        }
        .padding(.horizontal, 12).padding(.vertical, 14)
        .background(LinearGradient(colors: bg, startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
