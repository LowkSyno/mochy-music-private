@preconcurrency import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

/// Liked songs and your playlists show up when you swipe down on the home screen and search;
/// tapping one opens Re:Play and plays it.
@MainActor
enum Spotlight {
    private static var lastSignature: Int?
    private static let songPrefix = "song:"
    private static let playlistPrefix = "playlist:"

    /// re-indexes only when the liked songs or the playlists actually changed
    static func update(liked: [Song], playlists: [Playlist]) {
        let songs = Array(liked.prefix(500))
        var hasher = Hasher()
        for song in songs { hasher.combine(song.id) }
        for playlist in playlists {
            hasher.combine(playlist.id)
            hasher.combine(playlist.name)
            hasher.combine(playlist.songs.count)
        }
        let signature = hasher.finalize()
        guard signature != lastSignature else { return }
        lastSignature = signature

        var items: [CSSearchableItem] = songs.map { song in
            let attributes = CSSearchableItemAttributeSet(contentType: .audio)
            attributes.title = song.title
            attributes.artist = song.artist
            attributes.album = song.album
            attributes.contentDescription = [song.artist, "Liked on Re:Play"].filter { !$0.isEmpty }.joined(separator: " • ")
            if song.duration > 0 { attributes.duration = NSNumber(value: song.duration) }
            return CSSearchableItem(uniqueIdentifier: songPrefix + song.id, domainIdentifier: "liked", attributeSet: attributes)
        }
        items += playlists.map { playlist in
            let attributes = CSSearchableItemAttributeSet(contentType: .playlist)
            attributes.title = playlist.name
            attributes.contentDescription = "Playlist • \(playlist.detail)"
            attributes.keywords = ["playlist", "re:play"]
            return CSSearchableItem(uniqueIdentifier: playlistPrefix + playlist.id, domainIdentifier: "playlists", attributeSet: attributes)
        }
        let index = CSSearchableIndex.default()
        index.deleteAllSearchableItems { _ in
            index.indexSearchableItems(items) { error in
                if let error { Task { @MainActor in AppLog.note("spotlight: \(error.localizedDescription)") } }
            }
        }
    }

    /// a tapped search result: plays the song (with the rest of your likes after it) or the playlist
    static func open(_ identifier: String) {
        let library = Library.shared
        if identifier.hasPrefix(songPrefix) {
            let id = String(identifier.dropFirst(songPrefix.count))
            if let song = library.liked.first(where: { $0.id == id }) {
                Player.shared.play(song, in: library.liked)
            }
        } else if identifier.hasPrefix(playlistPrefix) {
            let id = String(identifier.dropFirst(playlistPrefix.count))
            if let playlist = library.playlist(id), !playlist.songs.isEmpty {
                Player.shared.playAll(playlist.songs)
                Toaster.shared.show("Playing \(playlist.name)", icon: "music.note.list")
            }
        }
    }
}
