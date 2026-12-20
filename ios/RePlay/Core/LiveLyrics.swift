import ActivityKit
import Foundation
import UIKit

/// The live card on the Lock Screen and in the Dynamic Island: the lyric being sung right now,
/// the song, a moving progress bar and play/pause/skip buttons, all in the cover's colours.
/// The widget extension (ios/Widgets) draws it; this keeps it up to date while music plays.
@MainActor
final class LiveLyrics {
    static let shared = LiveLyrics()
    static let settingKey = "rp.liveLyrics"

    /// off until you turn it on: it's a second card under the iPhone's own music player, which some find doubled up
    static var isOn: Bool {
        UserDefaults.standard.object(forKey: settingKey) as? Bool ?? false
    }

    private var activity: Activity<NowPlayingAttributes>?
    private var songId: String?
    /// only lines with a time; plain lyrics can't follow the song
    private var lines: [LyricLine] = []
    private var palette = Covers.Palette.plain
    private var art: Data?
    /// which song the colours and little cover above belong to
    private var coverFor: String?
    private var sent: NowPlayingAttributes.ContentState?
    private var lyricsTask: Task<Void, Never>?
    /// the newest state waiting to go out, and whether one is on its way to the card right now
    private var pending: ActivityContent<NowPlayingAttributes.ContentState>?
    private var pushing = false
    private var lastTry = Date.distantPast
    private var snapshot: Snapshot?
    /// what the DJ is saying right now; it takes the lyric's place on the card while it talks
    private var djLine: String?

    struct Snapshot {
        var song: Song
        var position: Double
        var duration: Double
        var isPlaying: Bool
    }

    private init() {
        // a card left over from the last time the app ran shows an old song: clear it away
        for old in Activity<NowPlayingAttributes>.activities {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
        _ = NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            // the app is closing: take the card down with it (waits up to a second for that to go through)
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                for card in Activity<NowPlayingAttributes>.activities {
                    await card.end(nil, dismissalPolicy: .immediate)
                }
                done.signal()
            }
            _ = done.wait(timeout: .now() + 1)
        }
    }

    // MARK: - fed by the player

    /// the player calls this whenever something changes, and twice a second while it plays
    func update(song: Song?, position: Double, duration: Double, isPlaying: Bool) {
        guard let song else {
            snapshot = nil
            stop()
            return
        }
        snapshot = Snapshot(song: song, position: position, duration: duration, isPlaying: isPlaying)
        guard Self.isOn else { return }
        if song.id != songId { songChanged(song) }
        send()
    }

    /// the player found the cover for a song
    func cover(_ image: UIImage, for id: String) {
        coverFor = id
        palette = Covers.palette(of: image)
        art = Covers.tinyJPEG(image)
        send()
    }

    /// the app came to the front: a card can only be started from there
    func appCameForward() {
        lastTry = .distantPast
        send()
    }

    /// something on the card changed outside the player, like the heart
    func refresh() {
        send()
    }

    /// the DJ started (or stopped, with nil) talking
    func djSays(_ text: String?) {
        djLine = text.map { String($0.prefix(130)) }
        send()
    }

    /// the switch in Settings changed
    func settingChanged() {
        if Self.isOn {
            if let snapshot { update(song: snapshot.song, position: snapshot.position, duration: snapshot.duration, isPlaying: snapshot.isPlaying) }
        } else {
            stop()
        }
    }

    // MARK: - inside

    private func songChanged(_ song: Song) {
        songId = song.id
        lines = []
        if coverFor != song.id {
            art = nil
            palette = .plain
        }
        lyricsTask?.cancel()
        lyricsTask = Task { [weak self] in
            let found = await Lyrics.shared.lines(for: song)
            guard !Task.isCancelled, let self, self.songId == song.id else { return }
            self.lines = found.filter { $0.time != nil }
            self.send()
        }
    }

    private func state() -> NowPlayingAttributes.ContentState? {
        guard let now = snapshot else { return nil }
        var line = "", next = ""
        if !lines.isEmpty {
            // a quarter second early, so the words show up as they're sung and not after
            let at = lines.lastIndex { ($0.time ?? 0) <= now.position + 0.25 }
            if let at {
                line = lines[at].text.isEmpty ? "♪" : lines[at].text
                next = lines[safe: at + 1]?.text ?? ""
            } else {
                line = "♪"
                next = lines[0].text
            }
        }
        if let djLine {
            line = "🎙 \(djLine)"
            next = ""
        }
        return NowPlayingAttributes.ContentState(
            title: String(now.song.title.prefix(80)),
            artist: String(now.song.artist.prefix(60)),
            line: String(line.prefix(140)),
            nextLine: String(next.prefix(90)),
            isPlaying: now.isPlaying,
            startedAt: Date().addingTimeInterval(-now.position),
            position: now.position,
            duration: max(now.duration, 1),
            tint: palette.tint,
            tintDeep: palette.deep,
            glow: palette.glow,
            art: art,
            nextUp: Player.shared.upNext.first.map { String("\($0.title) · \($0.artist)".prefix(70)) },
            liked: Library.shared.isLiked(now.song)
        )
    }

    /// sends the card a new state, but only when something you'd see has changed
    private func send() {
        guard Self.isOn, var state = state() else { return }
        if let sent, Self.looksTheSame(sent, state) { return }
        // the whole update has to fit in 4 KB; drop the little cover before going over
        if let size = try? JSONEncoder().encode(state).count, size > 3800 { state.art = nil }
        let content = ActivityContent(state: state, staleDate: state.isPlaying ? nil : Date().addingTimeInterval(15 * 60))

        if let activity, activity.activityState == .active {
            sent = state
            pending = content
            push(to: activity)
            return
        }
        activity = nil
        // a new card needs the app on screen, the user's OK in Settings, and a playing song
        guard state.isPlaying,
              UIApplication.shared.applicationState == .active,
              Date().timeIntervalSince(lastTry) > 30,
              ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        lastTry = Date()
        do {
            activity = try Activity.request(attributes: NowPlayingAttributes(), content: content, pushType: nil)
            sent = state
        } catch {
            AppLog.note("live lyrics card refused: \(error.localizedDescription)")
        }
    }

    /// one update at a time, and only ever the newest: lines that came and went while one was going through are
    /// skipped, so a slow update can't leave the card queued up behind old lines
    private func push(to card: Activity<NowPlayingAttributes>) {
        guard !pushing, let next = pending else { return }
        pending = nil
        pushing = true
        let began = Date()
        Task { [weak self] in
            await card.update(next)
            guard let self else { return }
            let took = Date().timeIntervalSince(began)
            if took > 2 { AppLog.note("live lyrics card took \(Int(took))s to take an update") }
            self.pushing = false
            if let current = self.activity, current.id == card.id { self.push(to: current) }
        }
    }

    private func stop() {
        sent = nil
        pending = nil
        lyricsTask?.cancel()
        songId = nil
        guard let card = activity else { return }
        activity = nil
        Task { await card.end(nil, dismissalPolicy: .immediate) }
    }

    /// the moving bar runs by itself, so only a jump of more than a second and a half needs an update
    private static func looksTheSame(_ a: NowPlayingAttributes.ContentState, _ b: NowPlayingAttributes.ContentState) -> Bool {
        guard a.title == b.title, a.artist == b.artist, a.line == b.line, a.nextLine == b.nextLine,
              a.isPlaying == b.isPlaying, a.duration == b.duration, a.tint == b.tint, a.art == b.art,
              a.nextUp == b.nextUp, a.liked == b.liked else { return false }
        if a.isPlaying {
            return abs(a.startedAt.timeIntervalSince(b.startedAt)) < 1.5
        }
        return abs(a.position - b.position) < 1
    }
}
