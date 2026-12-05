import Foundation
import UIKit
import BackgroundTasks
import UserNotifications

// MARK: - So lieu hanh vi (/api/ev): chi ten su kien co dinh, khong kem noi dung
enum Ev {
    static func send(_ name: String) {
        Task.detached { _ = try? await Api.request("POST", "/api/ev", ["name": name, "platform": "ios"]) }
    }
}

// MARK: - Bao loi khong lam van app (vd. khong phat duoc video): gui ngay, moi loi 1 lan / lan mo app
@MainActor enum SoftError {
    private static var sent = Set<String>()
    static func report(_ message: String, _ stack: String) {
        guard sent.count < 10, sent.insert(message).inserted else { return }
        let body: [String: Any] = [
            "message": String(message.prefix(500)), "stack": String(stack.prefix(8000)),
            "version": "\(Api.version) iOS", "code": Int(Api.build) ?? 0,
            "device": CrashReporter.deviceModel(), "android": "iOS " + UIDevice.current.systemVersion,
        ]
        Task.detached { _ = try? await Api.request("POST", "/api/app/crash", body) }
    }
}

// MARK: - Tai phim xem offline (file mp4 + phu de)

struct DlItem: Codable, Identifiable, Hashable {
    let epId: Int
    let seriesId: Int
    let seriesTitle: String
    let number: Int
    var wide: Bool = false
    var cover: String? = nil
    var subs: [String: String] = [:]   // lang -> ten file vtt
    var id: Int { epId }
}

@MainActor
final class Downloads: NSObject, ObservableObject {
    static let shared = Downloads()
    @Published private(set) var items: [DlItem] = []
    @Published private(set) var active: [Int: Double] = [:]
    @Published private(set) var titles: [Int: String] = [:]
    private var tasks: [Int: URLSessionDownloadTask] = [:]
    private var pending: [Int: DlItem] = [:]
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)

    nonisolated static var dir: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("dl", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    nonisolated static func file(_ epId: Int) -> URL { dir.appendingPathComponent("\(epId).mp4") }
    private var indexURL: URL { Self.dir.appendingPathComponent("index.json") }

    func load() {
        if let d = try? Data(contentsOf: indexURL), let list = try? JSONDecoder().decode([DlItem].self, from: d) {
            items = list.filter { FileManager.default.fileExists(atPath: Self.file($0.epId).path) }
        }
    }
    private func save() { try? JSONEncoder().encode(items).write(to: indexURL) }

    func isDone(_ epId: Int) -> Bool { items.contains { $0.epId == epId } }
    func item(_ epId: Int) -> DlItem? { items.first { $0.epId == epId } }
    /// Cac tap dang tai (chua xong).
    var queued: [DlItem] { pending.values.sorted { $0.epId < $1.epId } }
    func bytes(_ epId: Int) -> Int64 { (try? FileManager.default.attributesOfItem(atPath: Self.file(epId).path)[.size] as? Int64) ?? 0 }

    var sizeText: String? {
        let total = items.reduce(Int64(0)) { acc, m in
            acc + ((try? FileManager.default.attributesOfItem(atPath: Self.file(m.epId).path)[.size] as? Int64) ?? 0)
        }
        return total > 0 ? ByteCountFormatter.string(fromByteCount: total, countStyle: .file) : nil
    }

    /// Hoi may chu link phat cua tap; chi tai duoc file mp4 (HLS / YouTube thi bao khong ho tro).
    func start(series: Series, ep: Episode) {
        guard !isDone(ep.id), active[ep.id] == nil else { return }
        Task {
            guard let p: PlayInfo = try? await Api.get("/api/episodes/\(ep.id)/play"), let src = p.src, !p.hls, !p.youtube, let u = Api.url(src) else {
                toast(T.t("Tập \(ep.number) không tải về được (video trực tuyến).", "EP. \(ep.number) can't be downloaded (streaming only)."))
                return
            }
            var subs: [String: String] = [:]
            for t in p.subtitles {
                if let su = Api.url(t.url) {
                    var r = URLRequest(url: su); Api.authorize(&r)
                    if let (d, _) = try? await Api.session.data(for: r) {
                        let name = "\(ep.id)-\(t.lang).vtt"
                        try? d.write(to: Self.dir.appendingPathComponent(name))
                        subs[t.lang] = name
                    }
                }
            }
            pending[ep.id] = DlItem(epId: ep.id, seriesId: series.id, seriesTitle: series.title, number: ep.number, wide: series.wide, cover: series.cover, subs: subs)
            titles[ep.id] = "\(series.title) · \(T.ep(ep.number))"
            var req = URLRequest(url: u); Api.authorize(&req)
            let task = session.downloadTask(with: req)
            task.taskDescription = "\(ep.id)"
            tasks[ep.id] = task
            active[ep.id] = 0
            task.resume()
        }
    }

    func remove(_ epId: Int) {
        if let m = item(epId) { for f in m.subs.values { try? FileManager.default.removeItem(at: Self.dir.appendingPathComponent(f)) } }
        try? FileManager.default.removeItem(at: Self.file(epId))
        items.removeAll { $0.epId == epId }
        save()
    }

    fileprivate func finished(_ epId: Int, tmp: URL?) {
        tasks[epId] = nil; active[epId] = nil
        guard let tmp, var m = pending.removeValue(forKey: epId) else { return }
        try? FileManager.default.removeItem(at: Self.file(epId))
        do {
            try FileManager.default.moveItem(at: tmp, to: Self.file(epId))
            var list = items.filter { $0.epId != epId }
            m.subs = m.subs.filter { FileManager.default.fileExists(atPath: Self.dir.appendingPathComponent($0.value).path) }
            list.append(m)
            items = list
            save()
            toast(T.t("Đã tải xong \(m.seriesTitle) · \(T.ep(m.number))", "Downloaded \(m.seriesTitle) · \(T.ep(m.number))"))
        } catch { toast(T.t("Không lưu được tập phim.", "Couldn't save the episode.")) }
    }
    fileprivate func progress(_ epId: Int, _ p: Double) { active[epId] = p }
    fileprivate func failed(_ epId: Int) {
        tasks[epId] = nil; active[epId] = nil; pending[epId] = nil
        toast(T.t("Tải về bị lỗi, thử lại sau.", "Download failed, try again later."))
    }
}

extension Downloads: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = Int(downloadTask.taskDescription ?? "") else { return }
        let ok = (downloadTask.response as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? false
        // File tam bi xoa khi ham nay tra ve: chuyen sang cho khac ngay.
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent("dl-\(id)-\(UUID().uuidString).mp4")
        let moved = ok && (try? FileManager.default.moveItem(at: location, to: keep)) != nil
        Task { @MainActor in moved ? self.finished(id, tmp: keep) : self.failed(id) }
    }
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = Int(downloadTask.taskDescription ?? ""), totalBytesExpectedToWrite > 0 else { return }
        let p = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        Task { @MainActor in self.progress(id, p) }
    }
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard error != nil, let id = Int(task.taskDescription ?? "") else { return }
        Task { @MainActor in self.failed(id) }
    }
}

// MARK: - Bao loi app (crash) -> may chu (/api/app/crash), xem o trang quan tri "Loi app"

enum CrashReporter {
    static var file: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("last-crash.txt") }
    private static var fd: Int32 = -1

    static func install() {
        NSSetUncaughtExceptionHandler { e in
            let text = "\(e.name.rawValue): \(e.reason ?? "")\n----\n\(e.name.rawValue): \(e.reason ?? "")\n" + e.callStackSymbols.map { "\tat \($0)" }.joined(separator: "\n")
            try? text.write(to: CrashReporter.file, atomically: true, encoding: .utf8)
        }
        // Loi Swift (fatalError, ep kieu sai, tran mang...) di qua tin hieu: ghi ten tin hieu + ngan xep.
        fd = open(file.path + ".sig", O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        for s in [SIGABRT, SIGILL, SIGSEGV, SIGFPE, SIGBUS, SIGTRAP] {
            signal(s) { sig in
                let stack = Thread.callStackSymbols.map { "\tat \($0)" }.joined(separator: "\n")
                let text = "Signal \(sig)\n----\nSignal \(sig) (\(CrashReporter.sigName(sig)))\n\(stack)"
                if CrashReporter.fd >= 0 {
                    _ = text.withCString { write(CrashReporter.fd, $0, strlen($0)) }
                    close(CrashReporter.fd)
                }
                signal(sig, SIG_DFL)
                raise(sig)
            }
        }
    }

    static func sigName(_ s: Int32) -> String {
        switch s { case SIGABRT: return "SIGABRT"; case SIGILL: return "SIGILL"; case SIGSEGV: return "SIGSEGV"; case SIGFPE: return "SIGFPE"; case SIGBUS: return "SIGBUS"; case SIGTRAP: return "SIGTRAP"; default: return "\(s)" }
    }

    /// Gui loi da luu tu lan truoc (neu co), gui xong thi xoa.
    static func sendPending() async {
        // File .sig dang mo de ghi cho lan chay nay: chi gui ban cua lan truoc (rotate() doi ten luc khoi dong).
        let candidates = [file, URL(fileURLWithPath: file.path + ".prev")]
        for f in candidates {
            guard let text = try? String(contentsOf: f, encoding: .utf8), !text.isEmpty else { try? FileManager.default.removeItem(at: f); continue }
            let parts = text.components(separatedBy: "\n----\n")
            let msg = parts.first ?? text
            let stack = parts.count > 1 ? parts[1] : text
            do {
                _ = try await Api.request("POST", "/api/app/crash", [
                    "message": String(msg.prefix(500)), "stack": String(stack.prefix(8000)),
                    "version": "\(Api.version) iOS", "code": Int(Api.build) ?? 0,
                    "device": deviceModel(), "android": "iOS " + UIDevice.current.systemVersion,
                ])
                try? FileManager.default.removeItem(at: f)
            } catch let e as ApiError where (400..<500).contains(e.status) {
                try? FileManager.default.removeItem(at: f)
            } catch {}
        }
    }

    /// Goi truoc install(): giu lai file tin hieu cua lan chay truoc.
    static func rotate() {
        let sig = URL(fileURLWithPath: file.path + ".sig")
        let prev = URL(fileURLWithPath: file.path + ".prev")
        if let d = try? Data(contentsOf: sig), !d.isEmpty {
            try? FileManager.default.removeItem(at: prev)
            try? FileManager.default.moveItem(at: sig, to: prev)
        }
    }

    static func deviceModel() -> String {
        var s = utsname(); uname(&s)
        let id = withUnsafePointer(to: &s.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
        return "Apple \(id)"
    }
}

// MARK: - Thong bao tap moi (phim trong Danh sach co them tap)

enum NewEps {
    static let taskId = "top.au98.phim.neweps"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            schedule()
            let t = Task { await check(); task.setTaskCompleted(success: true) }
            task.expirationHandler = { t.cancel() }
        }
    }

    static func schedule() {
        guard Prefs.notifyNew else { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskId); return }
        let r = BGAppRefreshTaskRequest(identifier: taskId)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 3600)
        try? BGTaskScheduler.shared.submit(r)
    }

    static func askPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// So so tap phim yeu thich voi lan truoc; co tap moi thi hien thong bao.
    static func check() async {
        guard Prefs.notifyNew, Prefs.token != nil, let lib: Library = try? await Api.get("/api/library") else { return }
        let known = Prefs.epCounts
        var next: [String: Int] = [:]
        for s in lib.favorites {
            next["\(s.id)"] = s.epCount
            if !known.isEmpty, let before = known["\(s.id)"], s.epCount > before { notify(s, added: s.epCount - before) }
        }
        Prefs.epCounts = next
    }

    private static func notify(_ s: Series, added: Int) {
        let c = UNMutableNotificationContent()
        c.title = s.title
        c.body = added > 1 ? T.t("Đã có thêm \(added) tập mới — xem ngay!", "\(added) new episodes are out — watch now!")
            : T.t("Đã có tập \(s.epCount) — xem ngay!", "Episode \(s.epCount) is out — watch now!")
        c.sound = .default
        c.userInfo = ["series": s.id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ep-\(s.id)-\(s.epCount)", content: c, trigger: nil))
    }
}
