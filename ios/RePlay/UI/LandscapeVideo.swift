import Combine
import SwiftUI
import UIKit

/// Full-screen music video lying sideways, like Android's video mode: the picture fills the screen, the line being
/// sung sits in the corner in bold with the next one dimmer under it, and the song's small cover in the other corner.
/// The app stays upright, so the whole frame is turned a quarter round instead. Tap for play/pause and close.
struct LandscapeVideoView: View {
    @AppStorage(LyricsFont.key) private var lyricsFont = ""
    private var albumLook: AlbumLook? { Player.shared.current.flatMap { AlbumExtras.shared.look(forSong: $0.id) } }
    private var fontKey: String? { albumLook?.lyricsFont ?? (lyricsFont.isEmpty ? nil : lyricsFont) }
    @Environment(\.dismiss) private var dismiss
    @State private var lines: [LyricLine] = []
    @State private var active: Int?
    @State private var controls = false
    @State private var hideTask: Task<Void, Never>?
    /// which way the phone is held: the frame turns to match, so it's never upside down
    @State private var angle: Double = LandscapeVideoView.angle(for: UIDevice.current.orientation) ?? 90

    private var player: Player { Player.shared }
    private var mode: VideoMode { VideoMode.shared }

    var body: some View {
        GeometryReader { geo in
            // the turned frame: as wide as the screen is tall
            let wide = CGSize(width: geo.size.height, height: geo.size.width)
            frame(wide)
                .frame(width: wide.width, height: wide.height)
                .rotationEffect(.degrees(angle))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .environment(\.colorScheme, .dark)
        .task(id: "\(player.current?.id ?? "")#\(LyricsPrefs.shared.version)") {
            active = nil
            lines = []
            guard let song = player.current else { return }
            lines = await Lyrics.shared.lines(for: song)
        }
        .background(LandscapeLyricsClock(lines: lines, offset: LyricsPrefs.shared.offset(player.current?.id ?? ""), active: $active))
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            let orientation = UIDevice.current.orientation
            if let turned = Self.angle(for: orientation) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { angle = turned }
            } else if orientation == .portrait {
                // turned back upright: back to the player
                dismiss()
            }
        }
    }

    /// held with the top to the left, the frame turns clockwise; top to the right, the other way
    static func angle(for orientation: UIDeviceOrientation) -> Double? {
        switch orientation {
        case .landscapeLeft: return 90
        case .landscapeRight: return -90
        default: return nil
        }
    }

    private func frame(_ size: CGSize) -> some View {
        ZStack {
            Color.black
            VideoSurface()
            if mode.look != .playing, let cover = player.current?.artworkLarge {
                // no video (yet): the cover, blurred, so it's never a black screen
                Artwork(url: cover, corner: 0)
                    .frame(width: size.width, height: size.height)
                    .blur(radius: 30)
                    .clipped()
                    .overlay(Color.black.opacity(0.35))
            }
            // kept dark at the bottom so white lyrics always read over a bright video
            LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.75), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            lyrics
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.horizontal, 44)
                .padding(.bottom, 26)
            if let cover = player.current?.artworkSmall {
                Artwork(url: cover, corner: 10)
                    .frame(width: 46, height: 46)
                    .shadow(color: .black.opacity(0.4), radius: 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, 44)
                    .padding(.top, 22)
            }
            if controls { controlLayer }
        }
        .contentShape(Rectangle())
        .onTapGesture { showControls(!controls) }
        .overlay { VideoWatcher() }
    }

    /// the line being sung, bold, with the next one dimmer under it; timed lyrics only
    @ViewBuilder private var lyrics: some View {
        let now = active.flatMap { id in lines.firstIndex { $0.id == id } }
        let current = now.map { lines[$0].text } ?? ""
        let next = now.flatMap { lines[safe: $0 + 1]?.text } ?? ""
        VStack(alignment: .trailing, spacing: 4) {
            Text(current)
                .font(ReFonts.shared.font(fontKey, size: 26) ?? .inter(26, .bold))
                .tracking(fontKey == nil ? -0.8 : 0)
                .foregroundStyle(albumLook?.lyricsColor ?? .white)
            Text(next)
                .font(ReFonts.shared.font(fontKey, size: 22) ?? .inter(22, .semibold))
                .tracking(fontKey == nil ? -0.6 : 0)
                .foregroundStyle(Color.white.opacity(0.45))
        }
        .multilineTextAlignment(.trailing)
        .lineLimit(2)
        .shadow(color: .black.opacity(0.5), radius: 10)
        .frame(maxWidth: 520, alignment: .trailing)
        .id(active)
        .transition(.opacity.combined(with: .offset(y: 8)))
        .animation(.easeOut(duration: 0.35), value: active)
        .allowsHitTesting(false)
    }

    private var controlLayer: some View {
        ZStack {
            Color.black.opacity(0.3)
            HStack(spacing: 44) {
                round("backward.fill", size: 22) { player.previous() }
                round(player.isPlaying ? "pause.fill" : "play.fill", size: 30) { player.toggle() }
                round("forward.fill", size: 22) { player.next() }
            }
            round("xmark", size: 16) { dismiss() }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.trailing, 40)
                .padding(.top, 18)
        }
        .transition(.opacity)
    }

    private func round(_ icon: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button {
            action()
            showControls(true)
        } label: {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size * 2.6, height: size * 2.6)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
    }

    /// the buttons show for a few seconds after a tap, then get out of the way
    private func showControls(_ on: Bool) {
        hideTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { controls = on }
        guard on else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { controls = false }
        }
    }
}

/// tells the view which line is being sung, only when it changes
private struct LandscapeLyricsClock: View {
    let lines: [LyricLine]
    var offset: Double = 0
    @Binding var active: Int?

    var body: some View {
        let now: Double? = lines.first?.time == nil ? nil : Player.shared.position + 0.35 + offset
        let line = now.flatMap { now in lines.last(where: { ($0.time ?? 0) <= now })?.id }
        Color.clear
            .onAppear { active = line }
            .onChange(of: line) { _, fresh in active = fresh }
    }
}
