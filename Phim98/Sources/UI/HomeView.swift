import SwiftUI

/// Trang chu — giong HomeScreen.kt ben Android.
struct HomeView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var l = Loader<Home>.api("/api/home")
    var body: some View {
        LoadBox(l: l, skeleton: { SkelGrid() }) { h in HomeBody(h: h) }
            .task(id: app.version) { await l.load() }
    }
}

private let PAD: CGFloat = 16

private struct HomeBody: View {
    let h: Home
    var body: some View {
        let moviesRoute = Route.browse(title: T.t("Phim ngang 16:9", "16:9 movies"), orientation: "horizontal")
        let shortsRoute = Route.browse(title: T.t("Phim ngắn dọc", "Vertical shorts"), orientation: "vertical")
        let picks: [Series] = { var seen = Set<Int>(); return (h.featured + h.hot).filter { seen.insert($0.id).inserted }.prefix(6).map { $0 } }()
        let disc = h.discover.isEmpty ? h.fresh : h.discover
        let rank = Array(h.hot.prefix(3))
        let newest = Array((h.newest.isEmpty ? h.fresh : h.newest).prefix(3))
        let cells: [Cell] = {
            var c = disc.map { Cell.s($0) }
            if !rank.isEmpty { c.insert(.rank, at: min(1, c.count)) }
            if !newest.isEmpty { c.insert(.new, at: min(6, c.count)) }
            return c
        }()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if h.featured.isEmpty && h.hot.isEmpty {
                    EmptyState(text: T.t("Chưa có phim nào được đăng.", "No titles have been published yet.")).padding(.horizontal, PAD)
                }
                // Chip nhanh: Shorts, Phim ngang, the loai
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip("Shorts", icon: Ic.play, bg: C.accent.opacity(0.16), border: C.accent.opacity(0.45), fg: C.text) { Router.shared.go(shortsRoute) }
                        Chip(T.t("Phim ngang", "Movies"), icon: Ic.tv, bg: Color(hex: 0x50A0FF, alpha: 0.14), border: Color(hex: 0x50A0FF, alpha: 0.4), fg: C.text) {
                            Router.shared.go(moviesRoute)
                        }
                        ForEach(h.genres, id: \.self) { g in
                            Chip(g) { Router.shared.go(.browse(title: T.t("Thể loại: \(g)", "Genre: \(g)"), genre: g)) }
                        }
                    }.padding(.horizontal, PAD).padding(.vertical, 1)
                }
                if !h.wide.isEmpty { Hero(list: Array(h.wide.prefix(5))).padding(.horizontal, PAD) }
                if !h.continue.isEmpty {
                    SectionHead(T.t("Xem tiếp", "Continue watching"), more: T.t("Tất cả", "All"), onMore: { Router.shared.toTab(2) }).padding(.horizontal, PAD)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(h.continue) { s in
                                let d = s.duration ?? 0
                                CCard(s: s, label: T.ep(s.epNumber ?? 1), progress: d > 0 ? (s.position ?? 0) / d : 0).onTap {
                                    if let ep = s.episodeId { Router.shared.go(.player(seriesId: s.id, epId: ep)) } else { Router.shared.go(.series(s.id)) }
                                }
                            }
                        }.padding(.horizontal, PAD)
                    }
                }
                if !h.wide.isEmpty {
                    SectionHead(T.t("Phim ngang mới", "New movies"), more: T.t("Tất cả", "All"), onMore: { Router.shared.go(moviesRoute) }).padding(.horizontal, PAD)
                    let w = (UIScreen.main.bounds.width) * 0.74
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(h.wide) { s in WideCard(s: s).frame(width: w) }
                        }.padding(.horizontal, PAD)
                    }
                }
                if h.wideHot.count > 1 {
                    SectionHead(T.t("Phim ngang xem nhiều", "Most-watched movies"), more: T.t("Tất cả", "All"), onMore: { Router.shared.go(moviesRoute) }).padding(.horizontal, PAD)
                    RowsGrid(items: Array(h.wideHot.prefix(6)), cols: 2) { _, s in WideCard(s: s) }.padding(.horizontal, PAD).padding(.bottom, 16)
                }
                if !h.shorts.isEmpty {
                    SectionHead(T.t("Phim ngắn dọc", "Vertical shorts"), more: T.t("Lướt Shorts", "Swipe Shorts"), onMore: { Router.shared.go(shortsRoute) }).padding(.horizontal, PAD)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(h.shorts) { s in CCard(s: s, label: T.eps(s.epCount)).onTap { Router.shared.go(.series(s.id)) } }
                        }.padding(.horizontal, PAD)
                    }
                }
                if !picks.isEmpty {
                    SectionHead(T.t("Phim nổi bật", "Featured"), more: T.t("Xem thêm", "More"), onMore: { Router.shared.go(.ranking(newest: false)) }).padding(.horizontal, PAD)
                    RowsGrid(items: picks, cols: 3) { n, s in Poster(s: s, rank: n < 3 ? n + 1 : nil) }.padding(.horizontal, PAD).padding(.bottom, 16)
                }
                // Kham pha: luoi 2 cot so le, xen the Bang xep hang (vi tri 2) va Moi len song (vi tri 7)
                if !cells.isEmpty {
                    SectionHead(T.t("Khám phá", "Discover")).padding(.horizontal, PAD)
                    Masonry(cells: cells, rank: rank, newest: newest).padding(.horizontal, PAD)
                }
            }
            .padding(.top, 16).padding(.bottom, 28)
        }
        .refreshable { AppState.shared.version += 1 }
    }
}

private enum Cell: Identifiable {
    case s(Series), rank, new
    var id: String { switch self { case .s(let x): return "s\(x.id)"; case .rank: return "rank"; case .new: return "new" } }
}

/// Slide phim ngang tu chuyen moi 5 giay (.hero2).
private struct Hero: View {
    let list: [Series]
    @State private var page = 0
    var body: some View {
        Frame(ratio: 16 / 10, radius: 14) {
            ZStack(alignment: .bottomTrailing) {
                TabView(selection: $page) {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, s in
                        ZStack(alignment: .bottomLeading) {
                            Cover(series: s, wide: true, big: true)
                            LinearGradient(stops: [.init(color: .clear, location: 0.25), .init(color: Color(hex: 0x0B0B10, alpha: 0.92), location: 1)], startPoint: .top, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 0) {
                                Tag(text: T.t("PHIM NGANG", "MOVIE"), bg: Color(hex: 0x50A0FF, alpha: 0.2), fg: Color(hex: 0x8FC2FF))
                                Text(s.title).font(.bv(22, .heavy)).foregroundColor(.white).lineLimit(2).padding(.top, 8)
                                Text(heroSub(s)).font(.bv(13)).foregroundColor(Color.white.opacity(0.85)).lineLimit(2).padding(.top, 4).padding(.bottom, 10)
                                WBtn(T.t("Xem ngay", "Watch now"), kind: .primary, size: .sm, icon: Ic.play) { Router.shared.go(.series(s.id)) }
                            }
                            .padding(16).padding(.trailing, 30)
                        }
                        .onTap { Router.shared.go(.series(s.id)) }
                        .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                if list.count > 1 {
                    HStack(spacing: 5) {
                        ForEach(0..<list.count, id: \.self) { i in
                            Capsule().fill(page == i ? Color.white : Color.white.opacity(0.4)).frame(width: page == i ? 16 : 6, height: 6)
                        }
                    }.padding(14).allowsHitTesting(false)
                }
            }
        }
        .padding(.top, 18)
        .task(id: page) {
            guard list.count > 1 else { return }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled { withAnimation { page = (page + 1) % list.count } }
        }
    }
    private func heroSub(_ s: Series) -> String {
        let d = (s.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return d.isEmpty ? s.genreList.joined(separator: " · ") : d
    }
}

/// Luoi 2 cot so le: moi o dat vao cot dang thap hon.
private struct Masonry: View {
    let cells: [Cell]
    let rank: [Series]
    let newest: [Series]
    var body: some View {
        let cols: [[Cell]] = {
            var c: [[Cell]] = [[], []]
            var hgt: [Double] = [0, 0]
            for x in cells {
                var h = 2.1
                if case .s(let s) = x { h = (s.wide ? 9.0 / 16 : 4.0 / 3) + 0.45 }
                let k = hgt[0] <= hgt[1] ? 0 : 1
                c[k].append(x); hgt[k] += h
            }
            return c
        }()
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<2, id: \.self) { k in
                VStack(spacing: 16) {
                    ForEach(cols[k]) { c in cell(c) }
                }.frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }
    @ViewBuilder private func cell(_ c: Cell) -> some View {
        switch c {
        case .s(let s): DCard(s: s)
        case .rank: InfoCard(isRank: true, list: rank)
        case .new: InfoCard(isRank: false, list: newest)
        }
    }
}

private struct DCard: View {
    let s: Series
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Frame(ratio: s.wide ? 16 / 9 : 3 / 4) {
                ZStack {
                    Cover(series: s, wide: s.wide)
                    VStack {
                        HStack(alignment: .top) {
                            Badge(text: T.eps(s.epCount)); Spacer()
                            if s.wide { Badge(text: "16:9", bg: Color(hex: 0x286EDC, alpha: 0.85)) }
                        }
                        Spacer()
                    }.padding(8)
                }
            }
            Text(s.title).font(.bv(14, .semibold)).foregroundColor(C.text).lineLimit(2).padding(.top, 9)
            MiniTags(tags: Array(s.genreList.prefix(2)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onTap { Router.shared.go(.series(s.id)) }
    }
}

private let RANK_COLORS = [Color(hex: 0xFFCF4A), Color(hex: 0xD9DDE6), Color(hex: 0xE39B5C)]

/// The Bang xep hang / Moi len song trong luoi Kham pha.
private struct InfoCard: View {
    let isRank: Bool
    let list: [Series]
    var body: some View {
        let tint = isRank ? Color(hex: 0xFF8A3D, alpha: 0.14) : Color(hex: 0x50A0FF, alpha: 0.14)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Ico(isRank ? Ic.fire : Ic.spark, 16, isRank ? C.accent2 : Color(hex: 0x8FC2FF))
                Text(isRank ? T.t("Bảng xếp hạng", "Top chart") : T.t("Mới lên sóng", "New releases")).font(.bv(15.5, .bold)).foregroundColor(C.text).lineLimit(1)
            }
            .padding(.leading, 2).padding(.top, 2).padding(.bottom, 10)
            ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                HStack(spacing: 0) {
                    if isRank {
                        Text("\(i + 1)").font(.bv(18, .heavy)).italic().foregroundColor(RANK_COLORS[min(i, 2)]).padding(.leading, 4).frame(width: 22, alignment: .leading)
                    }
                    Frame(ratio: 3 / 4, radius: 8) { Cover(series: s) }.frame(width: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.title).font(.bv(13.5, .bold)).foregroundColor(C.text).lineLimit(1)
                        if isRank {
                            HStack(spacing: 4) { Ico(Ic.eye, 13, C.muted); Text(T.views(s.views)).font(.bv(12.5)).foregroundColor(C.muted) }
                        } else {
                            Text(s.genreList.first ?? T.eps(s.epCount)).font(.bv(12.5)).foregroundColor(C.muted).lineLimit(1)
                        }
                    }.padding(.leading, 9).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 5)
                .onTap { Router.shared.go(.series(s.id)) }
            }
            Spacer().frame(height: 8)
            WBtn(T.t("Xem thêm", "More"), size: .sm, full: true, trailing: Ic.chev) { Router.shared.go(.ranking(newest: !isRank)) }
        }
        .padding(12)
        .background(LinearGradient(colors: [tint, C.surface], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(C.line, lineWidth: 1))
    }
}
