// Shared by the app and its widget extension. Buttons on the lock screen card and in Control Center
// run these; being audio intents, iOS runs them inside the app itself, where the player lives.
import AppIntents
import Foundation

enum PlaybackCommand {
    case toggle, next, previous, shuffleLikes
}

/// The app plugs its player in here when it starts; in the widget extension nothing is plugged in.
@MainActor
enum PlaybackBridge {
    static var run: ((PlaybackCommand) -> Void)?
}

struct PlayPauseIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play or pause Re:Play"
    static let description = IntentDescription("Pauses the music, or plays it again.")

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.run?(.toggle)
        return .result()
    }
}

struct NextSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Skip to the next song"
    static let description = IntentDescription("Skips to the next song in Re:Play.")

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.run?(.next)
        return .result()
    }
}

struct PreviousSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Go back a song"
    static let description = IntentDescription("Starts the song over, or goes back to the one before.")

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.run?(.previous)
        return .result()
    }
}

struct ShuffleLikesIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Shuffle liked songs"
    static let description = IntentDescription("Shuffles the songs you liked in Re:Play.")

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.run?(.shuffleLikes)
        return .result()
    }
}
