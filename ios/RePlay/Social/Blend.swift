import Foundation
import Observation

/// one of someone's most played songs, as Blend mixes them (the same shape the Android app stores)
struct TasteSong: Codable, Hashable {
    var id: String
    var title: String
    var artist: String = ""
    var art: String?

    init(id: String, title: String, artist: String, art: String?) {
        self.id = id
        self.title = title
        self.artist = artist
        self.art = art
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        artist = (try? c.decodeIfPresent(String.self, forKey: .artist)) ?? ""
        art = try? c.decodeIfPresent(String.self, forKey: .art)
    }

    var song: Song { Song(id: id, title: title, artist: artist, artwork: art) }
}

/// one person in a Blend and their most played songs, most played first
struct BlendMember {
    var id: String
    var name: String
    var songs: [TasteSong]
}

/// a song in a Blend and who in it plays the song, in the Blend's own member order
struct BlendSong: Identifiable {
    var song: TasteSong
    var from: [String]
    var id: String { song.id }
}

/// Blend: one mix made of what you and your friends play most, two people or a whole group, new every day.
/// The mixing is a faithful copy of the Android app's, random numbers included, so everyone in a Blend
/// gets the very same list on their phone, iPhone or Android.
enum Blend {
    /// today's number for Blends: the same all day, so a Blend only changes once a day
    static func day(_ date: Date = Date()) -> Int64 {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        let midnight = utc.date(from: parts) ?? date
        return Int64((midnight.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// the same group always gets the same key, whoever opened it and in whatever order
    static func key(_ memberIds: [String]) -> String {
        Array(Set(memberIds)).sorted().joined(separator: ",")
    }

    /// mixes everyone's taste into one list: songs two or more of you play are the heart of it (up to 40%),
    /// the rest is taken in turn from each person, leaning hard towards what each plays most
    static func mix(_ people: [BlendMember], day: Int64 = Blend.day(), size: Int = 40) -> [BlendSong] {
        var seenMembers = Set<String>()
        let members = people.filter { seenMembers.insert($0.id).inserted }.sorted { $0.id < $1.id }
        guard !members.isEmpty else { return [] }
        var random = KotlinRandom(seed: day &* 1_000_003 &+ Int64(javaHash(key(members.map(\.id)))))

        var songById: [String: TasteSong] = [:]
        var ownerOrder: [String] = []
        var owners: [String: [String]] = [:]
        var weight: [String: Float] = [:]
        for member in members {
            let count = max(1, member.songs.count)
            for (index, song) in distinct(member.songs).enumerated() {
                if songById[song.id] == nil { songById[song.id] = song }
                if owners[song.id] == nil {
                    owners[song.id] = []
                    ownerOrder.append(song.id)
                }
                owners[song.id]?.append(member.id)
                weight[song.id] = (weight[song.id] ?? 0) + (1 - Float(index) / Float(count))
            }
        }

        // each shared song rolls its bit of luck once, in the order the songs first showed up
        var luck: [String: Float] = [:]
        let sharedIds = ownerOrder.filter { (owners[$0]?.count ?? 0) >= 2 }
        for id in sharedIds {
            luck[id] = (weight[id] ?? 0) + random.nextFloat() * 0.35
        }
        let shared = Array(sharedIds.sorted {
            let a = owners[$0]?.count ?? 0, b = owners[$1]?.count ?? 0
            if a != b { return a > b }
            return (luck[$0] ?? 0) > (luck[$1] ?? 0)
        }.prefix(Int(Float(size) * 0.4)))
        var used = Set(shared)

        // each person's own songs in today's order: a weighted draw where the top of their list comes early
        var queues: [[String]] = members.map { member in
            let own = distinct(member.songs).filter { !used.contains($0.id) }
            return own.enumerated().map { index, song -> (String, Double) in
                let w: Float = 1 - 0.85 * Float(index) / Float(max(1, own.count))
                return (song.id, pow(random.nextDouble(), 1.0 / Double(w)))
            }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
        }

        var sharedQueue = shared
        var out: [String] = []
        var turn = 0
        var slot = 0
        while out.count < size && (!sharedQueue.isEmpty || queues.contains { !$0.isEmpty }) {
            let sharedTurn = slot % 3 == 2 || queues.allSatisfy { $0.isEmpty }
            if sharedTurn && !sharedQueue.isEmpty {
                out.append(sharedQueue.removeFirst())
            } else {
                // the next person who still has songs left
                for step in 0..<members.count {
                    let q = (turn + step) % members.count
                    var next: String?
                    while !queues[q].isEmpty {
                        let candidate = queues[q].removeFirst()
                        if used.insert(candidate).inserted {
                            next = candidate
                            break
                        }
                    }
                    if let next {
                        out.append(next)
                        turn = (turn + step + 1) % members.count
                        break
                    }
                }
            }
            slot += 1
        }
        let order = members.map(\.id)
        return out.compactMap { id in
            guard let song = songById[id] else { return nil }
            let from = (owners[id] ?? []).sorted { (order.firstIndex(of: $0) ?? 0) < (order.firstIndex(of: $1) ?? 0) }
            return BlendSong(song: song, from: from)
        }
    }

    /// how alike two tastes are, 0 to 100; shared artists count for more than shared songs
    static func match(_ mine: [TasteSong], _ theirs: [TasteSong]) -> Int {
        guard !mine.isEmpty, !theirs.isEmpty else { return 0 }
        func overlap(_ a: Set<String>, _ b: Set<String>) -> Float {
            guard !a.isEmpty, !b.isEmpty else { return 0 }
            return Float(a.intersection(b).count) / Float(min(a.count, b.count))
        }
        let songs = overlap(Set(mine.map(\.id)), Set(theirs.map(\.id)))
        let people = overlap(Set(artists(mine).keys), Set(artists(theirs).keys))
        return min(max(Int((0.4 * songs + 0.6 * people) * 100), 0), 100)
    }

    /// a group's match: how alike each pair in it is, on average
    static func groupMatch(_ members: [BlendMember]) -> Int {
        var total = 0, pairs = 0
        for a in members.indices {
            for b in members.indices where b > a {
                total += match(members[a].songs, members[b].songs)
                pairs += 1
            }
        }
        return pairs == 0 ? 0 : total / pairs
    }

    /// artists two or more of you play, the most shared and most played first
    static func sharedArtists(_ members: [BlendMember], limit: Int = 6) -> [String] {
        var count: [String: Int] = [:], rank: [String: Int] = [:], shown: [String: String] = [:]
        for member in members {
            var seen = Set<String>()
            for (index, song) in member.songs.enumerated() {
                for (key, name) in artists([song]) {
                    if shown[key] == nil { shown[key] = name }
                    if seen.insert(key).inserted {
                        count[key, default: 0] += 1
                        rank[key, default: 0] += index
                    }
                }
            }
        }
        return count.filter { $0.value >= 2 }.keys
            .sorted { (count[$0] ?? 0, -(rank[$0] ?? 0)) > (count[$1] ?? 0, -(rank[$1] ?? 0)) }
            .prefix(limit)
            .compactMap { shown[$0] }
    }

    /// "Blend · You + Alex", and past two friends "Blend · You + 4 friends"
    static func name(friends: [String]) -> String {
        "Blend · You + " + (friends.count <= 2 ? friends.joined(separator: " + ") : "\(friends.count) friends")
    }

    private static func artists(_ songs: [TasteSong]) -> [String: String] {
        var out: [String: String] = [:]
        for song in songs {
            var parts = [song.artist]
            for separator in [", ", " & ", " x "] {
                parts = parts.flatMap { $0.components(separatedBy: separator) }
            }
            for part in parts {
                let name = part.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { out[name.lowercased()] = name }
            }
        }
        return out
    }

    private static func distinct(_ songs: [TasteSong]) -> [TasteSong] {
        var seen = Set<String>()
        return songs.filter { seen.insert($0.id).inserted }
    }

    /// Java's String.hashCode, which the Android app's seed uses
    static func javaHash(_ text: String) -> Int32 {
        var hash: Int32 = 0
        for unit in text.utf16 {
            hash = hash &* 31 &+ Int32(unit)
        }
        return hash
    }
}

/// Kotlin's Random(seed) (XorWow), so a Blend is mixed the same way here as on Android
struct KotlinRandom {
    private var x: Int32, y: Int32, z: Int32, w: Int32, v: Int32, addend: Int32

    init(seed: Int64) {
        let seed1 = Int32(truncatingIfNeeded: seed)
        let seed2 = Int32(truncatingIfNeeded: seed >> 32)
        x = seed1
        y = seed2
        z = 0
        w = 0
        v = ~seed1
        addend = (seed1 << 10) ^ Int32(bitPattern: UInt32(bitPattern: seed2) >> 4)
        for _ in 0..<64 { _ = nextInt() }
    }

    mutating func nextInt() -> Int32 {
        var t = x
        t = t ^ Int32(bitPattern: UInt32(bitPattern: t) >> 2)
        x = y
        y = z
        z = w
        let v0 = v
        w = v0
        t = (t ^ (t << 1)) ^ v0 ^ (v0 << 4)
        v = t
        addend = addend &+ 362_437
        return t &+ addend
    }

    private mutating func nextBits(_ count: Int32) -> Int32 {
        let value = nextInt()
        let upper = Int32(bitPattern: UInt32(bitPattern: value) >> UInt32(32 - count))
        return upper & ((-count) >> 31)
    }

    mutating func nextFloat() -> Float {
        Float(nextBits(24)) / Float(1 << 24)
    }

    mutating func nextDouble() -> Double {
        let high = Int64(nextBits(26))
        let low = Int64(nextBits(27))
        return Double((high << 27) &+ low) / Double(Int64(1) << 53)
    }
}

/// Blends saved to your library: a playlist that gets mixed again once a day from everyone's latest taste.
@MainActor
enum BlendStore {
    private struct Saved: Codable {
        var key: String
        var playlistId: String
        var day: Int64
    }

    private static let storeKey = "rp.savedBlends"

    private static var saved: [Saved] {
        get {
            guard let data = UserDefaults.standard.data(forKey: storeKey) else { return [] }
            return (try? JSONDecoder().decode([Saved].self, from: data)) ?? []
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { UserDefaults.standard.set(data, forKey: storeKey) }
        }
    }

    static func playlistId(for key: String) -> String? {
        saved.first { $0.key == key }.flatMap { Library.shared.playlist($0.playlistId) != nil ? $0.playlistId : nil }
    }

    /// the Blends you saved that still have their playlist, for the Library
    static var playlists: [Playlist] {
        saved.compactMap { Library.shared.playlist($0.playlistId) }
    }

    /// puts the songs in the Blend's playlist, making it the first time
    static func save(key: String, name: String, songs: [BlendSong]) {
        let list = songs.map(\.song.song)
        if let id = playlistId(for: key) {
            Library.shared.replaceSongs(of: id, with: list)
        } else {
            let made = Library.shared.createPlaylist(name, with: list)
            saved = saved.filter { $0.key != key } + [Saved(key: key, playlistId: made.id, day: Blend.day())]
            return
        }
        saved = saved.map { $0.key == key ? Saved(key: key, playlistId: $0.playlistId, day: Blend.day()) : $0 }
        Toaster.shared.show("Blend saved", detail: name, icon: "music.note.list")
    }

    /// once a day: mixes each saved Blend again from everyone's latest taste and rewrites its playlist
    static func refreshSaved() async {
        let today = Blend.day()
        let stale = saved.filter { $0.day < today }
        guard !stale.isEmpty, let me = Social.shared.me?.id else { return }
        let mine = Tastes.mine()
        guard !mine.isEmpty else { return }
        let friendIds = Array(Set(stale.flatMap { $0.key.split(separator: ",").map(String.init) }.filter { $0 != me }))
        guard let tastes = await Tastes.of(friendIds) else { return }
        var next: [Saved] = []
        for entry in saved {
            guard entry.day < today else { next.append(entry); continue }
            // a Blend whose playlist you deleted is forgotten
            guard Library.shared.playlist(entry.playlistId) != nil else { continue }
            let friends = entry.key.split(separator: ",").map(String.init).filter { $0 != me }
                .compactMap { id in tastes[id].map { BlendMember(id: id, name: "", songs: $0) } }
            guard !friends.isEmpty else { next.append(entry); continue }
            let mix = Blend.mix([BlendMember(id: me, name: "You", songs: mine)] + friends, day: today)
            Library.shared.replaceSongs(of: entry.playlistId, with: mix.map(\.song.song), quietly: true)
            next.append(Saved(key: entry.key, playlistId: entry.playlistId, day: today))
        }
        saved = next
    }
}

/// Your taste for Blend (your 50 most played songs) and your friends', kept on the friends server.
@MainActor
enum Tastes {
    private static let sentKey = "rp.tasteSent"

    /// your most played songs of the last month, or of all time when the month is quiet
    static func mine() -> [TasteSong] {
        let library = Library.shared
        let now = Date()
        let stats = Array(library.plays.values)
        let month = stats.filter { now.timeIntervalSince($0.last) < 30 * 86_400 }.sorted { $0.count > $1.count }
        var picked = (month.count >= 15 ? month : stats.sorted { $0.count > $1.count }).prefix(50).map(\.song)
        // a fresh install has no counts yet: what you played lately and liked stand in
        if picked.count < 15 {
            var seen = Set(picked.map(\.id))
            for song in library.recent + library.liked where picked.count < 50 && seen.insert(song.id).inserted {
                picked.append(song)
            }
        }
        return picked.map {
            TasteSong(id: $0.id, title: String($0.title.prefix(120)), artist: String($0.artist.prefix(120)),
                      art: $0.artworkSmall.map { String($0.absoluteString.prefix(400)) })
        }
    }

    /// sends your taste for friends' Blends, at most every six hours unless forced, and only when it changed
    static func upload(force: Bool = false) async {
        let sent = (UserDefaults.standard.string(forKey: sentKey) ?? "").split(separator: "|", maxSplits: 1).map(String.init)
        let sentAt = sent.first.flatMap { Double($0) } ?? 0
        let now = Date().timeIntervalSince1970
        guard force || now - sentAt > 6 * 3600 else { return }
        let songs = mine()
        guard !songs.isEmpty else { return }
        let ids = String(Blend.javaHash(songs.map(\.id).joined(separator: ",")))
        if ids != sent.dropFirst().first {
            guard await Social.shared.saveTaste(songs) else { return }
        }
        UserDefaults.standard.set("\(now)|\(ids)", forKey: sentKey)
    }

    /// several friends' tastes in one ask; someone without one yet is just missing, nil when it couldn't be read
    static func of(_ ids: [String]) async -> [String: [TasteSong]]? {
        await Social.shared.tastes(of: ids)
    }
}
