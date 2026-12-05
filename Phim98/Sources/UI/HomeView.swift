import SwiftUI

/// Trang chu: giong homeRender cua web.
struct HomeView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var router: Router
    @StateObject private var l = Loader<Home> { try await Api.get("/api/home") }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                LoadView(loader: l) { d in content(d, width: geo.size.width) }
                    .padding(.bottom, 24)
            }
            .refreshable { await l.load(silent: true) }
        }
        .task(id: app.version) { await l.load(silent: l.value != nil) }
    }

    @ViewBuilder private func content(_ d: Home, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Chip(text: "Shorts", icon: "play.fill", on: true) { router.go(.browse(title: T.t("Phim ngắn dọc", "Short dramas"), orientation: "vertical")) }
                    Chip(text: T.t("Phim ngang", "Movies"), icon: "tv", on: true, tint: Color(hex: 0x4D9DFF)) { router.go(.browse(title: T.t("Phim ngang 16:9", "Movies 16:9"), orientation: "horizontal")) }
                    ForEach(d.genres, id: \.self) { g in Chip(text: g) { router.go(.browse(title: g, genre: g)) } }
                }.padding(.horizontal, 16).padding(.top, 12)
            }

            let heroes = Array((d.wideHot + d.wide).reduce(into: [Series]()) { acc, s in if !acc.contains(where: { $0.id == s.id }) { acc.append(s) } }.prefix(6))
            if !heroes.isEmpty { Hero(items: heroes).padding(.horizontal, 16).padding(.top, 14) }

            VStack(alignment: .leading, spacing: 0) {
                if !d.continue.isEmpty {
                    SectionHead(title: T.t("Xem tiếp", "Continue watching"), more: T.t("Tất cả", "All")) { router.toTab(2) }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(d.continue) { s in
                                ContinueCard(s: s).frame(width: 118).onTap {
                                    if let ep = s.episodeId { router.go(.player(seriesId: s.id, epId: ep)) } else { router.go(.series(s.id)) }
                                }
                            }
                        }.padding(.horizontal, 16)
                    }.padding(.horizontal, -16)
                }
                if !d.wide.isEmpty {
                    SectionHead(title: T.t("Phim ngang mới", "New movies"), more: T.t("Xem thêm", "More")) { router.go(.browse(title: T.t("Phim ngang 16:9", "Movies 16:9"), orientation: "horizontal")) }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(d.wide) { s in WideCard(s: s).frame(width: min(width * 0.74, 360)).onTap { router.go(.series(s.id)) } }
                        }.padding(.horizontal, 16)
                    }.padding(.horizontal, -16)
                }
                if !d.wideHot.isEmpty {
                    SectionHead(title: T.t("Phim ngang xem nhiều", "Popular movies"))
                    PGrid(items: Array(d.wideHot.prefix(6)), cols: gridCols(width, base: 2)) { _, s in WideCard(s: s).onTap { router.go(.series(s.id)) } }
                }
                if !d.shorts.isEmpty {
                    SectionHead(title: T.t("Phim ngắn dọc", "Short dramas"), more: T.t("Lướt Shorts", "Browse")) { router.go(.browse(title: T.t("Phim ngắn dọc", "Short dramas"), orientation: "vertical")) }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(d.shorts) { s in Poster(s: s).frame(width: 112).onTap { router.go(.series(s.id)) } }
                        }.padding(.horizontal, 16)
                    }.padding(.horizontal, -16)
                }
                let picks = Array((d.featured + d.hot).reduce(into: [Series]()) { acc, s in if !acc.contains(where: { $0.id == s.id }) { acc.append(s) } }.prefix(6))
                if !picks.isEmpty {
                    SectionHead(title: T.t("Phim nổi bật", "Featured"), more: T.t("Xem thêm", "More")) { router.go(.ranking(newest: false)) }
                    PGrid(items: picks, cols: gridCols(width, base: 3)) { i, s in Poster(s: s, rank: i < 3 ? i + 1 : nil).onTap { router.go(.series(s.id)) } }
                }
                if !d.discover.isEmpty {
                    SectionHead(title: T.t("Khám phá", "Discover"))
                    PGrid(items: d.discover, cols: gridCols(width, base: 2)) { _, s in
                        VStack(alignment: .leading, spacing: 6) {
                            Cover(series: s, wide: s.wide, width: 480)
                                .aspectRatio(s.wide ? 16 / 9 : 3 / 4, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Text(s.title).font(.bv(14, .semibold)).foregroundColor(C.text).lineLimit(2)
                            Text("\(T.eps(s.epCount)) · \(T.views(s.views)) \(T.t("lượt xem", "views"))").font(.bv(12)).foregroundColor(C.muted)
                        }.onTap { router.go(.series(s.id)) }
                    }
                }
            }.padding(.horizontal, 16)
        }
    }
}

/// Banner lon tu chay 5 giay (giong .hero2).
struct Hero: View {
    let items: [Series]
    @EnvironmentObject var router: Router
    @State private var i = 0
    private let timer = Timer.publish(every: 5, on: .main, in: .common).autoconnect()
    var body: some View {
        TabView(selection: $i) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, s in
                ZStack(alignment: .bottomLeading) {
                    Cover(series: s, wide: true, width: 960)
                    LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.title).font(.bv(20, .heavy)).foregroundColor(.white).lineLimit(1)
                        Text(([T.eps(s.epCount)] + s.genreList.prefix(2)).joined(separator: " · ")).font(.bv(12.5)).foregroundColor(.white.opacity(0.8))
                    }.padding(14).padding(.bottom, 14)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .tag(idx)
                .onTap { router.go(.series(s.id)) }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .aspectRatio(16 / 10, contentMode: .fit)
        .onReceive(timer) { _ in withAnimation { i = (i + 1) % max(1, items.count) } }
    }
}

struct ContinueCard: View {
    let s: Series
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Cover(series: s)
                .aspectRatio(2 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .bottom) {
                    if let p = s.position, let d = s.duration, d > 0 {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(Color.white.opacity(0.25))
                                Rectangle().fill(C.accent).frame(width: g.size.width * min(1, p / d))
                            }
                        }.frame(height: 3).clipShape(Capsule()).padding(8)
                    }
                }
            Text(s.title).font(.bv(14, .semibold)).foregroundColor(C.text).lineLimit(1)
            if let n = s.epNumber { Text(T.ep(n)).font(.bv(12)).foregroundColor(C.muted) }
        }
    }
}
