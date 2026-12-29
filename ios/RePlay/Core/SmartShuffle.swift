import Foundation

/// Shuffle's two kinds. Shuffle: your own songs, every one once, handed to ShuffleOrder with what Re:Play knows about each.
/// Smart Shuffle: the same, with songs you might like mixed in (Player.tuneShuffle). Either way the order is dealt once
/// and stays put, so what the queue says is next really is next.
@MainActor
enum SmartShuffle {
    static let key = "rp.smartShuffle"
    /// the kind shuffle starts as: the one you used last
    static var on: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// `rest` mixed up to follow `song`; `station` holds songs known to go with it
    static func arrange(_ rest: [Song], after song: Song?, station: [Song] = []) -> [Song] {
        guard rest.count > 1 else { return rest }
        let now = Date()
        var fits = Set(station.map(\.id))
        if !station.isEmpty {
            // imported songs can be another copy of the one on the station
            let names = Set(station.map(copy))
            for one in rest where names.contains(copy(one)) { fits.insert(one.id) }
        }
        var rng = SystemRandomNumberGenerator()
        return ShuffleOrder.deal(rest.map { card($0, now) }, after: song.map { card($0, now) }, fits: fits, using: &rng).map { rest[$0] }
    }

    /// `song` got skipped right away: more by the same artist waits a while
    static func ease(_ rest: [Song], skipped song: Song) -> [Song] {
        let now = Date()
        return ShuffleOrder.ease(rest.map { card($0, now) }, skipped: lead(song)).map { rest[$0] }
    }

    private static func card(_ song: Song, _ now: Date) -> ShuffleOrder.Card {
        ShuffleOrder.Card(id: song.id, artist: lead(song), family: Taste.shared.family(of: song).map { "\($0)" }, bpm: Tempo.shared.bpm(song),
                          heard: Library.shared.plays[song.id].map { now.timeIntervalSince($0.last) / 3600 })
    }

    private static func lead(_ song: Song) -> String { AutoplayPicks.names(song.artist).first ?? "" }
    private static func copy(_ song: Song) -> String { GuessCheck.plain(song.title) + "|" + lead(song) }
}
