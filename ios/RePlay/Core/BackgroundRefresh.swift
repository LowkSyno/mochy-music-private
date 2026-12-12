import BackgroundTasks
import Foundation
import UserNotifications

/// Every few hours iOS wakes Re:Play for a moment: it checks the podcasts you follow and tells you about new
/// episodes, and refreshes your taste for friends' Blends. iOS decides exactly when, depending on how you use the app.
enum BackgroundRefresh {
    static let id = "com.replay.music.refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 3 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// what runs when iOS wakes the app
    static func run() async {
        schedule()
        let fresh = await Podcasts.shared.checkForNewEpisodes()
        await notify(fresh)
        await Tastes.upload()
    }

    /// asks once, the first time you follow a show
    static func askForAlerts() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    private static func notify(_ episodes: [PodcastEpisode]) async {
        let center = UNUserNotificationCenter.current()
        for episode in episodes.prefix(3) {
            let content = UNMutableNotificationContent()
            content.title = episode.showTitle
            content.body = "New episode: \(episode.title)"
            content.sound = .default
            content.userInfo = ["episode": episode.id]
            try? await center.add(UNNotificationRequest(identifier: "episode-\(episode.id)", content: content, trigger: nil))
        }
    }
}
