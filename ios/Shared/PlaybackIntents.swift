// Shared by the app and its widget extension. Buttons on the lock screen card and in Control Center
// run these; being audio intents, iOS runs them inside the app itself, where the player lives.
import AppIntents
import Foundation

enum PlaybackCommand {
    case toggle, next, previous, shuffleLikes, startDJ, continuePodcast, like
}

/// The app plugs its player in here when it starts; in the widget extension nothing is plugged in.
@MainActor
enum PlaybackBridge {
    static var run: ((PlaybackCommand) -> Void)?
    /// for the commands that can go wrong: does it, and says what went wrong (nil when it worked)
    static var answer: (@MainActor (PlaybackCommand) async -> String?)?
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

struct LikeSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Like the song playing"
    static let description = IntentDescription("Adds the song playing in Re:Play to your likes, or takes it out.")

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.run?(.like)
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

struct StartDJIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Start my DJ"
    static let description = IntentDescription("Starts a DJ set built from your own listening, with a voice between the runs.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let problem = await PlaybackBridge.answer?(.startDJ) {
            return .result(dialog: "\(problem)")
        }
        return .result(dialog: "Your DJ is on 🎧")
    }
}

struct ContinuePodcastIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Continue my podcast"
    static let description = IntentDescription("Picks up the episode you were listening to where you stopped, or plays the newest one from a show you follow.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let problem = await PlaybackBridge.answer?(.continuePodcast) {
            return .result(dialog: "\(problem)")
        }
        return .result(dialog: "Picking up where you stopped 🎙️")
    }
}
