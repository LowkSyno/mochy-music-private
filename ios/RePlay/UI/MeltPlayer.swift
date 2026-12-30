import MediaPlayer
import SwiftUI

// Melt: the cover from edge to edge, its foot melting into its own blurred colours, and on those the title, a tinted seek
// bar, three big buttons and one quiet row: lyrics, what you're listening on, the queue. Where the melt ends follows the
// title, so a small phone or the extra lines only ever move it. Android's MeltPlayerStyle; PlayerView lays it out.
// Ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord

enum MeltLook {
    static let button: CGFloat = 46
    static let headButton: CGFloat = 38

    /// eased, so there's no line where the melt starts or stops
    static let melt: [(CGFloat, Double)] = [(0, 0), (0.25, 0.09), (0.5, 0.38), (0.75, 0.78), (0.9, 0.96), (1, 1)]

    /// sharp picture down to a bit under the first words; as tall as the page is wide unless that hangs far below them
    static func reach(words: CGFloat, width: CGFloat, height: CGFloat) -> CGFloat {
        min(max(words * 1.04, min(width, words * 1.4)), height)
    }
}

/// Where Melt's parts sit, each at its own part of the whole screen's height, as Android's Melt has them. On a short iPhone
/// the gaps give way first.
struct MeltPlace {
    let full: CGFloat
    /// the safe area over it
    let top: CGFloat
    let width: CGFloat

    /// the seek bar's row with the times under it; the line runs through its first 28 points
    static let line: CGFloat = 44
    static let buttons: CGFloat = 72

    var side: CGFloat { width * 0.063 }
    private var lineAt: CGFloat { full * 0.698 - 14 }
    var above: CGFloat { max(lineAt - top, 0) }
    var underHead: CGFloat { max(lineAt - full * 0.588 - 21, 0) }
    var overButtons: CGFloat { max(full * 0.812 - Self.buttons / 2 - lineAt - Self.line, 0) }
    var overFoot: CGFloat { max(full * (0.927 - 0.812) - (Self.buttons + MeltLook.button) / 2, 0) }
    var overName: CGFloat { max(full * (0.97 - 0.927) - MeltLook.button / 2 - 7, 0) }
}

/// white words, and the cover's colours for the quiet parts, running from one side of the screen to the other
struct MeltInk: Equatable {
    let ink = Color.white
    var from = Color.white
    var to = Color.white
    var soft: Color { .white.opacity(0.52) }
    var quiet: Color { from.opacity(0.7) }
    var lit: Color { from }

    init(accent: String = "#FFFFFF") {
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        UIColor(Color(hexString: accent)).getRed(&r, green: &g, blue: &b, alpha: &a)
        let most = max(r, g, b)
        // the accent always has some colour in it, even a grey cover's; there it stays white
        let vivid: CGFloat = most > 0 ? (most - min(r, g, b)) / most : 0
        let colour: CGFloat = min(max((vivid - 0.19) / 0.08, 0), 1)
        func white(_ part: CGFloat) -> Color {
            Color(red: Double(1 - (1 - r) * part), green: Double(1 - (1 - g) * part), blue: Double(1 - (1 - b) * part))
        }
        from = white(0.42 * colour)
        to = white(0.72 * colour)
    }

    func across(_ left: Double, _ right: Double) -> LinearGradient {
        LinearGradient(colors: [from.opacity(left), to.opacity(right)], startPoint: .leading, endPoint: .trailing)
    }
}

/// Cuts a border off a cover: the black bars and the smeared strip some uploads carry along an edge, which would show as a
/// line across the top of the screen. A cover that simply has a plain background is left alone. Android's TrimBorder.
enum MeltTrim {
    static func clean(_ image: UIImage) -> UIImage? {
        guard let cg = image.cgImage, cg.width >= 32, cg.height >= 32 else { return nil }
        let scale = min(600 / CGFloat(max(cg.width, cg.height)), 1)
        let w = max(Int(CGFloat(cg.width) * scale), 32), h = max(Int(CGFloat(cg.height) * scale), 32)
        var grey = [UInt8](repeating: 0, count: w * h)
        let drawn: Bool = grey.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        func line(_ count: Int, _ at: (Int) -> Int) -> (light: Int, spread: Int) {
            var low = 255, high = 0, sum = 0, seen = 0
            for i in stride(from: 0, to: count, by: max(count / 64, 1)) {
                let light = Int(grey[at(i)])
                low = min(low, light)
                high = max(high, light)
                sum += light
                seen += 1
            }
            return (sum / max(seen, 1), high - low)
        }
        let top = edge(h * 12 / 100) { y in line(w) { y * w + $0 } }
        let bottom = edge(h * 12 / 100) { y in line(w) { (h - 1 - y) * w + $0 } }
        let left = edge(w * 12 / 100) { x in line(h) { $0 * w + x } }
        let right = edge(w * 12 / 100) { x in line(h) { $0 * w + w - 1 - x } }
        guard top + bottom + left + right > 0 else { return nil }
        let sx = CGFloat(cg.width) / CGFloat(w), sy = CGFloat(cg.height) / CGFloat(h)
        let rect = CGRect(x: CGFloat(left) * sx, y: CGFloat(top) * sy, width: CGFloat(w - left - right) * sx, height: CGFloat(h - top - bottom) * sy)
        return cg.cropping(to: rect.integral).map { UIImage(cgImage: $0) }
    }

    /// how many lines to cut from an edge: plain from side to side, up to where they stop changing on the way in
    static func edge(_ most: Int, _ line: (Int) -> (light: Int, spread: Int)) -> Int {
        guard most > 1 else { return 0 }
        var before = line(0)
        guard before.spread <= 14 else { return 0 }
        var cut = 0
        for i in 1..<most {
            let now = line(i)
            if now.spread > 14 { break }
            if abs(now.light - before.light) >= 4 { cut = i + 1 }
            before = now
        }
        return cut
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
    /// the buttons are away and the moving picture has the whole page
    var filled = false
    let onMoving: (Bool) -> Void

    /// the cover in very few pixels: it's only colour, and stays cheap on any phone
    @State private var tiny: UIImage?
    @State private var glare: Double = 0
    /// the cover without the border it came with, and the cover it was made from
    @State private var clean: (of: ObjectIdentifier, image: UIImage)?
    @State private var pageMoving = false

    private var player: Player { Player.shared }

    var body: some View {
        let end = covered ? 1 : (words > 1 ? words : size.height * 0.55)
        let whole = filled && !covered
        let reach = whole ? size.height : MeltLook.reach(words: covered ? size.width : end, width: size.width, height: size.height)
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
                .opacity(whole ? 0 : pageCanvas != nil && pageMoving && !covered ? 0.8 : 1)
            // then the title at the foot keeps a little shade of its own
            LinearGradient(stops: [.init(color: .clear, location: 0.78), .init(color: .black.opacity(0.55), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .opacity(whole ? 1 : 0)
            // the clock stays readable on a bright cover
            LinearGradient(colors: [.black.opacity(0.24), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 100)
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
                Image(uiImage: clean?.of == ObjectIdentifier(image) ? clean?.image ?? image : image).resizable().scaledToFill()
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
                    // drawn out to more than twice its size, so what follows is the cover's foot and not its bright top again
                    Image(uiImage: tiny).resizable().interpolation(.high).frame(width: size.width, height: reach * 2.4).scaleEffect(y: -1)
                }
                .frame(width: size.width, height: size.height, alignment: .top)
                .clipped()
                .blur(radius: 34, opaque: true)
                .id(ObjectIdentifier(tiny))
                .transition(.opacity)
            }
            // enough shade for white words on a white cover, without greying a dark one
            LinearGradient(stops: [.init(color: .black.opacity(0.1), location: at * 0.7),
                                   .init(color: .black.opacity(0.46 + glare), location: at),
                                   .init(color: .black.opacity(0.62 + glare), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .mask {
            let from = end * 0.68, to = end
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
        Task {
            let trimmed = await Task.detached(priority: .userInitiated) { MeltTrim.clean(cover) }.value
            guard let trimmed, player.cover === cover else { return }
            clean = (ObjectIdentifier(cover), trimmed)
        }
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
    var room = MeltLook.button
    let action: () -> Void

    var body: some View {
        Button(action: action) { MeltGlyph(icon: icon, size: size, tint: tint, dot: dot, room: room) }
            .buttonStyle(Pressable(scale: 0.85))
            .accessibilityLabel(label)
    }
}

struct MeltGlyph: View {
    let icon: String
    var size: CGFloat = 21
    var tint: Color = .white
    var dot = false
    var room = MeltLook.button

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(tint)
            .frame(width: room, height: MeltLook.button)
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
    let width: CGFloat
    let openArtist: () -> Void
    let openInfo: () -> Void
    @ViewBuilder var more: More

    var body: some View {
        let liked = Library.shared.isLiked(song)
        let size = min(max(width * 0.039, 15), 21)
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.inter(size, .bold))
                    .tracking(-0.4)
                    .foregroundStyle(ink.ink)
                    .lineLimit(1)
                    .onTapGesture(perform: openInfo)
                Text(song.artist)
                    .font(.inter(size, .medium))
                    .tracking(-0.4)
                    .foregroundStyle(ink.soft)
                    .lineLimit(1)
                    .onTapGesture(perform: openArtist)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(song.id)
            .transition(.opacity)
            Spacer(minLength: 10)
            MeltButton(icon: liked ? "star.fill" : "star", label: liked ? "Unlike" : "Like", size: 18, tint: ink.ink, room: MeltLook.headButton) {
                Haptics.tap()
                Library.shared.toggleLike(song)
            }
            more
        }
        .padding(.leading, width * 0.063)
        .padding(.trailing, max(width * 0.098 - MeltLook.headButton / 2, 0))
        .frame(height: 42)
    }
}

/// the line being sung, rolling up to the next; nothing at all for a song without timed words
struct MeltLyricLine: View {
    let song: Song
    let ink: MeltInk
    let side: CGFloat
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
                            .font(.inter(15, .semibold))
                            .foregroundStyle(at == nil ? ink.soft : ink.lit)
                            .lineLimit(1)
                            .id(at ?? -1)
                            .transition(.asymmetric(insertion: .offset(y: 11).combined(with: .opacity), removal: .offset(y: -11).combined(with: .opacity)))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(ink.soft)
                    }
                    .padding(.horizontal, side)
                    .padding(.vertical, 4)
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

/// a slim bar in the cover's colours, without a thumb, that gets thicker under your finger, the times close under it
struct MeltSeekBar: View {
    let ink: MeltInk
    let song: Song
    let side: CGFloat
    @State private var scrubbing: Double?
    @State private var width: CGFloat = 1

    private var player: Player { Player.shared }

    var body: some View {
        let total = max(player.duration, 1)
        let known = player.duration > 0
        let shown = scrubbing ?? player.position
        let part = min(max(shown / total, 0), 1)
        VStack(spacing: 0) {
            Capsule()
                .fill(ink.across(0.38, 0.48))
                .overlay(alignment: .leading) {
                    // never shorter than it's thick, so it starts as a dot
                    Capsule().fill(ink.across(0.94, 0.94))
                        .frame(width: max(width * CGFloat(part), scrubbing == nil ? 6 : 9))
                        .animation(scrubbing == nil ? .linear(duration: 0.5) : nil, value: part)
                }
                .clipShape(Capsule())
                .frame(height: scrubbing == nil ? 6 : 9)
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
                Text(player.isLoading && !known ? "Loading" : Song.clock(shown)).foregroundStyle(ink.from.opacity(0.72))
                Spacer()
                Text(known ? "-" + Song.clock(max(player.duration - shown, 0)) : "").foregroundStyle(ink.to.opacity(0.78))
            }
            .font(.inter(10.5, .medium).monospacedDigit())
            .overlay { TrueQualityPill(song: song, ink: ink) }
            .frame(height: 14)
            .offset(y: -6)
        }
        .padding(.horizontal, side)
    }
}

/// Only called lossless when the song really is: one of your own files. The light only runs over those; a good compressed
/// stream says so quietly, and the usual one says nothing. The light is BitChord's, like the player itself.
struct TrueQualityPill: View {
    let song: Song
    let ink: MeltInk

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SmoothMode.key) private var smooth = false

    static func isLossless(_ format: String) -> Bool {
        let words = format.uppercased()
        return ["FLAC", "ALAC", "WAV", "AIFF"].contains { words.contains($0) }
    }

    /// "AAC 256k" is 256
    private static func kbps(_ format: String) -> Int {
        guard let last = format.split(separator: " ").last, last.hasSuffix("k") else { return 0 }
        return Int(last.dropLast()) ?? 0
    }

    var body: some View {
        let format = Player.shared.quality
        // only your own files ever have one of these formats
        if Self.isLossless(format) {
            pill("Your own file, played as it is: \(format)", title: format.contains("Hi-Res") ? "Hi-Res Lossless" : "Lossless") {
                MeltWaves().stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 0.9, lineCap: .round)).frame(width: 15, height: 8)
                Shining(text: format.contains("Hi-Res") ? "Hi-Res Lossless" : "Lossless", still: smooth || reduceMotion)
            }
        } else if Self.kbps(format) >= 240 {
            pill("\(format): very good, but compressed, so not lossless", title: "High Quality") {
                Image(systemName: "headphones").font(.system(size: 9.5, weight: .semibold))
                Text("High Quality")
            }
            .foregroundStyle(Color.white.opacity(0.45))
        }
    }

    private func pill<Label: View>(_ detail: String, title: String, @ViewBuilder label: () -> Label) -> some View {
        Button {
            Haptics.tap()
            Toaster.shared.show(title, detail: detail, icon: "waveform")
        } label: {
            HStack(spacing: 4) { label() }
                .font(.inter(10.5, .medium))
                .padding(.horizontal, 9)
                .frame(height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressable())
    }

    /// words with a light running across them every three seconds
    private struct Shining: View {
        let text: String
        let still: Bool

        var body: some View {
            if still {
                Text(text).foregroundStyle(Color.white.opacity(0.8))
            } else {
                Text(text)
                    .foregroundStyle(Color.white.opacity(0.55))
                    .overlay {
                        TimelineView(.animation(minimumInterval: 1 / 30)) { time in
                            let at = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3
                            Text(text).foregroundStyle(Color.white).mask { Light(at: at) }
                        }
                    }
            }
        }
    }

    private struct Light: View {
        /// 0...1, from before the first letter to past the last
        let at: Double

        var body: some View {
            GeometryReader { box in
                let band = box.size.width * 0.6
                LinearGradient(colors: [.white.opacity(0), .white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: band * 2)
                    .offset(x: -band * 2 + CGFloat(at) * (box.size.width + band * 2))
            }
        }
    }
}

/// four waves running into each other
private struct MeltWaves: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        for i in 0..<4 {
            let x = rect.minX + w * (0.02 + 0.2 * CGFloat(i))
            p.move(to: CGPoint(x: x, y: rect.minY + h * (i == 0 ? 0.9 : 0.1)))
            if i == 0 {
                p.addQuadCurve(to: CGPoint(x: x + w * 0.18, y: rect.minY + h * 0.1), control: CGPoint(x: x + w * 0.05, y: rect.minY + h * 0.1))
            }
            let from: CGFloat = i == 0 ? x + w * 0.18 : x
            p.addCurve(to: CGPoint(x: from + w * 0.22, y: rect.minY + h * 0.9), control1: CGPoint(x: from + w * 0.13, y: rect.minY + h * 0.1),
                       control2: CGPoint(x: from + w * 0.09, y: rect.minY + h * 0.9))
        }
        return p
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
        let touch = MeltPlace.buttons
        // how wide a skip button's two triangles are; play is a little less tall
        let skip = min(max(width * 0.099, 36), 54)
        let unit = skip * 0.82 / GlyphShapes.melt.playSize.height
        let skipUnit = skip / GlyphShapes.melt.pairWidth
        let canGoOn = player.index + 1 < player.queue.count || player.repeatMode == .all
        HStack(spacing: 0) {
            if player.isPodcast {
                seconds(-15, "gobackward.15", touch: touch)
            } else {
                Button {
                    backCycle += 1
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { backPhase = Double(backCycle) }
                    player.previous()
                } label: {
                    SkipGlyph(position: backPhase, target: backCycle, unit: skipUnit, backwards: true, color: ink.ink, shapes: .melt)
                        .frame(width: touch, height: touch).contentShape(Circle())
                }
                .accessibilityLabel("Previous")
            }
            Spacer(minLength: 0)
            Button { player.toggle() } label: {
                PlayGlyph(pause: showsPause, unit: unit, color: ink.ink, shapes: .melt)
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
                    SkipGlyph(position: nextPhase, target: nextCycle, unit: skipUnit, backwards: false, color: ink.ink, shapes: .melt)
                        .frame(width: touch, height: touch).contentShape(Circle())
                }
                .opacity(canGoOn ? 1 : 0.36)
                .disabled(!canGoOn)
                .accessibilityLabel("Next")
            }
        }
        .buttonStyle(TransportPress())
        .padding(.horizontal, max(width * 0.195 - touch / 2, 0))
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
    let side: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
            SystemVolume(tint: UIColor(ink.lit), rest: UIColor(ink.ink).withAlphaComponent(0.26)).frame(height: 28)
            Image(systemName: "speaker.wave.3.fill")
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(ink.soft)
        .padding(.horizontal, side)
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
    let width: CGFloat
    /// between the buttons and the device's name
    let gap: CGFloat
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
        VStack(spacing: gap) {
            HStack(spacing: 0) {
                MeltButton(icon: "quote.bubble", label: "Lyrics", size: 19, tint: page == .lyrics ? .white : ink.quiet, dot: page == .lyrics) { flip(.lyrics) }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    device
                    ForEach(here.prefix(2)) { friend in face(friend) }
                }
                .background(Capsule().fill(ink.ink.opacity(here.isEmpty ? 0 : 0.14)))
                Spacer(minLength: 0)
                MeltButton(icon: "list.bullet", label: "Queue", size: 19, tint: page == .queue ? .white : ink.quiet, dot: page == .queue) { flip(.queue) }
                    .overlay(alignment: .bottomTrailing) {
                        // a small endless sign while more songs keep coming after it
                        if Player.shared.isRadio {
                            Image(systemName: "infinity")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 16, height: 16)
                                .background(Circle().fill(Color(red: 0.22, green: 0.2, blue: 0.23)))
                                .padding(.trailing, 5)
                                .padding(.bottom, 6)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .padding(.horizontal, max(width * 0.214 - MeltLook.button / 2, 0))
            // its room is always there, so nothing jumps when something connects
            Text(named ?? (output.onPhone ? " " : output.title))
                .font(.inter(10.5, .medium))
                .foregroundStyle(ink.soft)
                .lineLimit(1)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: named)
                .padding(.horizontal, 40)
                .frame(height: 14)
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
            MeltGlyph(icon: icon, size: 21, tint: ink.quiet)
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
