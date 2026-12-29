import Foundation

/// The order a shuffle plays in. Every song comes once and stays where it was dealt. The same artist is spread over the
/// whole list instead of turning up in clumps, songs you heard lately wait until later, and each song is a fair step from
/// the one before it.
enum ShuffleOrder {
    struct Card {
        var id: String
        /// the lead artist's bare name
        var artist: String
        /// the sort of music, when it's known
        var family: String?
        var bpm: Double?
        /// hours since you last heard it, nil when never (or long ago)
        var heard: Double?
    }

    /// how many songs from the front one can be picked out of turn, so nothing gets put off for long
    private static let reach = 6
    /// this many of the first songs may be ones that go with the song playing
    private static let opening = 8

    /// Places in `cards`, in the order they should play. `after` is the song before the first one, `fits` the ids of songs
    /// known to go with it (its YouTube Music station).
    static func deal<R: RandomNumberGenerator>(_ cards: [Card], after: Card?, fits: Set<String> = [], using rng: inout R) -> [Int] {
        guard cards.count > 1 else { return Array(cards.indices) }
        var waiting = spread(cards, using: &rng)
        var out: [Int] = []
        out.reserveCapacity(cards.count)
        var last = [after].compactMap { $0 }
        var passed = 0
        while !waiting.isEmpty {
            var pick: Int?
            // every other song at the start goes with what's on; the rest of the list still gets its turn in between
            if out.count < opening, out.count % 2 == 0, !fits.isEmpty {
                pick = waiting.prefix(max(60, cards.count / 3)).firstIndex { at in
                    let card = cards[at]
                    return fits.contains(card.id) && (card.heard ?? 1000) > 24 && !last.contains { $0.artist == card.artist }
                }
            }
            if pick == nil, passed < reach {
                pick = waiting.prefix(reach).indices.min { cost(cards[waiting[$0]], $0, last) < cost(cards[waiting[$1]], $1, last) }
            }
            var spot = pick ?? 0
            // still the artist that just played: look a little further for somebody else
            if let name = last.last?.artist, !name.isEmpty, cards[waiting[spot]].artist == name {
                spot = waiting.prefix(40).firstIndex { cards[$0].artist != name } ?? spot
            }
            // the front one has been passed over: after a few times it simply plays
            passed = spot == 0 ? 0 : passed + 1
            let at = waiting.remove(at: spot)
            out.append(at)
            last.append(cards[at])
            if last.count > 2 { last.removeFirst() }
        }
        return out
    }

    /// each artist's songs laid out evenly from front to back, from a random start
    private static func spread<R: RandomNumberGenerator>(_ cards: [Card], using rng: inout R) -> [Int] {
        let total = Double(cards.count)
        var byArtist: [String: [Int]] = [:]
        for (at, card) in cards.enumerated() { byArtist[card.artist.isEmpty ? "#\(at)" : card.artist, default: []].append(at) }
        var places = [Double](repeating: 0, count: cards.count)
        // in a set order, so the same luck gives the same list
        for name in byArtist.keys.sorted() {
            let theirs = (byArtist[name] ?? []).shuffled(using: &rng)
            let step = total / Double(theirs.count)
            let start = Double.random(in: 0..<step, using: &rng)
            for (turn, at) in theirs.enumerated() {
                places[at] = start + (Double(turn) + Double.random(in: -0.15...0.15, using: &rng)) * step + wait(cards[at].heard) * total
            }
        }
        return cards.indices.sorted { places[$0] == places[$1] ? $0 < $1 : places[$0] < places[$1] }
    }

    /// how much of the list goes by first, for a song you heard this many hours ago
    private static func wait(_ heard: Double?) -> Double {
        guard let heard else { return 0 }
        if heard < 4 { return 0.7 }
        if heard < 24 { return 0.4 }
        return heard < 72 ? 0.15 : 0
    }

    private static func cost(_ card: Card, _ offset: Int, _ last: [Card]) -> Double {
        var cost = Double(offset) * 0.3
        guard let before = last.last else { return cost }
        // never twice in a row if it can be helped; two songs apart is fine for somebody who's on half the list
        if !card.artist.isEmpty {
            if before.artist == card.artist { cost += 6 } else if last.contains(where: { $0.artist == card.artist }) { cost += 0.7 }
        }
        if let one = card.family, let two = before.family, one != two { cost += 1 }
        if let one = card.bpm, let two = before.bpm {
            let gap = min(abs(one - two), abs(one / 2 - two), abs(one * 2 - two))
            cost += min(gap / 40, 1) * 0.8
        }
        return cost
    }

    /// `extras` slipped into `list`, one after `first` songs and then one after every `every`; the ones there's no room for
    /// are left out
    static func weave<T>(_ list: [T], with extras: [T], every: Int, first: Int) -> [T] {
        var out: [T] = [], left = extras[...], wait = first
        for one in list {
            out.append(one)
            wait -= 1
            if wait <= 0, let extra = left.popFirst() {
                out.append(extra)
                wait = every
            }
        }
        return out
    }

    /// `skipped` wasn't it: songs by that artist coming up soon move further back. Places in `cards` again.
    static func ease(_ cards: [Card], skipped artist: String, soon: Int = 8, back: Int = 14) -> [Int] {
        guard !artist.isEmpty else { return Array(cards.indices) }
        let near = cards.indices.prefix(soon).filter { cards[$0].artist == artist }
        guard !near.isEmpty else { return Array(cards.indices) }
        var out = cards.indices.filter { !near.contains($0) }
        for (turn, at) in near.enumerated() { out.insert(at, at: min(back + turn * 4, out.count)) }
        return out
    }
}
