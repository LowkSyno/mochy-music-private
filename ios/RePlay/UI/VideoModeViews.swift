import AVFoundation
import SwiftUI
import UIKit

/// The music video behind the whole player, edge to edge and top to bottom like on Android: sharp at the top, then
/// blurring and darkening toward the controls so they stay easy to read. It stays see-through while Re:Play finds
/// and loads the video, so the moving or still cover shows until the video is actually playing, and for songs with
/// no video.
struct VideoBackdrop: View {
    private var mode: VideoMode { VideoMode.shared }

    var body: some View {
        ZStack {
            VideoSurface()
            // the lower part blurs in gradually, the way Android's player does
            Rectangle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .mask(
                    LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: .black, location: 0.66),
                                           .init(color: .black, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                )
            // a little shade under the clock, and more under the controls
            LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.14),
                                   .init(color: .clear, location: 0.38), .init(color: .black.opacity(0.35), location: 0.6),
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
