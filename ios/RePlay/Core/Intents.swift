import AppIntents
import Foundation

// Siri, Spotlight, the Shortcuts app and the Action Button can all run these.

struct ShuffleLikesIntent: AppIntent {
    static let title: LocalizedStringResource = "Shuffle liked songs"
    static let description = IntentDescription("Shuffles the songs you liked in Re:Play.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let liked = Library.shared.liked
        if liked.isEmpty {
            Toaster.shared.show("No liked songs yet", detail: "Tap ♡ on songs you love", icon: "heart")
        } else {
            Player.shared.playAll(liked, shuffle: true)
        }
        return .result()
    }
}

struct PlayPauseIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play or pause Re:Play"
    static let description = IntentDescription("Pauses the music, or plays it again.")

    @MainActor
    func perform() async throws -> some IntentResult {
        Player.shared.toggle()
        return .result()
    }
}

struct NextSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Skip to the next song"
    static let description = IntentDescription("Skips to the next song in Re:Play.")

    @MainActor
    func perform() async throws -> some IntentResult {
        Player.shared.next()
        return .result()
    }
}

struct FriendsPlayingIntent: AppIntent {
    static let title: LocalizedStringResource = "Play what a friend is playing"
    static let description = IntentDescription("Listens along with the first friend who's playing something right now.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        if Social.shared.state != .ready { await Social.shared.start() }
        await Social.shared.refreshFriends()
        if let friend = Social.shared.listeningNow.first {
            FriendsActions.playAlong(friend)
        } else {
            Toaster.shared.show("None of your friends is playing anything", emoji: "😴")
        }
        return .result()
    }
}

struct RePlayShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ShuffleLikesIntent(),
            phrases: ["Shuffle my likes in \(.applicationName)", "Play my liked songs in \(.applicationName)"],
            shortTitle: "Shuffle likes",
            systemImageName: "heart.fill"
        )
        AppShortcut(
            intent: FriendsPlayingIntent(),
            phrases: ["Play what my friends are playing in \(.applicationName)", "Listen along in \(.applicationName)"],
            shortTitle: "Listen along",
            systemImageName: "person.2.fill"
        )
        AppShortcut(
            intent: PlayPauseIntent(),
            phrases: ["Pause \(.applicationName)", "Resume \(.applicationName)"],
            shortTitle: "Play or pause",
            systemImageName: "playpause.fill"
        )
        AppShortcut(
            intent: NextSongIntent(),
            phrases: ["Skip the song in \(.applicationName)", "Next song in \(.applicationName)"],
            shortTitle: "Next song",
            systemImageName: "forward.fill"
        )
    }
}
