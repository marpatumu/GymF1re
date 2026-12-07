import SwiftUI
import UserNotifications

final class GymF1reNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@main
struct GymF1reApp: App {
    @UIApplicationDelegateAdaptor(GymF1reNotificationDelegate.self) private var delegate
    @State private var store = AppStore()

    init() {
        AudioSessionHelper.configure(muted: true)
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(store: store)
        }
    }
}
