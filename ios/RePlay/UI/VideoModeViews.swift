import AVFoundation
import SwiftUI
import UIKit

/// The music video's glow behind the whole player, like on Android: the video itself plays sharp and at its own shape
/// in the cover's spot (see PlayerView), and this is a big soft blur of it filling the screen around it, darker under
/// the controls so they stay easy to read. It stays see-through while Re:Play finds and loads the video, so the moving
/// or still cover shows until the video is actually playing, and for songs with no video.
struct VideoBackdrop: View {
    private var mode: VideoMode { VideoMode.shared }

    var body: some View {
        ZStack {
            // zoomed past the screen and blurred right through, so only its colours and movement are left
            VideoSurface()
                .scaleEffect(1.3)
            // a thin frost keeps the video's colours; the thick one turned bright videos (a desert, a white
            // room) into flat light grey
            Rectangle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
            // always dimmed well down, so a bright video still reads as a dark, coloured glow and the
            // white text on it stays easy to read
            Color.black.opacity(0.45)
            // darker at the very top (under the clock) and a lot darker under the controls
            LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: .clear, location: 0.2),
                                   .init(color: .clear, location: 0.5), .init(color: .black.opacity(0.35), location: 0.68),
                                   .init(color: .black.opacity(0.6), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .opacity(mode.look == .playing ? 1 : 0)
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.45), value: mode.look)
        .onAppear { mode.appeared() }
        .onDisappear { mode.disappeared() }
    }
}

/// Counts as a screen showing the music video while it's on screen, so the video keeps going (and a new song's video
/// loads) in the mini player too, not only in the full player.
struct VideoWatcher: View {
    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { VideoMode.shared.appeared() }
            .onDisappear { VideoMode.shared.disappeared() }
    }
}

/// the music video's picture, from VideoMode's own silent player
struct VideoSurface: UIViewRepresentable {
    /// true fills the spot and cuts off what doesn't fit (the blur behind); false shows the whole picture at its own shape
    var fill = true

    func makeUIView(context: Context) -> VideoSurfaceView { VideoSurfaceView(fill: fill) }
    func updateUIView(_ view: VideoSurfaceView, context: Context) { view.fill = fill }
}

/// The picture sits in a layer of its own inside the view, sized to the video's own shape: filling the view, or with
/// black bars baked into the video's frames, zoomed so the picture inside the bars fills it (like Android's crop).
/// When a scene drops its bars or brings them back, the zoom glides over 0.7 seconds.
final class VideoSurfaceView: UIView {
    private let playerLayer = AVPlayerLayer()

    var fill = true {
        didSet {
            guard fill != oldValue else { return }
            place(animated: false)
        }
    }

    init(fill: Bool = true) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        clipsToBounds = true
        self.fill = fill
        playerLayer.videoGravity = .resizeAspectFill
        // the same silent player as every other copy of the video, so they all move together
        playerLayer.player = VideoMode.shared.player
        layer.addSublayer(playerLayer)
        NotificationCenter.default.addObserver(self, selector: #selector(cropChanged), name: VideoMode.cropChanged, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        place(animated: false)
    }

    @objc private func cropChanged() {
        place(animated: window != nil)
    }

    private func place(animated: Bool) {
        let target: CGRect
        if fill {
            let crop = VideoMode.shared.crop
            target = VideoLetterbox.frame(in: bounds.size, video: crop.size, insetX: crop.insetX, insetY: crop.insetY)
            playerLayer.videoGravity = .resizeAspectFill
        } else {
            target = bounds
            playerLayer.videoGravity = .resizeAspect
        }
        guard playerLayer.frame != target else { return }
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.7)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1))
        } else {
            CATransaction.setDisableActions(true)
        }
        playerLayer.frame = target
        CATransaction.commit()
    }
}
