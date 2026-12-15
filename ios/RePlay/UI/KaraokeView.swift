import SwiftUI

/// Karaoke, Re:Play style: the singer turned down on the phone itself, the words big in the middle filling in as
/// they're sung, the music video or cover glowing behind, and dots counting you in before each verse.
struct KaraokeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var lines: [LyricLine] = []
    @State private var loading = true
    @State private var vocals: Double = 0.85

    private var player: Player { Player.shared }
    private var eightD: EightD { EightD.shared }

    var body: some View {
        ZStack {
            backdrop
            VStack(spacing: 0) {
                header
                if loading {
                    Spacer()
                    ProgressView().tint(.white)
                    Spacer()
                } else if lines.first?.time == nil {
                    Spacer()
                    Text("Karaoke needs timed lyrics, and this song doesn't have any yet 🥀")
                        .font(.inter(17, .semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                    Spacer()
                } else {
                    KaraokeLyrics(lines: lines, offset: LyricsPrefs.shared.offset(player.current?.id ?? ""))
                }
                controls
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .onAppear { eightD.setKaraoke(vocals) }
        .onDisappear { eightD.setKaraoke(0) }
        .onChange(of: vocals) { _, level in eightD.setKaraoke(level) }
        .task(id: "\(player.current?.id ?? "")#\(LyricsPrefs.shared.version)") {
            loading = true
            lines = []
            if let song = player.current { lines = await Lyrics.shared.lines(for: song) }
            loading = false
        }
    }

    /// the music video when there is one, else the cover, blurred right through and dimmed
    private var backdrop: some View {
        ZStack {
            Color.black
            if let cover = player.current?.artworkLarge {
                Artwork(url: cover, corner: 0)
                    .scaleEffect(1.6)
                    .blur(radius: 60)
                    .opacity(0.8)
            }
            if VideoMode.shared.look == .playing {
                VideoSurface()
                    .scaleEffect(1.4)
                    .blur(radius: 40)
                    .opacity(0.7)
            }
            Color.black.opacity(0.45)
        }
        .ignoresSafeArea()
        .overlay { VideoWatcher() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Artwork(url: player.current?.artworkSmall, corner: 10)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text("KARAOKE")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Color.white.opacity(0.6))
                Text(player.current?.title ?? "")
                    .font(.inter(16, .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close karaoke")
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
    }

    private var controls: some View {
        VStack(spacing: 16) {
            if !eightD.reachesSong {
                Text("This song streams in a way iPhone keeps closed, so the singer can't be turned down on it")
                    .font(.inter(12))
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 12) {
                Image(systemName: "music.mic")
                    .foregroundStyle(Color.white.opacity(0.7))
                Slider(value: Binding(get: { 1 - vocals }, set: { vocals = 1 - $0 }), in: 0...1)
                    .tint(.white)
                Text(vocals >= 0.95 ? "Off" : "\(Int(((1 - vocals) * 100).rounded()))%")
                    .font(.inter(13, .semibold).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.7))
                    .frame(width: 40, alignment: .trailing)
            }
            Text("Vocals")
                .font(.inter(12, .medium))
                .foregroundStyle(Color.white.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, -10)
            HStack(spacing: 48) {
                button("backward.fill", 22) { player.previous() }
                button(player.isPlaying ? "pause.fill" : "play.fill", 30) { player.toggle() }
                button("forward.fill", 22) { player.next() }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 28)
    }

    private func button(_ icon: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size * 2.4, height: size * 2.4)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
    }
}

/// The words: the line being sung large and filling in from left to right as it goes, the next two under it, and dots
/// counting you in when a verse is a few seconds off.
private struct KaraokeLyrics: View {
    let lines: [LyricLine]
    let offset: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { _ in
            let now = Player.shared.position + offset + 0.15
            let at = lines.lastIndex { ($0.time ?? 0) <= now }
            let sung = at.map { lines[$0] }
            let next = lines[safe: (at ?? -1) + 1]
            let start = sung?.time ?? 0
            let end = next?.time ?? (start + 4)
            // most of a line's time is singing; the last bit is a breath before the next
            let progress = min(max((now - start) / max((end - start) * 0.85, 0.3), 0), 1)
            let wait = (next?.time ?? now) - now
            VStack(spacing: 22) {
                Spacer()
                if next != nil, sung == nil || (sung?.text.isEmpty ?? true), wait > 0, wait < 4 {
                    CountIn(left: wait)
                }
                FillText(text: sung.map { $0.text.isEmpty ? "♪" : $0.text } ?? "♪", progress: sung == nil ? 0 : progress)
                    .id(sung?.id ?? -1)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                ForEach(Array([next, lines[safe: (at ?? -1) + 2]].compactMap { $0 }.enumerated()), id: \.element.id) { spot, line in
                    Text(line.text.isEmpty ? "♪" : line.text)
                        .font(.inter(spot == 0 ? 24 : 20, .bold))
                        .tracking(-0.8)
                        .foregroundStyle(Color.white.opacity(spot == 0 ? 0.4 : 0.2))
                        .multilineTextAlignment(.center)
                }
                Spacer()
            }
            .padding(.horizontal, 26)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: sung?.id)
        }
    }
}

/// a line in dim white with bright white sweeping over it, left to right
private struct FillText: View {
    let text: String
    let progress: Double

    var body: some View {
        let words = Text(text)
            .font(.inter(36, .heavy))
            .tracking(-1.4)
            .multilineTextAlignment(.center)
        words
            .foregroundStyle(Color.white.opacity(0.3))
            .overlay {
                GeometryReader { geo in
                    words
                        .foregroundStyle(.white)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: geo.size.width * progress)
                        }
                }
            }
            .shadow(color: .white.opacity(0.25 * progress), radius: 12)
    }
}

/// three dots that go out one by one before the singing starts
private struct CountIn: View {
    let left: Double

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { dot in
                Circle()
                    .fill(Color.white.opacity(left > Double(dot) + 0.0 ? 0.9 : 0.2))
                    .frame(width: 10, height: 10)
            }
        }
    }
}
