import SwiftUI
import UIKit

// Touch and hold the Re:Play icon on the Home Screen: Shuffle likes, My DJ, Continue podcast, Search.
// The items themselves are listed in Info.plist (project.yml); this is what hears them.

@MainActor
@Observable
final class QuickActions {
    static let shared = QuickActions()
    /// the one waiting to be done; RootView does it and clears it
    var requested: String?
}

final class AppDelegate: NSObject, UIApplicationDelegate {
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
