import SwiftUI

// What your RePlay card is made of, ported from Android's CardFinish.kt: plain colours, shiny ones that catch the
// light as the card leans, live ones that move on their own, and "Yours" (two colours of your own, still or flowing).
// The names are the same as Android's and get sent to the server as they are, so friends on either phone see the
// same card.

enum CardFinish: String, CaseIterable, Identifiable {
    // plain colours
    case graphite = "GRAPHITE", noir = "NOIR", midnight = "MIDNIGHT", ocean = "OCEAN", aurora = "AURORA", matcha = "MATCHA"
    case lavender = "LAVENDER", sakura = "SAKURA", cherry = "CHERRY", ember = "EMBER", sunset = "SUNSET"
    // shiny
    case holo = "HOLO", silver = "SILVER", gold = "GOLD", pearl = "PEARL"
    // live
    case prism = "PRISM", lava = "LAVA", galaxy = "GALAXY", tide = "TIDE", neon = "NEON"
    // your own
    case custom = "CUSTOM"

    enum Kind { case colour, shiny, live, custom }

    var id: String { rawValue }

    var label: String { self == .custom ? "Yours" : rawValue.capitalized }

    var kind: Kind {
        switch self {
        case .holo, .silver, .gold, .pearl: .shiny
        case .prism, .lava, .galaxy, .tide, .neon: .live
        case .custom: .custom
        default: .colour
        }
    }

    /// the bright metals take dark writing
    var darkText: Bool { self == .silver || self == .gold || self == .pearl }

    func moves(_ custom: CustomFinish) -> Bool { kind == .live || (self == .custom && custom.live) }

    static let key = "rp.cardFinish"
    static let customKey = "rp.cardCustom"
}

/// the "Yours" finish: two hues (0...360) from top to bottom, and whether they slowly flow round
struct CustomFinish: Equatable {
    var hueTop: Double
    var hueBottom: Double
    var live: Bool

    static let standard = CustomFinish(hueTop: 280, hueBottom: 200, live: false)

    var encoded: String { "\(Int(hueTop)),\(Int(hueBottom)),\(live ? 1 : 0)" }

    /// kept dark enough that white writing on the card always reads
    var top: Color { CardColour.hsl(hueTop, 0.62, 0.42) }
    var bottom: Color { CardColour.hsl(hueBottom, 0.62, 0.2) }

    /// a friend's look comes from the server, so anything odd in it falls back
    static func decode(_ raw: String?) -> CustomFinish {
        let parts = (raw ?? "").split(separator: ",").map(String.init)
        guard parts.count >= 3, let top = Double(parts[0]), let bottom = Double(parts[1]), top.isFinite, bottom.isFinite else { return .standard }
        return CustomFinish(hueTop: min(max(top, 0), 360), hueBottom: min(max(bottom, 0), 360), live: parts[2] == "1")
    }
}

/// a card's look as friends see it: the finish, and the colours when it's "Yours"
struct CardLook: Equatable {
    var finish: CardFinish
    var custom: CustomFinish

    static let plain = CardLook(finish: .graphite, custom: .standard)

    /// what gets sent to the server, like Android: AURORA, or CUSTOM|280,200,1
    var wire: String { finish == .custom ? "CUSTOM|\(custom.encoded)" : finish.rawValue }

    /// a friend's look from the server, nil when they haven't sent one
    static func from(wire: String?) -> CardLook? {
        guard let wire, !wire.isEmpty else { return nil }
        let name = wire.split(separator: "|", maxSplits: 1).first.map(String.init) ?? ""
        guard let finish = CardFinish(rawValue: name) else { return nil }
        let rest = wire.contains("|") ? String(wire.split(separator: "|", maxSplits: 1).last ?? "") : ""
        return CardLook(finish: finish, custom: finish == .custom ? CustomFinish.decode(rest) : .standard)
    }

    /// yours, as picked in Settings
    static var mine: CardLook {
        let defaults = UserDefaults.standard
        return CardLook(finish: CardFinish(rawValue: defaults.string(forKey: CardFinish.key) ?? "") ?? .graphite,
                        custom: CustomFinish.decode(defaults.string(forKey: CardFinish.customKey)))
    }

    /// the writing on the card
    var ink: Color { finish.darkText ? Color(red: 0x11 / 255, green: 0x11 / 255, blue: 0x14 / 255) : MochyCardFace.bodyText }
    var mutedInk: Color { finish.darkText ? Color(red: 0x3A / 255, green: 0x3A / 255, blue: 0x40 / 255) : MochyCardFace.mutedText }
}

enum CardColour {
    /// 0xAARRGGBB, the way Android writes its colours
    static func argb(_ value: UInt32) -> Color {
        Color(.sRGB,
              red: Double((value >> 16) & 0xFF) / 255,
              green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255,
              opacity: Double((value >> 24) & 0xFF) / 255)
    }

    static func hsl(_ hue: Double, _ saturation: Double, _ lightness: Double) -> Color {
        let h = (hue.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 360
        let c = (1 - abs(2 * lightness - 1)) * saturation
        let x = c * (1 - abs((h * 6).truncatingRemainder(dividingBy: 2) - 1))
        let m = lightness - c / 2
        var r = 0.0, g = 0.0, b = 0.0
        switch Int(h * 6) {
        case 0: r = c; g = x
        case 1: r = x; g = c
        case 2: g = c; b = x
        case 3: g = x; b = c
        case 4: r = x; b = c
        default: r = c; b = x
        }
        return Color(.sRGB, red: r + m, green: g + m, blue: b + m, opacity: 1)
    }
}

/// Smooth mode (Settings → Customisation): the live finishes and moving pictures hold still
enum SmoothMode {
    static let key = "rp.smoothMode"
    static var on: Bool { UserDefaults.standard.bool(forKey: key) }
}

/// Paints a finish. `sheen` (0...1 across the card) is where the light catches the shiny ones; the live ones tick on
/// their own about 30 times a second while they're on screen, and hold still in smooth mode.
struct CardFinishView: View {
    let look: CardLook
    var sheen: Double = 0.5
    /// the little previews in the picker shimmer on their own clock instead of the card's lean
    var shimmer = false

    @AppStorage(SmoothMode.key) private var smooth = false

    var body: some View {
        if (look.finish.moves(look.custom) || shimmer) && !smooth {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                canvas(time: t, sheen: shimmer ? 0.5 + 0.45 * sin(t * 0.9) : sheen)
            }
        } else {
            canvas(time: 0, sheen: sheen)
        }
    }

    private func canvas(time t: Double, sheen: Double) -> some View {
        Canvas { context, size in
            CardFinishPainter(look: look, size: size).paint(&context, time: t, sheen: sheen)
        }
    }
}

/// draws one frame of a finish, the same way Android's Modifier.cardFinish does
private struct CardFinishPainter {
    let look: CardLook
    let size: CGSize

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var rect: Path { Path(CGRect(origin: .zero, size: size)) }
    private var mid: CGPoint { CGPoint(x: w / 2, y: h / 2) }
    private var maxSide: CGFloat { max(w, h) }

    private func diag(_ colours: UInt32...) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: colours.map(CardColour.argb)), startPoint: .zero, endPoint: CGPoint(x: w, y: h))
    }

    private func stops(_ list: [(Double, UInt32)]) -> GraphicsContext.Shading {
        .linearGradient(Gradient(stops: list.map { .init(color: CardColour.argb($0.1), location: $0.0) }),
                        startPoint: .zero, endPoint: CGPoint(x: w, y: h))
    }

    private func vertical(_ top: UInt32, _ bottom: UInt32) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: [CardColour.argb(top), CardColour.argb(bottom)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h))
    }

    private var base: GraphicsContext.Shading {
        switch look.finish {
        case .graphite: return .color(CardColour.argb(0xFF171717))
        case .noir: return diag(0xFF0B0B0C, 0xFF030303)
        case .midnight: return diag(0xFF243B6B, 0xFF111A33, 0xFF0A0F1F)
        case .ocean: return diag(0xFF0E5C7E, 0xFF0A3148, 0xFF061A2B)
        case .aurora: return diag(0xFF115E58, 0xFF2B2463, 0xFF0F3D2E)
        case .matcha: return diag(0xFF4A6B2E, 0xFF2B401C, 0xFF16210F)
        case .lavender: return diag(0xFF63519A, 0xFF3D3266, 0xFF201B36)
        case .sakura: return diag(0xFF7A3553, 0xFF4A2035, 0xFF2A1420)
        case .cherry: return diag(0xFF8E1630, 0xFF520C1C, 0xFF26050C)
        case .ember: return diag(0xFF7A2E12, 0xFF41170A, 0xFF1E0B05)
        case .sunset: return diag(0xFFB5562C, 0xFF8A2D5A, 0xFF35143F)
        case .holo: return diag(0xFF2C2B36, 0xFF1E1D26)
        case .silver: return stops([(0, 0xFFBFC1C6), (0.35, 0xFFE9EAEE), (0.55, 0xFFA9ABB2), (0.8, 0xFFD7D9DE), (1, 0xFF9C9EA5)])
        case .gold: return stops([(0, 0xFFC9A44A), (0.35, 0xFFF2DA8C), (0.55, 0xFFB38B30), (0.8, 0xFFE6C870), (1, 0xFF9E7826)])
        case .pearl: return stops([(0, 0xFFE9E6EF), (0.4, 0xFFF8F6FB), (0.7, 0xFFDDD8E6), (1, 0xFFEDE9F2)])
        case .prism: return .color(CardColour.argb(0xFF141018))
        case .lava: return vertical(0xFF2E0A14, 0xFF12040A)
        case .galaxy: return diag(0xFF1C1344, 0xFF0B0A22, 0xFF050611)
        case .tide: return vertical(0xFF0D5876, 0xFF07283C)
        case .neon: return .color(CardColour.argb(0xFF09090F))
        case .custom:
            return .linearGradient(Gradient(colors: [look.custom.top, look.custom.bottom]), startPoint: .zero, endPoint: CGPoint(x: w, y: h))
        }
    }

    func paint(_ context: inout GraphicsContext, time t: Double, sheen: Double) {
        context.fill(rect, with: base)
        switch look.finish {
        case .prism:
            // a band of every colour turning slowly behind a dark veil, so the writing stays readable
            spin(&context, colours: Self.prism, degrees: t * 16)
            context.fill(rect, with: .color(.black.opacity(0.34)))
        case .custom where look.custom.live:
            spin(&context, colours: [look.custom.top, look.custom.bottom, look.custom.top, look.custom.bottom], degrees: t * 14)
        case .lava:
            // three warm blobs wandering slowly, like a lava lamp seen from the side
            blob(&context, 0xD9FF6A2B, w * (0.3 + 0.25 * sin(t * 0.5)), h * (0.5 + 0.4 * sin(t * 0.7 + 1)))
            blob(&context, 0xCCFF2E7E, w * (0.7 + 0.2 * sin(t * 0.4 + 2)), h * (0.45 + 0.45 * cos(t * 0.6)))
            blob(&context, 0xB3FFB443, w * (0.5 + 0.35 * cos(t * 0.33 + 4)), h * (0.6 + 0.35 * sin(t * 0.45 + 3)))
            context.fill(rect, with: .color(.black.opacity(0.2)))
        case .galaxy:
            // nebula clouds drifting, and stars twinkling each at its own pace
            blob(&context, 0x8C7B3FE4, w * (0.3 + 0.15 * sin(t * 0.12)), h * (0.4 + 0.2 * cos(t * 0.1)))
            blob(&context, 0x591FB5C9, w * (0.75 + 0.12 * cos(t * 0.09 + 1)), h * (0.7 + 0.15 * sin(t * 0.11)))
            blob(&context, 0x40E45FB0, w * (0.55 + 0.2 * sin(t * 0.07 + 2)), h * (0.15 + 0.1 * sin(t * 0.13 + 3)))
            for star in Self.stars {
                let twinkle = 0.25 + 0.75 * (0.5 + 0.5 * sin(t * star.speed + star.phase))
                let x = star.x * w, y = star.y * h
                context.fill(Path(ellipseIn: CGRect(x: x - star.radius, y: y - star.radius, width: star.radius * 2, height: star.radius * 2)),
                             with: .color(.white.opacity(twinkle)))
            }
        case .tide:
            // three waves rolling across the lower half, the far one slowest
            wave(&context, phase: t * 0.9, y: h * 0.48, height: h * 0.05, cycles: 1.2, colour: 0x4431C6E8)
            wave(&context, phase: t * 1.3 + 2, y: h * 0.6, height: h * 0.06, cycles: 1.6, colour: 0x4420A4C9)
            wave(&context, phase: t * 1.8 + 4, y: h * 0.74, height: h * 0.05, cycles: 2.1, colour: 0x5567E8F9)
        case .neon:
            // a lit edge breathing, with two glows chasing each other round it
            var edge = context
            edge.opacity = 0.55 + 0.3 * sin(t * 2.2)
            edge.stroke(rect, with: .linearGradient(Gradient(colors: [CardColour.argb(0xFF22E4FF), CardColour.argb(0xFFB04CFF), CardColour.argb(0xFFFF2BD6)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: w, y: h)), lineWidth: 4)
            let a = perimeter((t * 0.12).truncatingRemainder(dividingBy: 1))
            let b = perimeter((t * 0.12 + 0.5).truncatingRemainder(dividingBy: 1))
            blob(&context, 0xCC22E4FF, a.x, a.y, scale: 0.55)
            blob(&context, 0xCCFF2BD6, b.x, b.y, scale: 0.55)
        default:
            break
        }
        // a soft glow in one corner, so the colours read as a surface rather than a flat fill
        let glow: Double = look.finish == .graphite ? 0 : (look.finish == .noir || look.finish == .neon ? 0.05 : 0.12)
        if glow > 0 {
            let centre = CGPoint(x: w * 0.15, y: h * 0.1)
            context.fill(rect, with: .radialGradient(Gradient(colors: [.white.opacity(glow), .clear]), center: centre, startRadius: 0, endRadius: maxSide * 0.7))
        }
        shine(&context, sheen: sheen)
    }

    /// the light catching the shiny finishes as the card leans
    private func shine(_ context: inout GraphicsContext, sheen: Double) {
        switch look.finish {
        case .holo:
            // foil: a rainbow band that slides with the light, plus a fainter one going the other way
            let at = min(max(sheen, -0.3), 1.3)
            let span = w * 1.4
            let shift = (at - 0.5) * w
            let foil = Gradient(stops: [.init(color: CardColour.argb(0x00FF6FD8), location: 0), .init(color: CardColour.argb(0x66FF6FD8), location: 0.2),
                                        .init(color: CardColour.argb(0x667FD4FF), location: 0.4), .init(color: CardColour.argb(0x668CF5C8), location: 0.6),
                                        .init(color: CardColour.argb(0x66FFD27A), location: 0.8), .init(color: CardColour.argb(0x00FFD27A), location: 1)])
            context.fill(rect, with: .linearGradient(foil, startPoint: CGPoint(x: shift - span * 0.2, y: 0), endPoint: CGPoint(x: shift + span, y: h)))
            context.fill(rect, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.18), .clear]),
                                                      startPoint: CGPoint(x: w - shift - w * 0.3, y: h), endPoint: CGPoint(x: w - shift + w * 0.2, y: 0)))
        case .silver, .gold, .noir:
            // a bright streak that follows the light
            let centre = min(max(sheen, -0.2), 1.2) * w
            let strength = look.finish == .noir ? 0.07 : (look.finish == .gold ? 0.5 : 0.55)
            context.fill(rect, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(strength), .clear]),
                                                      startPoint: CGPoint(x: centre - w * 0.35, y: 0), endPoint: CGPoint(x: centre + w * 0.15, y: h)))
        case .pearl:
            // mother of pearl: a faint pink and blue shimmer that drifts with the light
            let shift = (min(max(sheen, -0.3), 1.3) - 0.5) * w
            let shimmer = Gradient(stops: [.init(color: .clear, location: 0), .init(color: CardColour.argb(0x30FFB7DA), location: 0.35),
                                           .init(color: CardColour.argb(0x30A9D8FF), location: 0.6), .init(color: .clear, location: 1)])
            context.fill(rect, with: .linearGradient(shimmer, startPoint: CGPoint(x: shift - w * 0.2, y: 0), endPoint: CGPoint(x: shift + w * 1.1, y: h)))
        default:
            // the plain ones keep the soft light that slid across the old card
            let centre = min(max(sheen, -0.2), 1.2) * w
            context.fill(rect, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.07), .clear]),
                                                      startPoint: CGPoint(x: centre - w * 0.35, y: 0), endPoint: CGPoint(x: centre + w * 0.15, y: h)))
        }
    }

    /// a wide band of colours turning round the card's middle
    private func spin(_ context: inout GraphicsContext, colours: [Color], degrees: Double) {
        let reach = maxSide * 1.2
        var turned = context
        turned.translateBy(x: mid.x, y: mid.y)
        turned.rotate(by: .degrees(degrees))
        turned.fill(Path(CGRect(x: -reach, y: -reach, width: reach * 2, height: reach * 2)),
                    with: .linearGradient(Gradient(colors: colours), startPoint: CGPoint(x: -reach, y: 0), endPoint: CGPoint(x: reach, y: 0)))
    }

    /// a soft round light centred on (x, y)
    private func blob(_ context: inout GraphicsContext, _ colour: UInt32, _ x: CGFloat, _ y: CGFloat, scale: CGFloat = 1) {
        let r = maxSide * 0.55 * scale
        let tint = CardColour.argb(colour)
        context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(colors: [tint, tint.opacity(0)]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
    }

    /// a filled sine wave from y down to the bottom
    private func wave(_ context: inout GraphicsContext, phase: Double, y: CGFloat, height: CGFloat, cycles: Double, colour: UInt32) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h))
        let step = max(w / 40, 2)
        var x: CGFloat = 0
        while x <= w + step {
            path.addLine(to: CGPoint(x: x, y: y + height * sin(x / w * cycles * 2 * .pi + phase)))
            x += step
        }
        path.addLine(to: CGPoint(x: w, y: h))
        path.closeSubpath()
        context.fill(path, with: .color(CardColour.argb(colour)))
    }

    /// a point going round the card's edge, u from 0 to 1 is once round
    private func perimeter(_ u: Double) -> CGPoint {
        var d = u * 2 * (w + h)
        if d < w { return CGPoint(x: d, y: 0) }
        d -= w
        if d < h { return CGPoint(x: w, y: d) }
        d -= h
        if d < w { return CGPoint(x: w - d, y: h) }
        d -= w
        return CGPoint(x: 0, y: h - d)
    }

    private static let prism: [Color] = [0xFFFF5F8F, 0xFFFFB35C, 0xFFF9F871, 0xFF6BF5A6, 0xFF5CC8FF, 0xFFA67CFF, 0xFFFF5F8F].map(CardColour.argb)

    private struct Star {
        let x: CGFloat, y: CGFloat, radius: CGFloat, phase: Double, speed: Double
    }

    /// the same 46 stars every time, so the sky doesn't jump about
    private static let stars: [Star] = {
        var seed: UInt64 = 7
        func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(Double(seed >> 33) / Double(UInt64(1) << 31))
        }
        return (0..<46).map { _ in
            Star(x: next(), y: next(), radius: 0.6 + next() * 1.2, phase: Double(next()) * 6.3, speed: 0.8 + Double(next()) * 2.2)
        }
    }()
}

// MARK: - picking one

/// Settings → Customisation → Your card: the finishes in groups as little cards, the picked one ringed and lifted, the
/// live ones moving, and two colour sliders for your own.
struct CardFinishPicker: View {
    @AppStorage(CardFinish.key) private var picked = CardFinish.graphite.rawValue
    @AppStorage(CardFinish.customKey) private var customRaw = ""
    /// a drag on a slider changes this right away and saves when the finger lifts
    @State private var custom = CustomFinish.standard

    private var finish: CardFinish { CardFinish(rawValue: picked) ?? .graphite }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            group("Colours", CardFinish.allCases.filter { $0.kind == .colour })
            group("Shiny", CardFinish.allCases.filter { $0.kind == .shiny })
            group("Live, they move", CardFinish.allCases.filter { $0.kind == .live })
            group("Make your own", [.custom])
            if finish == .custom {
                VStack(alignment: .leading, spacing: 14) {
                    HueSlider(title: "Top colour", hue: custom.hueTop, lightness: 0.42) { custom.hueTop = $0 } done: { save() }
                    HueSlider(title: "Bottom colour", hue: custom.hueBottom, lightness: 0.2) { custom.hueBottom = $0 } done: { save() }
                    SettingsToggleRow(icon: "wind", title: "Make it flow", detail: "The two colours slowly turn round the card",
                                      isOn: Binding(get: { custom.live }, set: { custom.live = $0; save() }))
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(SettingsKit.card))
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeOut(duration: 0.25), value: finish == .custom)
        .onAppear { custom = CustomFinish.decode(customRaw) }
    }

    private func save() {
        customRaw = custom.encoded
        Social.shared.cardChanged()
    }

    private func group(_ title: String, _ finishes: [CardFinish]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.inter(13, .semibold))
                .foregroundStyle(Theme.ink.opacity(0.5))
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(finishes) { option in
                        swatch(option)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func swatch(_ option: CardFinish) -> some View {
        let on = option == finish
        return Button {
            Haptics.tap()
            picked = option.rawValue
            Social.shared.cardChanged()
        } label: {
            VStack(spacing: 8) {
                CardFinishView(look: CardLook(finish: option, custom: custom), shimmer: option.kind == .shiny)
                    .frame(width: 76, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.ink.opacity(on ? 0.95 : 0.12), lineWidth: on ? 2 : 1))
                    .scaleEffect(on ? 1.06 : 1)
                    .offset(y: on ? -4 : 0)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: on)
                Text(option.label)
                    .font(.inter(12, on ? .bold : .medium))
                    .foregroundStyle(Theme.ink.opacity(on ? 1 : 0.55))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// a rounded rainbow track with a thumb in the picked colour; drag or tap anywhere on it
private struct HueSlider: View {
    let title: String
    let hue: Double
    let lightness: Double
    let onHue: (Double) -> Void
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.inter(13, .semibold))
                .foregroundStyle(Theme.ink.opacity(0.5))
            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let thumb: CGFloat = 15
                let x = min(max(hue / 360 * width, thumb), width - thumb)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: (0...12).map { CardColour.hsl(Double($0) * 30, 0.62, lightness) },
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 13)
                    Circle()
                        .fill(CardColour.hsl(hue, 0.62, lightness))
                        .padding(3)
                        .background(Circle().fill(.white))
                        .frame(width: thumb * 2, height: thumb * 2)
                        .offset(x: x - thumb)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let along = Double(min(max(drag.location.x / width, 0), 1))
                        onHue(along * 360)
                    }
                    .onEnded { _ in
                        Haptics.tap()
                        done()
                    })
            }
            .frame(height: 30)
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityValue("\(Int(hue)) degrees")
            .accessibilityAdjustableAction { direction in
                onHue(min(max(hue + (direction == .increment ? 15 : -15), 0), 360))
                done()
            }
        }
    }
}

/// Settings → Your card: your card on top, leaning and moving, with every finish under it
struct CardFinishPage: View {
    private var social: Social { Social.shared }

    var body: some View {
        SettingsPage(title: "Your card", searchable: false) {
            ProfileLeaningCard(name: social.me?.name ?? "You",
                               number: social.me?.friendCode.replacingOccurrences(of: "RP-", with: "") ?? "00000000000",
                               caption: social.me.map { "@\($0.username)" } ?? "your RePlay card")
                .frame(maxWidth: .infinity)
                .padding(.bottom, 26)
            CardFinishPicker()
                .padding(.bottom, 24)
            Text("Friends see your finish on your card, on iPhone and Android.")
                .font(.inter(13, .medium))
                .foregroundStyle(SettingsLook.path)
                .padding(.horizontal, 4)
                .padding(.bottom, 24)
        }
    }
}

/// Settings → Banner
struct BannerPage: View {
    var body: some View {
        SettingsPage(title: "Banner", searchable: false) {
            ProfileBannerPicker()
                .padding(.bottom, 24)
        }
    }
}
