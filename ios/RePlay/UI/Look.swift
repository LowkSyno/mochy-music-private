import SwiftUI
import UIKit

// Light or dark, like the Android app's sun and moon switch (Settings -> Customisation). Mochy's own dark unless you
// pick light, or let the phone decide; then the pages drawn for both go light: Home, Search, Library and Settings.
// The player keeps its cover's colours, and every other page stays dark exactly as it was made, so a page nobody has
// redrawn yet can never show white writing on white paper.

/// Android's light palette: a soft silver paper, white cards and near-black ink, the dark look turned over
enum LightUi {
    static let paper = UIColor(red: 0xF2 / 255, green: 0xF2 / 255, blue: 0xF4 / 255, alpha: 1)
    static let ink = UIColor(red: 0x11 / 255, green: 0x11 / 255, blue: 0x13 / 255, alpha: 1)
    static let muted = UIColor(red: 0x6E / 255, green: 0x6E / 255, blue: 0x76 / 255, alpha: 1)
    /// a picked chip, a soft fill, the circle behind a small icon
    static let soft = UIColor(red: 0xE4 / 255, green: 0xE4 / 255, blue: 0xE9 / 255, alpha: 1)
    static let line = UIColor(red: 0xDC / 255, green: 0xDC / 255, blue: 0xE1 / 255, alpha: 1)
}

extension Color {
    /// One colour on Mochy's dark and another on its light. Anything not drawn light (the player, the pages that stay
    /// dark, a dark corner of a light page) gets the dark one, exactly as it always was.
    static func look(_ dark: UIColor, _ light: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? light : dark })
    }
}

@MainActor @Observable
final class AppLook {
    static let shared = AppLook()
    static let key = "rp.look"

    enum Mode: String, CaseIterable {
        /// Mochy's own dark, as the app has always been
        case dark
        case light
        /// light or dark with the phone
        case phone
    }

    private(set) var mode: Mode
    /// the phone's own light or dark, for "Match my phone"; read each time the app comes forward
    private(set) var phoneLight = false
    /// the light pages on screen right now
    private var showing: Set<UUID> = []
    /// Home's dark cover is under the clock, so the clock and battery stay white over it
    private var heroUnderBar = false
    private var observer: NSObjectProtocol?

    private init() {
        mode = Mode(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .dark
        observer = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                AppLook.shared.readPhone()
            }
        }
    }

    /// whether the pages drawn for both are light right now
    var isLight: Bool { mode == .light || (mode == .phone && phoneLight) }

    /// What the window itself is drawn as: the clock and battery, menus, alerts and the keyboard follow it. Light only
    /// while a light page is the one on screen, so the clock is never white on the silver paper or black on a cover.
    var windowScheme: ColorScheme { isLight && !showing.isEmpty && !heroUnderBar ? .light : .dark }

    func set(_ mode: Mode) {
        readPhone()
        guard mode != self.mode else { return }
        self.mode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.key)
    }

    /// the phone's own setting; the window has its own, so this asks the scene the window sits in
    func readPhone() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
        let light = scene.traitCollection.userInterfaceStyle == .light
        if light != phoneLight { phoneLight = light }
    }

    fileprivate func shown(_ id: UUID) { showing.insert(id) }
    fileprivate func gone(_ id: UUID) { showing.remove(id) }

    func setHeroUnderBar(_ under: Bool) {
        if under != heroUnderBar { heroUnderBar = under }
    }
}

/// A page drawn for both looks: light while the app is light, dark as made otherwise. It tells the window while it's
/// on screen, so the clock and battery turn dark over its paper.
private struct LightPage: ViewModifier {
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, AppLook.shared.isLight ? .light : .dark)
            .onAppear { AppLook.shared.shown(id) }
            .onDisappear { AppLook.shared.gone(id) }
    }
}

extension View {
    /// a page drawn for both looks (Home, Search, Library, Settings)
    func lightPage() -> some View { modifier(LightPage()) }

    /// A page opened from a light page that stays Mochy's dark: what a link carries from its page doesn't reach it.
    /// A light page inside it turns itself light again.
    func darkPage() -> some View { environment(\.colorScheme, .dark) }

    /// a sheet or full screen cover that stays Mochy's dark, menus and keyboard included, whatever it opens over
    func darkSheet() -> some View { environment(\.colorScheme, .dark).preferredColorScheme(.dark) }
}

extension Theme {
    /// Mochy's dark page colour on its own, for a sheet that stays dark wherever it opens
    static var night: Color { Color(uiColor: AppTheme.shared.palette.night) }
}

/// The window's own light or dark (the clock and battery, menus, alerts and the keyboard). Everything drawn inside keeps
/// Mochy's dark unless a page asks for light.
struct WindowLook: ViewModifier {
    func body(content: Content) -> some View {
        content.preferredColorScheme(AppLook.shared.windowScheme)
    }
}

// MARK: - Settings → Customisation → Light & dark

/// Android's Light & dark card: the title, a line on what changes, the big word for what it is now and the glass sun
/// and moon switch, then Match my phone under it.
struct LookCard: View {
    private var look: AppLook { AppLook.shared }

    var body: some View {
        let light = look.isLight
        SettingsSearchable(words: ["Light & dark mode", "Light mode", "Dark mode", "Theme", "Appearance"]) {
            ZStack(alignment: .topLeading) {
                Text("Light & dark")
                    .font(.inter(15, .semibold))
                    .tracking(-0.45)
                    .foregroundStyle(Theme.ink.opacity(0.9))
                    .padding(.leading, 22)
                    .padding(.top, 22)
                Text(light ? "Home, Library, Search and Settings go light. The player keeps its cover's colours"
                           : "Mochy's own dark. Slide the moon over to the sun for light")
                    .font(.inter(11, .medium))
                    .foregroundStyle(Theme.ink.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 22)
                    .padding(.top, 52)
                    .padding(.trailing, 160)
                Text(light ? "Light" : "Dark")
                    .font(.inter(32, .bold))
                    .tracking(-1.44)
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.opacity)
                    .padding(.leading, 22)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                LookSwitch(light: light) { toLight, spot in
                    LookWash.run(from: spot) { look.set(toLight ? .light : .dark) }
                }
                .padding(.trailing, 22)
                .padding(.top, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            }
            .frame(height: 187)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(SettingsKit.card))
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.bottom, 11)

        SettingsGroupCard {
            SettingsToggleRow(icon: "iphone", title: "Match my phone",
                              detail: look.mode == .phone ? "Turns with your iPhone's dark mode" : nil,
                              isOn: Binding(get: { look.mode == .phone }, set: { on in
                                  // leaving the phone's lead keeps whatever it was showing, so nothing jumps
                                  let mode: AppLook.Mode = on ? .phone : (look.isLight ? .light : .dark)
                                  LookWash.run(from: nil) { look.set(mode) }
                              }))
        }
    }
}

/// The light and dark switch, like Android's: a glass pill with a lens that slides between a small sun and a small
/// moon, squeezing round as it goes while the moon inside it is eclipsed and comes out the other side as the sun.
/// Tap it, or drag the lens across.
struct LookSwitch: View {
    /// what the app is now
    let light: Bool
    /// the lens was sent to the other side; `spot` is the middle of the switch on screen, for the wash
    let onFlip: (_ light: Bool, _ spot: CGPoint?) -> Void

    /// where the lens is headed, or sits: 0 is dark with the lens on the moon at the right, 1 light on the sun at the left
    @State private var rest: CGFloat?
    @State private var run: LensRun?
    /// the lens under a finger, and where it was when the finger came down
    @State private var held: CGFloat?
    @State private var grabbed: CGFloat?
    @State private var spot = SpotBox()

    private let width: CGFloat = 124
    private let height: CGFloat = 56

    var body: some View {
        TimelineView(.animation(paused: run == nil)) { timeline in
            let raw = place(at: timeline.date)
            Canvas { context, size in
                LookSwitchArt.draw(&context, size: size, raw: raw)
            }
        }
        .frame(width: width, height: height)
        .background {
            GeometryReader { geo in
                let frame = geo.frame(in: .global)
                Color.clear
                    .onAppear { spot.rect = frame }
                    .onChange(of: frame) { _, now in spot.rect = now }
            }
        }
        .contentShape(Capsule())
        .onTapGesture { commit(toLight: target < 0.5) }
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { drag in
                    let from = grabbed ?? place(at: Date())
                    if grabbed == nil {
                        grabbed = from
                        run = nil
                    }
                    // the sun is on the left, so moving left goes toward light
                    let travel = max((width - LookSwitchArt.pad * 2) * 0.46, 1)
                    held = min(max(from - drag.translation.width / travel, 0), 1)
                }
                .onEnded { drag in
                    let at = held ?? target
                    let fling = drag.predictedEndTranslation.width - drag.translation.width
                    let toLight: Bool
                    if fling < -24 {
                        toLight = true
                    } else if fling > 24 {
                        toLight = false
                    } else {
                        toLight = at >= 0.5
                    }
                    grabbed = nil
                    commit(toLight: toLight, from: at)
                    held = nil
                }
        )
        // the app turned on its own, the phone going dark while following it: the lens goes along
        .onChange(of: light) { _, now in
            if held == nil { send(to: now ? 1 : 0) }
        }
        .task(id: run?.id) {
            guard let current = run else { return }
            try? await Task.sleep(for: .seconds(current.duration))
            if run?.id == current.id { run = nil }
        }
        .accessibilityElement()
        .accessibilityLabel("Light or dark")
        .accessibilityValue(light ? "Light" : "Dark")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { commit(toLight: !light) }
    }

    private var target: CGFloat { rest ?? (light ? 1 : 0) }

    private func place(at date: Date) -> CGFloat {
        if let held { return held }
        if let run { return run.value(at: date) }
        return target
    }

    private func commit(toLight: Bool, from start: CGFloat? = nil) {
        Haptics.tap()
        send(to: toLight ? 1 : 0, from: start)
        if toLight != light {
            let rect = spot.rect
            onFlip(toLight, rect == .zero ? nil : CGPoint(x: rect.midX, y: rect.midY))
        }
    }

    private func send(to end: CGFloat, from start: CGFloat? = nil) {
        let now = Date()
        // already on its way there
        if start == nil, let run, run.to == end { return }
        let begin = start ?? place(at: now)
        rest = end
        guard abs(begin - end) > 0.001 else {
            run = nil
            return
        }
        run = LensRun(from: begin, to: end, start: now)
    }
}

/// where the switch sits on screen; kept out of the view's state so scrolling past it never redraws it
private final class SpotBox {
    var rect: CGRect = .zero
}

/// One trip of the lens. A whole run from one end eases in, drifts slowly through the eclipse so it can be seen,
/// then carries on and presses a touch past the end before settling. A short one, after a drag lets go part way,
/// settles unhurried with a little give, like glass that has weight.
private struct LensRun {
    let id = UUID()
    let from: CGFloat
    let to: CGFloat
    let start: Date

    private var whole: Bool { abs(to - from) >= 0.9 }
    var duration: Double { whole ? 0.88 : 0.9 }

    func value(at date: Date) -> CGFloat {
        let s = max(date.timeIntervalSince(start), 0)
        return whole ? keyframes(s) : spring(s)
    }

    private func at(_ p: CGFloat) -> CGFloat { from + (to - from) * p }

    private func keyframes(_ s: Double) -> CGFloat {
        let ms = s * 1000
        if ms < 330 { return mix(from, at(0.45), CGFloat(LookCurve.inOut.y(ms / 330))) }
        if ms < 520 { return mix(at(0.45), at(0.57), CGFloat((ms - 330) / 190)) }
        if ms < 760 { return mix(at(0.57), at(1.03), CGFloat(LookCurve.glide.y((ms - 520) / 240))) }
        if ms < 880 { return mix(at(1.03), to, CGFloat(LookCurve.settle.y((ms - 760) / 120))) }
        return to
    }

    /// damping 0.8, stiffness 110, like Android's
    private func spring(_ s: Double) -> CGFloat {
        if s >= duration { return to }
        let w0 = Double(110).squareRoot()
        let zeta = 0.8
        let wd = w0 * (1 - zeta * zeta).squareRoot()
        let fade = exp(-zeta * w0 * s) * (cos(wd * s) + zeta * w0 / wd * sin(wd * s))
        return to + (from - to) * CGFloat(fade)
    }

    private func mix(_ a: CGFloat, _ b: CGFloat, _ f: CGFloat) -> CGFloat { a + (b - a) * f }
}

/// a cubic bezier ease, the kind Android and CSS use
struct LookCurve {
    let x1: Double, y1: Double, x2: Double, y2: Double

    static let inOut = LookCurve(x1: 0.4, y1: 0, x2: 0.6, y2: 1)
    static let glide = LookCurve(x1: 0.3, y1: 0, x2: 0.25, y2: 1)
    static let settle = LookCurve(x1: 0.4, y1: 0, x2: 0.2, y2: 1)
    /// Mochy's soft ease out for the wash, quick to start and long to settle
    static let wash = LookCurve(x1: 0.22, y1: 0.8, x2: 0.24, y2: 1)

    func y(_ x: Double) -> Double {
        let along = min(max(x, 0), 1)
        var low = 0.0
        var high = 1.0
        for _ in 0..<32 {
            let mid = (low + high) / 2
            if curve(mid, x1, x2) < along { low = mid } else { high = mid }
        }
        return curve((low + high) / 2, y1, y2)
    }

    private func curve(_ u: Double, _ a: Double, _ b: Double) -> Double {
        let m = 1 - u
        return 3 * m * m * u * a + 3 * m * u * u * b + u * u * u
    }
}

/// The switch in one pass, every colour taken from where the lens is rather than from the page, so it moves without a
/// jump when the page underneath turns.
enum LookSwitchArt {
    static let pad: CGFloat = 5

    static func draw(_ context: inout GraphicsContext, size: CGSize, raw: CGFloat) {
        // the overshoot never carries the lens out of the pill, it presses it a little flatter against the end instead
        let t = clamp(raw)
        let press = min(max(max(raw - 1, -raw), 0), 0.2)
        // the glass stays dark through the eclipse and only clears to silver once the sun is coming out
        let lit = smooth((t - 0.5) / 0.42)
        let w = size.width
        let h = size.height
        let trackRect = CGRect(x: 0, y: 0, width: w, height: h)
        let track = Capsule().path(in: trackRect)

        // the pill: clear glass on the dark, frosted silver on the light, with a thin bevel
        context.fill(track, with: .color(Tone.white(0.06).toward(.black(0.045), lit).color))
        var shade = context
        shade.clip(to: track)
        // a little shade pooled at the top inside edge, so the pill reads as pressed in
        shade.fill(Path(trackRect), with: .linearGradient(
            Gradient(stops: [.init(color: Tone.black(0.35).toward(.black(0.07), lit).color, location: 0),
                             .init(color: .clear, location: 0.45)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        context.stroke(track, with: .linearGradient(
            Gradient(colors: [Tone.white(0.2).toward(.black(0.07), lit).color,
                              Tone.white(0.07).toward(.white(0.95), lit).color]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)), lineWidth: 1)

        // the lens: wide at either end, squeezed to a round drop in the middle of its run
        let innerH = h - pad * 2
        let innerW = w - pad * 2
        let restW = innerW * 0.54
        let squeeze = 4 * t * (1 - t)
        let lensW = (restW + (innerH - restW) * squeeze) * (1 - press * 0.35)
        let lensH = innerH * (1 + 0.03 * squeeze + press * 0.06)
        let leftX = pad + restW / 2
        let rightX = w - pad - restW / 2
        let sunX = pad + innerW * 0.25
        let moonX = w - pad - innerW * 0.25
        let cx = rightX + (leftX - rightX) * t
        let cy = h / 2

        // the small sun and moon on the pill, each back only once the lens's edge has cleared it
        let faint = Tone.white(0.5).toward(.black(0.38), lit)
        let iconR = innerH * 0.13
        let gap = lensW / 2 + iconR * 1.4
        let sunShown = clamp((abs(cx - sunX) - gap) / (restW * 0.22))
        let moonShown = clamp((abs(cx - moonX) - gap) / (restW * 0.22))
        if sunShown > 0.01 { smallSun(&context, CGPoint(x: sunX, y: cy), iconR, faint.alpha(faint.a * sunShown).color) }
        if moonShown > 0.01 { smallMoon(&context, CGPoint(x: moonX, y: cy), iconR, faint.alpha(faint.a * moonShown).color) }

        let lens = CGRect(x: cx - lensW / 2, y: cy - lensH / 2, width: lensW, height: lensH)
        let lensPath = Capsule().path(in: lens)

        // its shadow, soft and a touch low, only round the outside so the glass stays clear
        context.drawLayer { layer in
            layer.clip(to: lensPath, options: .inverse)
            layer.addFilter(.shadow(color: Tone.black(0.55).toward(.black(0.16), lit).color, radius: 7, x: 0, y: 2.5,
                                    options: .shadowOnly))
            layer.fill(lensPath, with: .color(.black))
        }

        // the glass body: clearer in the middle, brighter toward the rim, like a thick drop
        context.fill(lensPath, with: .radialGradient(
            Gradient(colors: [Tone.white(0.025).toward(.white(0.72), lit).color,
                              Tone.white(0.1).toward(.white(0.97), lit).color]),
            center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: max(lensW, lensH) * 0.62))

        var inside = context
        inside.clip(to: lensPath)
        // a warm glow behind the eclipse, strongest halfway
        let glow = squeeze * squeeze
        if glow > 0.02 {
            let r = innerH * 0.62
            let warm = Tone(r: 1, g: 0xE3 / 255, b: 0xB3 / 255, a: 1)
            inside.fill(circle(CGPoint(x: cx, y: cy), r), with: .radialGradient(
                Gradient(colors: [warm.alpha(0.55 * glow).color, warm.alpha(0).color]),
                center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: r))
        }
        // the sheen across its top
        let sheen = CGRect(x: lens.minX + lensW * 0.14, y: lens.minY + lensH * 0.04, width: lensW * 0.72, height: lensH * 0.42)
        inside.fill(Path(ellipseIn: sheen), with: .linearGradient(
            Gradient(colors: [Tone.white(mix(0.14, 0.9, lit)).color, Tone.white(0).color]),
            startPoint: CGPoint(x: cx, y: lens.minY), endPoint: CGPoint(x: cx, y: lens.minY + lensH * 0.5)))

        // the thick rim: lit top left and bottom right, the way light runs round a lens
        context.stroke(lensPath, with: .linearGradient(
            Gradient(stops: [.init(color: Tone.white(0.9).color, location: 0),
                             .init(color: Tone.white(mix(0.22, 0.5, lit)).color, location: 0.35),
                             .init(color: Tone.white(0.12).toward(.black(0.1), lit).color, location: 0.7),
                             .init(color: Tone.white(0.7).color, location: 1)]),
            startPoint: CGPoint(x: lens.minX, y: lens.minY), endPoint: CGPoint(x: lens.maxX, y: lens.maxY)), lineWidth: 2.2)
        // and the inner edge of the glass, a thinner line a little way in
        let rim = lens.insetBy(dx: 3.2, dy: 3.2)
        if rim.width > 1, rim.height > 1 {
            context.stroke(Capsule().path(in: rim), with: .color(Tone.white(0.16).toward(.black(0.06), lit).color), lineWidth: 0.8)
        }

        // the moon becoming the sun
        celestial(&context, CGPoint(x: cx, y: cy), innerH * 0.21, t, lit)
    }

    /// a crescent at 0, a thin eclipse ring halfway, a dark sun with its rays at 1
    private static func celestial(_ context: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ t: CGFloat, _ lit: CGFloat) {
        // white on the dark glass, turning dark only once the glass has mostly cleared
        let ink = Tone.white(1).toward(Tone(r: 0x17 / 255, g: 0x17 / 255, b: 0x1A / 255, a: 1), smooth((lit - 0.3) / 0.35))
        if t <= 0.56 {
            // the shadow disc slides over the moon until only its rim is left lit, and holds there a moment
            let a = smooth(t / 0.45)
            let shadow = CGPoint(x: c.x + r * 0.62 * (1 - a), y: c.y - r * 0.42 * (1 - a))
            context.drawLayer { layer in
                layer.fill(circle(c, r), with: .color(ink.color))
                layer.blendMode = .clear
                layer.fill(circle(shadow, r * 0.88), with: .color(.black))
            }
            if a > 0.6 {
                // the corona, coming up as the eclipse closes
                let k = (a - 0.6) / 0.4
                context.stroke(circle(c, r * 1.18), with: .color(ink.alpha(0.22 * k).color), lineWidth: r * 0.1)
            }
        } else {
            // the ring tightens and fills to the sun's dark face, the rays turning out from it
            let b = smooth((t - 0.56) / 0.4)
            let outer = r * (1 - 0.3 * b)
            let hole = r * 0.88 * (1 - b)
            context.drawLayer { layer in
                layer.fill(circle(c, outer), with: .color(ink.color))
                if hole > r * 0.1 {
                    layer.blendMode = .clear
                    layer.fill(circle(c, hole), with: .color(.black))
                }
            }
            if b > 0.05 {
                let start = outer + r * 0.24
                let length = r * 0.32 * b
                var rays = context
                rays.translateBy(x: c.x, y: c.y)
                rays.rotate(by: .degrees(Double(45 * (1 - b))))
                rays.stroke(spokes(start, start + length), with: .color(ink.alpha(b).color),
                            style: StrokeStyle(lineWidth: r * 0.17, lineCap: .round))
            }
        }
    }

    /// the faint outlined sun on the pill
    private static func smallSun(_ context: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ color: Color) {
        let line = r * 0.22
        context.stroke(circle(c, r * 0.55), with: .color(color), lineWidth: line)
        var rays = context
        rays.translateBy(x: c.x, y: c.y)
        rays.stroke(spokes(r * 0.95, r * 1.3), with: .color(color), style: StrokeStyle(lineWidth: line, lineCap: .round))
    }

    /// the faint outlined crescent on the pill
    private static func smallMoon(_ context: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ color: Color) {
        let outer = circle(c, r * 1.05)
        let bite = circle(CGPoint(x: c.x + r * 0.55, y: c.y - r * 0.45), r * 0.9)
        context.stroke(outer.subtracting(bite), with: .color(color), lineWidth: r * 0.22)
    }

    /// eight short lines round the middle, from `inner` to `outer`
    private static func spokes(_ inner: CGFloat, _ outer: CGFloat) -> Path {
        var path = Path()
        for i in 0..<8 {
            let angle = CGFloat(i) * .pi / 4
            let dx = cos(angle)
            let dy = sin(angle)
            path.move(to: CGPoint(x: dx * inner, y: dy * inner))
            path.addLine(to: CGPoint(x: dx * outer, y: dy * outer))
        }
        return path
    }

    private static func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    private static func clamp(_ x: CGFloat) -> CGFloat { min(max(x, 0), 1) }

    private static func smooth(_ x: CGFloat) -> CGFloat {
        let c = clamp(x)
        return c * c * (3 - 2 * c)
    }

    private static func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
}

/// a colour that can be mixed toward another one, alpha and all
private struct Tone {
    var r: CGFloat
    var g: CGFloat
    var b: CGFloat
    var a: CGFloat

    static func white(_ a: CGFloat) -> Tone { Tone(r: 1, g: 1, b: 1, a: a) }
    static func black(_ a: CGFloat) -> Tone { Tone(r: 0, g: 0, b: 0, a: a) }

    func toward(_ other: Tone, _ f: CGFloat) -> Tone {
        Tone(r: r + (other.r - r) * f, g: g + (other.g - g) * f, b: b + (other.b - b) * f, a: a + (other.a - a) * f)
    }

    func alpha(_ value: CGFloat) -> Tone { Tone(r: r, g: g, b: b, a: value) }

    var color: Color { Color(.sRGB, red: Double(r), green: Double(g), blue: Double(b), opacity: Double(a)) }
}

/// The wash between the looks: a picture of the screen taken just before it turns, laid over the new one and opened
/// out in a soft circle from the switch, so the light (or the dark) spreads from where it was flipped.
@MainActor
enum LookWash {
    static func run(from spot: CGPoint?, _ change: () -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard !UIAccessibility.isReduceMotionEnabled,
              let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
              window.bounds.width > 0, window.bounds.height > 0,
              let shot = window.snapshotView(afterScreenUpdates: false) else {
            change()
            return
        }
        let bounds = window.bounds
        let origin = spot ?? CGPoint(x: bounds.midX, y: bounds.midY)
        shot.frame = bounds
        shot.isUserInteractionEnabled = false
        window.addSubview(shot)

        // the circle's soft edge, and how far it has to go to clear every corner
        let feather: CGFloat = 110
        let first: CGFloat = 64
        let far = hypot(max(origin.x, bounds.width - origin.x), max(origin.y, bounds.height - origin.y))
        let reach = far + feather
        // the old picture is see-through inside the circle and solid outside it
        let mask = CAGradientLayer()
        mask.type = .radial
        mask.frame = bounds
        mask.colors = [UIColor.clear.cgColor, UIColor.clear.cgColor, UIColor.black.cgColor]
        mask.startPoint = CGPoint(x: origin.x / bounds.width, y: origin.y / bounds.height)
        mask.endPoint = CGPoint(x: (origin.x + reach) / bounds.width, y: (origin.y + reach) / bounds.height)
        var steps: [[NSNumber]] = []
        for i in 0...48 {
            let p = CGFloat(LookCurve.wash.y(Double(i) / 48))
            let radius = first + (reach - first) * p
            let solid = max(radius - feather, 0)
            steps.append([NSNumber(value: 0), NSNumber(value: Double(solid / reach)), NSNumber(value: Double(radius / reach))])
        }
        mask.locations = steps.last
        shot.layer.mask = mask

        let opening = CAKeyframeAnimation(keyPath: "locations")
        opening.values = steps
        opening.duration = 0.76
        opening.calculationMode = .linear
        mask.add(opening, forKey: "wash")
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))
            shot.removeFromSuperview()
        }
        change()
    }
}
