import SwiftUI

// A little phone showing the app in one of its two looks, for the welcome screen and Settings → App style. Android's
// LookPhone.kt, with everything drawn in hundredths of the phone's width.

enum LookArt {
    /// how wide a little phone is for its height
    static let aspect: CGFloat = 100.0 / 206.0
    static let glows: [Color] = [rgb(0x8A5CFF), rgb(0xFF5C9E), rgb(0x2FD3C6)]
    /// what the pages of the welcome screen sit on
    static let page = rgb(0x101014)

    static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

struct LookPhone: View {
    let simple: Bool
    /// false holds it still
    var moving = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SmoothMode.key) private var smooth = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: simple || !moving || reduceMotion || smooth)) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 900)
            Canvas { canvas, size in
                let pen = LookPen(canvas: canvas, u: size.width / 100)
                let edge = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 14 * pen.u, style: .continuous)
                var inside = pen
                inside.canvas.clip(to: edge)
                if simple { inside.simpleHome() } else { inside.replayHome(CGFloat(time)) }
                pen.canvas.stroke(edge, with: .color(.white.opacity(0.2)), lineWidth: 1.6 * pen.u)
            }
        }
        .aspectRatio(LookArt.aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct LookPen {
    var canvas: GraphicsContext
    let u: CGFloat

    private static let bone = Color.white.opacity(0.9)
    private static let dim = Color.white.opacity(0.4)
    private static let covers: [(UInt32, UInt32)] = [
        (0xFF8A4C, 0xD6336C), (0x4C8DFF, 0x2B2E83), (0x34C98E, 0x0F5C5B),
        (0xFFD166, 0xE76F51), (0xB983FF, 0x5A2A9D), (0xFF6B9D, 0x7A1F5C),
    ]

    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * u, y: y * u) }

    private func shape(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x * u, y: y * u, width: w * u, height: h * u), cornerRadius: r * u)
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: Color) {
        canvas.fill(shape(x, y, w, h, r), with: .color(color))
    }

    private func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        canvas.fill(Path(ellipseIn: CGRect(x: (x - r) * u, y: (y - r) * u, width: r * 2 * u, height: r * 2 * u)), with: .color(color))
    }

    private func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color, _ strength: Double) {
        let light = GraphicsContext.Shading.radialGradient(Gradient(colors: [color.opacity(strength), color.opacity(0)]),
                                                           center: at(x, y), startRadius: 0, endRadius: r * u)
        canvas.fill(Path(ellipseIn: CGRect(x: (x - r) * u, y: (y - r) * u, width: r * 2 * u, height: r * 2 * u)), with: light)
    }

    /// a made up cover: two colours and a dot
    private func cover(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat, _ r: CGFloat, _ kind: Int) {
        let pair = Self.covers[kind % Self.covers.count]
        let paint = Gradient(colors: [LookArt.rgb(pair.0), LookArt.rgb(pair.1)])
        canvas.fill(shape(x, y, side, side, r), with: .linearGradient(paint, startPoint: at(x, y), endPoint: at(x + side, y + side)))
        dot(x + side * (kind % 2 == 0 ? 0.62 : 0.4), y + side * 0.45, side * 0.2, .white.opacity(0.3))
    }

    private func glass(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ strength: Double) {
        box(x, y, w, h, r, .white.opacity(strength))
        let rim = Gradient(colors: [.white.opacity(0.4), .white.opacity(0.06)])
        canvas.stroke(shape(x, y, w, h, r), with: .linearGradient(rim, startPoint: at(x, y), endPoint: at(x, y + h)), lineWidth: 0.7 * u)
    }

    func replayHome(_ t: CGFloat) {
        box(0, 0, 100, 206, 0, LookArt.rgb(0x08070C))
        let a: CGFloat = t * 2 * .pi / 9
        glow(26 + 14 * cos(a), 26 + 9 * sin(a), 74, LookArt.glows[0], 0.75)
        glow(82 + 12 * sin(a), 48 + 14 * cos(a), 66, LookArt.glows[1], 0.6)
        glow(46 + 22 * cos(a + 2), 148 + 12 * sin(a), 70, LookArt.glows[2], 0.42)

        box(9, 19, 24, 2.6, 1.3, Self.dim)
        box(9, 25, 56, 7.5, 3, Self.bone)
        dot(86, 25, 5, .white.opacity(0.32))

        jumpBackIn(t)

        var x: CGFloat = 8
        for (i, w) in [CGFloat(24), 30, 20].enumerated() {
            glass(x, 95, w, 9, 4.5, i == 0 ? 0.3 : 0.12)
            box(x + 5, 98.6, w - 10, 2, 1, i == 0 ? Self.bone : Self.dim)
            x += w + 4
        }

        box(9, 112, 38, 4.6, 2.3, Self.bone)
        for i in 0..<3 { cover(8 + CGFloat(i) * 41, 121, 37, 8, i + 4) }

        glass(8, 163, 84, 15, 5, 0.18)
        cover(10, 165, 11, 3, 3)
        box(25, 167.5, 30, 2.8, 1.4, Self.bone)
        box(25, 172.3, 18, 2.2, 1.1, Self.dim)
        dot(84, 170.5, 2.6, Self.bone)
        glass(8, 181, 84, 15, 7.5, 0.18)
        box(10, 183, 16, 11, 5.5, .white.opacity(0.24))
        for i in 0..<5 { dot(18 + CGFloat(i) * 16, 188.5, 2.5, i == 0 ? Self.bone : Self.dim) }
    }

    /// the big card, with light sweeping over it and the music itself
    private func jumpBackIn(_ t: CGFloat) {
        let card = shape(8, 41, 84, 48, 10)
        let paint = Gradient(colors: [LookArt.rgb(0xFF7A59), LookArt.rgb(0xD63BA0), LookArt.rgb(0x6A3DF0)])
        canvas.fill(card, with: .linearGradient(paint, startPoint: at(8, 41), endPoint: at(92, 89)))
        let shift: CGFloat = (t * 0.22).truncatingRemainder(dividingBy: 1.6) - 0.3
        let sweep = Gradient(colors: [.clear, .white.opacity(0.22), .clear])
        canvas.fill(card, with: .linearGradient(sweep, startPoint: at(8 + 84 * shift, 41), endPoint: at(30 + 84 * shift, 89)))
        cover(14, 48, 34, 6, 3)
        box(53, 53, 30, 5, 2.5, Self.bone)
        box(53, 61, 20, 3, 1.5, .white.opacity(0.6))
        glow(59, 76, 12, .white, 0.5)
        dot(59, 76, 6.4, .white)
        var play = Path()
        play.move(to: at(57.2, 72.9))
        play.addLine(to: at(62.2, 76))
        play.addLine(to: at(57.2, 79.1))
        play.closeSubpath()
        canvas.fill(play, with: .color(LookArt.rgb(0x1A1022)))
        for i in 0..<5 {
            let step = CGFloat(i)
            let h: CGFloat = 3 + 6 * (0.5 + 0.5 * sin(t * 5 + step * 1.3))
            box(72 + step * 3.2, 76 - h / 2, 1.7, h, 0.85, .white.opacity(0.85))
        }
    }

    func simpleHome() {
        box(0, 0, 100, 206, 0, LookArt.rgb(0x231541))
        glow(100, 84, 90, LookArt.rgb(0x35127A), 0.8)
        glow(0, 0, 80, LookArt.rgb(0x40344F), 0.8)
        box(8, 19, 24, 5.6, 2, Self.bone)
        dot(88, 21.8, 4.4, Self.dim)
        for row in 0..<4 {
            for column in 0..<2 {
                let x: CGFloat = 6 + CGFloat(column) * 44.8
                let y: CGFloat = 31 + CGFloat(row) * 14.6
                box(x, y, 43.2, 13, 2.8, .white.opacity(0.12))
                cover(x, y, 13, 2.8, row * 2 + column)
                box(x + 16, y + 5.2, 20 - CGFloat((row + column) % 3) * 4, 2.6, 1.3, Self.bone)
            }
        }
        box(6, 94, 50, 8.6, 4.3, .white.opacity(0.1))
        box(6.8, 94.8, 17, 7, 3.5, Self.bone)
        box(29, 97.4, 8, 1.8, 0.9, Self.dim)
        box(42, 97.4, 10, 1.8, 0.9, Self.dim)
        box(8, 109, 42, 4.2, 1.6, Self.bone)
        for i in 0..<2 {
            let x: CGFloat = 6 + CGFloat(i) * 56
            let pair = Self.covers[i == 0 ? 4 : 0]
            let paint = Gradient(colors: [LookArt.rgb(pair.0), LookArt.rgb(pair.1)])
            canvas.fill(shape(x, 117, 53, 70, 3.2), with: .linearGradient(paint, startPoint: at(x, 117), endPoint: at(x + 53, 187)))
        }
        let shade = Gradient(colors: [.clear, LookArt.rgb(0x1A1030)])
        canvas.fill(shape(0, 150, 100, 56, 0), with: .linearGradient(shade, startPoint: at(0, 150), endPoint: at(0, 186)))
        glass(53, 163, 42, 13, 6.5, 0.18)
        box(54.4, 164.4, 13, 10.2, 5.1, .white.opacity(0.24))
        for i in 0..<3 { dot(61 + CGFloat(i) * 13, 169.5, 2.4, i == 0 ? Self.bone : Self.dim) }
        glass(5, 180, 90, 15, 7.5, 0.18)
        cover(9, 182.2, 10.6, 2.2, 3)
        box(24, 184.4, 28, 2.8, 1.4, Self.bone)
        box(24, 189.2, 17, 2.2, 1.1, Self.dim)
        dot(76, 187.5, 2.6, Self.bone)
        dot(86, 187.5, 2.6, Self.bone)
    }
}
