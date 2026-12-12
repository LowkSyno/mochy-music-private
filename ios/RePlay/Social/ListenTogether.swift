import Foundation
import Observation

/// What the host is playing, sent to the room. The field names match the Android app's, so iPhones and
/// Android phones can be in the same room.
struct JamState: Codable, Equatable {
    var songId: String
    var title: String
    var artist: String
    var artwork: String?
    var durationSec: Int = -1
    var positionMs: Int64
    var playing: Bool
    /// the host's clock when this was sent, so a guest can work out where the song is by now
    var sentAt: Int64
    var hostName: String = ""

    init(songId: String, title: String, artist: String, artwork: String?, durationSec: Int, positionMs: Int64, playing: Bool, sentAt: Int64, hostName: String) {
        self.songId = songId
        self.title = title
        self.artist = artist
        self.artwork = artwork
        self.durationSec = durationSec
        self.positionMs = positionMs
        self.playing = playing
        self.sentAt = sentAt
        self.hostName = hostName
    }

    // the Android app may leave out fields that are at their default
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        songId = try c.decode(String.self, forKey: .songId)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        artist = (try? c.decodeIfPresent(String.self, forKey: .artist)) ?? ""
        artwork = try? c.decodeIfPresent(String.self, forKey: .artwork)
        durationSec = (try? c.decodeIfPresent(Int.self, forKey: .durationSec)) ?? -1
        positionMs = (try? c.decodeIfPresent(Int64.self, forKey: .positionMs)) ?? 0
        playing = (try? c.decodeIfPresent(Bool.self, forKey: .playing)) ?? true
        sentAt = (try? c.decodeIfPresent(Int64.self, forKey: .sentAt)) ?? Int64(Date().timeIntervalSince1970 * 1000)
        hostName = (try? c.decodeIfPresent(String.self, forKey: .hostName)) ?? ""
    }
}

/// a guest saying it's here, so the host answers right away and can count who's listening
struct JamHello: Codable {
    var userId: String
    var name: String = ""
}

/// Listen together: one phone hosts a room, everyone who joins with its code hears the same song at the
/// same moment. The host sends what's playing and where it is; guests follow and jump back in line
/// whenever they drift more than a moment apart. Same rooms as the Android app.
@MainActor
@Observable
final class ListenTogether {
    static let shared = ListenTogether()

    struct Session: Equatable {
        var code: String
        var hosting: Bool
        var hostName = ""
        var listeners = 0
        var nowPlaying: JamState?
    }

    private(set) var session: Session?
    private(set) var busy = false

    var hostingCode: String? { session?.hosting == true ? session?.code : nil }
    var isGuest: Bool { session?.hosting == false }

    @ObservationIgnored private var channel: Realtime?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var guestsSeen: [String: Date] = [:]
    @ObservationIgnored private var lastSent: Date = .distantPast
    @ObservationIgnored private var pendingSend: Task<Void, Never>?
    @ObservationIgnored private var tokenAt = Date()

    /// a guest more than this far off jumps to the host's spot
    private let drift: Double = 1.5
    private static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    private var myName: String { Social.shared.me?.name ?? "" }

    // MARK: - hosting

    /// starts a room with you as the host; returns the code to share, or nil when it couldn't
    @discardableResult
    func host() async -> String? {
        guard !busy else { return nil }
        busy = true
        defer { busy = false }
        leave(quietly: true)
        let code = String((0..<6).map { _ in Self.letters.randomElement() ?? "A" })
        guard let socket = await Social.shared.openRoom("jam-\(code)", onMessage: { [weak self] message in
            self?.heard(message)
        }) else {
            Toaster.shared.show("Couldn't start a room", detail: "Friends isn't connected yet", icon: "person.2.slash")
            return nil
        }
        channel = socket
        tokenAt = Date()
        session = Session(code: code, hosting: true, hostName: myName)
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.countGuests()
                self.sendState()
                await self.keepTokenFresh()
            }
        }
        sendState()
        Social.shared.republish()
        Haptics.success()
        return code
    }

    /// the player changed song, play/pause or position; the host tells the room (at most every 0.3 s)
    func playerChanged() {
        guard session?.hosting == true else { return }
        pendingSend?.cancel()
        let wait = max(0, 0.3 - Date().timeIntervalSince(lastSent))
        pendingSend = Task { [weak self] in
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
            guard !Task.isCancelled else { return }
            self?.sendState()
        }
    }

    private func sendState() {
        guard let channel, session?.hosting == true, let song = Player.shared.current else { return }
        let player = Player.shared
        let state = JamState(
            songId: song.id,
            title: song.title,
            artist: song.artist,
            artwork: song.artworkSmall?.absoluteString,
            durationSec: song.duration > 0 ? song.duration : Int(player.duration),
            positionMs: Int64(player.position * 1000),
            playing: player.isPlaying,
            sentAt: Self.now(),
            hostName: myName
        )
        session?.nowPlaying = state
        lastSent = Date()
        if let payload = Self.dictionary(state) {
            channel.send(event: "state", payload: payload)
        }
    }

    private func countGuests() {
        let now = Date()
        guestsSeen = guestsSeen.filter { now.timeIntervalSince($0.value) < 50 }
        session?.listeners = guestsSeen.count
    }

    // MARK: - joining

    /// joins someone's room by its code (or a replay://jam/CODE link); nil when it worked, else what went wrong
    @discardableResult
    func join(_ input: String) async -> String? {
        guard !busy else { return nil }
        let code = (input.split(separator: "/").last.map(String.init) ?? input)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard code.count >= 4 else { return "That code looks off" }
        guard let me = Social.shared.me?.id else { return "Friends isn't connected yet" }
        busy = true
        defer { busy = false }
        if DJ.shared.isOn { DJ.shared.stop() }
        leave(quietly: true)
        guard let socket = await Social.shared.openRoom("jam-\(code)", onMessage: { [weak self] message in
            self?.heard(message)
        }) else {
            return "Friends isn't connected yet"
        }
        channel = socket
        tokenAt = Date()
        session = Session(code: code, hosting: false)
        let hello = Self.dictionary(JamHello(userId: me, name: myName)) ?? [:]
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.channel?.send(event: "hello", payload: hello)
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                await self?.keepTokenFresh()
            }
        }
        Haptics.success()
        Toaster.shared.show("Joined room \(code)", detail: "You'll hear what the host plays", emoji: "🎧")
        return nil
    }

    /// leaves the room; a host closing it sends everyone home
    func leave(quietly: Bool = false) {
        guard let socket = channel else {
            session = nil
            return
        }
        let wasHosting = session?.hosting == true
        if wasHosting, let me = Social.shared.me?.id, let bye = Self.dictionary(JamHello(userId: me)) {
            socket.send(event: "bye", payload: bye)
        }
        channel = nil
        loop?.cancel()
        loop = nil
        pendingSend?.cancel()
        guestsSeen = [:]
        session = nil
        // a moment for the goodbye to go out before the line is closed
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            socket.close()
        }
        if wasHosting { Social.shared.republish() }
        if !quietly { Toaster.shared.show(wasHosting ? "Room ended" : "Left the room", icon: "person.2.fill") }
    }

    // MARK: - messages

    private func heard(_ message: J) {
        guard message["event"].string == "broadcast" else { return }
        let body = message["payload"]
        let inner = body["payload"]
        switch body["event"].string {
        case "hello":
            guard session?.hosting == true, let id = inner["userId"].string else { return }
            let isNew = guestsSeen[id] == nil
            guestsSeen[id] = Date()
            countGuests()
            sendState()
            if isNew {
                let name = inner["name"].string ?? ""
                Toaster.shared.show(name.isEmpty ? "Someone joined your room" : "\(name) joined your room", emoji: "👋")
            }
        case "state":
            guard session?.hosting == false, let state = Self.decode(JamState.self, inner) else { return }
            follow(state)
        case "bye":
            guard session?.hosting == false else { return }
            leave(quietly: true)
            Toaster.shared.show("The host ended the room", icon: "person.2.fill")
        default:
            break
        }
    }

    /// a guest lines its player up with what the host just said
    private func follow(_ state: JamState) {
        session?.hostName = state.hostName
        session?.nowPlaying = state
        let player = Player.shared
        let late = state.playing ? Double(min(max(Self.now() - state.sentAt, 0), 10_000)) / 1000 : 0
        let target = Double(state.positionMs) / 1000 + late
        guard player.current?.id == state.songId else {
            let song = Song(id: state.songId, title: state.title, artist: state.artist, artwork: state.artwork,
                            duration: max(state.durationSec, 0))
            // just that song: the host decides what comes next
            player.play(song, in: [song])
            // it's still loading; the host's next message (a few seconds away) lines up the spot
            return
        }
        if !player.isLoading, abs(player.position - target) > drift {
            player.seek(to: target)
        }
        if state.playing != player.isPlaying {
            if state.playing { player.resume() } else { player.pause() }
        }
    }

    /// sign-in tokens last an hour; the room gets a new one every ten minutes so it never drops
    private func keepTokenFresh() async {
        guard Date().timeIntervalSince(tokenAt) > 600 else { return }
        tokenAt = Date()
        if let token = await Social.shared.freshToken() { channel?.update(token: token) }
    }

    // MARK: - helpers

    private static func now() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    private static func dictionary<T: Encodable>(_ value: T) -> [String: Any]? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ json: J) -> T? {
        guard let raw = json.raw, JSONSerialization.isValidJSONObject(raw),
              let data = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
