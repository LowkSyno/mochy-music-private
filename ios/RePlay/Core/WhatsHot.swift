import Foundation
import Observation

// Home's "What's hot": not one chart for everybody, but what's big right now around the artists you play. For each of
// your top artists it looks up what YouTube Music ranks highest of theirs today and their newest release, and checks the
// charts for them and for artists like them. Worked out on the phone; the only things asked for are public artist pages.

@MainActor
@Observable
final class WhatsHot {
    static let shared = WhatsHot()

    struct Pick: Codable, Hashable, Identifiable {
        enum Kind: String, Codable { case fresh, chart, top }
        var song: Song
        var kind: Kind
        /// "New from …", "On the charts", "…'s biggest right now"
        var why: String
        var id: String { song.id }
    }

    /// one of the artists you play most
    struct Star: Codable, Hashable, Identifiable {
        var artist: ArtistRef
        /// put something out this year that's in the picks
        var fresh: Bool
        var id: String { artist.id }
    }

    private(set) var picks: [Pick] = []
    private(set) var stars: [Star] = []
    private(set) var working = false
    /// true once there was something of yours to go by; before that it's the plain charts
    private(set) var personal = false

    @ObservationIgnored private var madeFrom = ""
    @ObservationIgnored private var madeAt = Date.distantPast

    private struct Saved: Codable {
        var picks: [Pick]
        var stars: [Star]
        var personal: Bool
        var from: String
        var at: Date
    }

    private static let storeKey = "rp.whatsHot"

    private init() {
        guard let data = UserDefaults.standard.data(forKey: Self.storeKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        picks = saved.picks
        stars = saved.stars
        personal = saved.personal
        madeFrom = saved.from
        madeAt = saved.at
    }

    /// the artists you're into right now, strongest first, with how strong next to the first (0 to 1)
    private func favourites() -> [(name: String, weight: Double)] {
        let library = Library.shared
        let now = Date()
        var heat: [String: Double] = [:]
        var names: [String: String] = [:]
        func add(_ song: Song, _ amount: Double) {
            let name = ArtistParse.leadArtist(song.artist)
            let key = name.lowercased()
            guard !key.isEmpty else { return }
            heat[key, default: 0] += amount
            if names[key] == nil { names[key] = name }
        }
        for stat in library.plays.values { add(stat.song, stat.heat(at: now)) }
        for song in library.recent.prefix(40) { add(song, 0.25) }
        for song in library.liked.prefix(200) { add(song, 0.15) }
        let top = heat.sorted { $0.value > $1.value }.prefix(7)
        guard let most = top.first?.value, most > 0 else { return [] }
        return top.compactMap { entry in names[entry.key].map { ($0, max(entry.value / most, 0.35)) } }
    }

    func refresh(force: Bool = false) async {
        guard !working else { return }
        let favourites = favourites()
        let from = favourites.map { $0.name.lowercased() }.sorted().joined(separator: ",")
        let age = Date().timeIntervalSince(madeAt)
        // a new favourite counts after half an hour; otherwise it's looked up again every four hours
        guard force || picks.isEmpty || age > 4 * 3600 || (from != madeFrom && age > 1800) else { return }
        working = true
        defer { working = false }
        #if DEBUG && targetEnvironment(simulator)
        // the first screenshot of Home shows it still loading, the later ones loaded
        if picks.isEmpty, UserDefaults.standard.string(forKey: "rpTab") == "home" { try? await Task.sleep(for: .seconds(16)) }
        #endif

        async let charting = charts()
        var pages: [Int: ArtistPage] = [:]
        await withTaskGroup(of: (Int, ArtistPage?).self) { group in
            for (index, favourite) in favourites.enumerated() {
                let name = favourite.name
                group.addTask {
                    guard let found = await YouTube.shared.findArtist(named: name) else { return (index, nil) }
                    return (index, try? await YouTube.shared.artist(found.id))
                }
            }
            for await (index, page) in group { pages[index] = page }
        }
        let newest = await releases(of: pages)
        let chart = await charting
        guard !pages.isEmpty || !chart.isEmpty else { return }

        var scored: [(pick: Pick, score: Double, artist: String)] = []
        var mine: [String: Double] = [:]
        var similar: [String: (like: String, weight: Double)] = [:]
        for (index, page) in pages {
            let weight = favourites[index].weight
            let key = page.artist.name.lowercased()
            mine[key] = max(mine[key] ?? 0, weight)
            for other in page.similar.prefix(12) where similar[other.name.lowercased()] == nil {
                similar[other.name.lowercased()] = (page.artist.name, weight)
            }
            for (rank, song) in page.topSongs.prefix(force ? 10 : 4).enumerated() {
                let why = rank == 0 ? "\(page.artist.name)'s biggest right now" : "Big from \(page.artist.name)"
                scored.append((Pick(song: song, kind: .top, why: why), weight * max(1 - Double(rank) * 0.16, 0.3), key))
            }
            if let song = newest[index] {
                scored.append((Pick(song: song, kind: .fresh, why: "New from \(page.artist.name)"), 0.55 + weight * 0.75, key))
            }
        }
        for (rank, song) in chart.enumerated() {
            let lead = ArtistParse.leadArtist(song.artist).lowercased()
            let height = 1 - Double(rank) / Double(max(chart.count, 1)) * 0.5
            if let weight = mine[lead] {
                scored.append((Pick(song: song, kind: .chart, why: "#\(rank + 1) on the charts"), 0.7 + weight * height, lead))
            } else if let near = similar[lead] {
                scored.append((Pick(song: song, kind: .chart, why: "Charting, like \(near.like)"), 0.25 + near.weight * height * 0.7, lead))
            } else if mine.isEmpty {
                scored.append((Pick(song: song, kind: .chart, why: "#\(rank + 1) on the charts"), height, lead))
            }
        }
        // pulled down for something new: what was already on show steps back, and the rest is shaken up a little
        if force {
            let shownBefore = Set(picks.map(\.id))
            for at in scored.indices {
                scored[at].score += Double.random(in: -0.15...0.15) - (shownBefore.contains(scored[at].pick.song.id) ? 0.3 : 0)
            }
        }
        // what you had on a minute ago isn't news
        let justPlayed = Set(Library.shared.recent.prefix(8).map(\.id))
        for at in scored.indices where justPlayed.contains(scored[at].pick.song.id) { scored[at].score -= 0.4 }

        var out: [Pick] = []
        var titles = Set<String>()
        var perArtist: [String: Int] = [:]
        for entry in scored.sorted(by: { $0.score > $1.score }) {
            guard out.count < 15, perArtist[entry.artist, default: 0] < 3,
                  titles.insert(YouTube.plain(entry.pick.song.title) + "|" + entry.artist).inserted else { continue }
            perArtist[entry.artist, default: 0] += 1
            out.append(entry.pick)
        }
        guard !out.isEmpty else { return }
        picks = out
        personal = !mine.isEmpty
        stars = pages.sorted { $0.key < $1.key }.map { Star(artist: $0.value.artist, fresh: newest[$0.key] != nil) }
        madeFrom = from
        madeAt = Date()
        if let data = try? JSONEncoder().encode(Saved(picks: picks, stars: stars, personal: personal, from: from, at: madeAt)) {
            UserDefaults.standard.set(data, forKey: Self.storeKey)
        }
        AppLog.note("what's hot: \(out.count) songs around \(pages.count) artists")
    }

    /// today's chart songs: the ones listed on the charts page, or the songs of its first playlist
    private func charts() async -> [Song] {
        guard let result = try? await YouTube.shared.browse(.charts) else { return [] }
        let listed = result.shelves.flatMap(\.songs)
        if listed.count >= 10 { return Array(YouTube.unique(listed).prefix(100)) }
        for shelf in result.shelves {
            for case .list(let list) in shelf.items.prefix(1) {
                if let songs = try? await YouTube.shared.songs(of: list), songs.count >= 10 { return Array(songs.prefix(100)) }
            }
        }
        return listed
    }

    /// the first song of each artist's newest release, when it came out this year (or last, early in January)
    private func releases(of pages: [Int: ArtistPage]) async -> [Int: Song] {
        let calendar = Calendar.current
        var years = [String(calendar.component(.year, from: Date()))]
        if calendar.component(.month, from: Date()) == 1, let year = Int(years[0]) { years.append(String(year - 1)) }
        var newest: [Int: MusicList] = [:]
        for (index, page) in pages.sorted(by: { $0.key < $1.key }) where newest.count < 5 {
            // YouTube lists singles and albums newest first, with the year in the small line
            let singles = page.shelves.filter { $0.title.localizedCaseInsensitiveContains("single") }
            let shelves = singles + page.shelves.filter { $0.title.localizedCaseInsensitiveContains("album") }
            for shelf in shelves where newest[index] == nil {
                guard case .list(let list)? = shelf.items.first, years.contains(where: { list.subtitle.contains($0) }) else { continue }
                newest[index] = list
            }
        }
        var out: [Int: Song] = [:]
        await withTaskGroup(of: (Int, Song?).self) { group in
            for (index, list) in newest {
                group.addTask { (index, try? await YouTube.shared.songs(of: list).first) }
            }
            for await (index, song) in group { out[index] = song }
        }
        return out
    }
}
