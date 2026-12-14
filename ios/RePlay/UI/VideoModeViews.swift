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

/// the music video's picture, from VideoMode's own silent player
struct VideoSurface: UIViewRepresentable {
    /// true fills the spot and cuts off what doesn't fit (the blur behind); false shows the whole picture at its own shape
    var fill = true

    func makeUIView(context: Context) -> VideoSurfaceView { VideoSurfaceView(fill: fill) }
    func updateUIView(_ view: VideoSurfaceView, context: Context) { view.fill = fill }
}

final class VideoSurfaceView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    var fill = true {
        didSet { playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect }
    }

    init(fill: Bool = true) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        self.fill = fill
        playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        // the same silent player as every other copy of the video, so they all move together
        playerLayer.player = VideoMode.shared.player
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}
