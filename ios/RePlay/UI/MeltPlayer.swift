import MediaPlayer
import SwiftUI

// Melt: the cover from edge to edge, its foot melting into its own blurred colours, and on those the title, a tinted seek
// bar, three big buttons and one quiet row: lyrics, what you're listening on, the queue. Where the melt ends follows the
// title, so a small phone or the extra lines only ever move it. Android's MeltPlayerStyle; PlayerView lays it out.

enum MeltLook {
    static let side: CGFloat = 26
    /// how far a small round button's icon sits inside it, so icons line up with the words' edges
    static let inset: CGFloat = 12
    static let button: CGFloat = 46

    /// eased, so there's no line where the melt starts or stops
    static let melt: [(CGFloat, Double)] = [(0, 0), (0.25, 0.09), (0.5, 0.38), (0.75, 0.78), (0.9, 0.96), (1, 1)]

    /// sharp picture down to a bit under the first words; as tall as the page is wide unless that hangs far below them
    static func reach(words: CGFloat, width: CGFloat, height: CGFloat) -> CGFloat {
        min(max(words * 1.12, min(width, words * 1.4)), height)
    }
}

/// the cover's colours, light enough to read on them: words, and the lit parts
struct MeltInk: Equatable {
    var ink = Color.white
    var lit = Color.white
    var soft: Color { ink.opacity(0.72) }

    init(accent: String = "#FFFFFF") {
        ink = Self.white(toward: accent, 0.1)
        lit = Self.white(toward: accent, 0.42)
    }

    private static func white(toward hex: String, _ part: CGFloat) -> Color {
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        UIColor(Color(hexString: hex)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Color(red: Double(1 - (1 - r) * part), green: Double(1 - (1 - g) * part), blue: Double(1 - (1 - b) * part))
    }
}

/// The cover (still, moving, or the music video), then its own blurred colours over it: clear at the top and solid where
/// the words begin.
struct MeltPicture: View {
    let song: Song
    /// where the words start, from the top of the screen
    let words: CGFloat
    let size: CGSize
    /// a canvas the shape of the phone fills the page; any other one moves inside the cover's spot
    var pageCanvas: URL?
    var coverCanvas: URL?
    var showsVideo = false
    /// lyrics or the queue are open: only the colours
    var covered = false
    let onMoving: (Bool) -> Void

    /// the cover in very few pixels: it's only colour, and stays cheap on any phone
    @State private var tiny: UIImage?
    @State private var glare: Double = 0
    @State private var pageMoving = false

    private var player: Player { Player.shared }

    var body: some View {
        let end = covered ? 1 : (words > 1 ? words : size.height * 0.55)
        let reach = MeltLook.reach(words: covered ? size.width : end, width: size.width, height: size.height)
        ZStack(alignment: .top) {
            Color.black
            if !covered { picture(reach: reach).transition(.opacity) }
            if let pageCanvas, !covered {
                MovingCoverLayer(url: pageCanvas, backup: player.movingCoverBackup) { on in
                    pageMoving = on
                    onMoving(on)
                }
                .id(pageCanvas)
                .frame(width: size.width, height: size.height)
                .clipped()
            }
            colours(reach: reach, end: end)
                // a tall moving cover fills the page, so the colours let a little of it through
                .opacity(pageCanvas != nil && pageMoving && !covered ? 0.8 : 1)
            // the clock and the grip stay readable on a bright cover
            LinearGradient(colors: [.black.opacity(0.34), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 120)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { shrink() }
        .onChange(of: player.cover) { shrink() }
        .onChange(of: pageCanvas) { pageMoving = false }
    }

    private func picture(reach: CGFloat) -> some View {
        ZStack {
            if let image = player.cover {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Artwork(url: song.artworkLarge, corner: 0)
            }
            if let coverCanvas {
                MovingCoverLayer(url: coverCanvas, backup: player.movingCoverBackup).id(coverCanvas)
            }
            if VideoMode.shared.isOn, !player.isPodcast {
                VideoSurface(fill: true).opacity(showsVideo ? 1 : 0)
            }
        }
        .frame(width: size.width, height: reach)
        .clipped()
        .animation(.easeInOut(duration: 0.45), value: showsVideo)
        .id(song.id)
        .transition(.opacity)
    }

    /// the blurred cover where the sharp one lies, then the same mirrored under it, so the colours carry on from its edge
    private func colours(reach: CGFloat, end: CGFloat) -> some View {
        let height = max(size.height, 1)
        let at = min(max(end / height, 0.02), 0.9)
        return ZStack(alignment: .top) {
            Color(hexString: "#17131C")
            if let tiny {
                VStack(spacing: 0) {
                    soft(tiny, reach: reach)
                    soft(tiny, reach: reach).scaleEffect(y: -1)
                }
                .frame(width: size.width, height: size.height, alignment: .top)
                .clipped()
                .blur(radius: 34, opaque: true)
                .id(ObjectIdentifier(tiny))
                .transition(.opacity)
            }
            // enough shade for white words on a white cover, without greying a dark one
            LinearGradient(stops: [.init(color: .black.opacity(0.1), location: at * 0.7),
                                   .init(color: .black.opacity(0.36 + glare), location: at),
                                   .init(color: .black.opacity(0.52 + glare), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .mask {
            let from = end * 0.52, to = end * 1.02
            LinearGradient(stops: MeltLook.melt.map { step in
                Gradient.Stop(color: .black.opacity(step.1), location: min((from + (to - from) * step.0) / height, 1))
            }, startPoint: .top, endPoint: .bottom)
        }
    }

    private func soft(_ image: UIImage, reach: CGFloat) -> some View {
        Image(uiImage: image)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size.width, height: reach)
            .clipped()
    }

    private func shrink() {
        guard let cover = player.cover else { return }
        let small = cover.squareThumbnail(40)
        withAnimation(.easeInOut(duration: 0.7)) {
            tiny = small
            glare = Covers.brightness(of: small) * 0.24
        }
    }
}

/// one icon with nothing behind it, on a spot big enough for a thumb
struct MeltButton: View {
    let icon: String
    let label: String
    var size: CGFloat = 21
    var tint: Color = .white
    var dot = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { MeltGlyph(icon: icon, size: size, tint: tint, dot: dot) }
            .buttonStyle(Pressable(scale: 0.85))
            .accessibilityLabel(label)
    }
}

struct MeltGlyph: View {
    let icon: String
    var size: CGFloat = 21
    var tint: Color = .white
    var dot = false

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(tint)
            .frame(width: MeltLook.button, height: MeltLook.button)
            .overlay(alignment: .bottom) {
                if dot { Circle().fill(tint).frame(width: 4, height: 4).padding(.bottom, 4) }
            }
            .contentShape(Rectangle())
    }
}

/// the title and artist, a star to like it, and the menu
struct MeltHead<More: View>: View {
    let song: Song
    let ink: MeltInk
    let openArtist: () -> Void
    let openInfo: () -> Void
    @ViewBuilder var more: More

    var body: some View {
        let liked = Library.shared.isLiked(song)
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title)
                    .font(.inter(24, .bold))
                    .tracking(-0.6)
                    .foregroundStyle(ink.ink)
                    .lineLimit(1)
                    .onTapGesture(perform: openInfo)
                Text(song.artist)
                    .font(.inter(18, .medium))
                    .tracking(-0.3)
                    .foregroundStyle(ink.soft)
                    .lineLimit(1)
                    .onTapGesture(perform: openArtist)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(song.id)
            .transition(.opacity)
            Spacer(minLength: 10)
            MeltButton(icon: liked ? "star.fill" : "star", label: liked ? "Unlike" : "Like", tint: liked ? ink.lit : ink.ink) {
                Haptics.tap()
                Library.shared.toggleLike(song)
            }
            more
        }
        .padding(.leading, MeltLook.side)
        .padding(.trailing, MeltLook.side - MeltLook.inset)
    }
}

/// the line being sung, rolling up to the next; nothing at all for a song without timed words
struct MeltLyricLine: View {
    let song: Song
    let ink: MeltInk
    let open: () -> Void
    @State private var lines: [LyricLine] = []

    var body: some View {
        VStack(spacing: 0) {
            if lines.first?.time != nil {
                let now = Player.shared.position + 0.35
                let at = lines.lastIndex { ($0.time ?? 0) <= now && !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
                Button(action: open) {
                    HStack(spacing: 8) {
                        // before the first word it waits there, a little quieter
                        Text(lines[safe: at ?? 0]?.text ?? "")
                            .font(.inter(16, .semibold))
                            .foregroundStyle(at == nil ? ink.soft : ink.lit)
                            .lineLimit(1)
                            .id(at ?? -1)
                            .transition(.asymmetric(insertion: .offset(y: 11).combined(with: .opacity), removal: .offset(y: -11).combined(with: .opacity)))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(ink.soft)
                    }
                    .padding(.horizontal, MeltLook.side)
                    .padding(.top, 12)
                    .contentShape(Rectangle())
                    .animation(.easeInOut(duration: 0.32), value: at)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the lyrics")
                .transition(.opacity)
            }
        }
        .task(id: song.id) {
            lines = []
            let found = await Lyrics.shared.lines(for: song)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.3)) { lines = found } }
        }
    }
}

/// a plain bar in the cover's colour that gets thicker under your finger, the times under it
struct MeltSeekBar: View {
    let ink: MeltInk
    let song: Song
    @State private var scrubbing: Double?
    @State private var width: CGFloat = 1

    private var player: Player { Player.shared }

    var body: some View {
        let total = max(player.duration, 1)
        let known = player.duration > 0
        let shown = scrubbing ?? player.position
        let part = min(max(shown / total, 0), 1)
        VStack(spacing: 1) {
            Capsule()
                .fill(ink.ink.opacity(0.26))
                .overlay(alignment: .leading) {
                    Rectangle().fill(ink.lit)
                        .frame(width: width * CGFloat(part))
                        .animation(scrubbing == nil ? .linear(duration: 0.5) : nil, value: part)
                }
                .clipShape(Capsule())
                .frame(height: scrubbing == nil ? 6 : 11)
                .frame(height: 28)
                .animation(.spring(response: 0.28, dampingFraction: 0.72), value: scrubbing == nil)
                .onGeometryChange(for: CGFloat.self) { max($0.size.width, 1) } action: { width = $0 }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { scrubbing = Double(min(max($0.location.x / width, 0), 1)) * total }
                        .onEnded { _ in
                            if let scrubbing { player.seek(to: scrubbing) }
                            scrubbing = nil
                        }
                )
                .accessibilityElement()
                .accessibilityLabel("Song position")
                .accessibilityValue("\(Song.clock(player.position)) of \(Song.clock(player.duration))")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: player.seek(to: min(player.position + 10, max(player.duration - 1, 0)))
                    case .decrement: player.seek(to: max(player.position - 10, 0))
                    @unknown default: break
                    }
                }
            HStack {
                Text(player.isLoading && !known ? "Loading" : Song.clock(shown))
                Spacer()
                Text(known ? "-" + Song.clock(max(player.duration - shown, 0)) : "")
            }
            .font(.inter(12, .semibold).monospacedDigit())
            .foregroundStyle(ink.soft)
            .overlay { TrueQualityPill(song: song, ink: ink) }
            .frame(height: 22)
        }
        .padding(.horizontal, MeltLook.side)
    }
}

/// Only there when the song really is lossless: one of your own files that is. What streams is never called that.
struct TrueQualityPill: View {
    let song: Song
    let ink: MeltInk

    static func isLossless(_ format: String) -> Bool {
        let words = format.uppercased()
        return ["FLAC", "ALAC", "WAV", "AIFF"].contains { words.contains($0) }
    }

    var body: some View {
        let format = Player.shared.quality
        if MyFiles.isFile(song.id), Self.isLossless(format) {
            Button {
                Haptics.tap()
                Toaster.shared.show("Lossless", detail: "Your own file, played as it is: \(format)", icon: "waveform")
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "waveform").font(.system(size: 10, weight: .bold)).foregroundStyle(ink.lit)
                    Text("Lossless").font(.inter(11, .semibold)).foregroundStyle(ink.ink)
                }
                .padding(.horizontal, 9)
                .frame(height: 20)
                .background(Capsule().fill(ink.ink.opacity(0.14)))
            }
            .buttonStyle(Pressable())
        }
    }
}

/// back, play and forward, big, with the same moving shapes as Re:Play's player
struct MeltTransport: View {
    let ink: MeltInk
    let width: CGFloat

    @State private var showsPause = false
    @State private var squash: CGFloat = 1
    @State private var backCycle = 0
    @State private var nextCycle = 0
    @State private var backPhase: Double = 0
    @State private var nextPhase: Double = 0

    private var player: Player { Player.shared }

    var body: some View {
        let touch = min(max(width * 0.23, 68), 96)
        // the shapes' own units: play is 131 of them tall
        let unit = touch * 0.56 / TransportShapes.playSize.height
        let canGoOn = player.index + 1 < player.queue.count || player.repeatMode == .all
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            if player.isPodcast {
                seconds(-15, "gobackward.15", touch: touch)
            } else {
                Button {
                    backCycle += 1
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { backPhase = Double(backCycle) }
                    player.previous()
                } label: {
                    SkipGlyph(position: backPhase, target: backCycle, unit: unit * 0.92, backwards: true, color: ink.ink)
                        .frame(width: touch, height: touch).contentShape(Circle())
                }
                .accessibilityLabel("Previous")
            }
            Spacer(minLength: 0)
            Button { player.toggle() } label: {
                PlayGlyph(pause: showsPause, unit: unit, color: ink.ink)
                    .scaleEffect(squash)
                    .frame(width: touch, height: touch).contentShape(Circle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Spacer(minLength: 0)
            if player.isPodcast {
                seconds(30, "goforward.30", touch: touch)
            } else {
                Button {
                    nextCycle += 1
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { nextPhase = Double(nextCycle) }
                    player.next()
                } label: {
                    SkipGlyph(position: nextPhase, target: nextCycle, unit: unit * 0.92, backwards: false, color: ink.ink)
                        .frame(width: touch, height: touch).contentShape(Circle())
                }
                .opacity(canGoOn ? 1 : 0.36)
                .disabled(!canGoOn)
                .accessibilityLabel("Next")
            }
            Spacer(minLength: 0)
        }
        .buttonStyle(TransportPress())
        .padding(.horizontal, 14)
        .onAppear { showsPause = player.isPlaying }
        .onChange(of: player.isPlaying) { _, _ in swap() }
    }

    private func swap() {
        withAnimation(.easeIn(duration: 0.11)) {
            squash = 0.5
        } completion: {
            showsPause = Player.shared.isPlaying
            withAnimation(.spring(response: 0.31, dampingFraction: 0.34)) { squash = 1 }
        }
    }

    private func seconds(_ by: Double, _ icon: String, touch: CGFloat) -> some View {
        Button { player.skip(by: by) } label: {
            Image(systemName: icon).font(.system(size: 34, weight: .semibold)).foregroundStyle(ink.ink)
                .frame(width: touch, height: touch).contentShape(Circle())
        }
        .accessibilityLabel(by < 0 ? "Back 15 seconds" : "Forward 30 seconds")
    }
}

/// the phone's own volume, in the cover's colour
struct MeltVolume: View {
    let ink: MeltInk

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
            SystemVolume(tint: UIColor(ink.lit), rest: UIColor(ink.ink).withAlphaComponent(0.26)).frame(height: 28)
            Image(systemName: "speaker.wave.3.fill")
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(ink.soft)
        .padding(.horizontal, MeltLook.side)
        .padding(.top, 8)
    }
}

private struct SystemVolume: UIViewRepresentable {
    let tint: UIColor
    let rest: UIColor

    func makeUIView(context: Context) -> MPVolumeView { MPVolumeView(frame: .zero) }

    func updateUIView(_ view: MPVolumeView, context: Context) {
        guard let slider = view.subviews.compactMap({ $0 as? UISlider }).first else { return }
        slider.minimumTrackTintColor = tint
        slider.maximumTrackTintColor = rest
    }
}

/// Lyrics, what it's playing on (with friends' faces when they're on the same song) and the queue, the device's name under
/// them. Hold the device to pick its own icon.
struct MeltFoot: View {
    @Binding var page: PlayerView.Page
    let song: Song
    let ink: MeltInk
    let showsFriends: Bool
    let pickOutput: () -> Void
    /// a tap on a face says whose it is, in the device's place for a moment
    @State private var named: String?

    private var output: OutputNow { OutputNow.shared }

    private var friends: [Friend] {
        guard showsFriends, !Player.shared.isPodcast else { return [] }
        return Social.shared.friends.filter { $0.listening?.id == song.id }
    }

    var body: some View {
        let here = friends
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                MeltButton(icon: "quote.bubble", label: "Lyrics", tint: page == .lyrics ? ink.lit : ink.soft, dot: page == .lyrics) { flip(.lyrics) }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    device
                    ForEach(here.prefix(2)) { friend in face(friend) }
                }
                .background(Capsule().fill(ink.ink.opacity(here.isEmpty ? 0 : 0.14)))
                Spacer(minLength: 0)
                MeltButton(icon: "list.bullet", label: "Queue", tint: page == .queue ? ink.lit : ink.soft, dot: page == .queue) { flip(.queue) }
                    .overlay(alignment: .topTrailing) {
                        // a small endless sign while more songs keep coming after it
                        if Player.shared.isRadio {
                            Image(systemName: "infinity")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(.black.opacity(0.8))
                                .frame(width: 20, height: 14)
                                .background(Capsule().fill(ink.lit))
                                .padding(.top, 5)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .padding(.horizontal, MeltLook.side + 12)
            // its room is always there, so nothing jumps when something connects
            Text(named ?? (output.onPhone ? " " : output.title))
                .font(.inter(12, .medium))
                .foregroundStyle(ink.soft)
                .lineLimit(1)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: named)
                .padding(.horizontal, MeltLook.side)
                .frame(height: 16)
        }
        .task(id: named) {
            guard named != nil else { return }
            try? await Task.sleep(for: .seconds(2.6))
            if !Task.isCancelled { named = nil }
        }
    }

    private var device: some View {
        let icon = OutputIcon.symbol(output.look)
        return Button(action: pickOutput) {
            MeltGlyph(icon: icon, size: 22, tint: output.onPhone ? ink.soft : ink.lit)
        }
        .buttonStyle(Pressable(scale: 0.85))
        .contextMenu { if !output.onPhone { OutputIconMenu() } }
        .accessibilityLabel("Playing on \(output.title)")
        .accessibilityHint("Opens the list of speakers and headphones")
    }

    private func face(_ friend: Friend) -> some View {
        Button {
            named = "\(friend.profile.name) is on this song too"
        } label: {
            Avatar(name: friend.profile.name, data: Social.shared.avatars[friend.profile.id], size: 28)
        }
        .buttonStyle(Pressable(scale: 0.9))
        .padding(.trailing, 8)
        .accessibilityLabel("\(friend.profile.name) is on this song too")
    }

    private func flip(_ to: PlayerView.Page) {
        Haptics.tap()
        withAnimation(.easeInOut(duration: 0.3)) { page = page == to ? .main : to }
    }
}

enum OutputIcon {
    @MainActor private static var known: [OutputLook: String] = [:]

    /// the first of a look's symbols that this iOS has
    @MainActor static func symbol(_ look: OutputLook) -> String {
        if let hit = known[look] { return hit }
        let found = look.symbols.first { UIImage(systemName: $0) != nil } ?? "hifispeaker"
        known[look] = found
        return found
    }
}

/// the connected device's own icon, remembered for it
struct OutputIconMenu: View {
    var body: some View {
        let output = OutputNow.shared
        Section("Icon for \(output.title)") {
            Button { output.pick(nil) } label: {
                Label("Automatic", systemImage: output.pickedLook == nil ? "checkmark" : "wand.and.stars")
            }
            ForEach(OutputLook.allCases.filter { $0 != .phone }) { look in
                Button { output.pick(look) } label: { Label(look.label, systemImage: OutputIcon.symbol(look)) }
            }
        }
    }
}
