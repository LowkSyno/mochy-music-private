import AVFoundation
import Foundation
import Observation

// Guess the Song on iPhone. One phone hosts and runs the game, everyone who joins with the code hears the same clip.
// It speaks the same language as the Android app's game (same rooms, same messages), so iPhones and Androids play each
// other. What's new here when an iPhone hosts or plays alone:
//   - everyone who gets it scores, not only the first; faster is worth more
//   - typing forgives typos, says when you're close, and the right artist alone is worth something
//   - "Tricky answers" picks wrong options that sound like they could be right (same artist first)
//   - a song that won't play is swapped before the round starts, so nobody guesses at silence
// Nothing is stored on a server; the messages only pass through the room.

struct GuessSong: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var artist: String
    var artwork: String?
    var durationSec: Int = -1

    var song: Song { Song(id: id, title: title, artist: artist, artwork: artwork, duration: max(durationSec, 0)) }
}

struct GuessOption: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var artist: String
}

struct GuessPlayer: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var score = 0
    /// rounds got right in a row
    var streak = 0
    var bestStreak = 0
    var wins = 0
    var fastestMs: Int?
    var fiftyUsed = false
}

struct GuessReveal: Codable, Hashable {
    var song: GuessSong
    /// whoever got it first
    var winnerId: String?
    var winnerName: String?
    var winnerMs: Int?
    var points = 0
    var streak = 0
    var videoId: String?
    var picks: [String: String] = [:]
    var double = false
    var fifty = false
}

struct GuessRound: Codable, Hashable {
    var song: GuessSong
    var winnerId: String?
    var winnerName: String?
    var winnerMs: Int?
    var points = 0
}

enum GuessPhase {
    static let lobby = "lobby", countdown = "countdown", playing = "playing", reveal = "reveal", done = "done"
}

/// everything a phone needs to draw the game; the field names are Android's
struct GuessSnapshot: Codable, Hashable {
    var seq = 0
    var phase = GuessPhase.lobby
    var category = ""
    var typed = false
    var round = 0
    var rounds = 0
    var songId: String?
    var clipStartMs = 0
    var options: [GuessOption] = []
    var leftMs = 0
    var reveal: GuessReveal?
    var players: [GuessPlayer] = []
    var answered: [String] = []
    var misses: [String: Int] = [:]
    var hostId = ""
    var hostName = ""
    var clipMs = 20_000
    var hints: [String] = []
    var gameId = 0
    var double = false
    var cuts: [String: [String]] = [:]
    var history: [GuessRound] = []
    var videoId: String?
}

/// what only iPhones understand, sent beside the snapshot so an Android in the room never trips over it
struct GuessExtra: Codable, Hashable {
    var round = 0
    /// who already got it this round
    var solved: [String] = []
    /// who named the right artist
    var artist: [String] = []
    /// how often each player's guess was nearly it
    var close: [String: Int] = [:]
    /// what each player's round was worth, sent with the answer
    var gained: [String: Int] = [:]
}

private struct GuessHello: Codable {
    var userId: String
    var name = ""
}

private struct GuessAnswer: Codable {
    var userId: String
    var name = ""
    var round: Int
    var optionId: String?
    var text: String?
    var fifty = false
}

private struct GuessReaction: Codable {
    var userId: String
    var name = ""
    var emoji: String
}

// Android leaves out every field that's at its default, so each one is read as "this or the default"
private extension KeyedDecodingContainer {
    func or<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }

    func maybe<T: Decodable>(_ key: Key, _ type: T.Type) -> T? { (try? decodeIfPresent(type, forKey: key)) ?? nil }
}

extension GuessSong {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), title: c.or(.title, ""), artist: c.or(.artist, ""),
                  artwork: c.maybe(.artwork, String.self), durationSec: c.or(.durationSec, -1))
    }
}

extension GuessPlayer {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), name: c.or(.name, "Friend"), score: c.or(.score, 0), streak: c.or(.streak, 0),
                  bestStreak: c.or(.bestStreak, 0), wins: c.or(.wins, 0), fastestMs: c.maybe(.fastestMs, Int.self), fiftyUsed: c.or(.fiftyUsed, false))
    }
}

extension GuessReveal {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(song: try c.decode(GuessSong.self, forKey: .song), winnerId: c.maybe(.winnerId, String.self),
                  winnerName: c.maybe(.winnerName, String.self), winnerMs: c.maybe(.winnerMs, Int.self), points: c.or(.points, 0),
                  streak: c.or(.streak, 0), videoId: c.maybe(.videoId, String.self), picks: c.or(.picks, [:]),
                  double: c.or(.double, false), fifty: c.or(.fifty, false))
    }
}

extension GuessRound {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(song: try c.decode(GuessSong.self, forKey: .song), winnerId: c.maybe(.winnerId, String.self),
                  winnerName: c.maybe(.winnerName, String.self), winnerMs: c.maybe(.winnerMs, Int.self), points: c.or(.points, 0))
    }
}

extension GuessSnapshot {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        seq = c.or(.seq, 0)
        phase = c.or(.phase, GuessPhase.lobby)
        category = c.or(.category, "")
        typed = c.or(.typed, false)
        round = c.or(.round, 0)
        rounds = c.or(.rounds, 0)
        songId = c.maybe(.songId, String.self)
        clipStartMs = c.or(.clipStartMs, 0)
        options = c.or(.options, [])
        leftMs = c.or(.leftMs, 0)
        reveal = c.maybe(.reveal, GuessReveal.self)
        players = c.or(.players, [])
        answered = c.or(.answered, [])
        misses = c.or(.misses, [:])
        hostId = c.or(.hostId, "")
        hostName = c.or(.hostName, "")
        clipMs = c.or(.clipMs, 20_000)
        hints = c.or(.hints, [])
        gameId = c.or(.gameId, 0)
        double = c.or(.double, false)
        cuts = c.or(.cuts, [:])
        history = c.or(.history, [])
        videoId = c.maybe(.videoId, String.self)
    }
}

extension GuessAnswer {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(userId: try c.decode(String.self, forKey: .userId), name: c.or(.name, ""), round: c.or(.round, 0),
                  optionId: c.maybe(.optionId, String.self), text: c.maybe(.text, String.self), fifty: c.or(.fifty, false))
    }
}

/// what the songs come from; the same list and names as Android, so a guest's phone knows the colours by the name
enum GuessCategory: String, CaseIterable, Identifiable {
    case likes = "Your likes"
    case mostPlayed = "Your most played"
    case hits = "Today's hits"
    case pop = "Pop"
    case hipHop = "Hip-hop"
    case rnb = "R&B"
    case throwbacks = "Throwbacks"
    case twoThousands = "2000s"
    case twentyTens = "2010s"
    case nineties = "90s"
    case rock = "Rock"
    case latin = "Latin"
    case kpop = "K-pop"
    case viral = "Viral"
    case anime = "Anime"

    var id: String { rawValue }

    /// what's searched on YouTube Music; nil for the ones made of your own library
    var query: String? {
        switch self {
        case .likes, .mostPlayed: return nil
        case .hits: return "today's top hits"
        case .pop: return "pop hits"
        case .hipHop: return "hip hop hits"
        case .rnb: return "r&b hits"
        case .throwbacks: return "throwback hits"
        case .twoThousands: return "2000s hits"
        case .twentyTens: return "2010s hits"
        case .nineties: return "90s hits"
        case .rock: return "rock classics"
        case .latin: return "latin hits"
        case .kpop: return "k-pop hits"
        case .viral: return "viral hits"
        case .anime: return "anime openings"
        }
    }
}

/// how the host set the game up
struct GuessSetup {
    var category: GuessCategory = .hits
    /// one artist's songs instead of a category
    var artist = ""
    var typed = false
    var rounds = 10
    var clipSeconds = 20
    var tricky = false
}

/// your own record, on this phone only
struct GuessRecord: Codable, Equatable {
    var games = 0
    var wins = 0
    var bestScore = 0
    var bestStreak = 0
    var fastestMs: Int?
    var rounds = 0
    var right = 0
    var lastGame = 0

    private static let key = "rp.guess.record"

    static func load() -> GuessRecord {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(GuessRecord.self, from: $0) } ?? GuessRecord()
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: GuessRecord.key) }
    }
}

@MainActor
@Observable
final class GuessGame {
    static let shared = GuessGame()

    struct Session {
        /// the code friends join with; nil when you play alone
        var code: String?
        var hosting: Bool
        var myId: String
        var snap = GuessSnapshot()
        var extra = GuessExtra()
        var phaseEnds = Date()
        /// the host left, or nobody answers to that code
        var ended = false

        var me: GuessPlayer? { snap.players.first { $0.id == myId } }
    }

    struct Thrown: Identifiable {
        let id = UUID()
        let emoji: String
        let name: String
        let x: Double
    }

    static let reactions = ["🔥", "😭", "💀", "🤯", "👏", "🫡"]

    /// the game's page is open
    var presented = false
    private(set) var session: Session?
    private(set) var thrown: [Thrown] = []
    private(set) var record = GuessRecord.load()
    private(set) var busy = false

    @ObservationIgnored let clip = GuessClip()

    @ObservationIgnored private var channel: Realtime?
    @ObservationIgnored private var tokenAt = Date()
    @ObservationIgnored private var loops: [Task<Void, Never>] = []
    @ObservationIgnored private var game: Task<Void, Never>?
    @ObservationIgnored private var musicWasOn = false
    @ObservationIgnored private var lastThrow = Date.distantPast

    // only the host uses these
    @ObservationIgnored private var pool: [GuessSong] = []
    @ObservationIgnored private var spare: [GuessSong] = []
    @ObservationIgnored private var current: GuessSong?
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var lastSeen: [String: Date] = [:]
    @ObservationIgnored private var picks: [String: String] = [:]
    @ObservationIgnored private var fifties: Set<String> = []
    /// who got it this round, in order, and how long they took; points are only shown with the answer
    @ObservationIgnored private var solved: [(id: String, ms: Int, points: Int)] = []
    @ObservationIgnored private var roundOver = false
    @ObservationIgnored private var skipReveal = false
    @ObservationIgnored private var tricky = false

    private static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    private static let artistPoints = 150

    private var myName: String {
        let name = Social.shared.me?.name ?? ""
        return name.isEmpty ? "You" : name
    }
    private var myId: String { Social.shared.me?.id ?? "me" }
    var canPlayWithFriends: Bool { Social.shared.me != nil }

    // MARK: - starting, joining, leaving

    /// opens a lobby with you as the host; false when friends can't be reached
    @discardableResult
    func host(withFriends: Bool) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        leave()
        var fresh = Session(code: nil, hosting: true, myId: myId)
        fresh.snap.hostId = myId
        fresh.snap.hostName = myName
        fresh.snap.players = [GuessPlayer(id: myId, name: myName)]
        if withFriends {
            let code = String((0..<5).compactMap { _ in Self.letters.randomElement() })
            guard let socket = await Social.shared.openRoom("guess-\(code)", onMessage: { [weak self] in self?.heard($0) }) else { return false }
            channel = socket
            tokenAt = Date()
            fresh.code = code
            loops.append(Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2.5))
                    guard !Task.isCancelled else { return }
                    self?.send()
                    await self?.keepTokenFresh()
                }
            })
        }
        session = fresh
        return true
    }

    /// joins a friend's game by its code; nil when it worked, else what went wrong
    @discardableResult
    func join(_ input: String) async -> String? {
        guard !busy else { return nil }
        let code = (input.split(separator: "/").last.map(String.init) ?? input).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard code.count >= 4 else { return "That code looks off" }
        guard canPlayWithFriends else { return "Sign in on the Friends tab first" }
        busy = true
        defer { busy = false }
        leave()
        guard let socket = await Social.shared.openRoom("guess-\(code)", onMessage: { [weak self] in self?.heard($0) }) else {
            return "Friends isn't connected yet"
        }
        channel = socket
        tokenAt = Date()
        session = Session(code: code, hosting: false, myId: myId)
        let hello = Self.dictionary(GuessHello(userId: myId, name: myName))
        loops.append(Task { [weak self] in
            // the line takes a moment to open, so the first hellos come quickly
            for wait in [0.8, 1.5, 3] {
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                self?.channel?.send(event: "hello", payload: hello)
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled else { return }
                self?.channel?.send(event: "hello", payload: hello)
                await self?.keepTokenFresh()
            }
        })
        loops.append(Task { [weak self] in
            try? await Task.sleep(for: .seconds(14))
            guard !Task.isCancelled, let self, self.session?.snap.hostId.isEmpty == true else { return }
            self.session?.ended = true
        })
        return nil
    }

    /// leaves the game; the host leaving ends it for everyone. Your own music comes back if it was on
    func leave() {
        let wasHosting = session?.hosting == true
        if let socket = channel {
            socket.send(event: wasHosting ? "end" : "bye", payload: Self.dictionary(GuessHello(userId: myId)))
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                socket.close()
            }
        }
        channel = nil
        game?.cancel()
        game = nil
        loops.forEach { $0.cancel() }
        loops = []
        lastSeen = [:]
        current = nil
        session = nil
        thrown = []
        clip.stop()
        if musicWasOn {
            musicWasOn = false
            Player.shared.resume()
        }
    }

    /// the game's sound takes over from your music, which waits paused
    private func hush() {
        if ListenTogether.shared.isGuest { ListenTogether.shared.leave() }
        if DJ.shared.isOn { DJ.shared.stop() }
        if Player.shared.isPlaying {
            musicWasOn = true
            Player.shared.pause()
        }
        // the same sound setup your music uses, so the silent switch doesn't mute the clips
        Player.shared.applySessionMode()
    }

    /// you picked a song to play for real after the game
    func playForReal(_ song: GuessSong) {
        clip.stop()
        musicWasOn = false
        Player.shared.play(song.song)
        Toaster.shared.show("Playing \(song.title)", icon: "music.note")
    }

    // MARK: - what you do

    func pick(_ optionId: String) {
        guard let s = session, s.snap.phase == GuessPhase.playing, !s.snap.typed, !s.snap.answered.contains(s.myId) else { return }
        answer(GuessAnswer(userId: s.myId, name: myName, round: s.snap.round, optionId: optionId))
    }

    /// one a game: two wrong options go, and the answer is worth 60%
    func fifty() {
        guard let s = session, s.snap.phase == GuessPhase.playing, !s.snap.typed, !s.snap.answered.contains(s.myId),
              s.snap.cuts[s.myId] == nil, s.me?.fiftyUsed != true else { return }
        answer(GuessAnswer(userId: s.myId, name: myName, round: s.snap.round, fifty: true))
    }

    func type(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let s = session, s.snap.phase == GuessPhase.playing, s.snap.typed, !clean.isEmpty, !s.extra.solved.contains(s.myId) else { return }
        answer(GuessAnswer(userId: s.myId, name: myName, round: s.snap.round, text: String(clean.prefix(120))))
    }

    /// the host moves on from the answer early
    func next() { skipReveal = true }

    func throwEmoji(_ emoji: String) {
        guard session != nil, Date().timeIntervalSince(lastThrow) > 0.35 else { return }
        lastThrow = Date()
        land(emoji, from: "")
        channel?.send(event: "react", payload: Self.dictionary(GuessReaction(userId: myId, name: myName, emoji: emoji)))
    }

    private func land(_ emoji: String, from name: String) {
        let item = Thrown(emoji: emoji, name: name, x: Double.random(in: 0.12...0.88))
        thrown.append(item)
        if thrown.count > 24 { thrown.removeFirst() }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            self?.thrown.removeAll { $0.id == item.id }
        }
    }

    private func answer(_ a: GuessAnswer) {
        guard session != nil else { return }
        if session?.hosting == true {
            take(a)
            return
        }
        // a guest's pick shows straight away, before the host has answered
        if a.optionId != nil { session?.snap.answered.append(a.userId) }
        channel?.send(event: "answer", payload: Self.dictionary(a))
    }

    // MARK: - the host runs the game

    /// loads the songs, then plays the rounds; `onFail` says why it couldn't
    func start(_ setup: GuessSetup, onFail: @escaping (String) -> Void) {
        guard session?.hosting == true, session?.snap.phase == GuessPhase.lobby else { return }
        let artist = setup.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = artist.isEmpty ? setup.category.rawValue : artist
        tricky = setup.tricky
        hush()
        game?.cancel()
        game = Task { [weak self] in
            guard let self else { return }
            self.change { snap in
                snap.phase = GuessPhase.countdown
                snap.category = label
                snap.typed = setup.typed
                snap.round = 0
                snap.rounds = setup.rounds
                snap.clipMs = setup.clipSeconds * 1000
                snap.gameId = Int(Date().timeIntervalSince1970 * 1000)
                snap.players = snap.players.map { GuessPlayer(id: $0.id, name: $0.name) }
                snap.history = []
                Self.clearRound(&snap)
            }
            self.phase(lasts: 3)
            self.send()
            let songs = await Self.songs(for: setup.category, artist: artist)
            guard !Task.isCancelled else { return }
            guard songs.count >= 4 else {
                self.change { $0.phase = GuessPhase.lobby }
                self.send()
                onFail(artist.isEmpty ? "Not enough songs in \(label) yet" : "Couldn't find enough songs by \(label)")
                return
            }
            self.pool = songs
            let total = min(setup.rounds, songs.count)
            self.spare = Array(songs.dropFirst(total))
            var queue = Array(songs.prefix(total))
            for round in 1...total {
                guard !Task.isCancelled else { return }
                guard let song = await self.playable(from: &queue) else {
                    onFail("The songs aren't loading, check your connection")
                    break
                }
                if let after = queue.first { self.clip.warm(after.id) }
                await self.play(song, round: round, of: total)
            }
            guard !Task.isCancelled else { return }
            self.current = nil
            self.change { snap in
                Self.clearRound(&snap)
                snap.phase = snap.history.isEmpty ? GuessPhase.lobby : GuessPhase.done
            }
            self.phase(lasts: 0)
            self.send()
        }
    }

    /// back to the lobby with everyone who's still here
    func again() {
        guard session?.hosting == true else { return }
        game?.cancel()
        change { snap in
            Self.clearRound(&snap)
            snap.phase = GuessPhase.lobby
            snap.round = 0
        }
        phase(lasts: 0)
        send()
    }

    private static func clearRound(_ snap: inout GuessSnapshot) {
        snap.songId = nil
        snap.options = []
        snap.reveal = nil
        snap.answered = []
        snap.misses = [:]
        snap.hints = []
        snap.cuts = [:]
        snap.double = false
        snap.videoId = nil
    }

    /// the next song that really has a link to play; ones that don't are swapped for a spare
    private func playable(from queue: inout [GuessSong]) async -> GuessSong? {
        for _ in 0..<6 {
            guard let song = queue.isEmpty ? spare.popLast() : queue.removeFirst() else { return nil }
            if await clip.fetch(song.id) != nil { return song }
            if Task.isCancelled { return nil }
            AppLog.note("guess: a song wouldn't load, swapping it")
        }
        return nil
    }

    private func play(_ song: GuessSong, round: Int, of total: Int) async {
        current = song
        picks = [:]
        fifties = []
        solved = []
        roundOver = false
        skipReveal = false
        let options = choices(for: song)
        change { snap in
            Self.clearRound(&snap)
            snap.phase = GuessPhase.countdown
            snap.round = round
            snap.rounds = total
            snap.songId = song.id
            snap.clipStartMs = Self.clipStart(song.durationSec)
            snap.options = snap.typed ? [] : options
            // a longer game ends on a round that counts twice
            snap.double = total >= 5 && round == total
        }
        session?.extra = GuessExtra(round: round)
        phase(lasts: 3)
        send()
        let lookup = Task { [weak self] in
            guard let id = await YouTube.shared.musicVideo(for: song.song), !Task.isCancelled,
                  let self, self.current?.id == song.id, self.session?.snap.round == round else { return }
            self.change { $0.videoId = id }
            self.send()
        }
        try? await Task.sleep(for: .seconds(3))
        // a slow connection gets a few seconds more, so the clock never runs over silence
        for _ in 0..<50 where !clip.ready && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
        guard !Task.isCancelled else { return }

        let seconds = Double(session?.snap.clipMs ?? 20_000) / 1000
        let typed = session?.snap.typed == true
        startedAt = Date()
        change { $0.phase = GuessPhase.playing }
        phase(lasts: seconds)
        send()
        var clues = 0
        while !roundOver, !Task.isCancelled {
            let gone = Date().timeIntervalSince(startedAt)
            if gone >= seconds { break }
            // typing is harder than picking: who sings it, then the first letters, drop in as the clip runs
            if typed, clues == 0, gone > seconds * 0.4 {
                clues = 1
                change { $0.hints = ["By \(ArtistParse.leadArtist(song.artist))"] }
                send()
            } else if typed, clues == 1, gone > seconds * 0.7 {
                clues = 2
                change { $0.hints.append(GuessCheck.mask(song.title)) }
                send()
            }
            try? await Task.sleep(for: .milliseconds(60))
        }
        guard !Task.isCancelled else { return }

        settle(song)
        let hasVideo = session?.snap.videoId != nil
        if !hasVideo { lookup.cancel() }
        let stay = hasVideo ? 9.0 : 6.5
        phase(lasts: stay)
        send()
        let until = Date().addingTimeInterval(stay)
        while Date() < until, !skipReveal, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(80)) }
    }

    /// the round is over: points land, runs grow or end, and the answer goes out
    private func settle(_ song: GuessSong) {
        let first = solved.first
        let winners = Dictionary(solved.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let named = session?.extra.artist ?? []
        var gained: [String: Int] = [:]
        change { snap in
            for at in snap.players.indices {
                let id = snap.players[at].id
                if let win = winners[id] {
                    snap.players[at].streak += 1
                    snap.players[at].bestStreak = max(snap.players[at].bestStreak, snap.players[at].streak)
                    snap.players[at].wins += 1
                    snap.players[at].fastestMs = min(snap.players[at].fastestMs ?? .max, win.ms)
                    gained[id] = win.points
                } else {
                    snap.players[at].streak = 0
                    if named.contains(id) { gained[id] = Self.artistPoints * (snap.double ? 2 : 1) }
                }
                snap.players[at].score += gained[id] ?? 0
            }
            let winner = first.flatMap { win in snap.players.first { $0.id == win.id } }
            let reveal = GuessReveal(song: song, winnerId: winner?.id, winnerName: winner?.name, winnerMs: first?.ms, points: first?.points ?? 0,
                                     streak: winner?.streak ?? 0, videoId: snap.videoId, picks: self.picks, double: snap.double,
                                     fifty: first.map { self.fifties.contains($0.id) } ?? false)
            snap.reveal = reveal
            snap.history.append(GuessRound(song: song, winnerId: reveal.winnerId, winnerName: reveal.winnerName, winnerMs: reveal.winnerMs, points: reveal.points))
            snap.cuts = [:]
            snap.phase = GuessPhase.reveal
        }
        session?.extra.gained = gained
    }

    private func choices(for song: GuessSong) -> [GuessOption] {
        let title = GuessCheck.plain(song.title)
        let lead = ArtistParse.leadArtist(song.artist).lowercased()
        var others = pool.filter { $0.id != song.id && GuessCheck.plain($0.title) != title }.shuffled()
        if tricky {
            // the same artist's songs first: hearing who it is no longer gives the answer away
            let same = others.filter { ArtistParse.leadArtist($0.artist).lowercased() == lead }
            others = same + others.filter { ArtistParse.leadArtist($0.artist).lowercased() != lead }
        }
        return (Array(others.prefix(3)) + [song]).shuffled().map { GuessOption(id: $0.id, title: $0.title, artist: $0.artist) }
    }

    private func take(_ a: GuessAnswer) {
        guard let song = current, let s = session, s.hosting, s.snap.phase == GuessPhase.playing, a.round == s.snap.round, !roundOver else { return }
        lastSeen[a.userId] = Date()
        if !s.snap.players.contains(where: { $0.id == a.userId }) {
            change { $0.players.append(GuessPlayer(id: a.userId, name: a.name.isEmpty ? "Friend" : a.name)) }
        }
        if a.fifty {
            guard !s.snap.typed, !s.snap.answered.contains(a.userId), s.snap.cuts[a.userId] == nil,
                  s.snap.players.first(where: { $0.id == a.userId })?.fiftyUsed != true else { return }
            let gone = s.snap.options.filter { $0.id != song.id }.shuffled().prefix(2).map(\.id)
            fifties.insert(a.userId)
            change { snap in
                if let at = snap.players.firstIndex(where: { $0.id == a.userId }) { snap.players[at].fiftyUsed = true }
                snap.cuts[a.userId] = Array(gone)
            }
            send()
            return
        }
        guard !solved.contains(where: { $0.id == a.userId }) else { return }
        if s.snap.typed {
            let text = a.text ?? ""
            switch GuessCheck.judge(text, title: song.title, artist: song.artist) {
            case .right:
                score(a.userId)
            case .artist where !s.extra.artist.contains(a.userId):
                session?.extra.artist.append(a.userId)
            case .close:
                session?.extra.close[a.userId, default: 0] += 1
                change { $0.misses[a.userId, default: 0] += 1 }
            case .artist, .wrong:
                change { $0.misses[a.userId, default: 0] += 1 }
            }
        } else {
            guard !s.snap.answered.contains(a.userId), let option = a.optionId else { return }
            picks[a.userId] = option
            change { $0.answered.append(a.userId) }
            if option == song.id { score(a.userId) }
        }
        send()
        checkEveryoneDone()
    }

    private func score(_ id: String) {
        guard let s = session else { return }
        let ms = Int(Date().timeIntervalSince(startedAt) * 1000)
        let streak = (s.snap.players.first { $0.id == id }?.streak ?? 0) + 1
        var points = GuessCheck.points(ms: ms, clipMs: s.snap.clipMs, streak: streak)
        // first in the room gets a little extra
        if solved.isEmpty, s.snap.players.count > 1 { points += 100 }
        if fifties.contains(id) { points = points * 6 / 10 }
        if s.snap.double { points *= 2 }
        solved.append((id, ms, points / 10 * 10))
        // in typing mode the others see that you've got it, not what it is; picks don't say yet
        if s.snap.typed {
            session?.extra.solved.append(id)
            change { $0.answered.append(id) }
        }
    }

    /// everybody still here is done, so nobody has to sit out the clock
    private func checkEveryoneDone() {
        guard let s = session, s.snap.phase == GuessPhase.playing else { return }
        let here = s.snap.players.map(\.id).filter { $0 == s.myId || Date().timeIntervalSince(lastSeen[$0] ?? .distantPast) < 25 }
        if here.allSatisfy({ s.snap.answered.contains($0) }) { roundOver = true }
    }

    // MARK: - messages

    private func change(_ edit: (inout GuessSnapshot) -> Void) {
        guard var snap = session?.snap else { return }
        edit(&snap)
        session?.snap = snap
    }

    private func phase(lasts seconds: Double) { session?.phaseEnds = Date().addingTimeInterval(seconds) }

    /// the host's news to everyone: the whole game, and beside it what only iPhones know
    private func send() {
        guard session?.hosting == true else { return }
        change { $0.seq += 1 }
        session?.snap.leftMs = max(Int((session?.phaseEnds.timeIntervalSinceNow ?? 0) * 1000), 0)
        sync()
        guard let channel, let s = session else { return }
        channel.send(event: "extra", payload: Self.dictionary(s.extra))
        channel.send(event: "state", payload: Self.dictionary(s.snap))
    }

    private func heard(_ message: J) {
        guard message["event"].string == "broadcast" else { return }
        let inner = message["payload"]["payload"]
        let hosting = session?.hosting == true
        switch message["payload"]["event"].string {
        case "hello" where hosting:
            guard let hello = Self.decode(GuessHello.self, inner, or: { GuessHello(userId: $0["userId"].string ?? "", name: $0["name"].string ?? "") }),
                  !hello.userId.isEmpty else { return }
            lastSeen[hello.userId] = Date()
            if session?.snap.players.contains(where: { $0.id == hello.userId }) == false {
                change { $0.players.append(GuessPlayer(id: hello.userId, name: hello.name.isEmpty ? "Friend" : hello.name)) }
                Haptics.tap()
            }
            send()
        case "bye" where hosting:
            guard let id = inner["userId"].string else { return }
            lastSeen[id] = nil
            // someone leaving the lobby leaves the list too; once there are points they stay on the board
            if session?.snap.phase == GuessPhase.lobby { change { $0.players.removeAll { $0.id == id } } }
            send()
            checkEveryoneDone()
        case "answer" where hosting:
            if let a = Self.decode(GuessAnswer.self, inner) { take(a) }
        case "state" where !hosting:
            if let snap = Self.decode(GuessSnapshot.self, inner) { follow(snap) }
        case "extra" where !hosting:
            if let extra = Self.decode(GuessExtra.self, inner) { session?.extra = extra }
        case "end" where !hosting:
            session?.ended = true
            clip.stop()
        case "react":
            guard let emoji = inner["emoji"].string, emoji.count <= 4 else { return }
            land(emoji, from: inner["name"].string ?? "")
        default:
            break
        }
    }

    /// a guest takes over what the host says
    private func follow(_ snap: GuessSnapshot) {
        guard let now = session, !now.ended || now.snap.hostId.isEmpty else { return }
        // messages can overtake each other; an older one never rolls the screen back
        guard snap.seq > now.snap.seq || now.snap.hostId.isEmpty else { return }
        var fresh = snap
        // my own pick stays lit while the host's answer to it is on its way
        if now.snap.answered.contains(now.myId), snap.round == now.snap.round, snap.phase == GuessPhase.playing, !snap.answered.contains(now.myId) {
            fresh.answered.append(now.myId)
        }
        if now.snap.phase == GuessPhase.lobby, snap.phase == GuessPhase.countdown { hush() }
        session?.ended = false
        session?.snap = fresh
        // an Android host doesn't send the iPhone extras; last round's never hang over into this one
        if session?.extra.round != fresh.round { session?.extra = GuessExtra(round: fresh.round) }
        phase(lasts: Double(snap.leftMs) / 1000)
        sync()
    }

    /// the sound and your record follow the game, on every phone
    private func sync() {
        guard let s = session else { return }
        switch s.snap.phase {
        case GuessPhase.countdown:
            if let id = s.snap.songId { clip.load(id, from: Double(s.snap.clipStartMs) / 1000) }
        case GuessPhase.playing:
            if let id = s.snap.songId {
                clip.load(id, from: Double(s.snap.clipStartMs) / 1000)
                clip.play()
            }
        case GuessPhase.reveal:
            clip.play()
        case GuessPhase.done:
            clip.fadeOut()
            keep(s)
        default:
            clip.fadeOut()
        }
    }

    /// a finished game goes into your record once
    private func keep(_ s: Session) {
        guard s.snap.gameId != 0, s.snap.gameId != record.lastGame, let me = s.me else { return }
        let best = s.snap.players.map(\.score).max() ?? 0
        record.lastGame = s.snap.gameId
        record.games += 1
        record.rounds += s.snap.history.count
        record.right += me.wins
        record.bestScore = max(record.bestScore, me.score)
        record.bestStreak = max(record.bestStreak, me.bestStreak)
        if let ms = me.fastestMs { record.fastestMs = min(record.fastestMs ?? .max, ms) }
        if s.snap.players.count > 1, me.score > 0, me.score == best { record.wins += 1 }
        record.save()
    }

    /// sign-in tokens last an hour; the room gets a new one every ten minutes so a long evening never drops
    private func keepTokenFresh() async {
        guard Date().timeIntervalSince(tokenAt) > 600 else { return }
        tokenAt = Date()
        if let token = await Social.shared.freshToken() { channel?.update(token: token) }
    }

    private static func dictionary<T: Encodable>(_ value: T) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(value) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ json: J, or fallback: ((J) -> T)? = nil) -> T? {
        if let raw = json.raw, JSONSerialization.isValidJSONObject(raw),
           let data = try? JSONSerialization.data(withJSONObject: raw), let value = try? JSONDecoder().decode(type, from: data) {
            return value
        }
        return fallback?(json)
    }

    // MARK: - songs

    /// somewhere in the first half where the song has got going, never the quiet start
    private static func clipStart(_ duration: Int) -> Int {
        guard duration > 45 else { return 0 }
        return Int.random(in: Int(Double(duration) * 0.22)...Int(Double(duration) * 0.45)) * 1000
    }

    private static let heardKey = "rp.guess.heard"

    private static func songs(for category: GuessCategory, artist: String) async -> [GuessSong] {
        var found: [Song]
        if !artist.isEmpty {
            // their own page first: its songs are really theirs, and the ones people know
            var theirs: [Song] = []
            if let ref = await YouTube.shared.findArtist(named: artist), let page = try? await YouTube.shared.artist(ref.id) {
                if let all = page.allSongs { theirs = (try? await YouTube.shared.songs(of: all)) ?? [] }
                if theirs.count < 8 { theirs += page.topSongs }
            }
            if theirs.count < 8 {
                let more = (try? await YouTube.shared.search("\(artist) songs")) ?? []
                theirs += more.filter { $0.artist.localizedCaseInsensitiveContains(artist) }
            }
            found = theirs
        } else if category == .likes {
            found = Library.shared.liked
        } else if category == .mostPlayed {
            found = Library.shared.plays.values.sorted { $0.count > $1.count }.prefix(80).map(\.song)
        } else {
            let query = category.query ?? category.rawValue
            found = await YouTube.shared.featuredSongs(query)
            if found.count < 8 { found += (try? await YouTube.shared.search(query)) ?? [] }
        }
        // one of each title, so two versions of a song never sit side by side as different answers; no hour-long mixes
        var titles = Set<String>()
        let usable = found.filter { song in
            !MyFiles.isFile(song.id) && !song.title.isEmpty && song.duration < 900 && titles.insert(GuessCheck.plain(song.title)).inserted
        }
        // the ones from your last few games go to the back
        let heard = Set(UserDefaults.standard.stringArray(forKey: heardKey) ?? [])
        let shuffled = usable.shuffled()
        let order = shuffled.filter { !heard.contains($0.id) } + shuffled.filter { heard.contains($0.id) }
        let list = order.prefix(100).map { GuessSong(id: $0.id, title: $0.title, artist: $0.artist, artwork: $0.artwork, durationSec: $0.duration > 0 ? $0.duration : -1) }
        var remember = UserDefaults.standard.stringArray(forKey: heardKey) ?? []
        remember.insert(contentsOf: list.prefix(15).map(\.id), at: 0)
        UserDefaults.standard.set(Array(remember.prefix(60)), forKey: heardKey)
        return Array(list)
    }
}

// MARK: - judging a guess

enum GuessCheck {
    enum Verdict { case right, close, artist, wrong }

    /// a title boiled down for comparing: no (feat. …), no [Official Video], no accents or punctuation
    static func plain(_ title: String) -> String {
        var t = title.lowercased()
        t = t.replacingOccurrences(of: #"\(.*?\)|\[.*?\]"#, with: " ", options: .regularExpression)
        if let dash = t.range(of: " - ") { t = String(t[..<dash.lowerBound]) }
        t = t.replacingOccurrences(of: #"\b(feat|ft|featuring|prod)\b.*"#, with: " ", options: .regularExpression)
        t = t.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US")).replacingOccurrences(of: "&", with: " and ")
        t = t.replacingOccurrences(of: #"[^\p{L}\p{N} ]"#, with: " ", options: .regularExpression)
        return t.split(separator: " ").joined(separator: " ")
    }

    static func judge(_ guess: String, title: String, artist: String) -> Verdict {
        let g = bare(guess)
        let t = plain(title).isEmpty ? title.lowercased() : bare(title)
        guard !g.isEmpty else { return .wrong }
        let tight = t.replacingOccurrences(of: " ", with: "")
        if g == t || g.replacingOccurrences(of: " ", with: "") == tight { return .right }
        let allowed = t.count <= 4 ? 0 : t.count <= 8 ? 1 : t.count <= 14 ? 2 : 3
        let away = distance(g, t)
        if away <= allowed { return .right }
        // the title and the artist typed together count too: "blinding lights the weeknd"
        let lead = bare(ArtistParse.leadArtist(artist))
        if !lead.isEmpty, t.count >= 3, g == "\(t) \(lead)" || g == "\(lead) \(t)" { return .right }
        if !lead.isEmpty, g == lead || (lead.count > 4 && distance(g, lead) <= (lead.count > 8 ? 2 : 1)) { return .artist }
        // nearly: a typo or two too many, or a good part of the title
        if away <= allowed + 2, t.count > 4 { return .close }
        if g.count >= 4, t.contains(g), Double(g.count) >= Double(t.count) * 0.4 { return .close }
        return .wrong
    }

    private static func bare(_ text: String) -> String {
        let t = plain(text)
        return t.hasPrefix("the ") ? String(t.dropFirst(4)) : t
    }

    /// 1000 for an instant answer down to 500 at the buzzer, plus 100 for each one in a row after the first (up to 500)
    static func points(ms: Int, clipMs: Int, streak: Int) -> Int {
        let gone = min(max(Double(ms) / Double(max(clipMs, 1)), 0), 1)
        return Int(1000 * (1 - 0.5 * gone)) / 10 * 10 + min(max(100 * (streak - 1), 0), 500)
    }

    /// only each word's first letter: "Blinding Lights" → "B _ _ _ _ _ _ _   L _ _ _ _ _"
    static func mask(_ title: String) -> String {
        var clean = title.replacingOccurrences(of: #"\(.*?\)|\[.*?\]"#, with: "", options: .regularExpression)
        if let dash = clean.range(of: " - ") { clean = String(clean[..<dash.lowerBound]) }
        clean = clean.trimmingCharacters(in: .whitespaces)
        return (clean.isEmpty ? title : clean).split(separator: " ").map { word in
            word.enumerated().map { $0.offset == 0 || !($0.element.isLetter || $0.element.isNumber) ? String($0.element) : "_" }.joined(separator: " ")
        }.joined(separator: "   ")
    }

    private static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if abs(x.count - y.count) > 5 || x.isEmpty || y.isEmpty { return 99 }
        var before = Array(0...y.count)
        for i in 1...x.count {
            var row = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count {
                row[j] = min(row[j - 1] + 1, before[j] + 1, before[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            before = row
        }
        return before[y.count]
    }
}

// MARK: - the clip

/// The game's own little player: gets a clip ready during the countdown and starts it the moment the round does. Your
/// queue and your listening stats never hear about it.
@MainActor
final class GuessClip {
    private var player: AVPlayer?
    private var loading: Task<Void, Never>?
    private var fading: Task<Void, Never>?
    private var songId: String?
    private var wanted = false
    private var links: [String: (stream: Stream, at: Date)] = [:]
    private(set) var ready = false

    /// a song's link, kept for the few minutes it's needed; nil when it won't play
    func fetch(_ id: String) async -> Stream? {
        if let kept = links[id], Date().timeIntervalSince(kept.at) < 1200 { return kept.stream }
        guard let stream = try? await YouTube.shared.stream(for: id) else { return nil }
        links[id] = (stream, Date())
        return stream
    }

    /// the next round's link, asked for while this one is still on
    func warm(_ id: String) { Task { _ = await fetch(id) } }

    func load(_ id: String, from start: Double) {
        guard songId != id else { return }
        stop()
        songId = id
        loading = Task { [weak self] in
            guard let self, let stream = await self.fetch(id), !Task.isCancelled else { return }
            let item = AVPlayerItem(asset: AppProxy.asset(for: stream))
            let fresh = AVPlayer(playerItem: item)
            fresh.volume = 0
            self.player = fresh
            for _ in 0..<150 where item.status == .unknown {
                try? await Task.sleep(for: .milliseconds(80))
                if Task.isCancelled { return }
            }
            guard item.status == .readyToPlay else {
                AppLog.note("guess: a clip didn't start")
                return
            }
            _ = await fresh.seek(to: CMTime(seconds: start, preferredTimescale: 600))
            guard !Task.isCancelled else { return }
            self.ready = true
            if self.wanted { self.begin() }
        }
    }

    func play() {
        guard !wanted else { return }
        wanted = true
        if ready { begin() }
    }

    private func begin() {
        guard let player else { return }
        player.play()
        fading?.cancel()
        fading = Task {
            for step in 1...10 {
                player.volume = Float(step) / 10
                try? await Task.sleep(for: .milliseconds(40))
                if Task.isCancelled { return }
            }
        }
    }

    func fadeOut() {
        guard let old = player else { stop(); return }
        let from = old.volume
        stop(pausing: false)
        Task {
            for step in (0..<10).reversed() {
                old.volume = from * Float(step) / 10
                try? await Task.sleep(for: .milliseconds(50))
            }
            old.pause()
        }
    }

    func stop() { stop(pausing: true) }

    private func stop(pausing: Bool) {
        loading?.cancel()
        fading?.cancel()
        if pausing { player?.pause() }
        player = nil
        songId = nil
        wanted = false
        ready = false
        if links.count > 40 { links.removeAll() }
    }
}
