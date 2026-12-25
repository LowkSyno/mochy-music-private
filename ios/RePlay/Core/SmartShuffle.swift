import Foundation

/// Shuffle that listens to what's playing. Plain shuffle dealt the list out blind; this keeps it random but lets the
/// songs that go with the current one come up first: the ones on its YouTube Music station, by artists on that station,
/// or close to it in tempo. Songs you heard a moment ago wait, and the same artist isn't dealt twice in a row.
@MainActor
enum SmartShuffle {
    static let key = "rp.smartShuffle"
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// how many songs get dealt with care; the rest stay as mixed up as they were until their turn comes
    private static let ahead = 12
    /// a giant library is only looked through this far, so it stays quick
    private static let considered = 1500

    /// `rest` with the best fits for `song` moved to the front; songs you queued by hand (`pinned`) stay where they are
    static func arrange(_ rest: [Song], after song: Song, station: [Song], pinned: Set<String>) -> [Song] {
        let locked = Array(rest.prefix { pinned.contains($0.id) })
        let pool = Array(rest.dropFirst(locked.count))
        guard pool.count > 1 else { return rest }

        var places: [String: Int] = [:]
        var titles: Set<String> = []
        var stationArtists: Set<String> = []
        for (place, one) in station.enumerated() {
            if places[one.id] == nil { places[one.id] = place }
            if let name = firstArtist(one) {
                stationArtists.insert(name)
                titles.insert(GuessCheck.plain(one.title) + "|" + name)
            }
        }
        let artists = Set(AutoplayPicks.names(song.artist))
        let bpm = Tempo.shared.bpm(song)
        let plays = Library.shared.plays
        let now = Date()

        var scored: [(offset: Int, lead: String, score: Double)] = []
        for (offset, one) in pool.prefix(considered).enumerated() where !pinned.contains(one.id) {
            let name = firstArtist(one) ?? ""
            // luck first: two shuffles of the same list should never come out the same
            var score = Double.random(in: 0..<1)
            if let place = places[one.id] {
                score += 2.4 - Double(min(place, 40)) * 0.02
            } else if stationArtists.contains(name) {
                // imported songs can be another copy of the one on the station
                score += titles.contains(GuessCheck.plain(one.title) + "|" + name) ? 2 : 1.1
            }
            if !artists.isDisjoint(with: AutoplayPicks.names(one.artist)) { score += 0.8 }
            if let bpm, let theirs = Tempo.shared.bpm(one) {
                let gap = min(abs(theirs - bpm), abs(theirs / 2 - bpm), abs(theirs * 2 - bpm))
                if gap < 8 { score += 0.5 } else if gap > 30 { score -= 0.3 }
            }
            if Taste.shared.clashes(one, with: song) { score -= 2 }
            if let last = plays[one.id]?.last, now.timeIntervalSince(last) < 3 * 3600 { score -= 1.5 }
            scored.append((offset, name, score))
        }
        scored.sort { $0.score > $1.score }

        var lately: [String] = [firstArtist(locked.last ?? song) ?? ""]
        var taken: [Int] = []
        while !scored.isEmpty, taken.count < ahead {
            let spot = scored.firstIndex { !lately.contains($0.lead) } ?? 0
            let next = scored.remove(at: spot)
            taken.append(next.offset)
            lately.append(next.lead)
            if lately.count > 2 { lately.removeFirst() }
        }
        let gone = Set(taken)
        let left = pool.enumerated().filter { !gone.contains($0.offset) }.map { $0.element }
        return locked + taken.map { pool[$0] } + left
    }

    /// the whole list mixed up, opening on something you didn't just hear
    static func deal(_ list: [Song]) -> [Song] {
        var mixed = list.shuffled()
        guard on, mixed.count > 2 else { return mixed }
        let plays = Library.shared.plays
        let now = Date()
        if let opener = mixed.firstIndex(where: { song in
            guard let last = plays[song.id]?.last else { return true }
            return now.timeIntervalSince(last) > 3 * 3600
        }) {
            mixed.swapAt(0, opener)
        }
        return [mixed[0]] + arrange(Array(mixed.dropFirst()), after: mixed[0], station: [], pinned: [])
    }

    private static func firstArtist(_ song: Song) -> String? { AutoplayPicks.names(song.artist).first }
}
