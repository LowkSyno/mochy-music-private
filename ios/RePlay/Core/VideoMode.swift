import AVFoundation
import Foundation
import Observation
import UIKit
import VideoToolbox

/// The song and its music video as one, the way Mochy plays them on Android: once the video is ready it fills the
/// cover's spot in the full player, without its own sound and kept in step with the song. The song itself keeps
/// playing exactly as before, so the Lock Screen, the queue and background listening carry on as normal; the picture
/// only runs while the full player is open on screen. Settings can turn it off, and "Wrong video?" picks another.
///
/// Keeping in step works like Android's: VideoSync listens to both and finds where the song sits in the video (an
/// intro, a skit, a cut verse), then the picture is nudged a touch faster or slower to stay on the beat, with a jump
/// only when it's well off. Black bars baked into a video's frames are found as it plays and zoomed past.
@MainActor @Observable
final class VideoMode {
    static let shared = VideoMode()
    /// a new key, so everyone starts with videos on now that there's no Song/Video switch
    static let onKey = "rp.playerVideos"
    static let picksKey = "rp.videoPicks"
    static let qualityKey = "rp.videoQuality"
    private static let noneMark = "none"

    /// the video that goes with a song: Re:Play's own find, one you picked yourself, or none at all
    enum Choice: Equatable {
        case auto
        case noVideo
        case video(String)
    }

    /// the video's picture size, picked in the player's menu; Auto fits the connection by itself
    enum Quality: Int, CaseIterable, Identifiable {
        case auto = 0, p2160 = 2160, p1440 = 1440, p1080 = 1080, p720 = 720, p480 = 480, p360 = 360, p240 = 240, p144 = 144

        var id: Int { rawValue }
        var label: String {
            switch self {
            case .auto: return "Auto"
            case .p2160: return "4K"
            default: return "\(rawValue)p"
            }
        }
    }

    enum Look: Equatable {
        /// videos are off in Settings
        case off
        /// asking YouTube which video goes with the song
        case looking
        /// the video is found and getting ready
        case loading
        case playing
        /// the song has no music video
        case missing
        case failed
    }

    /// on unless it's turned off in Settings
    private(set) var isOn = UserDefaults.standard.object(forKey: VideoMode.onKey) as? Bool ?? true
    /// stays where you leave it, from song to song
    private(set) var quality = Quality(rawValue: UserDefaults.standard.integer(forKey: VideoMode.qualityKey)) ?? .auto
    private(set) var look: Look = .off
    /// the picture sizes this video comes in that this iPhone can play, biggest first; empty until they're known
    private(set) var sizes: [Int] = []
    /// the size playing when one was picked by hand: the pick itself, or the next one down when the video doesn't
    /// come that big (or comes that big only in a kind of video the iPhone can't play); nil on Auto
    private(set) var pickedTier: Int?
    /// the size of the picture actually coming in right now, read off the video itself
    private(set) var playingSize: Int?

    /// black bars baked into the video's frames, as a share of its width and height on each side, and the picture's own
    /// size: the screens showing the video zoom past the bars
    struct Crop: Equatable {
        var insetX = 0.0
        var insetY = 0.0
        var size = CGSize.zero
    }

    static let cropChanged = Notification.Name("rp.videoCropChanged")
    @ObservationIgnored private(set) var crop = Crop()
    /// videos you picked yourself, kept for good: song id → video id, or "none" for no video
    private var picks: [String: String] = UserDefaults.standard.dictionary(forKey: VideoMode.picksKey) as? [String: String] ?? [:]

    /// the player the picture comes from; it never makes a sound, the song does that
    @ObservationIgnored let player: AVPlayer = {
        let player = AVPlayer()
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        return player
    }()

    @ObservationIgnored private var songId: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var statusWatch: NSKeyValueObservation?
    /// the video's own HLS link, to fall back on when the size picked by hand won't play
    @ObservationIgnored private var fullStream: Stream?
    @ObservationIgnored private var playingPicked = false
    /// every picture size in the video's HLS link, and the one picked out of it by hand
    @ObservationIgnored private var variants: [YouTube.VideoVariant] = []
    @ObservationIgnored private var pickedVariant: YouTube.VideoVariant?
    /// song id → the video that goes with it, so going back to a song doesn't ask again
    @ObservationIgnored private var found: [String: String] = [:]
    @ObservationIgnored private var noVideo: Set<String> = []
    @ObservationIgnored private var lastSeek = Date.distantPast
    /// how many screens show the video right now; with none it rests
    @ObservationIgnored private var showing = 0
    /// where the song sits in its video, once both have been listened to; until then they run side by side
    @ObservationIgnored private var map: SongVideoMap?
    @ObservationIgnored private var mapTask: Task<Void, Never>?
    /// a small copy of each new frame, for finding black bars
    @ObservationIgnored private var output: AVPlayerItemVideoOutput?
    @ObservationIgnored private var sizeWatch: NSKeyValueObservation?
    @ObservationIgnored private var topBottom = LetterboxStabilizer()
    @ObservationIgnored private var leftRight = LetterboxStabilizer()
    /// four times a second while the video shows: keeping in step and looking for bars
    @ObservationIgnored private var loop: Task<Void, Never>?
    /// the picture's speed: a touch off 1 while it catches up with the song
    @ObservationIgnored private var speed: Float = 1
    @ObservationIgnored private var seekStartedAt: Date?
    /// how long a jump takes to load on this connection, so the next one aims that far ahead
    @ObservationIgnored private var seekLatency = 0.6

    private init() {}

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        UserDefaults.standard.set(on, forKey: VideoMode.onKey)
        if on {
            followPlayer()
        } else {
            stop()
        }
    }

    func setQuality(_ new: Quality) {
        guard new != quality else { return }
        quality = new
        UserDefaults.standard.set(new.rawValue, forKey: VideoMode.qualityKey)
        // the video on screen switches over now and picks up where the song is
        guard songId != nil, look != .off else { return }
        if let full = fullStream, !variants.isEmpty {
            if new != .auto, let pick = variant(for: new.rawValue) {
                // already the size on screen (a bigger pick that stepped down to it): nothing to reload
                if pick != pickedVariant { play(pick) }
            } else {
                attach(full)
            }
            return
        }
        songId = nil
        followPlayer()
    }

    /// what the quality menu offers: Auto and the sizes this video comes in, or every size until they're known
    var qualityChoices: [Quality] {
        let known = sizes.compactMap { Quality(rawValue: $0) }
        return known.isEmpty ? Quality.allCases : [.auto] + known
    }

    /// the menu's tick: Auto, or the size really playing, so a 4K pick on a video that tops out at 1080p shows 1080p
    var shownQuality: Quality {
        guard quality != .auto else { return .auto }
        if let pickedTier { return Quality(rawValue: pickedTier) ?? quality }
        // nothing this iPhone can play at a fixed size: the video runs on Auto
        return sizes.isEmpty ? quality : .auto
    }

    /// a menu line: Auto says what it's playing right now, like YouTube's "Auto (720p)"
    func label(for choice: Quality) -> String {
        if choice == .auto, pickedTier == nil, let playingSize {
            return "Auto (\(Quality(rawValue: playingSize)?.label ?? "\(playingSize)p"))"
        }
        return choice.label
    }

    /// H.264 and HEVC play on every iPhone this runs on, AV1 only on the chips made for it, and VP9 (YouTube's own,
    /// the only kind it has above 1080p for most videos) is tried until it fails on this iPhone; a kind that failed is
    /// skipped for two weeks
    private static func canPlay(_ codec: YouTube.VideoVariant.Codec) -> Bool {
        if let failed = (UserDefaults.standard.dictionary(forKey: failedKindsKey) as? [String: Date])?[codec.rawValue],
           Date().timeIntervalSince(failed) < 14 * 24 * 3600 {
            return false
        }
        switch codec {
        case .avc, .hevc, .vp9: return true
        case .av1: return VTIsHardwareDecodeSupported(CMVideoCodecType(0x6176_3031))
        case .other: return false
        }
    }

    private static let failedKindsKey = "rp.videoKindsFailed"

    private static func remember(failed codec: YouTube.VideoVariant.Codec) {
        // H.264 and HEVC always play, so a failure there was the connection, not the kind of video
        guard codec == .vp9 || codec == .av1 else { return }
        var failed = UserDefaults.standard.dictionary(forKey: failedKindsKey) as? [String: Date] ?? [:]
        failed[codec.rawValue] = Date()
        UserDefaults.standard.set(failed, forKey: failedKindsKey)
    }

    /// the playable picture for a size picked by hand: the biggest that isn't over it, else the smallest there is; of a
    /// size's copies, the most dependable kind, then the sharpest
    private func variant(for wanted: Int) -> YouTube.VideoVariant? {
        let usable = variants.filter { Self.canPlay($0.codec) }
        guard let tier = usable.map(\.tier).filter({ $0 <= wanted }).max() ?? usable.map(\.tier).min() else { return nil }
        let same = usable.filter { $0.tier == tier }
        for codec in [YouTube.VideoVariant.Codec.avc, .hevc, .av1, .vp9] {
            if let best = same.filter({ $0.codec == codec }).max(by: { $0.bandwidth < $1.bandwidth }) { return best }
        }
        return nil
    }

    private func refreshSizes() {
        let tiers = Set(variants.filter { Self.canPlay($0.codec) }.map(\.tier))
        sizes = tiers.sorted(by: >)
    }

    /// plays one picture size out of the video's HLS link
    private func play(_ pick: YouTube.VideoVariant) {
        guard var stream = fullStream else { return }
        stream.url = pick.url
        attach(stream, picked: pick)
    }

    func choice(for songId: String) -> Choice {
        guard let pick = picks[songId] else { return .auto }
        return pick == VideoMode.noneMark ? .noVideo : .video(pick)
    }

    /// the video playing (or that would play) with this song, if it's known yet
    func videoId(for songId: String) -> String? {
        if case .video(let id) = choice(for: songId) { return id }
        return found[songId]
    }

    /// "Wrong video?": remembers what you picked for this song and shows it right away. Picking a video turns
    /// the switch to Video, so you see it straight away
    func choose(_ choice: Choice, for song: Song) {
        switch choice {
        case .auto: picks[song.id] = nil
        case .noVideo: picks[song.id] = VideoMode.noneMark
        case .video(let id): picks[song.id] = id
        }
        UserDefaults.standard.set(picks, forKey: VideoMode.picksKey)
        found[song.id] = nil
        noVideo.remove(song.id)
        // start this song's video over with the new pick
        if songId == song.id {
            task?.cancel()
            statusWatch = nil
            clearPicture()
            player.replaceCurrentItem(with: nil)
            songId = nil
        }
        if case .video = choice, !isOn {
            setOn(true)
        } else if isOn {
            followPlayer()
        }
        AppLog.note("video picked by hand")
    }

    /// a screen showing the video came up or went away
    func appeared() {
        showing += 1
        followPlayer()
    }

    func disappeared() {
        showing = max(0, showing - 1)
        if showing == 0 { player.pause() }
        updateLoop()
    }

    private func followPlayer() {
        let main = Player.shared
        follow(main.current, at: main.position, playing: main.isPlaying)
    }

    /// Called by the player twice a second: starts the right video for the song, and keeps it in step with it.
    func follow(_ song: Song?, at position: Double, playing: Bool) {
        guard isOn, let song, !Podcasts.shared.isEpisode(song.id) else {
            if look != .off { stop() }
            return
        }
        if song.id != songId {
            // only fetch a video while one is on screen (the full player or the mini player) and the app is open, so
            // it costs no data while the phone is locked
            guard showing > 0, UIApplication.shared.applicationState == .active else {
                if player.currentItem != nil { stop() }
                return
            }
            load(song)
            return
        }
        sync(at: position, playing: playing)
        updateLoop()
    }

    /// where the picture should be for a song position
    private enum Aim {
        /// in step, at this moment of the video
        case at(Double)
        /// the song's own intro, before the video's part starts: wait on the video's first moment
        case hold(Double)
        /// past the end of the video: it just plays on
        case free
    }

    /// Off the map once the two have been lined up; before that (or for a video that doesn't share the song's
    /// recording) side by side, a video shorter than the song starting over, like on Android.
    private func aim(for position: Double, length: Double) -> Aim {
        if let map {
            let at = map.videoTime(at: position)
            if at < 0 { return .hold(0) }
            if length.isFinite, length > 0, at > length { return .free }
            return .at(at)
        }
        if length.isFinite, length > 1, position >= length {
            return .at(position.truncatingRemainder(dividingBy: length))
        }
        return .at(max(0, position))
    }

    /// Android's way of keeping in step: a small gap closes by playing the picture a touch faster or slower (up to
    /// 12%), so there's no jump and no stall; only a gap over 1.2 seconds jumps, aimed ahead by however long the last
    /// jumps took to load so it lands on the beat instead of behind it.
    private func sync(at position: Double, playing: Bool) {
        guard showing > 0, UIApplication.shared.applicationState == .active, look == .playing,
              let item = player.currentItem, item.status == .readyToPlay else {
            if player.timeControlStatus != .paused { player.pause() }
            return
        }
        let length = item.duration.seconds
        let now = player.currentTime().seconds
        let expected: Double
        switch aim(for: position, length: length) {
        case .free:
            if playing { setSpeed(1) } else if player.rate != 0 { player.pause() }
            return
        case .hold(let start):
            if player.rate != 0 { player.pause() }
            if !now.isFinite || abs(now - start) > 0.1, Date().timeIntervalSince(lastSeek) > 0.5 {
                lastSeek = Date()
                player.seek(to: VideoMode.time(start), toleranceBefore: .zero, toleranceAfter: .zero)
            }
            return
        case .at(let at):
            expected = at
        }
        let drift = now.isFinite ? now - expected : .infinity
        guard playing else {
            speed = 1
            if player.rate != 0 { player.pause() }
            // paused: the picture follows along when you scrub the song
            if abs(drift) > 0.25, Date().timeIntervalSince(lastSeek) > 0.3 {
                lastSeek = Date()
                player.seek(to: VideoMode.time(expected), toleranceBefore: .zero, toleranceAfter: .zero)
            }
            return
        }
        // a jump still loading, or the picture waiting for data: jumping again now throws away what's on its way
        if let started = seekStartedAt {
            if Date().timeIntervalSince(started) < 9 { return }
            seekStartedAt = nil
        }
        if player.timeControlStatus == .waitingToPlayAtSpecifiedRate { return }
        if abs(drift) > 1.2 {
            guard Date().timeIntervalSince(lastSeek) > 1 else { return }
            var goal = expected + min(max(seekLatency, 0), 3)
            if length.isFinite, length > 0.1 { goal = min(goal, length - 0.05) }
            let started = Date()
            seekStartedAt = started
            lastSeek = started
            setSpeed(1)
            player.seek(to: VideoMode.time(goal), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
                Task { @MainActor in
                    self?.seekLanded(started, finished: finished)
                }
            }
            return
        }
        let nudge = abs(drift) < 0.04 ? 0 : min(max(-drift / 2.5, -0.12), 0.12)
        setSpeed(Float(1 + nudge))
    }

    private func seekLanded(_ started: Date, finished: Bool) {
        guard seekStartedAt == started else { return }
        seekStartedAt = nil
        guard finished else { return }
        // learn how long a jump takes on this connection, so the next one aims that far ahead
        seekLatency = seekLatency * 0.6 + Date().timeIntervalSince(started) * 0.4
    }

    /// plays the picture at this speed (which also starts it); tiny changes are skipped
    private func setSpeed(_ value: Float) {
        if abs(value - speed) >= 0.004 { speed = value }
        if abs(player.rate - speed) > 0.001 { player.rate = speed }
    }

    private static func time(_ seconds: Double) -> CMTime {
        CMTime(seconds: max(0, seconds), preferredTimescale: 600)
    }

    /// runs four times a second while the video is on screen and playing, like Android's sync loop
    private func updateLoop() {
        let wanted = showing > 0 && look == .playing
        if wanted, loop == nil {
            loop = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled, let self else { return }
                    self.tick()
                }
            }
        } else if !wanted, let running = loop {
            running.cancel()
            loop = nil
        }
    }

    private func tick() {
        let main = Player.shared
        guard main.current?.id == songId else { return }
        sync(at: main.exactPosition, playing: main.isSounding)
        lookForBars()
    }

    /// Reads a small copy of the newest frame and feeds what it says about black bars to the two steadiers; when one
    /// of them moves, the screens showing the video zoom in or out (see VideoSurfaceView).
    private func lookForBars() {
        guard let output, UIApplication.shared.applicationState == .active else { return }
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        guard output.hasNewPixelBuffer(forItemTime: time),
              let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil),
              let luma = VideoLetterbox.lumaGrid(of: buffer) else { return }
        let reading = VideoLetterbox.analyze(luma: luma, width: VideoLetterbox.grid, height: VideoLetterbox.grid)
        let now = CACurrentMediaTime()
        let vertical = topBottom.offer(reading.vertical, at: now)
        let horizontal = leftRight.offer(reading.horizontal, at: now)
        guard vertical || horizontal else { return }
        setCrop(Crop(insetX: leftRight.inset, insetY: topBottom.inset, size: crop.size))
    }

    private func setCrop(_ new: Crop) {
        guard new != crop else { return }
        crop = new
        NotificationCenter.default.post(name: VideoMode.cropChanged, object: nil)
    }

    /// starts listening to the song and its video side by side (VideoSync), to find where one sits in the other
    private func lineUp(song: String, video: String) {
        mapTask?.cancel()
        map = nil
        // the song is the video itself: nothing to line up
        guard song != video else { return }
        mapTask = Task { [weak self] in
            let found = await VideoSync.shared.map(song: song, video: video)
            guard let self, !Task.isCancelled, self.songId == song, let found else { return }
            self.map = found
            self.lastSeek = .distantPast
            AppLog.note("video lined up with the song in \(found.runs.count) part(s)")
        }
    }

    private func load(_ song: Song) {
        task?.cancel()
        statusWatch = nil
        clearPicture()
        forgetSizes()
        player.replaceCurrentItem(with: nil)
        songId = song.id
        let pick = picks[song.id]
        if pick == VideoMode.noneMark || (pick == nil && noVideo.contains(song.id)) {
            look = .missing
            updateLoop()
            return
        }
        look = .looking
        updateLoop()
        let known = pick ?? found[song.id]
        task = Task { [weak self] in
            let videoId: String?
            if let known {
                videoId = known
            } else {
                videoId = await YouTube.shared.musicVideo(for: song)
            }
            guard let self, !Task.isCancelled, self.songId == song.id else { return }
            guard let videoId else {
                self.noVideo.insert(song.id)
                self.look = .missing
                return
            }
            self.found[song.id] = videoId
            self.lineUp(song: song.id, video: videoId)
            self.look = .loading
            do {
                let stream = try await YouTube.shared.videoStream(for: videoId)
                // the sizes it comes in, for the quality menu and for a size picked by hand
                let variants = stream.isHLS ? await YouTube.shared.videoVariants(in: stream.url, userAgent: stream.userAgent) : []
                guard !Task.isCancelled, self.songId == song.id else { return }
                self.fullStream = stream
                self.variants = variants
                self.refreshSizes()
                if self.quality != .auto, let pick = self.variant(for: self.quality.rawValue) {
                    self.play(pick)
                } else {
                    self.attach(stream)
                }
            } catch {
                guard !Task.isCancelled, self.songId == song.id else { return }
                self.look = .failed
                AppLog.note("video wouldn't load")
            }
        }
    }

    private func attach(_ stream: Stream, picked pick: YouTube.VideoVariant? = nil) {
        let picked = pick != nil
        playingPicked = picked
        pickedVariant = pick
        pickedTier = pick?.tier
        playingSize = nil
        let asset = AVURLAsset(url: stream.url, options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": stream.userAgent]])
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 8
        // a size picked by hand is the only one in its link; on Auto, 1080p at most, lighter in Low Power Mode
        // and on mobile data, where a video plays with every song
        if !picked {
            item.preferredMaximumResolution = ProcessInfo.processInfo.isLowPowerModeEnabled
                ? CGSize(width: 854, height: 480)
                : CGSize(width: 1920, height: 1080)
            item.preferredMaximumResolutionForExpensiveNetworks = CGSize(width: 854, height: 480)
        }
        // a small copy of each new frame in the phone's own video format, read for black bars
        let frames = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        item.add(frames)
        output = frames
        topBottom.reset()
        leftRight.reset()
        setCrop(Crop())
        let songId = self.songId
        statusWatch = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            let status = observed.status
            Task { @MainActor in
                self?.itemChanged(status, songId: songId)
            }
        }
        sizeWatch = item.observe(\.presentationSize, options: [.new]) { [weak self] observed, _ in
            let size = observed.presentationSize
            Task { @MainActor in
                self?.pictureSized(size, songId: songId)
            }
        }
        player.replaceCurrentItem(with: item)
    }

    private func pictureSized(_ size: CGSize, songId: String?) {
        guard songId == self.songId, size.width > 0, size.height > 0 else { return }
        let tier = YouTube.tier(width: Int(size.width), height: Int(size.height))
        if playingSize != tier { playingSize = tier }
        setCrop(Crop(insetX: crop.insetX, insetY: crop.insetY, size: size))
    }

    private func itemChanged(_ status: AVPlayerItem.Status, songId: String?) {
        guard songId == self.songId else { return }
        switch status {
        case .readyToPlay:
            look = .playing
            lastSeek = .distantPast
            seekStartedAt = nil
            followPlayer()
            updateLoop()
        case .failed:
            // the size picked by hand won't play (YouTube's VP9, or AV1 on an older chip): that kind is skipped from
            // now on and the next size down plays, rather than dropping back to Auto's smallest picture
            if playingPicked, let failed = pickedVariant {
                Self.remember(failed: failed.codec)
                variants.removeAll { $0 == failed }
                refreshSizes()
                if let next = variant(for: quality.rawValue) {
                    AppLog.note("picked video size wouldn't play, stepping down")
                    play(next)
                } else if let full = fullStream {
                    AppLog.note("picked video size wouldn't play, back to auto")
                    attach(full)
                }
                return
            }
            look = .failed
            AppLog.note("video link refused")
        default:
            break
        }
    }

    private func stop() {
        task?.cancel()
        task = nil
        statusWatch = nil
        fullStream = nil
        playingPicked = false
        forgetSizes()
        clearPicture()
        player.pause()
        player.replaceCurrentItem(with: nil)
        songId = nil
        look = .off
        updateLoop()
    }

    private func forgetSizes() {
        variants = []
        pickedVariant = nil
        playingPicked = false
        if !sizes.isEmpty { sizes = [] }
        if pickedTier != nil { pickedTier = nil }
        if playingSize != nil { playingSize = nil }
    }

    /// forgets everything about the last video's picture: its place in the song, its bars and its speed
    private func clearPicture() {
        mapTask?.cancel()
        mapTask = nil
        map = nil
        sizeWatch = nil
        output = nil
        topBottom.reset()
        leftRight.reset()
        setCrop(Crop())
        speed = 1
        seekStartedAt = nil
    }
}
