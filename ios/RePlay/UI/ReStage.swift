import SwiftUI

// ReEditor 2.0's drawing: what a dressed-up album page puts on screen, shared by the page and the editor's live copy of
// it, so what you see while editing is what you get.

// MARK: - the artwork

/// the artwork's own light and colours: brightness, contrast, colour, warmth, blur, or two colours in place of its own
struct ReGrade: ViewModifier {
    let look: AlbumLook

    func body(content: Content) -> some View {
        if look.isGraded {
            let duo = look.duoDark != nil && look.duoLight != nil
            content
                .saturation(duo ? 0 : 1 + look.saturation)
                .contrast(1 + look.contrast * 0.6 + (duo ? 0.2 : 0))
                .brightness(look.light * 0.35)
                .colorMultiply(warm)
                .blur(radius: look.blur * 28)
                .scaleEffect(1 + look.blur * 0.16)
                .overlay {
                    if duo, let light = look.duoLight { Color(argb: light).blendMode(.multiply) }
                }
                .overlay {
                    if duo, let dark = look.duoDark { Color(argb: dark).blendMode(.lighten) }
                }
                .compositingGroup()
        } else {
            content
        }
    }

    private var warm: Color {
        let w = look.warmth
        return w >= 0 ? Color(red: 1, green: 1 - 0.1 * w, blue: 1 - 0.36 * w) : Color(red: 1 + 0.34 * w, green: 1 + 0.08 * w, blue: 1)
    }
}

extension View {
    func reGrade(_ look: AlbumLook) -> some View { modifier(ReGrade(look: look)) }

    /// Moves and zooms the artwork in its frame. It zooms in by itself as far as a move needs, so an edge never shows.
    func rePlace(_ look: AlbumLook) -> some View {
        let zoom = max(look.artZoom, 1 + 2 * max(abs(look.artX), abs(look.artY)))
        return visualEffect { content, proxy in
            content
                .scaleEffect(zoom)
                .offset(x: look.artX * proxy.size.width, y: look.artY * proxy.size.height)
        }
    }

    /// The bottom of the artwork melting into the page: into its colour, or see-through when the page has more than one.
    @ViewBuilder func reMelt(_ look: AlbumLook, into page: Color) -> some View {
        let fade = look.fadeStops
        if look.livePage {
            mask {
                LinearGradient(stops: [.init(color: .black, location: fade.start),
                                       .init(color: .black.opacity(0.22), location: fade.mid),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        } else {
            overlay {
                LinearGradient(stops: [.init(color: page.opacity(0), location: fade.start),
                                       .init(color: page.opacity(0.78), location: fade.mid),
                                       .init(color: page, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

// MARK: - behind the songs

/// the page itself: one colour, a fade into a second one, and slow light moving through it
struct RePageBack: View {
    let look: AlbumLook
    let page: Color
    @AppStorage(SmoothMode.key) private var smooth = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            page
            if let second = look.background2 {
                LinearGradient(stops: [.init(color: page, location: 0.3), .init(color: Color(argb: second), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            if look.aura {
                TimelineView(.animation(minimumInterval: 1 / 20, paused: smooth || reduceMotion)) { context in
                    glow(at: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func glow(at t: Double) -> some View {
        let colors = [look.tertiaryColor, look.background2.map { Color(argb: $0) }, look.lyricsColor, look.primaryColor].compactMap { $0 }
        let used = colors.isEmpty ? [Color.white] : Array(colors.prefix(3))
        return Canvas { canvas, size in
            for (index, color) in used.enumerated() {
                let i = Double(index)
                let x = Double(size.width) * (0.5 + 0.42 * sin(t / 7 + i * 2.1))
                let y = Double(size.height) * (0.55 + 0.32 * cos(t / 9 + i * 1.7))
                let reach = Double(size.width) * 0.75
                let spot = CGRect(x: x - reach, y: y - reach, width: reach * 2, height: reach * 2)
                canvas.fill(Path(ellipseIn: spot),
                            with: .radialGradient(Gradient(colors: [color.opacity(0.3), color.opacity(0)]),
                                                  center: CGPoint(x: x, y: y), startRadius: 0, endRadius: reach))
            }
        }
    }
}

// MARK: - in the air

/// snow, rain, embers and friends over the artwork. Every piece's path comes from its number and the time, so there's
/// nothing to keep track of.
struct ReAirView: View {
    let look: AlbumLook
    var live = true
    @AppStorage(SmoothMode.key) private var smooth = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if look.air != .none {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: smooth || reduceMotion || !live)) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
                Canvas { canvas, size in
                    let count = Int(14 + 90 * look.airAmount)
                    for index in 0..<count { piece(index, at: t, in: size, canvas: &canvas) }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// a number between 0 and 1 that's always the same for the same piece
    private func luck(_ index: Int, _ salt: Double) -> Double {
        let v = sin(Double(index) * 127.1 + salt * 311.7) * 43758.5453
        return v - v.rounded(.down)
    }

    private func piece(_ index: Int, at t: Double, in size: CGSize, canvas: inout GraphicsContext) {
        let a = luck(index, 1), b = luck(index, 2), c = luck(index, 3)
        let w = Double(size.width), h = Double(size.height)
        /// 0 at the start of its trip, 1 at the end, over and over
        func trip(_ seconds: Double) -> Double { (t / seconds + b).truncatingRemainder(dividingBy: 1) }
        func dot(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }

        switch look.air {
        case .none:
            break
        case .snow:
            let p = trip(7 + 8 * c)
            let x = a * w + sin(t * (0.4 + c) + a * 9) * 18
            canvas.fill(dot(x, p * (h + 20) - 10, 1.2 + 2.6 * c), with: .color(.white.opacity(0.35 + 0.55 * c)))
        case .rain:
            let p = trip(0.7 + 0.6 * c)
            let x = a * (w + 60) - p * 40
            let y = p * (h + 60) - 40
            var line = Path()
            line.move(to: CGPoint(x: x, y: y))
            line.addLine(to: CGPoint(x: x - 3, y: y + 14 + 16 * c))
            canvas.stroke(line, with: .color(.white.opacity(0.14 + 0.24 * c)), lineWidth: 1.1)
        case .embers:
            let p = trip(4 + 5 * c)
            let x = a * w + sin(t * (0.8 + c) + a * 7) * 22
            let y = h - p * h * (0.6 + 0.4 * c)
            let color = Color(red: 1, green: 0.35 + 0.45 * c, blue: 0.12)
            let shine = sin(p * .pi)
            canvas.fill(dot(x, y, 4.5 + 3 * c), with: .color(color.opacity(0.16 * shine)))
            canvas.fill(dot(x, y, 1 + 1.4 * c), with: .color(color.opacity(0.95 * shine)))
        case .stars:
            let shine = pow(max(sin(t * (0.5 + 1.3 * c) + a * 20), 0), 3)
            let r = 1.5 + 4 * c
            let x = a * w, y = b * h * 0.85
            var star = Path()
            star.move(to: CGPoint(x: x, y: y - r))
            star.addQuadCurve(to: CGPoint(x: x + r, y: y), control: CGPoint(x: x, y: y))
            star.addQuadCurve(to: CGPoint(x: x, y: y + r), control: CGPoint(x: x, y: y))
            star.addQuadCurve(to: CGPoint(x: x - r, y: y), control: CGPoint(x: x, y: y))
            star.addQuadCurve(to: CGPoint(x: x, y: y - r), control: CGPoint(x: x, y: y))
            canvas.fill(star, with: .color(.white.opacity(0.12 + 0.88 * shine)))
        case .dust:
            let x = a * w + sin(t / (5 + 6 * c) + a * 8) * 40
            let y = b * h + cos(t / (6 + 5 * a) + c * 8) * 34
            let shine = 0.5 + 0.5 * sin(t * (0.3 + c) + b * 9)
            canvas.fill(dot(x, y, 0.8 + 1.6 * c), with: .color(Color(red: 1, green: 0.95, blue: 0.82).opacity(0.6 * shine)))
        case .bubbles:
            guard index % 3 == 0 else { return }
            let p = trip(8 + 7 * c)
            let r = 4 + 13 * c
            let x = a * w + sin(t * 0.7 + a * 9) * 16
            let y = h + 20 - p * (h + 50)
            canvas.stroke(dot(x, y, r), with: .color(.white.opacity(0.4)), lineWidth: 1)
            canvas.fill(dot(x - r * 0.35, y - r * 0.4, r * 0.16), with: .color(.white.opacity(0.7)))
        case .petals:
            guard index % 2 == 0 else { return }
            let p = trip(8 + 7 * c)
            let x = a * (w + 80) - p * 70 + sin(t * (0.6 + c) + a * 8) * 24
            let y = p * (h + 40) - 20
            var petal = canvas
            petal.translateBy(x: x, y: y)
            petal.rotate(by: .radians(t * (0.5 + c) + a * 6))
            let wide = 4 + 5 * abs(cos(t * (0.7 + b) + c * 5))
            petal.fill(Path(ellipseIn: CGRect(x: -wide / 2, y: -5.5, width: wide, height: 11)),
                       with: .color(Color(red: 1, green: 0.68 + 0.16 * c, blue: 0.79).opacity(0.85)))
        }
    }
}

// MARK: - stickers

/// everything stuck on the artwork; it fills the artwork's frame
struct ReStickers: View {
    let stickers: [ReSticker]
    /// the one being moved in the editor, with a line round it
    var selected: String? = nil
    var tap: ((String) -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            ForEach(stickers) { sticker in
                ReStickerView(sticker: sticker)
                    .modifier(ReStickerMove(move: sticker.move ?? .still))
                    .id(sticker.move ?? .still)
                    .padding(8)
                    .overlay {
                        if sticker.id == selected {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white, style: StrokeStyle(lineWidth: 1.5 / max(sticker.scale, 0.3), dash: [6, 4]))
                                .shadow(color: .black.opacity(0.5), radius: 2)
                        }
                    }
                    .contentShape(Rectangle())
                    .scaleEffect(sticker.scale)
                    .rotationEffect(.degrees(sticker.angle))
                    .onTapGesture { tap?(sticker.id) }
                    .position(x: sticker.x * geo.size.width, y: sticker.y * geo.size.height)
            }
        }
        .allowsHitTesting(tap != nil)
    }
}

private struct ReStickerView: View {
    let sticker: ReSticker

    var body: some View {
        let color = Color(argb: sticker.color)
        Group {
            switch sticker.kind {
            case .words:
                Text(sticker.value)
                    .font(ReFonts.shared.font(sticker.font, size: 30) ?? .inter(30, .black))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(color)
                    .fixedSize()
            case .symbol:
                Image(systemName: sticker.value)
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(color)
            case .picture:
                if let picture = AlbumExtras.shared.picture(sticker.value) {
                    Image(uiImage: picture).resizable().scaledToFit().frame(width: 150, height: 150)
                }
            }
        }
        .shadow(color: sticker.glow ? color.opacity(0.9) : .clear, radius: 12)
        .accessibilityLabel(sticker.kind == .words ? sticker.value : "Sticker")
    }
}

// MARK: - the title's letters

/// words filled the way the look says: plain, fading between two colours, only their outline, or a light passing over
struct ReLetters: View {
    let look: AlbumLook
    let text: Text
    var font: Font
    var tracking: CGFloat = 0
    var spacing: CGFloat = 4

    @AppStorage(SmoothMode.key) private var smooth = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let ink = look.primaryColor ?? .white
        Group {
            switch look.titleFill {
            case .plain:
                words.foregroundStyle(ink)
            case .gradient:
                let second = look.titleColor2.map { Color(argb: $0) } ?? look.tertiaryColor ?? ink.opacity(0.45)
                words.foregroundStyle(LinearGradient(colors: [ink, second], startPoint: .topLeading, endPoint: .bottomTrailing))
            case .outline:
                ZStack {
                    ForEach(0..<12, id: \.self) { step in
                        let turn = Double(step) / 12 * 2 * .pi
                        words.offset(x: cos(turn) * 1.4, y: sin(turn) * 1.4).accessibilityHidden(true)
                    }
                    words.blendMode(.destinationOut)
                }
                .foregroundStyle(ink)
                .compositingGroup()
            case .shine:
                words
                    .foregroundStyle(ink.opacity(0.72))
                    .overlay {
                        TimelineView(.animation(minimumInterval: 1 / 30, paused: smooth || reduceMotion)) { context in
                            // across in about a second and a half, then a rest
                            let part = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 1.6
                            LinearGradient(colors: [.clear, .white, .clear],
                                           startPoint: UnitPoint(x: part * 1.6 - 0.6, y: 0.2), endPoint: UnitPoint(x: part * 1.6, y: 0.8))
                        }
                        .mask { words }
                        .accessibilityHidden(true)
                    }
            }
        }
        .shadow(color: look.titleGlow > 0 ? (look.titleColor2.map { Color(argb: $0) } ?? ink).opacity(0.9 * look.titleGlow) : .clear,
                radius: 22 * look.titleGlow)
    }

    private var words: some View {
        text
            .font(font)
            .tracking(tracking + look.titleSpacing * 6)
            .textCase(look.titleCaps ? .uppercase : nil)
            .lineSpacing(spacing)
            .lineLimit(3)
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(look.textSide)
    }
}

extension AlbumLook {
    var textSide: TextAlignment {
        switch titleSide {
        case .left: .leading
        case .middle: .center
        case .right: .trailing
        }
    }
    var stackSide: HorizontalAlignment {
        switch titleSide {
        case .left: .leading
        case .middle: .center
        case .right: .trailing
        }
    }
    var frameSide: Alignment {
        switch titleSide {
        case .left: .leading
        case .middle: .center
        case .right: .trailing
        }
    }
}

// MARK: - Play

/// the Play button's looks, in the shape and fill picked in the ReEditor. `auto` is the cover's own colour.
struct RePlayLabel: View {
    let look: AlbumLook
    let auto: Color?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.buttonShape.corner, style: .continuous)
        let fill = look.tertiaryColor ?? auto
        HStack(spacing: 6) {
            Image(systemName: "play.fill").font(.system(size: 15, weight: .semibold))
            Text("Play").font(.inter(16, .bold)).tracking(-0.6)
        }
        .foregroundStyle(ink(fill))
        .padding(.leading, 17)
        .padding(.trailing, 21)
        .frame(height: 33)
        .background {
            switch look.buttonFill {
            case .solid: shape.fill(fill ?? Theme.pillFill)
            case .glass: shape.fill(.ultraThinMaterial).overlay(shape.fill((fill ?? .white).opacity(0.22)))
            case .line: shape.strokeBorder(fill ?? .white, lineWidth: 1.8)
            }
        }
        .contentShape(Rectangle())
    }

    private func ink(_ fill: Color?) -> Color {
        switch look.buttonFill {
        case .solid: look.tertiary.map(\.writing) ?? (fill == nil ? Theme.pillInk : .white)
        case .glass: look.primaryColor ?? .white
        case .line: fill ?? .white
        }
    }
}
