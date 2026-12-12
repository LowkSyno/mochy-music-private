import AVFoundation
import SwiftUI
import UIKit

/// A silent video that loops forever and fills its frame, for Apple Music's moving artist banners.
/// It never makes a sound and never touches the music: it's muted, has no lock-screen controls and
/// pauses when the app goes to the background.
struct LoopingVideo: UIViewRepresentable {
    let url: URL
    /// called once the first frame is on screen, so the video can fade in over the photo
    var onReady: () -> Void = {}

    func makeUIView(context: Context) -> LoopingVideoView {
        let view = LoopingVideoView()
        view.onReady = onReady
        view.play(url)
        return view
    }

    func updateUIView(_ view: LoopingVideoView, context: Context) {
        view.onReady = onReady
        if view.url != url { view.play(url) }
    }

    static func dismantleUIView(_ view: LoopingVideoView, coordinator: ()) {
        view.stop()
    }
}

final class LoopingVideoView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    private(set) var url: URL?
    var onReady: (() -> Void)?
    private var player: AVPlayer?
    private var readyWatch: NSKeyValueObservation?
    private var endWatch: NSObjectProtocol?
    private var activeWatch: NSObjectProtocol?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        playerLayer.videoGravity = .resizeAspectFill
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func play(_ url: URL) {
        stop()
        self.url = url
        let item = AVPlayerItem(url: url)
        // a banner doesn't need the sharpest stream; this keeps it light on data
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
        // round and round: back to the start each time it ends
        endWatch = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak player] _ in
            player?.seek(to: .zero)
            player?.play()
        }
        // carry on after the app comes back
        activeWatch = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak player] _ in
            player?.play()
        }
        player.play()
    }

    func stop() {
        player?.pause()
        playerLayer.player = nil
        player = nil
        readyWatch = nil
        if let endWatch { NotificationCenter.default.removeObserver(endWatch) }
        if let activeWatch { NotificationCenter.default.removeObserver(activeWatch) }
        endWatch = nil
        activeWatch = nil
        url = nil
    }
}
