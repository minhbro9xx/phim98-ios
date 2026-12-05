import SwiftUI

// MARK: - Trang phim (.detail) — giong SeriesScreen.kt

struct SeriesView: View {
    let id: Int
    @EnvironmentObject var app: AppState
    @StateObject private var l: Loader<SeriesDetail>
    init(id: Int) {
        self.id = id
        _l = StateObject(wrappedValue: Loader<SeriesDetail>.api("/api/series/\(id)"))
    }
    var body: some View {
        LoadBox(l: l, skeleton: { SkelList() }) { d in SeriesBody(d: d) }
            .task(id: app.version) { await l.load() }
    }
}

private struct SeriesBody: View {
    let d: SeriesDetail
    @State private var fav: Bool
    init(d: SeriesDetail) { self.d = d; _fav = State(initialValue: d.favorite) }

    var body: some View {
        let s = d.series
        let resume = d.history?.episodeId.flatMap { h in d.episodes.first { $0.id == h } }
        let first = resume ?? d.episodes.first
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // iOS khong co nut Back cung -> them nut quay lai nho (giong ListPage)
                Button { Router.shared.back() } label: { Ico(Ic.back, 20).frame(width: 34, height: 34, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain).padding(.bottom, 4)
                HStack(alignment: .top, spacing: 0) {
                    Frame(ratio: 2 / 3, radius: 16) { Cover(series: s) }.frame(width: 110)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(s.title).font(.bv(21, .heavy)).foregroundColor(C.text).fixedSize(horizontal: false, vertical: true)
                        if let o = s.titleOrig, !o.trimmingCharacters(in: .whitespaces).isEmpty { Text(o).font(.bv(15)).foregroundColor(C.muted) }
                        if !s.genreList.isEmpty {
                            FlowLayout(spacing: 8) {
                                ForEach(s.genreList, id: \.self) { g in Chip(g) { Router.shared.go(.browse(title: T.t("Thể loại: \(g)", "Genre: \(g)"), genre: g)) } }
                            }.padding(.vertical, 12)
                        } else { Spacer().frame(height: 10) }
                        FlowLayout(spacing: 4) {
                            if s.wide { Tag(text: T.t("PHIM NGANG 16:9", "16:9 MOVIE"), bg: Color(hex: 0x50A0FF, alpha: 0.2), fg: Color(hex: 0x8FC2FF)) }
                            else { Tag(text: T.t("PHIM DỌC 9:16", "VERTICAL 9:16"), bg: Color.white.opacity(0.08), fg: Color(hex: 0xC9C7D6)) }
                            Text(T.t("\(d.episodes.count) tập · \(T.num(s.views)) lượt xem", "\(d.episodes.count) episodes · \(T.num(s.views)) views"))
                                .font(.bv(13.5)).foregroundColor(C.muted)
                        }
                        FlowLayout(spacing: 10) {
                            if let first {
                                WBtn("▶ " + (resume != nil ? T.t("Xem tiếp tập \(first.number)", "Continue EP. \(first.number)") : T.t("Xem từ tập 1", "Watch from EP. 1")),
                                     kind: .primary) { Router.shared.go(.player(seriesId: s.id, epId: first.id)) }
                            }
                            WBtn(fav ? T.t("♥ Đã thích", "♥ Liked") : T.t("♡ Yêu thích", "♡ Favorite")) { toggleFav(s.id) }
                        }.padding(.top, 16)
                    }
                    .padding(.leading, 16).frame(maxWidth: .infinity, alignment: .leading)
                }
                if let desc = s.description, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(desc).font(.bv(15)).foregroundColor(C.text).lineSpacing(6).padding(.top, 18).padding(.bottom, 10)
                } else { Spacer().frame(height: 16) }
                WCard(padding: 16) {
                    FreeLine(s: s)
                }.padding(.top, 6).padding(.bottom, 22)
                SectionHead(T.t("Danh sách tập", "Episodes"), top: 0)
                if d.episodes.isEmpty { Text(T.t("Chưa có tập nào.", "No episodes yet.")).font(.bv(15)).foregroundColor(C.muted) }
                else { EpGrid(eps: d.episodes, current: resume?.id) { e in Router.shared.go(.player(seriesId: s.id, epId: e.id)) } }
            }
            .padding(16).padding(.bottom, 20)
        }
    }

    private func toggleFav(_ sid: Int) {
        Task {
            do {
                let r: FavResult = try await Api.post("/api/favorites/\(sid)")
                fav = r.favorite
                if r.favorite { NewEps.askPermission() }
                toast(r.favorite ? T.t("Đã lưu vào Danh sách", "Saved to My list") : T.t("Đã bỏ khỏi Danh sách", "Removed from My list"))
            } catch { toastErr(error) }
        }
    }
}

/// "MIEN PHI N tap dau · cac tap sau X credit/tap ... · VIP xem tat ca ›"
private struct FreeLine: View {
    let s: Series
    var body: some View {
        let free = T.t("MIỄN PHÍ", "FREE")
        HStack(alignment: .top, spacing: 8) {
            Tag(text: free, bg: C.ok.opacity(0.15), fg: C.ok).padding(.top, 1)
            (Text(T.t("\(s.freeEps) tập đầu  ·  các tập sau ", "first \(s.freeEps) episodes  ·  then "))
             + Text(T.t("\(T.num(s.epPrice)) credit", "\(T.num(s.epPrice)) credits")).fontWeight(.bold)
             + Text(T.t("/tập hoặc xem quảng cáo để mở  ·  ", "/episode or watch an ad to unlock  ·  "))
             + Text(T.t("VIP xem tất cả ›", "VIP watches everything ›")).foregroundColor(C.gold).fontWeight(.semibold))
                .font(.bv(14)).foregroundColor(C.text).lineSpacing(5)
                .onTap { Router.shared.toTab(1) }
        }
    }
}

/// Luoi so tap (.ep-grid): o toi thieu 62, cao 46.
struct EpGrid: View {
    let eps: [Episode]
    let current: Int?
    let onClick: (Episode) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 10)], spacing: 10) {
            ForEach(eps) { e in EpBox(e: e, current: e.id == current).onTap { onClick(e) } }
        }
    }
}

private struct EpBox: View {
    let e: Episode
    let current: Bool
    var body: some View {
        let locked = e.access == nil
        ZStack(alignment: .topTrailing) {
            Text("\(e.number)").font(.bv(15, .semibold)).foregroundColor(locked && !current ? C.muted : .white)
                .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
            if locked { Ico(Ic.lock, 10, C.gold).padding(.top, 4).padding(.trailing, 5) }
        }
        .background(current ? AnyView(C.grad) : AnyView(C.surface))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(current ? .clear : C.line, lineWidth: 1))
    }
}

/// Xep chu / nut tu dong xuong dong (giong FlowRow).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, width: CGFloat = 0
        for v in subviews {
            let sz = v.sizeThatFits(.unspecified)
            let w = min(sz.width, maxW)
            if x > 0 && x + w > maxW { y += rowH + spacing; x = 0; rowH = 0 }
            x += w + spacing; rowH = max(rowH, sz.height); width = max(width, x - spacing)
        }
        return CGSize(width: proposal.width ?? width, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        // can giua theo chieu doc trong moi hang
        var rows: [[(LayoutSubview, CGSize)]] = [[]]
        var cx: CGFloat = 0
        for v in subviews {
            var sz = v.sizeThatFits(.unspecified); sz.width = min(sz.width, bounds.width)
            if cx > 0 && cx + sz.width > bounds.width { rows.append([]); cx = 0 }
            rows[rows.count - 1].append((v, sz)); cx += sz.width + spacing
        }
        for row in rows {
            rowH = row.map { $0.1.height }.max() ?? 0
            x = bounds.minX
            for (v, sz) in row {
                v.place(at: CGPoint(x: x, y: y + (rowH - sz.height) / 2), proposal: ProposedViewSize(sz))
                x += sz.width + spacing
            }
            y += rowH + spacing
        }
    }
}

// MARK: - Tim kiem / the loai / phim ngang / xep hang

struct SearchView: View {
    let q: String
    @StateObject private var l: Loader<Items<Series>>
    init(q: String) {
        self.q = q
        let enc = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? q
        _l = StateObject(wrappedValue: Loader { try await Api.get("/api/series?q=" + enc) })
    }
    var body: some View {
        ListPage(title: T.t("Kết quả cho “\(q)”", "Results for “\(q)”"), l: l)
            .task { await l.load() }
    }
}

struct BrowseView: View {
    let title: String
    @StateObject private var l: Loader<Items<Series>>
    init(title: String, orientation: String?, genre: String?, sort: String?) {
        self.title = title
        var p: [String] = []
        if let g = genre { p.append("genre=" + (g.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? g)) }
        if let o = orientation { p.append("orientation=\(o)") }
        p.append("sort=\(sort ?? "new")")
        let path = "/api/series?" + p.joined(separator: "&")
        _l = StateObject(wrappedValue: Loader { try await Api.get(path) })
    }
    var body: some View {
        ListPage(title: title, l: l).task { await l.load() }
    }
}

private struct ListPage: View {
    let title: String
    @ObservedObject var l: Loader<Items<Series>>
    var body: some View {
        LoadBox(l: l, skeleton: { SkelGrid() }) { d in
            let list = d.items
            let allWide = !list.isEmpty && list.allSatisfy { $0.wide }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 0) {
                        Button { Router.shared.back() } label: { Ico(Ic.back, 20).frame(width: 34, height: 34, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain)
                        Text(title).font(.bv(20, .bold)).foregroundColor(C.text).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                        Text(T.t("\(list.count) phim", "\(list.count) titles")).font(.bv(15)).foregroundColor(C.muted).padding(.leading, 8)
                    }
                    if list.isEmpty { EmptyState(text: T.t("Không tìm thấy phim phù hợp.", "No matching titles.")) }
                    if allWide {
                        RowsGrid(items: list, cols: 2, vSpacing: 18) { _, s in WideCard(s: s) }
                    } else {
                        RowsGrid(items: list, cols: 3, vSpacing: 18) { _, s in Poster(s: s, sub: T.t("\(T.views(s.views)) lượt xem", "\(T.views(s.views)) views")) }
                    }
                }
                .padding(16)
            }
            .refreshable { await l.load() }
        }
    }
}

private let RANK_COLORS = [Color(hex: 0xFFCF4A), Color(hex: 0xD9DDE6), Color(hex: 0xE39B5C)]

struct RankingView: View {
    let newest: Bool
    @StateObject private var l: Loader<Items<Series>>
    init(newest: Bool) {
        self.newest = newest
        _l = StateObject(wrappedValue: Loader<Items<Series>>.api("/api/series" + (newest ? "?sort=new" : "")))
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { Router.shared.back() } label: { Ico(Ic.back, 20).frame(width: 30, height: 46, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain)
                HStack(spacing: 0) {
                    ForEach([false, true], id: \.self) { k in
                        let on = k == newest
                        HStack(spacing: 6) {
                            Ico(k ? Ic.spark : Ic.fire, 15, on ? (k ? Color(hex: 0x8FC2FF) : C.accent2) : C.muted)
                            Text(k ? T.t("Mới lên sóng", "New releases") : T.t("Xếp hạng", "Top chart")).font(.bv(14, .semibold)).foregroundColor(on ? C.text : C.muted)
                        }
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .background(on ? C.surface2 : Color.clear).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .onTap { if !on { Router.shared.replace(.ranking(newest: k)) } }
                    }
                }
                .padding(4).background(C.surface).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(C.line, lineWidth: 1))
            }
            .padding(16)
            LoadBox(l: l, skeleton: { SkelList() }) { d in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if d.items.isEmpty { EmptyState(text: T.t("Chưa có phim nào.", "No titles yet.")) }
                        ForEach(Array(d.items.enumerated()), id: \.element.id) { i, s in HRow(s: s, rank: newest ? nil : i + 1) }
                    }.padding(.horizontal, 16).padding(.bottom, 24)
                }
                .refreshable { await l.load() }
            }
        }
        .task { await l.load() }
    }
}

/// Hang phim ngang (.hrow): so hang + anh + ten + luot xem + the loai.
struct HRow: View {
    let s: Series
    let rank: Int?
    var body: some View {
        HStack(spacing: 0) {
            if let rank {
                Text("\(rank)").font(.bv(20, .heavy)).italic().foregroundColor(rank <= 3 ? RANK_COLORS[rank - 1] : C.muted).frame(width: 30, alignment: .leading)
            }
            Cover(series: s).frame(width: 64, height: 86).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                Text(s.title).font(.bv(15, .bold)).foregroundColor(C.text).lineLimit(2)
                HStack(spacing: 0) {
                    Text(T.eps(s.epCount) + " · ").font(.bv(12.5)).foregroundColor(C.muted)
                    Ico(Ic.eye, 13, C.muted).padding(.trailing, 3)
                    Text(T.views(s.views)).font(.bv(12.5)).foregroundColor(C.muted)
                }.padding(.top, 3)
                MiniTags(tags: Array(s.genreList.prefix(3)))
            }
            .padding(.leading, 12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 7)
        .onTap { Router.shared.go(.series(s.id)) }
    }
}
