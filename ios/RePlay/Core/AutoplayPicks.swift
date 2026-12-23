import Foundation

/// Which songs come after a song's own radio runs low. It used to ask for more like whatever was playing right then,
/// so every batch was one step further from the song you picked. Now everything is found through that first song and
/// the ones YouTube put closest to it. (Android: playback/queues/AutoplayPicks.kt)
struct RadioTrail {
    /// the song the radio was started from
    let start: Song
    /// the first songs of its station: the closest ones to it
    private(set) var near: [Song] = []
    private var asked: Set<String> = []

    init(start: Song) {
        self.start = start
    }

    /// the first station arrived
    mutating func opened(with station: [Song]) {
        guard near.isEmpty else { return }
        near = Array(station.filter { $0.id != start.id }.prefix(12))
    }

    /// the songs to ask about next: the first one every time, plus two of its neighbours not asked about yet
    mutating func seeds() -> [String] {
        var left = near.filter { !asked.contains($0.id) }
        if left.isEmpty {
            asked.removeAll()
            left = near
        }
        // neighbours by the same artist go first
        let artists = Set(AutoplayPicks.names(start.artist))
        let same = left.filter { !artists.isDisjoint(with: AutoplayPicks.names($0.artist)) }
        let others = left.filter { artists.isDisjoint(with: AutoplayPicks.names($0.artist)) }
        let picked = (same + others).prefix(2).map(\.id)
        asked.formUnion(picked)
        return [start.id] + picked
    }
}

enum AutoplayPicks {
    /// puts several stations together: songs more than one of them agrees on first, then ones by `artists`, then the rest
    /// in the stations' own order, without the same artist back to back when there's a choice
    static func blend(_ stations: [[Song]], artists: Set<String>, without known: Set<String>, limit: Int = 25) -> [Song] {
        struct Pick {
            let song: Song
            var stations: Int
            var place: Int
            var score: Int
            let order: Int
        }
        var picks: [String: Pick] = [:]
        for station in stations {
            var seen: Set<String> = []
            for (place, song) in station.enumerated() where !known.contains(song.id) && seen.insert(song.id).inserted {
                if var pick = picks[song.id] {
                    pick.stations += 1
                    pick.place = min(pick.place, place)
                    picks[song.id] = pick
                } else {
                    picks[song.id] = Pick(song: song, stations: 1, place: place, score: 0, order: picks.count)
                }
            }
        }
        var left: [Pick] = picks.values.map { found in
            var pick = found
            let byThem = !artists.isDisjoint(with: names(found.song.artist))
            pick.score = (found.stations - 1) * 2 + (byThem ? 1 : 0)
            return pick
        }
        left.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            if a.place != b.place { return a.place < b.place }
            return a.order < b.order
        }
        var result: [Song] = []
        var lately: [String] = []
        while !left.isEmpty, result.count < limit {
            let spot = left.firstIndex { !lately.contains(names($0.song.artist).first ?? "") } ?? 0
            let next = left.remove(at: spot).song
            result.append(next)
            lately.append(names(next.artist).first ?? "")
            if lately.count > 2 { lately.removeFirst() }
        }
        return result
    }

    /// "Drake, 21 Savage & Travis Scott" as its separate names, in small letters
    static func names(_ artist: String) -> [String] {
        artist.lowercased()
            .replacingOccurrences(of: " & ", with: ", ")
            .components(separatedBy: ", ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

/// a song's station, or nothing when it doesn't load
enum YouTubeRadio {
    static func songs(_ id: String?) async -> [Song] {
        guard let id else { return [] }
        return (try? await YouTube.shared.radio(after: id)) ?? []
    }
}
