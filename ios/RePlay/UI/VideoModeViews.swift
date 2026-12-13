import AVFoundation
import SwiftUI
import UIKit

/// The music video in the cover's spot, edge to edge like on Android. It stays see-through while Re:Play finds and
/// loads it, so the moving or still cover shows until the video is actually playing, and for songs with no video.
struct VideoStage: View {
    private var mode: VideoMode { VideoMode.shared }

    var body: some View {
        VideoSurface()
            .opacity(mode.look == .playing ? 1 : 0)
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.45), value: mode.look)
            .onAppear { mode.appeared() }
            .onDisappear { mode.disappeared() }
    }
}

/// the music video's picture, from VideoMode's own silent player
struct VideoSurface: UIViewRepresentable {
    func makeUIView(context: Context) -> VideoSurfaceView { VideoSurfaceView() }
    func updateUIView(_ view: VideoSurfaceView, context: Context) {}
}

final class VideoSurfaceView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        // fills the spot like the cover does, cutting off the sides of a wide video
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.player = VideoMode.shared.player
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}
