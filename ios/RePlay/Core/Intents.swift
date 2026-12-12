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

struct PlaySongIntent: AppIntent {
    static let title: LocalizedStringResource = "Play a song"
    static let description = IntentDescription("Finds a song on YouTube Music and plays it in Re:Play, with a radio of similar songs after it.")
    static let openAppWhenRun = true

    @Parameter(title: "Song", requestValueDialog: "What should I play?")
    var query: String

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$query) in Re:Play")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let song = try? await YouTube.shared.search(query).first else {
            return .result(dialog: "I couldn't find \(query) 🥀")
        }
        Player.shared.play(song)
        return .result(dialog: "Playing \(song.title) by \(song.artist)")
    }
}

/// one of your playlists, so Siri can say "play Gym in Re:Play"
struct PlaylistEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Playlist"
    static var defaultQuery = PlaylistQuery()

    var id: String
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct PlaylistQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [PlaylistEntity] {
        identifiers.compactMap { id in Library.shared.playlist(id).map { PlaylistEntity(id: $0.id, name: $0.name) } }
    }

    @MainActor
    func entities(matching string: String) async throws -> [PlaylistEntity] {
        Library.shared.playlists
            .filter { $0.name.localizedCaseInsensitiveContains(string) }
            .map { PlaylistEntity(id: $0.id, name: $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [PlaylistEntity] {
        Library.shared.playlists.map { PlaylistEntity(id: $0.id, name: $0.name) }
    }
}

struct PlayPlaylistIntent: AppIntent {
    static let title: LocalizedStringResource = "Play a playlist"
    static let description = IntentDescription("Plays one of your Re:Play playlists.")
    static let openAppWhenRun = true

    @Parameter(title: "Playlist")
    var playlist: PlaylistEntity

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let found = Library.shared.playlist(playlist.id), !found.songs.isEmpty else {
            Toaster.shared.show("That playlist is empty", icon: "music.note.list")
            return .result()
        }
        Player.shared.playAll(found.songs, shuffle: shuffle)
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
            intent: PlayPlaylistIntent(),
            phrases: ["Play \(\.$playlist) in \(.applicationName)", "Put on \(\.$playlist) in \(.applicationName)"],
            shortTitle: "Play a playlist",
            systemImageName: "music.note.list"
        )
        AppShortcut(
            intent: PlaySongIntent(),
            phrases: ["Play a song in \(.applicationName)", "Find a song in \(.applicationName)"],
            shortTitle: "Play a song",
            systemImageName: "magnifyingglass"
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
