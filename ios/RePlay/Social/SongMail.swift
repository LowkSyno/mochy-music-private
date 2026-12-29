// Songs friends send each other, over the live connection friends already use, so nothing new is stored on the server.
// The same "song" message Android sends (Pings.kt); the ones you get are kept on this iPhone only.
// Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
import Foundation
import Observation

/// a song a friend sent you, and when it arrived
struct SentSong: Codable, Hashable, Identifiable {
    var from: String
    var songId: String
    var title: String
    var artist: String
    var art: String?
    var at: Date
    var id: String { from + songId }

    var song: Song { Song(id: songId, title: title, artist: artist, artwork: art) }
}

@MainActor
@Observable
final class SongMail {
    static let shared = SongMail()

    private static let key = "rp.songMail"
    private static let size = 40
    /// newest first
    private(set) var inbox: [SentSong] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key), let list = try? JSONDecoder().decode([SentSong].self, from: data) { inbox = list }
    }

    /// only ids a song can really have (YouTube's), so a friend's app can't slip in anything else
    nonisolated static func canSend(_ id: String?) -> Bool {
        id?.range(of: "^[A-Za-z0-9_-]{5,64}\\z", options: .regularExpression) != nil
    }

    func from(_ friendId: String) -> [SentSong] { inbox.filter { $0.from == friendId } }

    func keep(_ song: SentSong) {
        inbox = Array(([song] + inbox.filter { $0.id != song.id }).prefix(Self.size))
        if let data = try? JSONEncoder().encode(inbox) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
