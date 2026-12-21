import AVFoundation
import SwiftUI
import UIKit

/// A silent video that loops forever and fills its frame, for Apple Music's moving covers and artist banners.
/// It never makes a sound and never touches the music: it's muted, has no lock-screen controls and
/// pauses when the app goes to the background.
///
/// It also keeps an eye on itself: a video that stops moving gets a nudge, then a fresh start, then its backup
/// link if it has one; and if none of that helps, `onFail` lets the page fade it out so no frozen frame is left.
struct LoopingVideo: UIViewRepresentable {
    let url: URL
    /// tried when `url` won't play or keeps freezing
    var fallback: URL? = nil
    /// where in the video it starts the first time round, in seconds
    var startAt: Double = 0
    /// called once the first frame is on screen, so the video can fade in over the photo
    var onReady: () -> Void = {}
    /// called when it can't be made to play, so the page can show the photo again
    var onFail: () -> Void = {}

    func makeUIView(context: Context) -> LoopingVideoView {
        let view = LoopingVideoView()
        view.onReady = onReady
        view.onFail = onFail
        view.startAt = startAt
        view.start(url, fallback: fallback)
        return view
    }

    func updateUIView(_ view: LoopingVideoView, context: Context) {
        view.onReady = onReady
        view.onFail = onFail
        if view.wanted != url {
            view.start(url, fallback: fallback)
        } else {
            view.offer(fallback)
        }
    }

    static func dismantleUIView(_ view: LoopingVideoView, coordinator: ()) {
        view.stop()
    }
}

final class LoopingVideoView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    /// the video asked for; what's playing may be its backup
    private(set) var wanted: URL?
    var startAt: Double = 0
    var onReady: (() -> Void)?
    var onFail: (() -> Void)?

    private var playing: URL?
    private var fallback: URL?
    private var usedFallback = false
    private var player: AVPlayer?
    private var readyWatch: NSKeyValueObservation?
    private var statusWatch: NSKeyValueObservation?
    private var watches: [NSObjectProtocol] = []
    private var heartbeat: Task<Void, Never>?
    /// where the video was at the last check, and how many checks in a row it hasn't moved
    private var lastTime: Double = -1
    private var stuckChecks = 0
    private var restarts = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        playerLayer.videoGravity = .resizeAspectFill
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func start(_ url: URL, fallback: URL?) {
        stop()
        wanted = url
        self.fallback = fallback == url ? nil : fallback
        usedFallback = false
        restarts = 0
        load(url)
    }

    /// a backup that turned up after the video started (the Lock Screen copy finishing its download)
    func offer(_ backup: URL?) {
        guard !usedFallback, backup != wanted else { return }
        fallback = backup
    }

    func stop() {
        tearDown()
        wanted = nil
        playing = nil
        fallback = nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // off screen it rests; back on screen it carries on where it was
        if window == nil {
            player?.pause()
        } else {
            resume()
        }
    }

    // MARK: - playing

    private func load(_ url: URL) {
        tearDown()
        playing = url
        let item = AVPlayerItem(url: url)
        // a cover doesn't need the sharpest stream; this keeps it light on data
        item.preferredPeakBitRate = 3_000_000
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        player.actionAtItemEnd = .none
        playerLayer.player = player
        self.player = player

        readyWatch = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { self?.onReady?() }
        }
        statusWatch = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            DispatchQueue.main.async { self?.recover() }
        }
        let center = NotificationCenter.default
        watches = [
            // round and round: back to the start each time it ends
            center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak player] _ in
                player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                player?.play()
            },
            // ran out of video to show for a moment: ask again once there's more
            center.addObserver(forName: AVPlayerItem.playbackStalledNotification, object: item, queue: .main) { [weak player] _ in
                player?.play()
            },
            center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.recover() }
            },
            // carry on after the app comes back
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.resume() }
            },
        ]
        lastTime = -1
        stuckChecks = 0
        if startAt > 0 { player.seek(to: CMTime(seconds: startAt, preferredTimescale: 600)) }
        player.play()

        // once a second: is it actually moving?
        heartbeat = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                self?.check()
            }
        }
    }

    private func resume() {
        guard let player, window != nil else { return }
        lastTime = -1
        stuckChecks = 0
        player.play()
    }

    private func check() {
        guard let player, window != nil, UIApplication.shared.applicationState == .active else {
            stuckChecks = 0
            return
        }
        // still loading: give a slow connection a while before starting over
        guard player.currentItem?.status == .readyToPlay else {
            stuckChecks += 1
            if stuckChecks >= 15 { recover() }
            return
        }
        let now = player.currentTime().seconds
        if now.isFinite, abs(now - lastTime) > 0.05 {
            lastTime = now
            stuckChecks = 0
            return
        }
        stuckChecks += 1
        if stuckChecks == 2 {
            // a nudge: past the end goes back to the start, then play again
            if let item = player.currentItem, item.duration.isNumeric, now >= item.duration.seconds - 0.3 {
                player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            }
            player.play()
        } else if stuckChecks >= 6 {
            recover()
        }
    }

    /// stuck for good or broken: the backup link first, then a fresh start, then let the page show the photo
    private func recover() {
        guard wanted != nil else { return }
        if let backup = fallback {
            fallback = nil
            usedFallback = true
            restarts = 0
            load(backup)
        } else if restarts < 2, let again = playing {
            restarts += 1
            load(again)
        } else {
            tearDown()
            onFail?()
        }
    }

    private func tearDown() {
        heartbeat?.cancel()
        heartbeat = nil
        player?.pause()
        playerLayer.player = nil
        player = nil
        readyWatch = nil
        statusWatch = nil
        for watch in watches { NotificationCenter.default.removeObserver(watch) }
        watches = []
    }
}
