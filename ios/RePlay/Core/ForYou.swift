import Foundation
import Observation

// Home's "made for you" rows, the way Spotify and Apple Music mix them in with your history: songs that
// grow out of what you've been playing ("Because you played …"), one mix of all of them, and liked
// songs you haven't played in a while. Worked out on the phone from YouTube Music's own radio for each
// seed song, kept so home shows them straight away next time, and made again when your listening moves on.

@MainActor
@Observable
final class ForYou {
    static let shared = ForYou()

    struct Row: Codable, Hashable, Identifiable {
        enum Kind: String, Codable { case mix, because, artist, forgotten }
        var kind: Kind
        var title: String
        /// the small line over the title ("Because you played"), with the seed's cover beside the title
        var reason: String?
        var seed: Song?
        var songs: [Song]

        var id: String { kind.rawValue + (seed?.id ?? "") }
    }

    /// as they were made; `rows` leaves out what you blocked since
    private var allRows: [Row] = []
    var rows: [Row] {
        let blocked = Blocked.shared
        guard !blocked.artists.isEmpty || !blocked.songs.isEmpty else { return allRows }
        return allRows.compactMap { row in
            // your own likes stay yours
            guard row.kind != .forgotten else { return row }
            if let seed = row.seed, blocked.hides(seed) { return nil }
            var left = row
            left.songs = row.songs.filter { !blocked.hides($0) }
            return left.songs.count >= 3 ? left : nil
        }
    }
    private(set) var working = false
    @ObservationIgnored private var madeFrom = ""
    @ObservationIgnored private var madeAt = Date.distantPast

    private struct Saved: Codable {
        var rows: [Row]
        var seeds: String
        var at: Date
    }

    private static let storeKey = "rp.forYou.2"
    /// made again at least this often, even if you keep playing the same things
    private static let freshFor: TimeInterval = 3 * 3600

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storeKey),
           let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            allRows = saved.rows
            madeFrom = saved.seeds
            madeAt = saved.at
        }
    }

    func rows(of kind: Row.Kind) -> [Row] { rows.filter { $0.kind == kind } }

    /// the rows that grew out of one song or one artist, dealt out in turn
    var grown: [Row] { rows.filter { $0.kind == .because || $0.kind == .artist } }

    /// up to 6 songs to grow the rows from, each by a different artist: the last thing you played (so home
    /// answers what you're into right now), then what you play most lately, then recent plays and likes
    /// `mixed` picks from the same songs in another order, for a pull to refresh
    private func seeds(mixed: Bool = false) -> [Song] {
        let library = Library.shared
        let now = Date()
        var picked: [Song] = []
        var artists = Set<String>()
        func take(_ song: Song) {
            guard picked.count < 6, !Blocked.shared.hides(song), !picked.contains(where: { $0.id == song.id }) else { return }
            let artist = ArtistParse.leadArtist(song.artist).lowercased()
            guard artist.isEmpty || artists.insert(artist).inserted else { return }
            picked.append(song)
        }
        // not one autoplay put on: that says nothing about you
        let recent = library.recent.filter { Taste.shared.wasPicked($0) }
        if let last = recent.first { take(last) }
        let hottest = library.plays.values.sorted(by: { $0.heat(at: now) > $1.heat(at: now) }).prefix(40).map(\.song)
        for song in mixed ? hottest.prefix(14).shuffled() : hottest { take(song) }
        for song in recent.prefix(30) { take(song) }
        for song in library.liked.prefix(30) { take(song) }
        return picked
    }

    /// makes the rows again if what you've been playing has moved on, or they're a few hours old
    func refresh(force: Bool = false) async {
        guard !working else { return }
        let usual = self.seeds()
        let seeds = force ? self.seeds(mixed: true) : usual
        guard !seeds.isEmpty else {
            allRows = []
            return
        }
        let key = usual.map(\.id).joined(separator: ",")
        let age = Date().timeIntervalSince(madeAt)
        // new seeds every song you play would mean a fetch every song, so a change waits 20 minutes
        let moved = key != madeFrom && age > 20 * 60
        guard force || allRows.isEmpty || moved || age > Self.freshFor else { return }
        working = true
        defer { working = false }

        var radios: [Int: [Song]] = [:]
        await withTaskGroup(of: (Int, [Song]).self) { group in
            for (index, seed) in seeds.enumerated() {
                let id = seed.id
                group.addTask { (index, (try? await YouTube.shared.radio(after: id)) ?? []) }
            }
            for await (index, songs) in group { radios[index] = songs }
        }
        // a network that's down keeps the rows you had
        guard radios.values.contains(where: { !$0.isEmpty }) else { return }
        // only what goes with each song stays, best first; shaken up when you pulled for something new
        for (index, seed) in seeds.enumerated() {
            let songs = await Taste.shared.line([radios[index] ?? []], after: seed, lookups: 3, limit: 30)
            radios[index] = force ? Array(songs.prefix(20)).shuffled() + songs.dropFirst(20) : songs
        }
        // "More like …": the artist's own station without the artist
        var stations: [Int: [Song]] = [:]
        for (index, seed) in seeds.prefix(3).enumerated() {
            guard let radio = await Taste.shared.page(of: seed.artist)?.radioId,
                  let mix = try? await YouTube.shared.mix(radio) else { continue }
            let own = Taste.key(seed.artist)
            let others = mix.filter { !AutoplayPicks.names($0.artist).contains(own) }
            stations[index] = await Taste.shared.line([others], after: seed, lookups: 2, limit: 15)
        }

        let library = Library.shared
        // what you've just been playing isn't news; the seeds themselves never show up in their own rows
        let heardLately = Set(library.recent.prefix(25).map(\.id)).union(seeds.map(\.id))
        var made: [Row] = []
        var used = Set<String>()

        // one mix of everything: the seeds' radios dealt out in turn, so no one artist takes it over
        var lanes: [[Song]] = seeds.indices.map { index in
            (radios[index] ?? []).filter { song in !heardLately.contains(song.id) }
        }
        var mix: [Song] = []
        var seen = Set<String>()
        while mix.count < 24, lanes.contains(where: { !$0.isEmpty }) {
            for lane in lanes.indices where !lanes[lane].isEmpty && mix.count < 24 {
                let song = lanes[lane].removeFirst()
                if seen.insert(song.id).inserted { mix.append(song) }
            }
        }
        if mix.count >= 6 {
            made.append(Row(kind: .mix, title: "Recommended for you", reason: nil, seed: nil, songs: mix))
            // the "because" rows skip the mix's first few, so the rows under it don't open on the same songs
            used.formUnion(mix.prefix(4).map(\.id))
        }

        for (index, seed) in seeds.enumerated() {
            let songs = (radios[index] ?? []).filter { !heardLately.contains($0.id) && !used.contains($0.id) }.prefix(15)
            guard songs.count >= 5 else { continue }
            made.append(Row(kind: .because, title: seed.title, reason: "Because you played", seed: seed, songs: Array(songs)))
            let shown = Set(songs.map(\.id))
            let others = (stations[index] ?? []).filter { !heardLately.contains($0.id) && !shown.contains($0.id) }
            if others.count >= 5 {
                made.append(Row(kind: .artist, title: ArtistParse.leadArtist(seed.artist), reason: "More like", seed: seed, songs: others))
            }
        }

        // liked songs you haven't played for a while, a new handful each day
        let playedLately = Set(library.recent.prefix(80).map(\.id))
        let quiet = library.liked.filter { !playedLately.contains($0.id) }
        if quiet.count >= 5 {
            var generator = DaySeed(day: force ? Int.random(in: 1...1_000_000) : Int(Date().timeIntervalSince1970 / 86_400))
            made.append(Row(kind: .forgotten, title: "Don't forget these", reason: nil, seed: nil,
                            songs: Array(quiet.shuffled(using: &generator).prefix(15))))
        }

        allRows = made
        madeFrom = key
        madeAt = Date()
        if let data = try? JSONEncoder().encode(Saved(rows: made, seeds: key, at: madeAt)) {
            UserDefaults.standard.set(data, forKey: Self.storeKey)
        }
        AppLog.note("for you: \(made.count) rows from \(seeds.count) seeds")
    }
}

/// the same shuffle all day, a new one tomorrow
private struct DaySeed: RandomNumberGenerator {
    private var state: UInt64

    init(day: Int) { state = UInt64(truncatingIfNeeded: day) &* 0x9E37_79B9_7F4A_7C15 | 1 }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
