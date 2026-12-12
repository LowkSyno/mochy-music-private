import SwiftUI
import UIKit
import UserNotifications

// Touch and hold the Re:Play icon on the Home Screen: Shuffle likes, My DJ, Continue podcast, Search.
// The items themselves are listed in Info.plist (project.yml); this is what hears them.

@MainActor
@Observable
final class QuickActions {
    static let shared = QuickActions()
    /// the one waiting to be done; RootView does it and clears it
    var requested: String?
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // new-episode alerts: show them even with the app open, and play the episode when one is tapped
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.content.userInfo["episode"] as? String
        Task { @MainActor in
            if let id, let episode = Podcasts.shared.episode(id) {
                Podcasts.shared.play(episode)
            }
        }
        completionHandler()
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // the app was closed and an icon shortcut opened it
        if let type = options.shortcutItem?.type {
            MainActor.assumeIsolated { QuickActions.shared.requested = type }
        }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = QuickActionSceneDelegate.self
        return config
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    // the app was already running in the background
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        let type = shortcutItem.type
        MainActor.assumeIsolated { QuickActions.shared.requested = type }
        completionHandler(true)
    }
}
