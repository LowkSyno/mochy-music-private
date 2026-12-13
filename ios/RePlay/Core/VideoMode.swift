import AVFoundation
import Foundation
import Observation
import UIKit

/// The song and its music video as one, the way Mochy plays them on Android: once the video is ready it fills the
/// cover's spot in the full player, without its own sound and kept in step with the song. The song itself keeps
/// playing exactly as before, so the Lock Screen, the queue and background listening carry on as normal; the picture
/// only runs while the full player is open on screen. Settings can turn it off, and "Wrong video?" picks another.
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
    /// song id → the video that goes with it, so going back to a song doesn't ask again
    @ObservationIgnored private var found: [String: String] = [:]
    @ObservationIgnored private var noVideo: Set<String> = []
    @ObservationIgnored private var lastSeek = Date.distantPast
    /// how many screens show the video right now; with none it rests
    @ObservationIgnored private var showing = 0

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
        songId = nil
        followPlayer()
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
            // only fetch a video while one is on screen, so it costs no data with the player closed
            guard showing > 0 else {
                if player.currentItem != nil { stop() }
                return
            }
            load(song)
            return
        }
        guard showing > 0, UIApplication.shared.applicationState == .active, look == .playing,
              let item = player.currentItem, item.status == .readyToPlay else {
            if player.timeControlStatus != .paused { player.pause() }
            return
        }
        let target = aligned(position, in: item)
        let now = player.currentTime().seconds
        let drift = now.isFinite ? now - target : .infinity
        if playing {
            // far off: jump to where the song is (a touch ahead, since the jump itself takes a moment)
            if abs(drift) > 0.4, Date().timeIntervalSince(lastSeek) > 1.5 {
                lastSeek = Date()
                player.seek(to: CMTime(seconds: target + 0.15, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            }
            if player.timeControlStatus == .paused { player.play() }
        } else {
            if player.timeControlStatus != .paused { player.pause() }
            if abs(drift) > 0.25 {
                player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            }
        }
    }

    /// where in the video the song's position lands; a video shorter than the song starts over, like on Android
    private func aligned(_ position: Double, in item: AVPlayerItem) -> Double {
        let length = item.duration.seconds
        if length.isFinite, length > 1, position >= length {
            return position.truncatingRemainder(dividingBy: length)
        }
        return max(0, position)
    }

    private func load(_ song: Song) {
        task?.cancel()
        statusWatch = nil
        player.replaceCurrentItem(with: nil)
        songId = song.id
        let pick = picks[song.id]
        if pick == VideoMode.noneMark || (pick == nil && noVideo.contains(song.id)) {
            look = .missing
            return
        }
        look = .looking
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
            self.look = .loading
            do {
                let stream = try await YouTube.shared.videoStream(for: videoId)
                var picked: URL?
                if self.quality != .auto, stream.isHLS {
                    picked = await YouTube.shared.videoVariant(in: stream.url, userAgent: stream.userAgent, height: self.quality.rawValue)
                }
                guard !Task.isCancelled, self.songId == song.id else { return }
                self.fullStream = stream
                if let picked {
                    var fixed = stream
                    fixed.url = picked
                    self.attach(fixed, picked: true)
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

    private func attach(_ stream: Stream, picked: Bool = false) {
        playingPicked = picked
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
        let songId = self.songId
        statusWatch = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            let status = observed.status
            Task { @MainActor in
                self?.itemChanged(status, songId: songId)
            }
        }
        player.replaceCurrentItem(with: item)
    }

    private func itemChanged(_ status: AVPlayerItem.Status, songId: String?) {
        guard songId == self.songId else { return }
        switch status {
        case .readyToPlay:
            look = .playing
            lastSeek = .distantPast
            followPlayer()
        case .failed:
            // the size picked by hand won't play on this iPhone (4K can need a newer one): Auto takes over
            if playingPicked, let full = fullStream {
                AppLog.note("picked video quality wouldn't play, back to auto")
                attach(full)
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
        player.pause()
        player.replaceCurrentItem(with: nil)
        songId = nil
        look = .off
    }
}
