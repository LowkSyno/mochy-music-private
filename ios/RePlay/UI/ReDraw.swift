import SwiftUI
import UIKit

// ReEditor 3.0's new drawing: lines drawn on the artwork, the shapes it can be cut to, the title and stickers moving, and
// the theme song. The page and the editor's copy of it use the same pieces, so what you see while editing is what you get.

// MARK: - lines

/// finished lines; it fills the artwork's frame
struct ReDrawing: View {
    let lines: [ReStroke]

    var body: some View {
        Canvas { canvas, size in
            for line in lines { ReInkPen.draw(line, in: &canvas, size: size) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// the line under the finger. It's kept outside the editor's own state, so a point only redraws this one line.
@MainActor
@Observable
final class ReInk {
    var line: ReStroke?
}

struct ReInkLine: View {
    let ink: ReInk

    var body: some View {
        ReDrawing(lines: ink.line.map { [$0] } ?? [])
    }
}

enum ReInkPen {
    static func draw(_ s: ReStroke, in canvas: inout GraphicsContext, size: CGSize) {
        guard s.points.count >= 2 else { return }
        let at: [CGPoint] = (0..<(s.points.count / 2)).map {
            CGPoint(x: s.points[$0 * 2] * Double(size.width), y: s.points[$0 * 2 + 1] * Double(size.height))
        }
        let color = Color(argb: s.color)
        let wide = s.size
        if s.brush == .spray {
            spray(at, color, wide, &canvas)
            return
        }
        func dot(_ p: CGPoint, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }
        if at.count == 1 {
            if s.brush == .neon { canvas.fill(dot(at[0], wide * 1.6), with: .color(color.opacity(0.25))) }
            let fill: Color = s.brush == .neon ? .white : color.opacity(s.brush == .marker ? 0.55 : 1)
            canvas.fill(dot(at[0], wide / 2), with: .color(fill))
            return
        }
        // through the middles between the points, so a shaky finger still draws a smooth line
        var path = Path()
        path.move(to: at[0])
        for i in 1..<max(at.count - 1, 1) {
            path.addQuadCurve(to: CGPoint(x: (at[i].x + at[i + 1].x) / 2, y: (at[i].y + at[i + 1].y) / 2), control: at[i])
        }
        path.addLine(to: at[at.count - 1])
        func pull(_ width: Double, _ ink: Color, _ cap: CGLineCap = .round) {
            canvas.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: cap, lineJoin: .round))
        }
        switch s.brush {
        case .pen:
            pull(wide, color)
        case .marker:
            pull(wide * 2.2, color.opacity(0.55), .square)
        case .neon:
            pull(wide * 4.6, color.opacity(0.09))
            pull(wide * 3, color.opacity(0.16))
            pull(wide * 1.8, color.opacity(0.55))
            pull(wide * 0.75, .white)
        case .spray:
            break
        }
    }

    private static func spray(_ at: [CGPoint], _ color: Color, _ wide: Double, _ canvas: inout GraphicsContext) {
        // the same dots every time it's drawn
        var seed = UInt64(at.count &* 31 &+ 7)
        func luck() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 33) / Double(UInt64(1) << 31)
        }
        let r = max(wide * 0.1, 0.7)
        var dots = Path()
        for p in at {
            for _ in 0..<12 {
                let turn = luck() * 2 * .pi
                // more of them near the middle
                let far = wide * 2.4 * luck() * luck()
                dots.addEllipse(in: CGRect(x: p.x + far * cos(turn) - r, y: p.y + far * sin(turn) - r, width: r * 2, height: r * 2))
            }
        }
        canvas.fill(dots, with: .color(color.opacity(0.7)))
    }
}

// MARK: - shapes

/// the outline of a shape the artwork is cut to
struct ReOutline: Shape {
    let kind: AlbumLook.ArtShape

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        switch kind {
        case .full, .square:
            return Path(rect)
        case .card, .wide:
            return Path(roundedRect: rect, cornerRadius: min(w, h) * 0.1, style: .continuous)
        case .circle:
            return Path(ellipseIn: rect)
        case .arch:
            let r = min(w / 2, h)
            let foot = w * 0.05
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + r))
            path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + r), radius: w / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - foot))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - foot, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + foot, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - foot), control: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        case .heart:
            var path = Path()
            path.move(to: p(0.5, 1))
            path.addCurve(to: p(0, 0.31), control1: p(0.34, 0.87), control2: p(0, 0.64))
            path.addCurve(to: p(0.28, 0), control1: p(0, 0.12), control2: p(0.13, 0))
            path.addCurve(to: p(0.5, 0.15), control1: p(0.38, 0), control2: p(0.46, 0.06))
            path.addCurve(to: p(0.72, 0), control1: p(0.54, 0.06), control2: p(0.62, 0))
            path.addCurve(to: p(1, 0.31), control1: p(0.87, 0), control2: p(1, 0.12))
            path.addCurve(to: p(0.5, 1), control1: p(1, 0.64), control2: p(0.66, 0.87))
            path.closeSubpath()
            return path
        }
    }
}

/// The artwork as the look wears it: its light and colours, where it sits, and its effects, over the whole space or cut to
/// a shape on a soft copy of itself. `band` is how tall the space over the title is, `soft` the still that stands behind.
struct ReCover<Picture: View>: View {
    let look: AlbumLook
    let band: CGFloat
    var soft: UIImage? = nil
    var live = true
    @ViewBuilder let picture: Picture

    var body: some View {
        ZStack {
            if look.artShape == .full {
                worn
            } else {
                behind
                GeometryReader { geo in cut(in: geo.size) }
            }
        }
        .overlay { ReEffects(look: look) }
        .overlay { ReAirView(look: look, live: live) }
        .clipped()
        .allowsHitTesting(false)
    }

    // the clear view gives it its size; the picture spills over and is cut off
    private var worn: some View {
        Color.clear
            .overlay { ZStack { picture }.reDrift(look.drift) }
            .scaleEffect(x: look.artFlip ? -1 : 1)
            .reGrade(look)
            .rePlace(look)
            .clipped()
    }

    private var behind: some View {
        Color(white: 0.1)
            .overlay {
                if let still = AlbumExtras.shared.picture(look.artFile) ?? soft {
                    Image(uiImage: still).resizable().scaledToFill().blur(radius: 38, opaque: true).scaleEffect(1.25)
                }
            }
            .overlay { Color.black.opacity(0.34) }
            .reGrade(look)
            .clipped()
    }

    private func cut(in space: CGSize) -> some View {
        let side = min(space.width * 0.58, band * 0.44) * min(max(look.artSize, 0.5), 1.4)
        let shape = ReOutline(kind: look.artShape)
        return worn
            .frame(width: side * look.artShape.across, height: side * look.artShape.high)
            .clipShape(shape)
            .overlay { shape.stroke(Color.white.opacity(0.2), lineWidth: 1) }
            .shadow(color: .black.opacity(0.45), radius: 26, y: 12)
            // under the top bar, over the title
            .position(x: space.width / 2, y: band * 0.42)
    }
}

// MARK: - moving

/// how the title comes in when the page opens
struct ReEntrance: ViewModifier {
    let move: AlbumLook.TitleMove
    @AppStorage(SmoothMode.key) private var smooth = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let here = shown || move == .off || smooth || reduceMotion
        content
            .offset(y: move == .rise && !here ? 30 : 0)
            .scaleEffect(move == .zoom && !here ? 1.4 : 1)
            .blur(radius: move == .focus && !here ? 16 : 0)
            .opacity(here || move == .reveal ? 1 : 0)
            .modifier(ReWipe(on: move == .reveal, open: here))
            .onAppear {
                withAnimation(.spring(response: 0.9, dampingFraction: 0.86).delay(0.15)) { shown = true }
            }
    }
}

/// uncovered from the left, like a curtain; only masked while it's wanted, so a glow isn't cut off otherwise
private struct ReWipe: ViewModifier {
    let on: Bool
    let open: Bool

    func body(content: Content) -> some View {
        if on {
            content.mask(alignment: .leading) {
                GeometryReader { geo in
                    Rectangle().frame(width: open ? geo.size.width + 120 : 0, height: geo.size.height + 120).offset(x: -60, y: -60)
                }
            }
        } else {
            content
        }
    }
}

/// a sticker moving by itself
struct ReStickerMove: ViewModifier {
    let move: ReSticker.Move
    @AppStorage(SmoothMode.key) private var smooth = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .offset(y: move == .float ? (on ? -7 : 7) : 0)
            .scaleEffect(move == .pulse && on ? 1.14 : 1)
            .rotationEffect(.degrees(move == .spin ? (on ? 360 : 0) : move == .wiggle ? (on ? 8 : -8) : 0))
            .onAppear {
                guard move != .still, !smooth, !reduceMotion else { return }
                let pace: Animation = switch move {
                case .spin: .linear(duration: 9).repeatForever(autoreverses: false)
                case .wiggle: .easeInOut(duration: 0.45).repeatForever(autoreverses: true)
                case .pulse: .easeInOut(duration: 0.8).repeatForever(autoreverses: true)
                default: .easeInOut(duration: 2).repeatForever(autoreverses: true)
                }
                withAnimation(pace) { on = true }
            }
    }
}

// MARK: - the theme song

/// plays the page's theme song once per visit: over silence, or over anything when the look says so
struct RePageTheme: ViewModifier {
    let look: AlbumLook
    let songs: [Song]
    @State private var started = false

    func body(content: Content) -> some View {
        content.onChange(of: songs.count, initial: true) {
            guard !started, let theme = look.themeSong, let song = songs.first(where: { $0.id == theme.id }) else { return }
            started = true
            let player = Player.shared
            guard player.current?.id != song.id, look.themeOverMusic || !player.isPlaying else { return }
            player.play(song, in: songs)
        }
    }
}

// MARK: - the page's title, wherever it is

/// the title in its look, or a logo the page already has (Apple Music's drawing of an artist's name) while the look
/// leaves the title alone
struct RePageTitle: View {
    let title: String
    let look: AlbumLook
    let band: CGFloat
    var logo: UIImage? = nil

    var body: some View {
        if look.mode == .normal, let logo {
            Image(uiImage: logo)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: min(260 * look.size, 330), maxHeight: 72 * look.size, alignment: look.frameSide)
                .rotationEffect(.degrees(look.titleTilt))
                .modifier(ReTitlePlace(look: look, band: band))
                .accessibilityLabel(title)
        } else {
            AlbumTitleView(title: title, look: look, band: band)
        }
    }
}

/// a title moved by hand, off its usual place, and how it comes in
struct ReTitlePlace: ViewModifier {
    let look: AlbumLook
    let band: CGFloat

    func body(content: Content) -> some View {
        if band > 0 {
            content
                .modifier(ReEntrance(move: look.titleMove))
                .id(look.titleMove)
                .offset(x: look.titleX * min(UIScreen.main.bounds.width, 500), y: look.titleY * band)
        } else {
            content
        }
    }
}
