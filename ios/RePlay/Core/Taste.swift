import Foundation
import Observation

// Knows what goes with what, so autoplay and Home stay near what you listen to. YouTube's station for a song it doesn't
// know much about gets padded with whatever else comes from the same place (church music after trinibad), and nothing
// here used to check. Now each song has to belong: by the artist, by an artist close to them, or at least not from a
// world of its own like gospel or nursery rhymes. Genres come from Apple's public search, one artist name at a time,
// and are kept on the phone. (Android: playback/queues/TasteRules.kt)

@MainActor
@Observable
final class Taste {
    static let shared = Taste()

    /// the artists you play and the ones close to them, in small letters; Home's rows are measured against it
    private(set) var circle: Set<String> = []

    /// artist name → Apple's genre; "" when Apple doesn't know them
    @ObservationIgnored private var genres: [String: String] = [:]
    /// songs that only ever came on by themselves: they say less about you than the ones you picked
    @ObservationIgnored private var byThemselves: [String] = []
    @ObservationIgnored private var skips: [Skip] = []
    /// when Apple was asked something in the last minute
    @ObservationIgnored private var asked: [Date] = []
    @ObservationIgnored private var pages: [String: (page: ArtistPage?, at: Date)] = [:]

    private struct Skip: Codable {
        var artist: String
        var at: Date
    }

    private static let genreKey = "rp.taste.genres"
    private static let circleKey = "rp.taste.circle"
    private static let aloneKey = "rp.taste.byThemselves"
    private static let skipKey = "rp.taste.skips"

    private init() {
        let store = UserDefaults.standard
        genres = store.dictionary(forKey: Self.genreKey) as? [String: String] ?? [:]
        circle = Set(store.stringArray(forKey: Self.circleKey) ?? [])
        byThemselves = store.stringArray(forKey: Self.aloneKey) ?? []
        if let data = store.data(forKey: Self.skipKey), let saved = try? JSONDecoder().decode([Skip].self, from: data) { skips = saved }
    }

    static func key(_ artist: String) -> String { AutoplayPicks.names(artist).first ?? "" }

    // MARK: - what you do

    func cameOnByThemselves(_ songs: [Song]) {
        let have = Set(byThemselves)
        // songs you know already are yours, however they came on
        let played = Library.shared.plays
        byThemselves += songs.map(\.id).filter { !have.contains($0) && played[$0] == nil }
        if byThemselves.count > 500 { byThemselves.removeFirst(byThemselves.count - 500) }
        UserDefaults.standard.set(byThemselves, forKey: Self.aloneKey)
    }

    func chose(_ songs: [Song]) {
        guard !byThemselves.isEmpty else { return }
        let ids = Set(songs.map(\.id))
        let left = byThemselves.filter { !ids.contains($0) }
        guard left.count != byThemselves.count else { return }
        byThemselves = left
        UserDefaults.standard.set(left, forKey: Self.aloneKey)
    }

    func wasPicked(_ song: Song) -> Bool { !byThemselves.contains(song.id) }

    /// you skipped a song autoplay put on, right at its start
    func skipped(_ song: Song) {
        let artist = Self.key(song.artist)
        guard !artist.isEmpty else { return }
        skips.append(Skip(artist: artist, at: Date()))
        if skips.count > 100 { skips.removeFirst(skips.count - 100) }
        if let data = try? JSONEncoder().encode(skips) { UserDefaults.standard.set(data, forKey: Self.skipKey) }
    }

    /// artists you skipped twice or more in the last two weeks
    private func unwanted() -> Set<String> {
        let since = Date().addingTimeInterval(-14 * 86_400)
        var count: [String: Int] = [:]
        for skip in skips where skip.at > since { count[skip.artist, default: 0] += 1 }
        return Set(count.filter { $0.value >= 2 }.keys)
    }

    // MARK: - genres

    func family(of song: Song) -> TasteRules.Family? {
        TasteRules.marked(title: song.title, artist: song.artist, album: song.album)
            ?? TasteRules.family(genre: genres[Self.key(song.artist)])
    }

    /// going by what's known already, without asking anybody
    func clashes(_ song: Song, with start: Song) -> Bool {
        TasteRules.clash(family(of: start), family(of: song))
    }

    /// asks Apple about the artists it doesn't know yet, a few at a time: their search only allows about 20 a minute
    func learn(_ artists: [String], limit: Int, urgent: Bool = false) async {
        // Home only uses part of the minute's searches, so the song that's about to play can always be checked
        let now = Date()
        asked.removeAll { now.timeIntervalSince($0) > 60 }
        let limit = min(limit, (urgent ? 17 : 8) - asked.count)
        guard limit > 0 else { return }
        var seen = Set<String>()
        let missing = artists.map { Self.key($0) }.filter { !$0.isEmpty && genres[$0] == nil && seen.insert($0).inserted }.prefix(limit)
        guard !missing.isEmpty else { return }
        asked += missing.map { _ in now }
        var found: [String: String] = [:]
        await withTaskGroup(of: (String, String?).self) { group in
            for name in missing {
                group.addTask { (name, await Taste.askApple(name)) }
            }
            for await (name, genre) in group { if let genre { found[name] = genre } }
        }
        genres.merge(found) { _, new in new }
        if genres.count > 3000 { genres = genres.filter { circle.contains($0.key) || found[$0.key] != nil } }
        UserDefaults.standard.set(genres, forKey: Self.genreKey)
    }

    /// nil when it couldn't be asked, "" when Apple has nobody by that name
    private nonisolated static func askApple(_ name: String) async -> String? {
        guard let answer = await LyricSources.getJSON("https://itunes.apple.com/search",
                                                      ["term": name, "media": "music", "entity": "musicArtist", "limit": "5", "country": "us"]),
              answer["results"].exists else { return nil }
        let wanted = plain(name)
        let match = answer["results"].array.first { plain($0["artistName"].string ?? "") == wanted }
        return match?["primaryGenreName"].string ?? ""
    }

    private nonisolated static func plain(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).filter { $0.isLetter || $0.isNumber }
    }

    // MARK: - artists

    /// the page of the artist by exactly this name; somebody else's page would be worse than none
    /// `id`: when it's known already, which saves looking the artist up
    func page(of artist: String, id: String? = nil) async -> ArtistPage? {
        let name = ArtistParse.leadArtist(artist)
        let key = Self.key(artist)
        guard !name.isEmpty, !key.isEmpty else { return nil }
        if let kept = pages[key], Date().timeIntervalSince(kept.at) < 1800 { return kept.page }
        var known = id
        if known == nil {
            guard let found = await YouTube.shared.findArtist(named: name) else { return nil }
            guard Self.plain(found.name) == Self.plain(name) else {
                pages[key] = (nil, Date())
                return nil
            }
            known = found.id
        }
        guard let known, let page = try? await YouTube.shared.artist(known) else { return nil }
        if pages.count > 60 { pages.removeAll() }
        pages[key] = (page, Date())
        return page
    }

    /// several artists' pages at once, in the order asked
    private func pages(of artists: [(name: String, id: String?)]) async -> [ArtistPage] {
        let going = artists.map { one in Task { await self.page(of: one.name, id: one.id) } }
        var found: [ArtistPage] = []
        for task in going { if let page = await task.value { found.append(page) } }
        return found
    }

    /// what's known without asking anyone: the same artist, or the same kind of music
    func surelyFits(_ song: Song, with start: Song) -> Bool {
        if !Set(AutoplayPicks.names(song.artist)).isDisjoint(with: AutoplayPicks.names(start.artist)) { return true }
        guard let kind = family(of: start), let theirs = family(of: song) else { return false }
        return TasteRules.fit([kind], theirs, known: false) == .right
    }

    /// who you play and who's close to them, worked out along with What's hot
    func drawCircle(around pages: [ArtistPage]) {
        let library = Library.shared
        var names = Set<String>()
        for page in pages {
            names.insert(Self.key(page.artist.name))
            for other in page.similar.prefix(20) { names.insert(Self.key(other.name)) }
        }
        for stat in library.plays.values where stat.count >= 2 && wasPicked(stat.song) { names.insert(Self.key(stat.song.artist)) }
        for song in library.liked.prefix(500) { names.insert(Self.key(song.artist)) }
        names.remove("")
        circle = names.subtracting(unwanted())
        UserDefaults.standard.set(Array(circle), forKey: Self.circleKey)
    }

    // MARK: - lining songs up

    /// The songs of these stations that go with `start`, best first. Songs more than one station has, by the same artist
    /// or by artists close to them lead; what clashes is out; `lookups` is how many unknown artists Apple is asked about.
    /// `starts` are all the songs that were started, when it was a list. `queued` (song keys) are already in the queue:
    /// with it, what you just heard, skipped or turned away stays out too.
    func line(_ stations: [[Song]], after start: Song, wide: Bool = false, lookups: Int = 10, limit: Int = 25,
              starts: [Song] = [], queued: Set<String>? = nil) async -> [Song] {
        let starts = starts.isEmpty ? [start] : starts
        // the artists that fill the list speak for it
        let leads = Self.leads(of: starts)
        async let started: Void = learn(leads.map(\.artist), limit: leads.count, urgent: wide)
        let found = await pages(of: leads.map { ($0.artist, nil) })
        await started
        var all = stations
        func ownStation() async -> [Song] {
            guard let radio = found.first?.radioId else { return [] }
            return (try? await YouTube.shared.mix(radio)) ?? []
        }
        if wide { all.append(await ownStation()) }

        let own = Set(starts.flatMap { AutoplayPicks.names($0.artist) })
        let ring = found.flatMap { $0.similar }
        let close = Set(ring.map { Self.key($0.name) })
        var further = Set<String>()
        let unwanted = self.unwanted()
        let mine = circle
        let titles = starts.map(\.title)
        let startKeys = Set(starts.map { TasteRules.songKey(title: $0.title, artist: $0.artist) })
        let memory = queued == nil ? nil : VibeMemory.shared
        let heard = memory?.heardLately() ?? []

        struct Pick {
            let song: Song
            let artist: String
            let key: String
            var stations: Int
            var place: Int
            let order: Int
        }
        func gathered() -> [Pick] {
            var picks: [String: Pick] = [:]
            for station in all {
                var seen = Set<String>()
                for (place, song) in station.enumerated() where song.id != start.id && !Blocked.shared.hides(song) && seen.insert(song.id).inserted {
                    if var pick = picks[song.id] {
                        pick.stations += 1
                        pick.place = min(pick.place, place)
                        picks[song.id] = pick
                    } else {
                        picks[song.id] = Pick(song: song, artist: Self.key(song.artist),
                                              key: TasteRules.songKey(title: song.title, artist: song.artist),
                                              stations: 1, place: place, order: picks.count)
                    }
                }
            }
            return Array(picks.values)
        }
        var picks = gathered()

        func vouched(_ pick: Pick) -> Bool {
            close.contains(pick.artist) || further.contains(pick.artist) || !own.isDisjoint(with: AutoplayPicks.names(pick.song.artist))
        }
        func worlds() -> Set<TasteRules.Family> {
            let kinds = Set(starts.compactMap { family(of: $0) })
            if !kinds.isEmpty { return kinds }
            // nobody knows what the first song is, but its station is mostly one of those worlds: then that's what it is
            let known = picks.compactMap { family(of: $0.song) }
            guard known.count >= 6 else { return [] }
            return Set(known.filter { one in one.apart && known.filter { $0 == one }.count * 2 > known.count }.prefix(1))
        }
        func ranked() -> [Pick] {
            let kinds = worlds()
            let scored: [(pick: Pick, score: Double)] = picks.compactMap { pick in
                let theirs = family(of: pick.song)
                if !kinds.isEmpty ? kinds.allSatisfy({ TasteRules.clash($0, theirs) }) : TasteRules.clash(nil, theirs) { return nil }
                if startKeys.contains(pick.key) || queued?.contains(pick.key) == true { return nil }
                if let memory, memory.turnedAway(key: pick.key, artist: pick.artist, family: theirs) { return nil }
                var score = Double(pick.stations - 1) * 1.5 - Double(min(pick.place, 50)) * 0.04
                if !own.isDisjoint(with: AutoplayPicks.names(pick.song.artist)) { score += 1 }
                if close.contains(pick.artist) { score += 1.6 } else if mine.contains(pick.artist) { score += 0.6 }
                score += kinds.map { TasteRules.pull($0, theirs) }.max() ?? 0
                if theirs == nil, !vouched(pick) { score -= 0.6 }
                if unwanted.contains(pick.artist) { score -= 2.5 }
                score -= Double(memory?.skips(of: pick.artist) ?? 0) * 1.2
                if heard.contains(pick.key) { score -= 4 }
                if TasteRules.oddCopy(pick.song.title, after: titles) { score -= 4 }
                return (pick, score)
            }
            var taken = Set<String>()
            return scored.sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                return a.pick.order < b.pick.order
            }.map { $0.pick }.filter { taken.insert($0.key).inserted }
        }
        func sorted() -> [Pick] {
            let kinds = worlds()
            return TasteRules.pick(ranked(), enough: 10) { pick in
                let fit = TasteRules.fit(kinds, family(of: pick.song), known: vouched(pick) || pick.stations > 1)
                let stale = heard.contains(pick.key) || TasteRules.oddCopy(pick.song.title, after: titles)
                return stale && fit == .right ? .unsure : fit
            }
        }

        // the ones about to play that nobody speaks for get looked up; then everything is put in order again
        let strangers = ranked().prefix(limit).filter { !vouched($0) }.map { $0.artist }
        await learn(strangers, limit: lookups, urgent: lookups >= 10)

        if queued != nil, sorted().filter({ vouched($0) || family(of: $0.song) != nil }).count < 10 {
            // not much here belongs, so ask further: the artist's own station, and who the artists beside them sit next to
            if !wide { all.append(await ownStation()) }
            var asked = Set<String>()
            let beside = ring.filter { asked.insert($0.id).inserted }.prefix(4)
            for page in await pages(of: beside.map { ($0.name, $0.id) }) {
                further.formUnion(page.similar.map { Self.key($0.name) })
            }
            picks = gathered()
        }

        var left = sorted()
        var out: [Song] = []
        var lately: [String] = [Self.key(start.artist)]
        while !left.isEmpty, out.count < limit {
            let spot = left.firstIndex { !lately.contains($0.artist) } ?? 0
            let next = left.remove(at: spot)
            out.append(next.song)
            lately.append(next.artist)
            if lately.count > 2 { lately.removeFirst() }
        }
        return out
    }

    /// one song by each of the three artists there's the most of
    private static func leads(of starts: [Song]) -> [Song] {
        var count: [String: Int] = [:]
        var first: [String: Int] = [:]
        for (place, song) in starts.enumerated() {
            let name = key(song.artist)
            guard !name.isEmpty else { continue }
            count[name, default: 0] += 1
            if first[name] == nil { first[name] = place }
        }
        let names = count.keys.sorted { a, b in
            if count[a] != count[b] { return (count[a] ?? 0) > (count[b] ?? 0) }
            return (first[a] ?? 0) < (first[b] ?? 0)
        }
        return names.prefix(3).compactMap { first[$0].map { starts[$0] } }
    }

    // MARK: - Home

    /// YouTube's rows are the same for everybody here, so only what's near your music stays. Somebody new sees them all
    func near(_ all: [Shelf]) -> [Shelf] {
        // what you blocked is out of every row, however new you are
        let blocked = Blocked.shared
        let shelves = blocked.artists.isEmpty && blocked.songs.isEmpty ? all : all.compactMap { shelf -> Shelf? in
            let items = shelf.items.filter { item in
                switch item {
                case .song(let song): return !blocked.hides(song)
                case .list(let list): return !list.subtitle.components(separatedBy: " • ").contains { blocked.hides(artist: $0) }
                }
            }
            return items.isEmpty ? nil : Shelf(title: shelf.title, items: items)
        }
        guard circle.count >= 8 else { return shelves }
        return shelves.compactMap { shelf in
            let items = shelf.items.filter { item in
                switch item {
                case .song(let song): return circle.contains(Self.key(song.artist))
                case .list(let list):
                    let names = list.subtitle.components(separatedBy: " • ").flatMap { AutoplayPicks.names($0) }
                    return names.contains { circle.contains($0) }
                }
            }
            return items.count >= 3 ? Shelf(title: shelf.title, items: items) : nil
        }
    }
}
