import Foundation
import Observation

// Knows what goes with what, so autoplay and Home stay near what you listen to. YouTube's station for a song it doesn't
// know much about gets padded with whatever else comes from the same place (church music after trinibad), and nothing
// here used to check. Now each song has to belong: by the artist, by an artist close to them, or at least not from a
// world of its own like gospel or nursery rhymes. Genres come from Apple's public search, one artist name at a time,
// and are kept on the phone. (Android: playback/queues/TasteRules.kt)

enum TasteRules {
    enum Family: String {
        case faith, kids, classical, spoken, wellness
        case caribbean, hipHop, rnb, african, latin, electronic, pop, rock, country, jazz, indian, asian

        /// worlds of their own: never mixed into something else, only played after their own kind
        var apart: Bool {
            switch self {
            case .faith, .kids, .classical, .spoken, .wellness: return true
            default: return false
            }
        }

        /// the ones people play side by side
        var near: Set<Family> {
            switch self {
            case .caribbean: return [.hipHop, .african, .rnb, .latin]
            case .hipHop: return [.rnb, .caribbean, .african, .pop, .electronic]
            case .rnb: return [.hipHop, .pop, .african, .caribbean, .jazz]
            case .african: return [.caribbean, .hipHop, .rnb, .electronic]
            case .latin: return [.pop, .caribbean, .hipHop]
            case .electronic: return [.pop, .hipHop, .african]
            case .pop: return [.rnb, .hipHop, .electronic, .rock, .latin, .asian]
            case .rock: return [.pop, .country]
            case .country: return [.rock, .pop]
            case .jazz: return [.rnb]
            case .indian, .asian: return [.pop, .hipHop]
            default: return []
            }
        }
    }

    /// the words Apple's genre names carry; read from the top, so "Christian Rap" is faith before it's rap
    private static let words: [(Family, [String])] = [
        (.faith, ["christian", "gospel", "devotional", "worship", "religious"]),
        (.kids, ["children", "kids", "lullab"]),
        (.spoken, ["spoken", "comedy", "audiobook", "podcast"]),
        (.wellness, ["fitness", "new age", "meditation", "healing", "karaoke"]),
        (.caribbean, ["reggae", "dancehall", "soca", "calypso", "caribbean", "ska", "dub"]),
        (.latin, ["latin", "reggaeton", "salsa", "bachata", "urbano", "brazil", "sertanejo", "mpb", "samba", "cumbia"]),
        (.asian, ["k-pop", "j-pop", "anime", "mandopop", "cantopop", "c-pop"]),
        (.indian, ["bollywood", "indian", "hindi", "punjabi", "tamil", "telugu", "chutney"]),
        (.african, ["afro", "african", "amapiano"]),
        (.hipHop, ["hip-hop", "hip hop", "rap"]),
        (.rnb, ["r&b", "soul", "funk"]),
        (.electronic, ["electronic", "dance", "house", "techno", "trance", "dubstep"]),
        (.classical, ["classical", "opera", "chamber", "choral"]),
        (.jazz, ["jazz", "blues"]),
        (.country, ["country", "folk", "americana", "singer/songwriter"]),
        (.rock, ["rock", "metal", "punk", "alternative", "indie", "grunge"]),
        (.pop, ["pop"]),
    ]

    static func family(genre: String?) -> Family? {
        guard let genre = genre?.lowercased(), !genre.isEmpty else { return nil }
        // these two hold another family's word inside them
        if genre.contains("reggaeton") { return .latin }
        if genre.contains("dubstep") { return .electronic }
        return words.first { entry in entry.1.contains { genre.contains($0) } }?.0
    }

    /// what the names alone give away, for songs whose artist nobody has filed under anything
    static func marked(title: String, artist: String, album: String?) -> Family? {
        let by = " " + (artist + " " + (album ?? "")).lowercased() + " "
        let name = " " + title.lowercased() + " "
        for word in ["gospel", "worship", "ministries", "tabernacle", "church choir", "hymns", "praise team"] where by.contains(word) { return .faith }
        for word in ["worship", "hymn", "gospel mix", "gospel medley", "praise medley"] where name.contains(word) { return .faith }
        for word in ["nursery rhymes", "kids songs", "cocomelon"] where by.contains(word) || name.contains(word) { return .kids }
        return nil
    }

    /// `other` has no business after something from `start`
    static func clash(_ start: Family?, _ other: Family?) -> Bool {
        guard let other else { return false }
        if other.apart { return start != other }
        return start?.apart == true
    }

    /// a little up for the same kind of music, down for something far off
    static func pull(_ start: Family?, _ other: Family?) -> Double {
        guard let start, let other else { return 0 }
        if start == other { return 0.8 }
        return start.near.contains(other) ? 0.2 : -1.2
    }
}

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
    func page(of artist: String) async -> ArtistPage? {
        let name = ArtistParse.leadArtist(artist)
        let key = Self.key(artist)
        guard !name.isEmpty, !key.isEmpty else { return nil }
        if let kept = pages[key], Date().timeIntervalSince(kept.at) < 1800 { return kept.page }
        guard let found = await YouTube.shared.findArtist(named: name) else { return nil }
        guard Self.plain(found.name) == Self.plain(name) else {
            pages[key] = (nil, Date())
            return nil
        }
        guard let page = try? await YouTube.shared.artist(found.id) else { return nil }
        if pages.count > 60 { pages.removeAll() }
        pages[key] = (page, Date())
        return page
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

    /// the songs of these stations that go with `start`, best first. Songs more than one station has, by the same artist
    /// or by artists close to them lead; what clashes is out; `lookups` is how many unknown artists Apple is asked about
    func line(_ stations: [[Song]], after start: Song, wide: Bool = false, lookups: Int = 10, limit: Int = 25) async -> [Song] {
        async let started: Void = learn([start.artist], limit: 1, urgent: wide)
        let page = await self.page(of: start.artist)
        await started
        var all = stations
        if wide, let radio = page?.radioId, let mix = try? await YouTube.shared.mix(radio) { all.append(mix) }

        let own = Set(AutoplayPicks.names(start.artist))
        let close = Set((page?.similar ?? []).map { Self.key($0.name) })
        let unwanted = self.unwanted()
        let mine = circle

        struct Pick {
            let song: Song
            let artist: String
            var stations: Int
            var place: Int
            let order: Int
        }
        var picks: [String: Pick] = [:]
        for station in all {
            var seen = Set<String>()
            for (place, song) in station.enumerated() where song.id != start.id && seen.insert(song.id).inserted {
                if var pick = picks[song.id] {
                    pick.stations += 1
                    pick.place = min(pick.place, place)
                    picks[song.id] = pick
                } else {
                    picks[song.id] = Pick(song: song, artist: Self.key(song.artist), stations: 1, place: place, order: picks.count)
                }
            }
        }

        func vouched(_ pick: Pick) -> Bool {
            close.contains(pick.artist) || !own.isDisjoint(with: AutoplayPicks.names(pick.song.artist))
        }
        func ranked() -> [Pick] {
            let kind = family(of: start)
            let known = picks.values.compactMap { family(of: $0.song) }
            // nobody knows what the first song is, but its station is mostly one of those worlds: then that's what it is
            let world = kind ?? known.first { one in one.apart && known.filter { $0 == one }.count * 2 > known.count && known.count >= 6 }
            let scored: [(pick: Pick, score: Double)] = picks.values.compactMap { pick in
                let theirs = family(of: pick.song)
                if TasteRules.clash(world, theirs) { return nil }
                var score = Double(pick.stations - 1) * 1.5 - Double(min(pick.place, 50)) * 0.04
                if !own.isDisjoint(with: AutoplayPicks.names(pick.song.artist)) { score += 1 }
                if close.contains(pick.artist) { score += 1.6 } else if mine.contains(pick.artist) { score += 0.6 }
                score += TasteRules.pull(world, theirs)
                if theirs == nil, !vouched(pick) { score -= 0.6 }
                if unwanted.contains(pick.artist) { score -= 2.5 }
                return (pick, score)
            }
            return scored.sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                return a.pick.order < b.pick.order
            }.map { $0.pick }
        }

        // the ones about to play that nobody speaks for get looked up; then everything is put in order again
        let strangers = ranked().prefix(limit).filter { !vouched($0) }.map { $0.artist }
        await learn(strangers, limit: lookups, urgent: lookups >= 10)

        var left = ranked()
        // enough to go on: the ones nobody could say anything about stay out altogether
        let sure = left.filter { vouched($0) || $0.stations > 1 || family(of: $0.song) != nil }
        if sure.count >= 12 { left = sure }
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

    // MARK: - Home

    /// YouTube's rows are the same for everybody here, so only what's near your music stays. Somebody new sees them all
    func near(_ shelves: [Shelf]) -> [Shelf] {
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
