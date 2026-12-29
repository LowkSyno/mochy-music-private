// Re:Play for iPhone.
// Built on top of Mochy Music by realidkroo (https://github.com/realidkroo/mochy-music), which is GPL-3.0.
// Mochy grew out of ViviMusic and Metrolist; their credits stay with this app too.
import SwiftUI
import UIKit

@main
struct RePlayApp: App {
    // hears the shortcuts on the app icon (touch and hold it)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // before anything saves something of its own: is this a new install?
        FirstOpen.check()
        // covers are cached on disk so scrolling back never downloads them twice
        URLCache.shared = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 512 * 1024 * 1024)
        NetworkNow.start()
        // sets up background audio and the lock screen controls right away
        _ = Player.shared
        // the lock screen card's and Control Center's buttons reach the player through this
        PlaybackBridge.connect()
        // Inter in the title bars, and the stock tab bar out of the way of Mochy's floating one
        Inter.styleBars()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                // Mochy's dark inside, unless a page asks for light (Look.swift); the window itself follows the page on
                // screen, so the clock, menus and keyboard match it
                .environment(\.colorScheme, .dark)
                .modifier(WindowLook())
                .font(.inter(.body))
        }
        // iOS wakes the app now and then: new podcast episodes, your taste for Blends
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) {
            await BackgroundRefresh.run()
        }
    }
}

extension Notification.Name {
    static let deviceDidShake = Notification.Name("rp.deviceDidShake")
}

// shake to report a bug: the window hears the shake and tells the app
extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
    }
}
