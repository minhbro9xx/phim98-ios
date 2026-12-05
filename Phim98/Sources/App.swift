import SwiftUI
import AVFoundation
import BackgroundTasks
import UserNotifications

@main
struct Phim98App: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var app = AppState.shared
    @StateObject private var router = Router.shared
    @StateObject private var ui = UIState.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(router)
                .environmentObject(ui)
                .preferredColorScheme(.dark)
                .tint(C.accent)
                .onOpenURL { DeepLink.open($0) }
                .task {
                    ShotMode.apply()
                    await app.refreshRetry()
                    await CrashReporter.sendPending()
                    Downloads.shared.load()
                }
                .onChange(of: phase) { p in
                    if p == .active { Task { await NewEps.check() } }
                    if p == .background { NewEps.schedule() }
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        CrashReporter.rotate()
        CrashReporter.install()
        // Anh bia: luu dem tren may (AsyncImage dung URLCache chung).
        URLCache.shared = URLCache(memoryCapacity: 60 << 20, diskCapacity: 300 << 20)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        UNUserNotificationCenter.current().delegate = self
        NewEps.register()
        return true
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Orientation.mask
    }

    // Bam thong bao tap moi -> mo trang phim.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if let s = response.notification.request.content.userInfo["series"] as? Int {
            Task { @MainActor in Router.shared.toTab(0); Router.shared.go(.series(s)) }
        }
        completionHandler()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

/// Link phim98://s/ID, phim98://watch/ID hoac https://phim.au98.top/s/ID.
enum DeepLink {
    @MainActor static func open(_ url: URL) {
        var parts = url.pathComponents.filter { $0 != "/" }
        if url.scheme == "phim98", let h = url.host { parts.insert(h, at: 0) }
        guard parts.count >= 2, let id = Int(parts[1]) else { return }
        let r = Router.shared
        if parts[0] == "s" { r.toTab(0); r.go(.series(id)) }
        else if parts[0] == "watch" {
            Task {
                guard let o = try? await Api.json("GET", "/api/episodes/\(id)/info"), let sid = o["series_id"] as? Int else { return }
                r.toTab(0); r.go(.series(sid)); r.go(.player(seriesId: sid, epId: id))
            }
        }
    }
}
