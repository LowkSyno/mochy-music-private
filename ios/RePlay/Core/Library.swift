import Foundation
import Observation

/// What lives only on this phone: songs you liked, what you played lately, your searches and how
/// long you listened each week (that last number is what the friends leaderboard shows).
@MainActor
@Observable
final class Library {
    static let shared = Library()

    private(set) var liked: [Song] = []
    private(set) var recent: [Song] = []
    private(set) var searches: [String] = []
    /// seconds listened, by the monday that starts the week ("2026-12-07")
    private(set) var listening: [String: Double] = [:]
    /// playlists you made, newest change first
    private(set) var playlists: [Playlist] = []
    /// how often each song got a real listen (30 seconds or more), for the DJ
    private(set) var plays: [String: PlayStat] = [:]
    /// Re:Wrapped: each month ("2026-12") on its own, so any month can be looked back on
    private(set) var months: [String: MonthLog] = [:]

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var playlistNames: [String]?

    private struct Stored: Codable {
        var liked: [Song] = []
        var recent: [Song] = []
        var searches: [String] = []
        var listening: [String: Double] = [:]
        var playlists: [Playlist] = []
        var plays: [String: PlayStat] = [:]
        var months: [String: MonthLog] = [:]

        init(liked: [Song], recent: [Song], searches: [String], listening: [String: Double], playlists: [Playlist], plays: [String: PlayStat],
             months: [String: MonthLog]) {
            self.liked = liked
            self.recent = recent
            self.searches = searches
            self.listening = listening
            self.playlists = playlists
            self.plays = plays
            self.months = months
        }

        // every field is optional when reading, so a file from an older version still opens
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            liked = (try? c.decodeIfPresent([Song].self, forKey: .liked)) ?? []
            recent = (try? c.decodeIfPresent([Song].self, forKey: .recent)) ?? []
            searches = (try? c.decodeIfPresent([String].self, forKey: .searches)) ?? []
            listening = (try? c.decodeIfPresent([String: Double].self, forKey: .listening)) ?? [:]
            playlists = (try? c.decodeIfPresent([Playlist].self, forKey: .playlists)) ?? []
            plays = (try? c.decodeIfPresent([String: PlayStat].self, forKey: .plays)) ?? [:]
            months = (try? c.decodeIfPresent([String: MonthLog].self, forKey: .months)) ?? [:]
        }
    }

    private static var fileURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("library.json")
    }

    private init() {
        guard let data = try? Data(contentsOf: Library.fileURL),
              let stored = try? JSONDecoder().decode(Stored.self, from: data) else {
            #if DEBUG && targetEnvironment(simulator)
            pretendListener()
            #endif
            return
        }
        liked = stored.liked
        recent = stored.recent
        searches = stored.searches
        listening = stored.listening
        playlists = stored.playlists
        plays = stored.plays
        months = stored.months
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Only in the simulator that takes the build's screenshots, never on a phone: a listener with some history, so
    /// the pictures show the rows a real person's Home has. No covers, so they're YouTube's wide stills.
    private func pretendListener() {
        let songs: [(String, String, String)] = [
            ("fJ9rUzIMcZQ", "Bohemian Rhapsody (Official Video Remastered)", "Queen"),
            ("4NRXx6U8ABQ", "Blinding Lights", "The Weeknd"),
            ("JGwWNGJdvx8", "Shape of You", "Ed Sheeran"),
            ("hT_nvWreIhg", "Counting Stars", "OneRepublic"),
            ("09R8_2nJtjg", "Sugar", "Maroon 5"),
            ("RgKAFK5djSk", "See You Again (feat. Charlie Puth)", "Wiz Khalifa"),
            ("kJQP7kiw5Fk", "Despacito (feat. Daddy Yankee)", "Luis Fonsi"),
        ]
        let now = Date()
        recent = songs.map { Song(id: $0.0, title: $0.1, artist: $0.2, duration: 215) }
        liked = Array(recent.dropFirst(2))
        searches = ["The Weeknd", "rainy day jazz", "Queen", "songs that go hard", "Maroon 5"]
        for (index, song) in recent.enumerated() {
            plays[song.id] = PlayStat(song: song, count: 20 - index, heat: Double(20 - index), first: now, last: now)
        }
    }
    #endif

    func isLiked(_ song: Song) -> Bool { liked.contains { $0.id == song.id } }

    // MARK: - your playlists

    func playlist(_ id: String) -> Playlist? { playlists.first { $0.id == id } }

    @discardableResult
    func createPlaylist(_ name: String, with songs: [Song] = []) -> Playlist {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlist = Playlist(name: clean.isEmpty ? "My playlist" : String(clean.prefix(80)), songs: Library.unique(songs))
        playlists.insert(playlist, at: 0)
        Haptics.success()
        Toaster.shared.show("Playlist made", detail: playlist.name, icon: "music.note.list")
        save()
        return playlist
    }

    func rename(_ id: String, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        change(id) { $0.name = String(clean.prefix(80)) }
    }

    func markImported(_ id: String, from source: ImportSource, album: Bool) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].importedFrom = source.rawValue
        playlists[i].importedAlbum = album
        save()
    }

    /// a running import's next songs, onto the end; ones it already has are left where they are
    func fillImport(_ id: String, with songs: [Song]) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].songs = Library.unique(playlists[i].songs + songs)
        playlists[i].updated = Date()
        // the phone's own search gets the list once it's all there, not again with every few songs
        save(searchable: false)
    }

    /// the import is done filling its playlist
    func importFilled() { save() }

    /// Manage imports: everything that came over from one service leaves the library
    func deleteImports(from source: ImportSource) {
        playlists.removeAll { $0.importedFrom == source.rawValue }
        save()
    }

    func deletePlaylist(_ id: String) {
        playlists.removeAll { $0.id == id }
        save()
    }

    func add(_ song: Song, to id: String) {
        guard let playlist = playlist(id) else { return }
        if playlist.songs.contains(where: { $0.id == song.id }) {
            Toaster.shared.show("Already in \(playlist.name)", detail: song.title, icon: "checkmark.circle")
            return
        }
        change(id) { $0.songs.append(song) }
        Haptics.tap()
        Toaster.shared.show("Added to \(playlist.name)", detail: song.title, icon: "text.badge.plus")
    }

    /// swaps a playlist's songs for new ones (a Blend mixed again)
    func replaceSongs(of id: String, with songs: [Song], quietly: Bool = false) {
        guard playlist(id) != nil else { return }
        let fresh = Library.unique(songs)
        if quietly {
            // a daily refresh shouldn't jump the playlist to the top of your list
            guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
            playlists[i].songs = fresh
            playlists[i].updated = Date()
            save()
        } else {
            change(id) { $0.songs = fresh }
        }
    }

    func removeSongs(at offsets: IndexSet, from id: String) {
        change(id) { $0.songs.remove(atOffsets: offsets) }
    }

    func moveSongs(in id: String, from source: IndexSet, to destination: Int) {
        change(id) { $0.songs.move(fromOffsets: source, toOffset: destination) }
    }

    /// edits one playlist and moves it to the top, the most recently changed first
    private func change(_ id: String, _ edit: (inout Playlist) -> Void) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        var playlist = playlists[i]
        edit(&playlist)
        playlist.updated = Date()
        playlists.remove(at: i)
        playlists.insert(playlist, at: 0)
        save()
    }

    private static func unique(_ songs: [Song]) -> [Song] {
        var seen = Set<String>()
        return songs.filter { seen.insert($0.id).inserted }
    }

    func toggleLike(_ song: Song) {
        if let i = liked.firstIndex(where: { $0.id == song.id }) {
            liked.remove(at: i)
        } else {
            liked.insert(song, at: 0)
            Toaster.shared.show("Added to Liked songs", detail: song.title, icon: "heart.fill")
            // Settings → "Download songs I like"
            if Downloads.autoLikes { Downloads.shared.download([song], quietly: true) }
        }
        Haptics.tap()
        save()
    }

    func recordPlay(_ song: Song) {
        recent.removeAll { $0.id == song.id }
        recent.insert(song, at: 0)
        if recent.count > 100 { recent.removeLast(recent.count - 100) }
        save()
    }

    /// a song got a real listen
    func countPlay(_ song: Song) {
        let now = Date()
        var stat = plays[song.id] ?? PlayStat(song: song, count: 0, heat: 0, first: now, last: now)
        stat.song = song
        // a song autoplay put on says less about you than one you picked
        stat.heat = stat.heat(at: now) + (Taste.shared.wasPicked(song) ? 1 : 0.3)
        stat.count += 1
        stat.last = now
        plays[song.id] = stat
        logMonth { $0.played(song, at: now) }
        // keep the file small: the songs played least and longest ago go first
        if plays.count > 1500 {
            let drop = plays.values.sorted { ($0.count, $0.last) < ($1.count, $1.last) }.prefix(plays.count - 1500)
            for old in drop { plays[old.song.id] = nil }
        }
        save()
    }

    func clearRecent() {
        recent = []
        save()
    }

    func remember(search: String) {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searches.removeAll { $0.caseInsensitiveCompare(text) == .orderedSame }
        searches.insert(text, at: 0)
        if searches.count > 12 { searches.removeLast(searches.count - 12) }
        save()
    }

    func forget(search: String) {
        searches.removeAll { $0 == search }
        save()
    }

    func addListening(seconds: Double) {
        let week = Library.weekStart()
        listening[week, default: 0] += seconds
        logMonth { $0.seconds += seconds }
        // only the last few weeks matter
        if listening.count > 6 {
            for key in listening.keys.sorted().dropLast(6) { listening[key] = nil }
        }
        save()
    }

    private func logMonth(_ change: (inout MonthLog) -> Void) {
        let key = MonthLog.key(for: Date())
        var log = months[key] ?? MonthLog()
        change(&log)
        months[key] = log
        // about a year and a bit of months is plenty
        if months.count > 14 {
            for old in months.keys.sorted().dropLast(14) { months[old] = nil }
        }
    }

    /// every minute you've listened, all weeks together
    var totalMinutes: Int { Int(listening.values.reduce(0, +) / 60) }

    func minutes(weeksAgo: Int = 0) -> Int {
        Int((listening[Library.weekStart(weeksAgo: weeksAgo)] ?? 0) / 60)
    }

    /// the monday of this week (or an earlier one), written like the server stores it
    static func weekStart(weeksAgo: Int = 0) -> String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let now = Date()
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let day = calendar.date(byAdding: .weekOfYear, value: -weeksAgo, to: start) ?? start
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: day)
    }

    // writes a moment later, so a burst of changes is one write
    private func save(searchable: Bool = true) {
        saveTask?.cancel()
        let stored = Stored(liked: liked, recent: recent, searches: searches, listening: listening, playlists: playlists, plays: plays, months: months)
        if searchable { Spotlight.update(liked: liked, playlists: playlists) }
        if playlistNames != playlists.map(\.name) {
            playlistNames = playlists.map(\.name)
            RePlayShortcuts.updateAppShortcutParameters()
        }
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            if let data = try? JSONEncoder().encode(stored) {
                try? data.write(to: Library.fileURL, options: .atomic)
            }
        }
    }
}
