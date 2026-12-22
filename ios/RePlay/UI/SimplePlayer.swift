import AVFoundation
import SwiftUI

// The player in the Simple look: one plain colour from the cover sinking to near black, a square cover, the title with its
// heart, and the usual buttons all in view. PlayerView lays these out and keeps doing everything else (lyrics, the queue,
// the menu and every sheet), so both looks can do the same things.

enum SimplePlayerLook {
    static let side: CGFloat = 24
    static let bottom = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255)
}

struct SimplePlayerBackground: View {
    let tint: Color

    var body: some View {
        LinearGradient(stops: [.init(color: tint, location: 0), .init(color: SimplePlayerLook.bottom, location: 0.78),
                               .init(color: SimplePlayerLook.bottom, location: 1)], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// Where a song's canvas plays: a tall one (Spotify's) fills the page behind the buttons, any other moves in the cover.
enum SimpleCanvas: Equatable {
    case page(URL), cover(URL)

    /// what each one turned out to be, so opening the player again doesn't ask twice
    @MainActor private static var known: [URL: Bool] = [:]

    /// true for one made for a phone's screen (9:16). A stream that doesn't say its shape counts as a cover.
    @MainActor static func fillsPage(_ url: URL) async -> Bool {
        if let hit = known[url] { return hit }
        guard let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
              let (size, turn) = try? await track.load(.naturalSize, .preferredTransform) else { return false }
        let box = CGRect(origin: .zero, size: size).applying(turn)
        let tall = box.width > 0 && box.width / max(box.height, 1) < 0.7
        if known.count > 200 { known.removeAll() }
        known[url] = tall
        return tall
    }
}

/// the canvas edge to edge, shaded at both ends so the writing and the buttons stay easy to read
struct SimpleCanvasPage: View {
    let url: URL
    let backup: URL?
    let onMoving: (Bool) -> Void
    @State private var moving = false

    var body: some View {
        MovingCoverLayer(url: url, backup: backup) { on in
            moving = on
            onMoving(on)
        }
        .overlay {
            LinearGradient(stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .black.opacity(0.08), location: 0.2),
                                   .init(color: .black.opacity(0.12), location: 0.5), .init(color: .black.opacity(0.78), location: 0.82),
                                   .init(color: .black.opacity(0.86), location: 1)], startPoint: .top, endPoint: .bottom)
                .opacity(moving ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// the way down, what it's playing from, and the menu
struct SimplePlayerHeader<MenuButton: View>: View {
    let song: Song
    let room: String?
    let close: () -> Void
    @ViewBuilder var menu: MenuButton

    var body: some View {
        HStack(spacing: 8) {
            Button(action: close) { SimpleGlyph(icon: "chevron.down", size: 20) }
                .buttonStyle(Pressable(scale: 0.85))
                .accessibilityLabel("Close player")
            Text(room ?? song.album ?? "")
                .font(.inter(13, .semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            menu
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
    }
}

/// an icon with nothing behind it, on a spot big enough for a thumb
struct SimpleGlyph: View {
    let icon: String
    var size: CGFloat = 20
    var opacity: Double = 1
    /// a small dot under it while it's on
    var dot = false

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Color.white.opacity(opacity))
            .frame(width: 44, height: 44)
            .overlay(alignment: .bottom) {
                if dot { Circle().fill(Color.white).frame(width: 4, height: 4).padding(.bottom, 3) }
            }
            .contentShape(Rectangle())
    }
}

/// the cover, as wide as the page unless a short screen leaves less room; the music video takes its place while it plays
struct SimplePlayerCover: View {
    let song: Song
    /// the canvas moving over the still, when there's one for this spot
    var canvas: URL?
    /// true while a canvas fills the page: the cover steps aside, but its spot stays for swiping songs
    var hidden = false

    private var player: Player { Player.shared }

    var body: some View {
        let video = VideoMode.shared
        let showsVideo = video.isOn && !player.isPodcast && video.look == .playing
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                ZStack {
                    if let image = player.cover {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Artwork(url: song.artworkLarge, corner: 0)
                    }
                    if let canvas { MovingCoverLayer(url: canvas, backup: player.movingCoverBackup).id(canvas) }
                    if video.isOn, !player.isPodcast {
                        VideoSurface(fill: true)
                            .opacity(showsVideo ? 1 : 0)
                            .allowsHitTesting(false)
                    }
                }
                .opacity(hidden ? 0 : 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .animation(.easeInOut(duration: 0.3), value: showsVideo)
            .contentShape(Rectangle())
            .id(song.id)
            .accessibilityLabel("Cover of \(song.title)")
    }
}

struct SimplePlayerTitle: View {
    let song: Song
    /// a small cover beside it, while the canvas has the big one's place
    var showsCover = false
    let openArtist: () -> Void
    let openInfo: () -> Void

    var body: some View {
        let liked = Library.shared.isLiked(song)
        HStack(spacing: 12) {
            if showsCover {
                Artwork(url: song.artworkSmall, corner: 5)
                    .frame(width: 48, height: 48)
                    .transition(.opacity)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.inter(22, .bold))
                    .tracking(-0.6)
                    .lineLimit(1)
                    .onTapGesture(perform: openInfo)
                Text(song.artist)
                    .font(.inter(16, .medium))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .lineLimit(1)
                    .onTapGesture(perform: openArtist)
            }
            Spacer(minLength: 0)
            Button { Library.shared.toggleLike(song) } label: {
                SimpleGlyph(icon: liked ? "heart.fill" : "heart", size: 24)
            }
            .buttonStyle(Pressable(scale: 0.85))
            .accessibilityLabel(liked ? "Unlike" : "Like")
        }
        .padding(.leading, SimplePlayerLook.side)
        .padding(.trailing, SimplePlayerLook.side - 10)
    }
}

/// shuffle, back, play, forward, repeat; an episode gets its 15 and 30 second skips instead
struct SimpleTransport: View {
    private var player: Player { Player.shared }

    var body: some View {
        let canGoOn = player.index + 1 < player.queue.count || player.repeatMode == .all
        HStack(spacing: 0) {
            if player.isPodcast {
                button("gobackward.15", "Back 15 seconds", size: 28) { player.skip(by: -15) }
                Spacer(minLength: 0)
                playButton
                Spacer(minLength: 0)
                button("goforward.30", "Forward 30 seconds", size: 28) { player.skip(by: 30) }
            } else {
                Button { player.toggleShuffle() } label: {
                    SimpleGlyph(icon: "shuffle", opacity: player.shuffled ? 1 : 0.6, dot: player.shuffled)
                }
                .accessibilityLabel(player.shuffled ? "Shuffle on" : "Shuffle off")
                Spacer(minLength: 0)
                button("backward.end.fill", "Previous", size: 28) { player.previous() }
                Spacer(minLength: 0)
                playButton
                Spacer(minLength: 0)
                button("forward.end.fill", "Next", size: 28) { player.next() }
                    .opacity(canGoOn ? 1 : 0.36)
                    .disabled(!canGoOn)
                Spacer(minLength: 0)
                Button { player.cycleRepeat() } label: {
                    SimpleGlyph(icon: player.repeatMode == .one ? "repeat.1" : "repeat", opacity: player.repeatMode == .off ? 0.6 : 1,
                                dot: player.repeatMode != .off)
                }
                .accessibilityLabel(player.repeatMode == .off ? "Repeat off" : player.repeatMode == .one ? "Repeating this song" : "Repeating all")
            }
        }
        .buttonStyle(Pressable(scale: 0.88))
        .padding(.horizontal, player.isPodcast ? 60 : SimplePlayerLook.side - 12)
    }

    private var playButton: some View {
        Button { player.toggle() } label: {
            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 27, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 66, height: 66)
                .background(Circle().fill(Color.white))
        }
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
    }

    private func button(_ icon: String, _ label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 56, height: 56)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

/// where it plays, the lyrics, share and the queue. Lyrics and the queue stay lit while they're open; tap again to go back
struct SimplePlayerFoot: View {
    let song: Song
    @Binding var page: PlayerView.Page
    let pickOutput: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: pickOutput) { SimpleGlyph(icon: "airplayaudio", opacity: 0.7) }
                .accessibilityLabel("Play on another device")
            Spacer(minLength: 0)
            Button { flip(.lyrics) } label: {
                SimpleGlyph(icon: "quote.bubble", opacity: page == .lyrics ? 1 : 0.7, dot: page == .lyrics)
            }
            .accessibilityLabel("Lyrics")
            if let url = song.shareURL {
                ShareLink(item: url, message: Text("\(song.title) · \(song.artist)")) {
                    SimpleGlyph(icon: "square.and.arrow.up", opacity: 0.7)
                }
                .accessibilityLabel("Share")
            }
            Button { flip(.queue) } label: {
                SimpleGlyph(icon: "list.bullet", opacity: page == .queue ? 1 : 0.7, dot: page == .queue)
            }
            .accessibilityLabel("Queue")
        }
        .buttonStyle(Pressable(scale: 0.85))
        .padding(.horizontal, SimplePlayerLook.side - 12)
    }

    private func flip(_ to: PlayerView.Page) {
        Haptics.tap()
        withAnimation(.easeInOut(duration: 0.25)) { page = page == to ? .main : to }
    }
}
