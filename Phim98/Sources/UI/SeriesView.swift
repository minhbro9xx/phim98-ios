import SwiftUI

/// Trang chi tiet phim: anh bia, thong tin, nut xem / yeu thich / tai, danh sach tap.
struct SeriesView: View {
    let id: Int
    @EnvironmentObject var app: AppState
    @StateObject private var l: Loader<SeriesDetail>
    init(id: Int) {
        self.id = id
        _l = StateObject(wrappedValue: Loader { try await Api.get("/api/series/\(id)") })
    }

    var body: some View {
        VStack(spacing: 0) {
            PageTitle(title: l.value?.series.title ?? "")
            ScrollView {
                LoadView(loader: l) { d in SeriesBody(d: d) }
            }
            .refreshable { await l.load(silent: true) }
        }
        .task(id: app.version) { await l.load(silent: l.value != nil) }
    }
}

private struct SeriesBody: View {
    let d: SeriesDetail
    @EnvironmentObject var router: Router
    @EnvironmentObject var app: AppState
    @ObservedObject private var dl = Downloads.shared
    @State private var fav: Bool
    init(d: SeriesDetail) { self.d = d; _fav = State(initialValue: d.favorite) }

    var body: some View {
        let s = d.series
        let resume = d.history?.episodeId.flatMap { h in d.episodes.first { $0.id == h } }
        let first = resume ?? d.episodes.first
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Cover(series: s, width: 360)
                    .frame(width: 110).aspectRatio(2 / 3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 8) {
                    Text(s.title).font(.bv(21, .heavy)).foregroundColor(C.text)
                    FlowChips(items: s.genreList)
                    Text("\(T.eps(d.episodes.count)) · \(T.views(s.views)) \(T.t("lượt xem", "views"))").font(.bv(13)).foregroundColor(C.muted)
                    if s.wide { Tag(text: "16:9", color: Color(hex: 0x4D9DFF)) }
                }
            }
            HStack(spacing: 10) {
                if let first {
                    WBtn(resume != nil ? T.t("Xem tiếp \(T.ep(first.number))", "Continue \(T.ep(first.number))") : T.t("Xem từ tập 1", "Watch EP. 1"),
                         kind: .primary, full: true, icon: "play.fill") { router.go(.player(seriesId: s.id, epId: first.id)) }
                }
                WBtn(fav ? T.t("Đã lưu", "Saved") : T.t("Yêu thích", "Save"), icon: fav ? "heart.fill" : "heart") { toggleFav(s.id) }
            }
            WCard {
                Group {
                    Text(T.t("Miễn phí ", "Free ")).foregroundColor(C.ok).fontWeight(.bold)
                    + Text(T.t("\(s.freeEps) tập đầu, các tập sau \(T.num(s.epPrice)) credit / tập. ", "first \(s.freeEps) episodes, then \(T.num(s.epPrice)) credits each. ")).foregroundColor(C.text)
                    + Text(T.t("VIP xem tất cả ›", "VIP watches all ›")).foregroundColor(C.gold).fontWeight(.semibold)
                }
                .font(.bv(14)).lineSpacing(4)
                .onTap { router.toTab(1) }
            }
            if let desc = s.description, !desc.isEmpty {
                Text(desc).font(.bv(14)).foregroundColor(C.text.opacity(0.85)).lineSpacing(4)
            }
            HStack {
                Text(T.t("Danh sách tập", "Episodes")).font(.bv(18, .bold)).foregroundColor(C.text)
                Spacer()
                let free = d.episodes.filter { !$0.locked }
                if !free.isEmpty {
                    Button { for e in free { dl.start(series: s, ep: e) } ; toast(T.t("Đang tải \(free.count) tập xem được…", "Downloading \(free.count) episodes…")) } label: {
                        Label(T.t("Tải các tập mở", "Download open"), systemImage: "arrow.down.circle").font(.bv(13, .semibold)).foregroundColor(C.muted)
                    }.buttonStyle(.plain)
                }
            }.padding(.top, 6)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 8)], spacing: 8) {
                ForEach(d.episodes) { e in
                    let cur = e.id == resume?.id
                    ZStack(alignment: .topTrailing) {
                        Text("\(e.number)").font(.bv(15, .bold)).foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(cur ? AnyView(C.gradH) : AnyView(C.surface2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        if e.locked {
                            Image(systemName: "lock.fill").font(.system(size: 9)).foregroundColor(C.muted).padding(5)
                        } else if dl.isDone(e.id) {
                            Image(systemName: "arrow.down.circle.fill").font(.system(size: 10)).foregroundColor(C.ok).padding(4)
                        }
                    }
                    .onTap { router.go(.player(seriesId: s.id, epId: e.id)) }
                }
            }
        }
        .padding(16).padding(.bottom, 20)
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

struct FlowChips: View {
    let items: [String]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(items.prefix(3), id: \.self) { g in
                Text(g).font(.bv(12, .medium)).foregroundColor(C.text.opacity(0.85))
                    .padding(.horizontal, 9).padding(.vertical, 4).background(C.surface2).clipShape(Capsule())
            }
        }
    }
}

// MARK: - Tim kiem / danh sach / xep hang

struct SearchView: View {
    let initial: String
    @EnvironmentObject var router: Router
    @State private var q = ""
    @State private var items: [Series]? = nil
    @State private var busy = false
    @FocusState private var focus: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                BackCircle()
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(C.muted)
                    TextField(T.t("Tìm phim…", "Search…"), text: $q).font(.bv(15)).foregroundColor(C.text)
                        .focused($focus).submitLabel(.search).onSubmit { Task { await run() } }
                        .autocorrectionDisabled()
                    if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(C.muted) } }
                }
                .padding(.horizontal, 14).frame(height: 40).background(C.surface).clipShape(Capsule())
            }.padding(.horizontal, 16).padding(.vertical, 8)
            GeometryReader { geo in
                ScrollView {
                    if busy { ProgressView().tint(C.accent).padding(40) }
                    else if let items {
                        if items.isEmpty { EmptyState(icon: "magnifyingglass", title: T.t("Không tìm thấy phim", "No results"), text: T.t("Thử từ khoá khác nhé.", "Try another keyword.")) }
                        else {
                            PGrid(items: items, cols: gridCols(geo.size.width, base: 3)) { _, s in Poster(s: s).onTap { router.go(.series(s.id)) } }.padding(16)
                        }
                    } else {
                        EmptyState(icon: "film", title: T.t("Tìm phim bạn thích", "Find something to watch"), text: T.t("Nhập tên phim hoặc thể loại.", "Type a title or genre."))
                    }
                }
            }
        }
        .onAppear { if q.isEmpty { q = initial }; focus = initial.isEmpty; if !initial.isEmpty { Task { await run() } } }
        .onChange(of: q) { v in
            let cur = v
            Task { try? await Task.sleep(nanoseconds: 400_000_000); if cur == q && cur.trimmingCharacters(in: .whitespaces).count >= 2 { await run() } }
        }
    }

    private func run() async {
        let k = q.trimmingCharacters(in: .whitespaces)
        guard !k.isEmpty else { return }
        busy = items == nil
        let r: Items<Series>? = try? await Api.get("/api/series?q=" + (k.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? k))
        items = r?.items ?? []
        busy = false
    }
}

struct BrowseView: View {
    let title: String
    let orientation: String?
    let genre: String?
    let sort: String?
    @EnvironmentObject var router: Router
    @StateObject private var l: Loader<Items<Series>>
    init(title: String, orientation: String?, genre: String?, sort: String?) {
        self.title = title; self.orientation = orientation; self.genre = genre; self.sort = sort
        var p: [String] = []
        if let g = genre { p.append("genre=" + (g.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? g)) }
        if let o = orientation { p.append("orientation=\(o)") }
        p.append("sort=\(sort ?? "new")")
        let path = "/api/series?" + p.joined(separator: "&")
        _l = StateObject(wrappedValue: Loader { try await Api.get(path) })
    }
    var body: some View {
        VStack(spacing: 0) {
            PageTitle(title: title, sub: l.value.map { T.t("\($0.items.count) phim", "\($0.items.count) titles") })
            GeometryReader { geo in
                ScrollView {
                    LoadView(loader: l) { d in
                        if d.items.isEmpty { EmptyState(icon: "film", title: T.t("Chưa có phim", "Nothing here yet")) }
                        else if orientation == "horizontal" {
                            PGrid(items: d.items, cols: gridCols(geo.size.width, base: 2)) { _, s in WideCard(s: s).onTap { router.go(.series(s.id)) } }.padding(16)
                        } else {
                            PGrid(items: d.items, cols: gridCols(geo.size.width, base: 3)) { _, s in Poster(s: s).onTap { router.go(.series(s.id)) } }.padding(16)
                        }
                    }
                }.refreshable { await l.load(silent: true) }
            }
        }
        .task { await l.load(silent: l.value != nil) }
    }
}

struct RankingView: View {
    @State var newest: Bool
    @EnvironmentObject var router: Router
    @State private var items: [Series]? = nil
    var body: some View {
        VStack(spacing: 0) {
            PageTitle(title: T.t("Bảng xếp hạng", "Rankings"))
            Picker("", selection: $newest) {
                Text(T.t("Xem nhiều", "Popular")).tag(false)
                Text(T.t("Mới nhất", "Newest")).tag(true)
            }.pickerStyle(.segmented).padding(.horizontal, 16).padding(.bottom, 8)
            ScrollView {
                if let items {
                    LazyVStack(spacing: 12) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, s in
                            HStack(spacing: 12) {
                                if !newest {
                                    Text("\(i + 1)").font(.system(size: 22, weight: .black).italic())
                                        .foregroundColor(i < 3 ? C.accent : C.muted).frame(width: 30)
                                }
                                Cover(series: s, width: 200).frame(width: 64, height: 88).clipShape(RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(s.title).font(.bv(15, .semibold)).foregroundColor(C.text).lineLimit(2)
                                    Text(s.genreList.prefix(2).joined(separator: " · ")).font(.bv(12)).foregroundColor(C.muted)
                                    Text("\(T.eps(s.epCount)) · \(T.views(s.views))").font(.bv(12)).foregroundColor(C.muted)
                                }
                                Spacer()
                            }.onTap { router.go(.series(s.id)) }
                        }
                    }.padding(16)
                } else { ProgressView().tint(C.accent).padding(40) }
            }
        }
        .task(id: newest) {
            let r: Items<Series>? = try? await Api.get("/api/series" + (newest ? "?sort=new" : ""))
            items = r?.items ?? []
        }
    }
}
