import AVFoundation
import SwiftUI
import UIKit

/// Song | Video at the top of the full player, like YouTube Music's own switch
struct SongVideoSwitch: View {
    private var mode: VideoMode { VideoMode.shared }

    var body: some View {
        HStack(spacing: 2) {
            option("Song", picked: !mode.isOn) { mode.setOn(false) }
            option("Video", picked: mode.isOn) { mode.setOn(true) }
        }
        .padding(3)
        .glassPanel(Capsule())
    }

    private func option(_ title: String, picked: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard !picked else { return }
            Haptics.tap()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { action() }
        } label: {
            Text(title)
                .font(.inter(13, .bold))
                .tracking(-0.2)
                .foregroundStyle(picked ? Color.black : Color.white.opacity(0.85))
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background {
                    if picked { Capsule().fill(Color.white) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// What the cover spot shows with the switch on Video: the music video over a dark blur of the cover while it finds
/// and loads it, or the plain cover with a small note when the song has no video.
struct VideoStage: View {
    /// how far down the video sits, under the clock, the grabber and the switch
    let topInset: CGFloat

    private var mode: VideoMode { VideoMode.shared }
    private var player: Player { Player.shared }

    var body: some View {
        ZStack(alignment: .top) {
            backdrop
                .opacity(mode.look == .missing ? 0 : 1)
            VStack(spacing: 14) {
                ZStack {
                    VideoSurface()
                        .opacity(mode.look == .playing ? 1 : 0)
                    if mode.look == .looking || mode.look == .loading {
                        ProgressView()
                            .tint(.white)
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .opacity(mode.look == .missing ? 0 : 1)
                if let note {
                    Text(note)
                        .font(.inter(13, .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .glassPanel(Capsule())
                }
            }
            .padding(.top, topInset)
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.35), value: mode.look)
        .onAppear { mode.appeared() }
        .onDisappear { mode.disappeared() }
    }

    @ViewBuilder private var backdrop: some View {
        if let cover = player.cover {
            Image(uiImage: cover)
                .resizable()
                .scaledToFill()
                .blur(radius: 40)
                .overlay(Color.black.opacity(0.55))
        } else {
            Color.black
        }
    }

    private var note: String? {
        switch mode.look {
        case .missing:
            let picked = player.current.map { mode.choice(for: $0.id) == .noVideo } ?? false
            return picked ? "Video off for this song" : "No video for this song"
        case .failed: return "The video didn't load"
        default: return nil
        }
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
        playerLayer.videoGravity = .resizeAspect
        playerLayer.player = VideoMode.shared.player
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}
