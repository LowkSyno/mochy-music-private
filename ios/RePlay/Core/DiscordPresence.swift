import Foundation
import Observation

/// Keeps your Discord status on the song that's playing: what goes up, when, and coming back after a lost connection.
/// Android's DiscordPresence, from Mochy Music by realidkroo.
@MainActor
@Observable
final class DiscordPresence {
    static let shared = DiscordPresence()
    private static let settingsKey = "rp.discord.settings"

    enum State { case off, idle, connecting, retrying, live }

    private(set) var state = State.off
    private(set) var settings: DiscordSettings

    private struct Sent {
        let activity: DiscordActivity
        let large: String?
        let small: String?
    }

    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var sleeper: Task<Void, Never>?
    @ObservationIgnored private var nudged = false

    @ObservationIgnored private var gateway: DiscordGateway?
    /// which connection is the current one, so an old one closing isn't news
    @ObservationIgnored private var gatewayNumber = 0
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var nextTry = Date.distantPast
    @ObservationIgnored private var renewedAt = Date.distantPast

    @ObservationIgnored private var last: Sent?
    @ObservationIgnored private var pace = DiscordPace()
    @ObservationIgnored private var pictureTry = Date.distantPast
    /// Discord's name for each web picture, so each is handed over once
    @ObservationIgnored private var assets: [String: String] = [:]
    @ObservationIgnored private var refused: Set<String> = []

    @ObservationIgnored private var songId: String?
    @ObservationIgnored private var pausedAt: Date?
    private var lines: [DiscordTrack.Line] = []
    @ObservationIgnored private var linesFor: String?

    private init() {
        settings = UserDefaults.standard.data(forKey: Self.settingsKey)
            .flatMap { try? JSONDecoder().decode(DiscordSettings.self, from: $0) } ?? DiscordSettings()
    }

    func change(_ edited: DiscordSettings) {
        guard settings != edited else { return }
        settings = edited
        UserDefaults.standard.set(try? JSONEncoder().encode(edited), forKey: Self.settingsKey)
        nudge()
    }

    private var active: Bool { DiscordLink.shared.signedIn && settings.enabled }

    /// Something changed: the song, a setting, a picture that got ready. Look again now.
    func nudge() {
        guard active || loop != nil else { return }
        nudged = true
        sleeper?.cancel()
        guard loop == nil else { return }
        loop = Task {
            while true {
                nudged = false
                let rest = await step()
                guard active else { break }
                await pause(rest)
            }
            await leave()
            loop = nil
            // switched on again while the last status was coming down
            if active { nudge() }
        }
    }

    func appCameForward() {
        guard active else { return }
        nextTry = .distantPast
        DiscordPictures.shared.tryAgain()
        nudge()
    }

    /// another canvas was picked for a song, or the still cover
    func canvasChanged(for song: String) {
        DiscordPictures.shared.tryAgain(song: song)
        nudge()
    }

    /// takes the status down and hangs up
    func leave() async {
        await hide()
        state = .off
    }

    private func pause(_ seconds: Double) async {
        if !nudged {
            let nap = Task { () -> Void in try? await Task.sleep(nanoseconds: UInt64(max(seconds, 0.05) * 1_000_000_000)) }
            sleeper = nap
            await nap.value
            sleeper = nil
        }
        // a new song changes several things in a row, and typing a line shouldn't send a status per letter
        if nudged { try? await Task.sleep(nanoseconds: 400_000_000) }
    }

    // MARK: the song

    /// what's playing, as the status needs it; the page's preview reads this too
    func track() -> DiscordTrack? {
        let player = Player.shared
        guard let song = player.current else { return nil }
        let file = MyFiles.isFile(song.id)
        return DiscordTrack(
            id: song.id, title: song.title, artist: song.artist, album: song.album, quality: player.quality,
            artwork: song.artworkLarge?.absoluteString, onYouTube: !file,
            seconds: player.duration > 0 ? player.duration : Double(song.duration),
            position: player.exactPosition, speed: player.currentSpeed,
            // loading the next song isn't a pause
            playing: player.isPlaying || player.isLoading,
            lines: linesFor == song.id ? lines : [])
    }

    private func loadLines() {
        guard settings.usesLyrics, let song = Player.shared.current, !Player.shared.isPodcast, linesFor != song.id else { return }
        linesFor = song.id
        lines = []
        Task {
            let found = await Lyrics.shared.lines(for: song)
            guard linesFor == song.id else { return }
            lines = found.compactMap { line in line.time.map { DiscordTrack.Line(time: $0, text: line.text) } }
            if !lines.isEmpty { nudge() }
        }
    }

    // MARK: one look

    /// does what's needed right now and says how long to rest
    private func step() async -> Double {
        guard active else { return 0 }
        guard let track = track() else {
            await hide()
            state = .idle
            return 3600
        }
        if songId != track.id {
            songId = track.id
            DiscordPictures.shared.newSong()
        }
        loadLines()
        if track.playing {
            pausedAt = nil
            await send()
            let wait = follows(track) ? track.nextLyric(ahead: DiscordActivity.lead, most: settings.refresh) : settings.refresh
            return gateway == nil ? max(nextTry.timeIntervalSinceNow, wait) : wait
        }
        // a paused song stays up for a while, frozen, and then comes down so your profile doesn't claim it forever
        let since = pausedAt ?? Date()
        pausedAt = since
        let left = 600 - Date().timeIntervalSince(since)
        guard !settings.clearOnPause, left > 0 else {
            await hide()
            state = .idle
            return 3600
        }
        await send()
        return gateway == nil ? min(left, max(nextTry.timeIntervalSinceNow, 3)) : left
    }

    private func follows(_ track: DiscordTrack) -> Bool { settings.usesLyrics && track.playing && !track.lines.isEmpty }

    private func send() async {
        guard let before = track() else { return }
        let first = DiscordActivity.build(before, settings, now: Date())
        guard worth(first) else { return }
        let changed = !first.looksLike(last?.activity)
        let lyrics = follows(before)
        let wait = pace.wait(refresh: settings.refresh, lyrics: lyrics, now: Date())
        if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
        guard let gateway = await connect(), let token = await DiscordLink.shared.token() else { return }
        if lyrics, let now = track() {
            let hold = DiscordPace.hold(untilNext: now.nextLyric(ahead: DiscordActivity.lead, most: 3600))
            if hold > 0 { try? await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000)) }
        }
        // worked out again after the wait, or the words would be from before it
        guard active, let track = track() else { return }
        let activity = DiscordActivity.build(track, settings, now: Date())
        if changed, activity.looksLike(last?.activity) { return }
        let (large, small) = await names(activity, token: token)
        guard active, let body = try? JSONSerialization.data(withJSONObject: activity.json(app: DiscordWeb.app, large: large, small: small)),
              await gateway.show(body) else { return }
        last = Sent(activity: activity, large: large, small: small)
        pace.sentOne(Date())
        state = .live
    }

    /// The same status again isn't worth a message, unless a picture is ready now that wasn't last time, or one Discord
    /// couldn't take gets another try every fifteen seconds.
    private func worth(_ activity: DiscordActivity) -> Bool {
        guard let last, activity.looksLike(last.activity) else { return true }
        if better(activity.large, than: last.large) || better(activity.small, than: last.small) { return true }
        let missing = last.large == nil || (activity.small != nil && last.small == nil)
        guard missing, Date().timeIntervalSince(pictureTry) > 15 else { return false }
        pictureTry = Date()
        // the no may have been a hiccup on Discord's side
        refused = []
        return true
    }

    private func better(_ picture: DiscordPicture?, than sent: String?) -> Bool {
        switch picture {
        case .canvas, .spinning, .custom, .local: break
        default: return false
        }
        guard let best = DiscordPictures.shared.candidates(picture).first(where: { !refused.contains($0) }) else { return false }
        return name(best) != sent
    }

    // MARK: pictures

    /// a picture sent to Discord itself already goes by Discord's name
    private func name(_ link: String) -> String? { link.hasPrefix("mp:") ? link : assets[link] }

    private func names(_ activity: DiscordActivity, token: String) async -> (String?, String?) {
        let large = await firstTaken(DiscordPictures.shared.candidates(activity.large), token: token)
        let small = await firstTaken(DiscordPictures.shared.candidates(activity.small), token: token)
        return (large, small)
    }

    /// one address at a time, best first: asked for together, one bad picture took the cover down with it
    private func firstTaken(_ links: [String], token: String) async -> String? {
        for link in links {
            if let known = name(link) { return known }
            if refused.contains(link) { continue }
            guard await Self.exists(link) else {
                refused.insert(link)
                continue
            }
            await register([link], token: token)
            if let known = name(link) { return known }
        }
        return nil
    }

    /// whether a picture is really there; only a clear "no" counts, a bad connection doesn't
    private static func exists(_ link: String) async -> Bool {
        guard let url = URL(string: link) else { return false }
        var ask = URLRequest(url: url, timeoutInterval: 8)
        ask.httpMethod = "HEAD"
        guard let reply = try? await DiscordWeb.session.data(for: ask).1 as? HTTPURLResponse else { return true }
        return reply.statusCode != 404 && reply.statusCode != 410
    }

    private func register(_ links: [String], token: String) async {
        let path = "/applications/\(DiscordWeb.app)/external-assets"
        var reply = try? await DiscordWeb.json(path, token: token, ["urls": links])
        if reply?.code == 401, let fresh = await DiscordLink.shared.renew(token) {
            reply = try? await DiscordWeb.json(path, token: fresh, ["urls": links])
        }
        guard let reply, reply.ok, let found = DiscordAnswers.registered(reply.data, count: links.count) else {
            if let reply {
                AppLog.note("discord: picture turned down, HTTP \(reply.code)")
                // told no for good, unlike "too fast" or "Discord is down"
                if [400, 404, 422].contains(reply.code) { refused.formUnion(links) }
            }
            return
        }
        if assets.count > 400 { assets = [:] }
        for (link, asset) in zip(links, found) {
            if let asset { assets[link] = asset } else { refused.insert(link) }
        }
    }

    // MARK: the connection

    private static let waits: [Double] = [2, 5, 15, 30, 60]

    /// a ready connection, made when there's none; nil while Discord can't be reached
    private func connect() async -> DiscordGateway? {
        if let gateway, await gateway.ready, await !gateway.closed { return gateway }
        guard Date() >= nextTry else { return nil }
        guard !NetworkNow.offline else {
            state = .retrying
            nextTry = Date().addingTimeInterval(15)
            return nil
        }
        guard let token = await DiscordLink.shared.token() else { return nil }
        state = failures == 0 ? .connecting : .retrying
        gatewayNumber += 1
        let number = gatewayNumber
        let fresh = DiscordGateway(token: token, session: DiscordWeb.session) { code in
            Task { @MainActor in await DiscordPresence.shared.closed(number, code: code, token: token) }
        }
        gateway = fresh
        guard await fresh.connect() else { return nil }
        // switched off or signed out while it was connecting
        guard active, gatewayNumber == number else {
            await fresh.close()
            return nil
        }
        failures = 0
        return fresh
    }

    private func closed(_ number: Int, code: Int, token: String) async {
        // one we hung up on ourselves isn't news
        guard gatewayNumber == number, gateway != nil else { return }
        gateway = nil
        last = nil
        failures += 1
        nextTry = Date().addingTimeInterval(Self.waits[min(failures, Self.waits.count) - 1])
        AppLog.note("discord: connection closed with \(code)")
        if active { state = .retrying }
        // iOS doesn't always pass Discord's own number on, so a few closed doors in a row get a new key too
        let stuck = failures >= 3 && !NetworkNow.offline
        if code == DiscordGateway.keyRefused || stuck, Date().timeIntervalSince(renewedAt) > 600 {
            renewedAt = Date()
            _ = await DiscordLink.shared.renew(token)
        }
        nudge()
    }

    private func hide() async {
        last = nil
        guard let old = gateway else { return }
        gateway = nil
        gatewayNumber += 1
        // clear first: hanging up alone can leave the old song up for a minute
        _ = await old.show(nil)
        await old.close()
    }
}
