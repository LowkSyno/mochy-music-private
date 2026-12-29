// What two friends have in common, from both people's most played songs, and the small milestones that come with it.
// The same rules as Android's Friendship.kt, so both phones say the same thing.
// Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
import Foundation

/// an artist you both play, with a cover to show and the songs of theirs either of you plays
struct SharedArtist: Identifiable, Hashable {
    let name: String
    let art: String?
    let songs: [TasteSong]
    var id: String { name.lowercased() }
}

/// one thing friends reach together; `next` finishes the sentence "Next: …"
struct FriendStep: Identifiable, Hashable {
    let title: String
    let next: String
    let done: Bool
    var id: String { title }
}

enum Friendship {
    private static func names(_ song: TasteSong) -> [String] {
        var parts = [song.artist]
        for cut in [", ", " & ", " x "] { parts = parts.flatMap { $0.components(separatedBy: cut) } }
        return parts.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
    }

    // the same song can have another id on another phone (the video and the album version), so its name counts too
    private static func key(_ song: TasteSong) -> String {
        song.title.trimmingCharacters(in: .whitespaces).lowercased() + "|" + (names(song).first ?? "")
    }

    /// the songs you both play, the ones you both play most first
    static func songs(_ mine: [TasteSong], _ theirs: [TasteSong]) -> [TasteSong] {
        var byId: [String: Int] = [:], byName: [String: Int] = [:]
        for (at, song) in mine.enumerated() {
            if byId[song.id] == nil { byId[song.id] = at }
            if !names(song).isEmpty, byName[key(song)] == nil { byName[key(song)] = at }
        }
        var found: [(song: TasteSong, rank: Int)] = []
        for (at, song) in theirs.enumerated() {
            if let mineAt = byId[song.id] ?? byName[key(song)] { found.append((song, at + mineAt)) }
        }
        var seen = Set<String>()
        return found.sorted { $0.rank < $1.rank }.map { $0.song }.filter { seen.insert(key($0)).inserted }
    }

    /// the artists you both play, each with a cover and their songs from both of you
    static func artists(_ mine: [TasteSong], _ theirs: [TasteSong], limit: Int = 10) -> [SharedArtist] {
        guard !mine.isEmpty, !theirs.isEmpty else { return [] }
        let shared = Blend.sharedArtists([BlendMember(id: "me", name: "", songs: mine), BlendMember(id: "them", name: "", songs: theirs)], limit: limit)
        var seen = Set<String>()
        let all = (theirs + mine).filter { seen.insert(key($0)).inserted }
        return shared.map { name in
            let songs = all.filter { names($0).contains(name.lowercased()) }
            return SharedArtist(name: name, art: songs.compactMap(\.art).first, songs: songs)
        }
    }

    /// `match` is nil while their songs aren't known
    static func steps(first: String, artists: Int, songs: Int, sentToYou: Int, days: Int, match: Int?) -> [FriendStep] {
        [
            FriendStep(title: "Same artist", next: "find an artist you both play", done: artists > 0),
            FriendStep(title: "Same song", next: "find a song you both play", done: songs > 0),
            FriendStep(title: "First gift", next: "get a song from \(first)", done: sentToYou > 0),
            FriendStep(title: "One month", next: "be friends for a month", done: days >= 30),
            FriendStep(title: "In sync", next: "reach a 50% match", done: (match ?? 0) >= 50),
            FriendStep(title: "100 days", next: "be friends for 100 days", done: days >= 100),
        ]
    }

    static func level(_ steps: [FriendStep]) -> String {
        switch steps.filter(\.done).count {
        case 0, 1: return "Just getting started"
        case 2, 3: return "Getting close"
        case 4, 5: return "Real ones"
        default: return "Inseparable"
        }
    }

    /// "Today", "12 days", "5 months", "2 years"
    static func length(_ days: Int) -> String {
        if days < 1 { return "Today" }
        if days == 1 { return "1 day" }
        if days < 60 { return "\(days) days" }
        if days < 730 { return "\(days / 30) months" }
        return "\(days / 365) years"
    }

    static func time(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes)m" }
        return "\(minutes / 60)h" + (minutes % 60 == 0 ? "" : " \(minutes % 60)m")
    }
}
