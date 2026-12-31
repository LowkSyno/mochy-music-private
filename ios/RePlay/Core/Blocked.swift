import Foundation
import Observation

/// What you never want suggested: artists you blocked and single songs. Home, radio, Smart Shuffle and autoplay leave
/// them out; searching for them and playing them yourself still works. Kept on this phone.
/// (Android: utils/BlockedArtists.kt and NotRecommended.kt)
@MainActor
@Observable
final class Blocked {
    static let shared = Blocked()

    struct Entry: Codable, Hashable, Identifiable {
        var id: String
        var name: String
    }

    /// newest first; an artist's id is the name in small letters
    private(set) var artists: [Entry]
    /// newest first, by song id
    private(set) var songs: [Entry]

    private static let artistKey = "rp.blocked.artists"
    private static let songKey = "rp.blocked.songs"

    private init() {
        artists = Self.read(Self.artistKey)
        songs = Self.read(Self.songKey)
    }

    func hides(_ song: Song) -> Bool {
        if songs.contains(where: { $0.id == song.id }) { return true }
        guard !artists.isEmpty else { return false }
        let by = Self.spread(song.artist)
        return artists.contains { by.contains(Self.spread($0.id)) }
    }

    func hides(artist: String) -> Bool {
        guard !artists.isEmpty else { return false }
        let by = Self.spread(artist)
        return artists.contains { by.contains(Self.spread($0.id)) }
    }

    func isBlocked(artist: String) -> Bool { artists.contains { $0.id == Self.key(artist) } }
    func isBlocked(song id: String) -> Bool { songs.contains { $0.id == id } }

    func block(artist: String) {
        let key = Self.key(artist)
        guard !key.isEmpty, !isBlocked(artist: artist) else { return }
        artists.insert(Entry(id: key, name: artist.trimmingCharacters(in: .whitespaces)), at: 0)
        save()
    }

    func unblock(artist: String) {
        artists.removeAll { $0.id == Self.key(artist) }
        save()
    }

    func block(song: Song) {
        guard !isBlocked(song: song.id) else { return }
        songs.insert(Entry(id: song.id, name: song.artist.isEmpty ? song.title : "\(song.title) • \(song.artist)"), at: 0)
        save()
    }

    func unblock(song id: String) {
        songs.removeAll { $0.id == id }
        save()
    }

    static func key(_ artist: String) -> String { artist.trimmingCharacters(in: .whitespaces).lowercased() }

    /// ", drake, 21 savage, ": a whole name is found in it, a piece of a longer one isn't
    private static func spread(_ artist: String) -> String {
        ", " + key(artist).replacingOccurrences(of: " & ", with: ", ") + ", "
    }

    private static func read(_ key: String) -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    private func save() {
        if let data = try? JSONEncoder().encode(artists) { UserDefaults.standard.set(data, forKey: Self.artistKey) }
        if let data = try? JSONEncoder().encode(songs) { UserDefaults.standard.set(data, forKey: Self.songKey) }
    }
}
