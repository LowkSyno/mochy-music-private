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
