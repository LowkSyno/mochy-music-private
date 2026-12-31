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

    /// the list that was playing before autoplay carried on after it; empty when it was one song's radio
    private(set) var list: [Song] = []

    init(start: Song) {
        self.start = start
    }

    /// carries on after a list: a few songs from all over it are asked about, so it stays like the whole list
    init(start: Song, list: [Song]) {
        self.start = start
        self.list = Array(list.shuffled().prefix(60))
        near = Array(self.list.filter { $0.id != start.id }.prefix(12))
    }

    /// back after the app was closed, with the songs it had already found
    init(start: Song, near: [Song]) {
        self.start = start
        self.near = Array(near.prefix(12))
    }

    /// everything that was started, which decides what fits
    var starts: [Song] { list.isEmpty ? [start] : [start] + list }

    /// why a song came on, in the player's menu
    var reason: String { list.isEmpty ? "Picked after \(start.title)" : "Picked to go with your list" }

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
        if let songs = try? await YouTube.shared.radio(after: id), !songs.isEmpty { return songs }
        // one dropped answer shouldn't leave you without a next song
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        guard !Task.isCancelled else { return [] }
        return (try? await YouTube.shared.radio(after: id)) ?? []
    }
}
