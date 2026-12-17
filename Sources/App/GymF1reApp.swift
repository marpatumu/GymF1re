import SwiftUI
import UIKit
import UserNotifications

final class GymF1reNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            UIView.setAnimationsEnabled(false)
        }
        #endif
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.identifier == RestTimerController.notificationID { return [] }
        return [.banner, .sound]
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
            if ProcessInfo.processInfo.arguments.contains("--share-visual-audit") {
                SharePosterVisualAuditView()
            } else {
                RootTabView(store: store)
            }
        }
    }
}
