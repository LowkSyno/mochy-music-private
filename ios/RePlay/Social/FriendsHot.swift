// What's hot with your friends: the songs several of them play most, worked out on this iPhone from the same lists Blend
// mixes. The same rules as Android's FriendsHot.kt.
// Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
import Foundation
import Observation

/// a song and the ids of the friends who play it a lot, whoever plays it most first
struct HotSong: Identifiable {
    let song: TasteSong
    let fans: [String]
    var id: String { song.id }
}

enum HotMix {
    // the same song comes under different ids (video, album version), so its name counts, without what's in brackets
    private static func key(_ song: TasteSong) -> String {
        func plain(_ text: String) -> String {
            String(text.lowercased().replacingOccurrences(of: "[(\\[].*?[)\\]]", with: "", options: .regularExpression).filter { $0.isLetter || $0.isNumber })
        }
        let title = plain(song.title)
        return title.isEmpty ? song.id : title + "|" + plain(song.artist.components(separatedBy: ",").first ?? "")
    }

    /// Songs two or more friends share come first, the most shared on top. The rest is filled in turn from the top of
    /// each friend's list, so one friend with a long list doesn't take the whole row.
    static func of(_ tastes: [String: [TasteSong]], size: Int = 15) -> [HotSong] {
        var songs: [String: TasteSong] = [:], fans: [String: [String: Double]] = [:]
        // in a fixed order, so the row doesn't reshuffle every time it's loaded
        let people = tastes.keys.sorted()
        for friend in people {
            let list = tastes[friend] ?? []
            for (index, song) in list.enumerated() {
                let k = key(song)
                if songs[k] == nil { songs[k] = song }
                let weight = 1 - Double(index) / Double(list.count)
                fans[k, default: [:]][friend] = max(fans[k]?[friend] ?? 0, weight)
            }
        }
        func rank(_ k: String) -> (Int, Double) { (fans[k]?.count ?? 0, fans[k]?.values.reduce(0, +) ?? 0) }
        var picked = Array(songs.keys.filter { rank($0).0 >= 2 }.sorted { a, b in rank(a) == rank(b) ? a < b : rank(a) > rank(b) }.prefix(size))
        var seen = Set(picked)
        var queues = people.map { (tastes[$0] ?? []).map(key) }
        while picked.count < size, queues.contains(where: { !$0.isEmpty }) {
            for i in queues.indices where picked.count < size {
                while !queues[i].isEmpty {
                    let next = queues[i].removeFirst()
                    if seen.insert(next).inserted {
                        picked.append(next)
                        break
                    }
                }
            }
        }
        return picked.compactMap { k in
            songs[k].map { song in
                let mine = (fans[k] ?? [:]).sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
                return HotSong(song: song, fans: mine.map { $0.key })
            }
        }
    }

    /// "Al plays this", "Al and Bo", "Al, Bo and 2 more"
    static func line(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return "\(names[0]) plays this"
        case 2: return "\(names[0]) and \(names[1])"
        default: return "\(names[0]), \(names[1]) and \(names.count - 2) more"
        }
    }
}

@MainActor
@Observable
final class FriendsHot {
    static let shared = FriendsHot()

    private(set) var songs: [HotSong] = []
    @ObservationIgnored private var loadedAt = Date.distantPast
    @ObservationIgnored private var loadedFor = Set<String>()

    private init() {}

    /// what's there is kept for half an hour, unless it's forced or your friends changed
    func load(_ friendIds: [String], force: Bool = false) async {
        let ids = Set(friendIds)
        guard !ids.isEmpty else {
            songs = []
            loadedFor = ids
            return
        }
        guard force || ids != loadedFor || Date().timeIntervalSince(loadedAt) > 30 * 60 else { return }
        guard let tastes = await Tastes.of(Array(ids)), !Task.isCancelled else { return }
        songs = HotMix.of(tastes)
        loadedFor = ids
        loadedAt = Date()
    }
}
