import CoreMotion
import SwiftUI
import UIKit

// The Mochy ID card, ported from the Android app (ProfileIdCard + LeaningIdCard).
// The front: the Mochy mark, your picture, your name, a small caption, your number in the corner and
// "RE:PLAY" sliding up a wavy strip down the right side. The card leans after your finger, follows how
// you tip the phone, sways a little on its own for a few seconds after it shows up, and flips over on a tap.

/// the card's face, drawn the same size-relative way Android does it (everything scales with the card's width)
struct MochyCardFace: View {
    let name: String
    let avatar: Data?
    /// the number in the corner, shown as "USR  #<number>"
    let number: String
    /// the small line under the name: "joined at …" or "@handle"
    let caption: String
    var owner = false
    var pressed = false
    /// 0...1 across the card, where the soft light sits
    var sheen: Double = 0.5
    /// 0...1, how far the side strip's text has slid
    var marquee: Double = 0
    /// what the card is made of (Settings → Customisation → Your card), graphite unless picked
    var look: CardLook = .plain
    /// your own card: your moving picture plays on it when you picked a GIF
    var mine = false

    /// width to height, from the Android mock (332 x 176)
    static let aspect: CGFloat = 1.89
    /// Mochy's graphite card grey, #171717
    static let graphite = Color(red: 0x17 / 255, green: 0x17 / 255, blue: 0x17 / 255)
    /// the side strip, #222222
    static let stripColor = Color(red: 0x22 / 255, green: 0x22 / 255, blue: 0x22 / 255)
    static let bodyText = Color(red: 0xE0 / 255, green: 0xE0 / 255, blue: 0xE0 / 255)
    static let mutedText = Color(red: 0x8A / 255, green: 0x8A / 255, blue: 0x8A / 255)

    var body: some View {
        Color.clear
            .aspectRatio(Self.aspect, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let u = geo.size.width / 332
                    HStack(spacing: 0) {
                        content(u)
                        MarqueeStrip(text: "RE:PLAY", fontSize: 16.5 * u, progress: marquee)
                            .frame(width: 42 * u)
                    }
                }
            }
            // the finish, with the light sliding across it as the card leans
            .background(CardFinishView(look: look, sheen: sheen).allowsHitTesting(false))
            .overlay {
                if pressed { Color.white.opacity(0.10).allowsHitTesting(false) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func content(_ u: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("navLogo")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 14 * u, height: 15.5 * u)
                .foregroundStyle(look.mutedInk)
            Spacer(minLength: 0)
            HStack(spacing: 16 * u) {
                picture(84 * u)
                VStack(alignment: .leading, spacing: 2 * u) {
                    HStack(spacing: 6 * u) {
                        Text(name)
                            .font(.inter(26 * u, .bold))
                            .tracking(-0.6)
                            .lineLimit(1)
                            .foregroundStyle(look.ink)
                        if owner {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 18 * u, weight: .semibold))
                                .foregroundStyle(MochyCardFace.holo)
                        }
                    }
                    Text(caption)
                        .font(.inter(11 * u, .medium))
                        .lineLimit(1)
                        .foregroundStyle(look.mutedInk)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Text("USR  #\(number)")
                    .foregroundStyle(look.mutedInk)
                if owner {
                    Text(" · OWNER")
                        .fontWeight(.bold)
                        .foregroundStyle(MochyCardFace.holo)
                }
            }
            .font(.system(size: 10.5 * u, design: .monospaced))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.leading, 20 * u)
        .padding(.top, 15 * u)
        .padding(.trailing, 10 * u)
        .padding(.bottom, 14 * u)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder private func picture(_ size: CGFloat) -> some View {
        if mine {
            MyPicture(name: name, still: avatar, size: size)
        } else if let avatar, let image = UIImage(data: avatar) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            ZStack {
                Circle().fill(Color(red: 0x5A / 255, green: 0x5A / 255, blue: 0x60 / 255))
                Text(String(name.first ?? "?").uppercased())
                    .font(.inter(size * 0.4, .bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .frame(width: size, height: size)
        }
    }

    /// the owner's shimmer, the same four colours Android uses
    static let holo = LinearGradient(colors: [Color(red: 0xB5 / 255, green: 0x7B / 255, blue: 0xFF / 255),
                                              Color(red: 0x7F / 255, green: 0xD4 / 255, blue: 0xFF / 255),
                                              Color(red: 0x8C / 255, green: 0xF5 / 255, blue: 0xC8 / 255),
                                              Color(red: 0xFF / 255, green: 0xD2 / 255, blue: 0x7A / 255)],
                                     startPoint: .leading, endPoint: .trailing)
}

/// the wavy strip down the card's right side, with its word reading bottom to top and gliding upward
struct MarqueeStrip: View {
    let text: String
    let fontSize: CGFloat
    /// 0...1 through one full pass
    let progress: Double
    var color = Color(red: 0xDC / 255, green: 0xDC / 255, blue: 0xDC / 255)

    var body: some View {
        Canvas { context, size in
            let word = context.resolve(Text(text + "   ").font(.inter(fontSize, .bold)).tracking(0.8).foregroundStyle(color))
            let measured = word.measure(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
            let step = max(measured.width, 1)
            let waveInset = size.width * 0.14
            let bandCentre = waveInset + (size.width - waveInset) / 2
            // turn a quarter to the left at the strip's bottom, so the text runs up the strip
            context.translateBy(x: bandCentre, y: size.height)
            context.rotate(by: .degrees(-90))
            var x = -step + CGFloat(progress) * step
            while x < size.height {
                context.draw(word, at: CGPoint(x: x, y: 0), anchor: .leading)
                x += step
            }
        }
        .background(ScallopedEdge().fill(MochyCardFace.stripColor))
    }
}

/// a soft wavy left edge, six waves tall, for the card's side strip
struct ScallopedEdge: Shape {
    func path(in rect: CGRect) -> Path {
        let waves = 6
        let waveH = rect.height / CGFloat(waves)
        let amp = min(rect.width * 0.16, 8)
        let c = waveH * 0.18
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + amp, y: rect.minY))
        for i in 0..<waves {
            let y0 = rect.minY + CGFloat(i) * waveH
            let mid = y0 + waveH / 2
            let y1 = y0 + waveH
            p.addCurve(to: CGPoint(x: rect.minX, y: mid),
                       control1: CGPoint(x: rect.minX + amp, y: y0 + c),
                       control2: CGPoint(x: rect.minX, y: mid - c))
            p.addCurve(to: CGPoint(x: rect.minX + amp, y: y1),
                       control1: CGPoint(x: rect.minX, y: mid + c),
                       control2: CGPoint(x: rect.minX + amp, y: y1 - c))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

/// what the leaning card tells its face each frame
struct CardMoment {
    var pressed = false
    var sheen: Double = 0.5
    var marquee: Double = 0
}

/// Holds a card face and makes it feel like a real card: it leans after your finger, follows the phone's tilt,
/// sways for 10 seconds after it shows up or gets touched, and flips to `back` on a tap (when there is one).
struct LeaningCard<Front: View, Back: View>: View {
    let flipped: Bool
    let hasBack: Bool
    let onTap: (() -> Void)?
    let front: (CardMoment) -> Front
    let back: () -> Back

    init(flipped: Bool = false, hasBack: Bool = false, onTap: (() -> Void)? = nil,
         @ViewBuilder front: @escaping (CardMoment) -> Front, @ViewBuilder back: @escaping () -> Back) {
        self.flipped = flipped
        self.hasBack = hasBack
        self.onTap = onTap
        self.front = front
        self.back = back
    }

    @State private var lean = CGSize.zero
    @State private var pressed = false
    @State private var flip: Double = 0
    @State private var wokeAt = Date()
    @State private var asleep = false
    /// where the strip's text was when it last started or stopped, so it carries on from there
    @State private var marqueeBase: Double = 0
    @State private var marqueeFrom = Date()
    @State private var tiltOn = false
    @Environment(\.scenePhase) private var scenePhase

    private var tilt: DeviceTilt { DeviceTilt.shared }

    /// how long the card stays lively after it shows up or gets touched, and how long it takes to ease in and out
    private static var awakeFor: Double { 10 }
    private static var easeIn: Double { 0.7 }
    private static var easeOut: Double { 1.4 }
    /// one pass of the side strip's text
    private static var marqueePeriod: Double { 5.2 }

    var body: some View {
        let tiltX = tilt.rotationX
        let tiltY = tilt.rotationY
        TimelineView(.animation(paused: asleep)) { timeline in
            let now = timeline.date
            let amount = swayAmount(at: now)
            let t = now.timeIntervalSinceReferenceDate
            let swayX = cos(t * 0.7) * 2 * amount
            let swayY = sin(t * 0.9) * 3 * amount
            let moment = CardMoment(pressed: pressed,
                                    sheen: min(max(0.5 + (Double(lean.width) + tiltY + swayY) / 140, 0), 1),
                                    marquee: marqueeProgress(at: now))
            ZStack {
                front(moment)
                    .modifier(CardSide(angle: flip, isFront: true))
                if hasBack {
                    back()
                        .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                        .modifier(CardSide(angle: flip, isFront: false))
                }
            }
            .modifier(CardTurn(angle: flip))
            .rotation3DEffect(.degrees(tiltX + swayX), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
            .rotation3DEffect(.degrees(tiltY + swayY), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        }
        // the finger's lean sits outside the timeline so its springs run on their own
        .rotation3DEffect(.degrees(Double(lean.height)), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
        .rotation3DEffect(.degrees(Double(lean.width)), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .scaleEffect(pressed ? 0.965 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.72), value: pressed)
        .modifier(CardTouch(onMove: moved, onEnd: ended))
        .onAppear {
            wake()
            tilting(true)
        }
        .onDisappear { tilting(false) }
        .onChange(of: scenePhase) { _, phase in
            tilting(phase == .active)
            if phase == .active { wake() }
        }
        .onChange(of: flipped) { _, isFlipped in
            wake()
            withAnimation(.spring(response: 0.48, dampingFraction: 0.62)) { flip = isFlipped && hasBack ? 180 : 0 }
        }
        .task(id: wokeAt) {
            // after the lively spell and the ease out, the card holds still and stops drawing frames
            let left = wokeAt.addingTimeInterval(Self.easeIn + Self.awakeFor + Self.easeOut + 0.1).timeIntervalSinceNow
            try? await Task.sleep(for: .seconds(max(left, 0)))
            guard !Task.isCancelled else { return }
            marqueeBase = marqueeProgress(at: Date())
            asleep = true
        }
    }

    private func tilting(_ on: Bool) {
        guard on != tiltOn else { return }
        tiltOn = on
        if on { tilt.start() } else { tilt.stop() }
    }

    // MARK: - the lively spell

    private func wake() {
        let now = Date()
        if asleep {
            asleep = false
            marqueeFrom = now
            wokeAt = now
        } else {
            // pick up the sway from wherever it is now, so it never jumps
            wokeAt = now.addingTimeInterval(-swayAmount(at: now) * Self.easeIn)
        }
    }

    /// 0 at rest, eases up to 1 for the lively spell, then back down
    private func swayAmount(at now: Date) -> Double {
        let e = now.timeIntervalSince(wokeAt)
        if e < 0 { return 0 }
        if e < Self.easeIn { return e / Self.easeIn }
        if e < Self.easeIn + Self.awakeFor { return 1 }
        let out = e - Self.easeIn - Self.awakeFor
        return out < Self.easeOut ? 1 - out / Self.easeOut : 0
    }

    private func marqueeProgress(at now: Date) -> Double {
        if asleep { return marqueeBase }
        let e = max(now.timeIntervalSince(marqueeFrom), 0)
        return (marqueeBase + e / Self.marqueePeriod).truncatingRemainder(dividingBy: 1)
    }

    // MARK: - the finger

    private func moved(_ translation: CGSize) {
        if !pressed {
            pressed = true
            wake()
        }
        let target = CGSize(width: min(max(translation.width * 0.09, -26), 26),
                            height: min(max(-translation.height * 0.07, -18), 18))
        withAnimation(.interactiveSpring(response: 0.35, dampingFraction: 0.86)) { lean = target }
    }

    private func ended(_ wasTap: Bool) {
        pressed = false
        // a loose spring, so the card wobbles back level like it has weight
        withAnimation(.spring(response: 0.6, dampingFraction: 0.42)) { lean = .zero }
        guard wasTap, let onTap else { return }
        // a button on the card (copy, share) that took this tap doesn't flip the card too
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            if Date().timeIntervalSince(CardTapGuard.lastChildTap) > 0.4 { onTap() }
        }
    }
}

extension LeaningCard where Back == EmptyView {
    init(onTap: (() -> Void)? = nil, @ViewBuilder front: @escaping (CardMoment) -> Front) {
        self.init(flipped: false, hasBack: false, onTap: onTap, front: front) { EmptyView() }
    }
}

/// buttons on a card call `CardTapGuard.tapped()` so their tap doesn't also flip the card
enum CardTapGuard {
    @MainActor static var lastChildTap = Date.distantPast
    @MainActor static func tapped() { lastChildTap = Date() }
}

/// turns the card round, dipping it back a touch mid turn like a card flipped between two fingers
private struct CardTurn: ViewModifier, Animatable {
    var angle: Double
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let mid = sin(min(max(angle, 0), 180) * .pi / 180)
        content
            .scaleEffect(1 - 0.06 * mid)
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
    }
}

/// shows the front for the first half of a turn and the back for the second
private struct CardSide: ViewModifier, Animatable {
    var angle: Double
    let isFront: Bool
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let showing = (angle <= 90) == isFront
        content
            .opacity(showing ? 1 : 0)
            .allowsHitTesting(showing)
    }
}

// MARK: - touch

/// follows a finger on the card without stopping the page from scrolling under it
private struct CardTouch: ViewModifier {
    let onMove: (CGSize) -> Void
    let onEnd: (Bool) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(CardTouchRecognizer(onMove: onMove, onEnd: onEnd))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { onMove($0.translation) }
                    .onEnded { value in
                        onEnd(hypot(value.translation.width, value.translation.height) < 12)
                    }
            )
        }
    }
}

/// a UIKit touch follower that shares the touch with the scroll view, so a swipe on the card still scrolls the page
@available(iOS 18.0, *)
private struct CardTouchRecognizer: UIGestureRecognizerRepresentable {
    let onMove: (CGSize) -> Void
    let onEnd: (Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0
        recognizer.allowableMovement = .greatestFiniteMagnitude
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let point = recognizer.location(in: recognizer.view)
        let coordinator = context.coordinator
        switch recognizer.state {
        case .began:
            coordinator.start = point
            coordinator.moved = false
            onMove(.zero)
        case .changed:
            let shift = CGSize(width: point.x - coordinator.start.x, height: point.y - coordinator.start.y)
            if hypot(shift.width, shift.height) > 12 { coordinator.moved = true }
            onMove(shift)
        case .ended:
            onEnd(!coordinator.moved)
        case .cancelled, .failed:
            onEnd(false)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start = CGPoint.zero
        var moved = false

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

// MARK: - the phone's tilt

/// How far the phone has been tipped from the way it's being held, as a lean for the card, in degrees.
/// It settles back level while you hold still, so it answers a movement instead of staying leant.
/// Reading the phone's motion needs no permission on iPhone.
@MainActor
@Observable
final class DeviceTilt {
    static let shared = DeviceTilt()

    /// the phone's top edge tipping towards or away from you
    private(set) var rotationX: Double = 0
    /// the phone rolling left or right
    private(set) var rotationY: Double = 0

    private let motion = CMMotionManager()
    @ObservationIgnored private var users = 0
    @ObservationIgnored private var restPitch = Double.nan
    @ObservationIgnored private var restRoll = Double.nan
    @ObservationIgnored private var leanX: Double = 0
    @ObservationIgnored private var leanY: Double = 0

    // the same feel as Android: how much it follows, how fast it re-levels, how smooth it is, and the smallest change worth drawing
    private let follow = 0.9
    private let recentre = 0.012
    private let smoothing = 0.22
    private let stillDegrees = 0.05
    private let maxDegrees = 14.0

    func start() {
        users += 1
        guard users == 1, motion.isDeviceMotionAvailable else { return }
        restPitch = .nan
        motion.deviceMotionUpdateInterval = 1.0 / 60
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let gravity = data?.gravity else { return }
            MainActor.assumeIsolated { self.read(gravity) }
        }
    }

    func stop() {
        users = max(users - 1, 0)
        guard users == 0 else { return }
        motion.stopDeviceMotionUpdates()
        leanX = 0
        leanY = 0
        rotationX = 0
        rotationY = 0
    }

    private func read(_ g: CMAcceleration) {
        let degrees = 180 / Double.pi
        let pitch = atan2(g.y, g.z) * degrees
        let roll = asin(min(max(g.x, -1), 1)) * degrees
        if restPitch.isNaN {
            restPitch = pitch
            restRoll = roll
        }
        let dPitch = wrap(pitch - restPitch)
        let dRoll = roll - restRoll
        restPitch = wrap(restPitch + dPitch * recentre)
        restRoll += dRoll * recentre

        let targetX = min(max(-dPitch * follow, -maxDegrees), maxDegrees)
        let targetY = min(max(dRoll * follow, -maxDegrees), maxDegrees)
        leanX += (targetX - leanX) * smoothing
        leanY += (targetY - leanY) * smoothing
        if abs(leanX - rotationX) >= stillDegrees || abs(leanY - rotationY) >= stillDegrees {
            rotationX = leanX
            rotationY = leanY
        }
    }

    private func wrap(_ d: Double) -> Double {
        var v = d
        while v > 180 { v -= 360 }
        while v < -180 { v += 360 }
        return v
    }
}

// MARK: - the cards people see

/// your own card on the profile page: picture, name, joined date and number
struct ProfileLeaningCard: View {
    let name: String
    let number: String
    let caption: String
    var onTap: (() -> Void)? = nil

    @AppStorage(CardFinish.key) private var finish = CardFinish.graphite.rawValue
    @AppStorage(CardFinish.customKey) private var custom = ""

    private var social: Social { Social.shared }

    var body: some View {
        let me = social.me
        let look = CardLook(finish: CardFinish(rawValue: finish) ?? .graphite, custom: CustomFinish.decode(custom))
        LeaningCard(onTap: onTap) { moment in
            MochyCardFace(name: name,
                          avatar: me.flatMap { social.avatars[$0.id] },
                          number: number,
                          caption: caption,
                          owner: me?.isOwner ?? false,
                          pressed: moment.pressed,
                          sheen: moment.sheen,
                          marquee: moment.marquee,
                          look: look,
                          mine: true)
        }
        .frame(maxWidth: 380)
    }
}

/// the back of your friend card: a QR code friends scan to add you, with copy and share
struct MochyCardBack: View {
    let me: Profile

    var body: some View {
        Color.clear
            .aspectRatio(MochyCardFace.aspect, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let u = geo.size.width / 332
                    HStack(spacing: 16 * u) {
                        if let qr = QRCode.image(for: me.addLink) {
                            Image(uiImage: qr)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .padding(12 * u)
                                .frame(width: geo.size.height - 32 * u, height: geo.size.height - 32 * u)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 16 * u, style: .continuous))
                                .accessibilityLabel("QR code to add @\(me.username)")
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text("SCAN TO ADD ME")
                                .font(.system(size: 10 * u, design: .monospaced))
                                .foregroundStyle(FriendsLook.muted)
                            Text("@\(me.username)")
                                .font(.inter(21 * u, .bold))
                                .lineLimit(1)
                                .foregroundStyle(.white)
                                .padding(.top, 3 * u)
                            Text(me.friendCode)
                                .font(.system(size: 11 * u, design: .monospaced))
                                .foregroundStyle(FriendsLook.muted)
                            HStack(spacing: 6 * u) {
                                Button {
                                    CardTapGuard.tapped()
                                    UIPasteboard.general.string = me.addLink
                                    Haptics.success()
                                    Toaster.shared.show("Link copied, send it to a friend 🤝", icon: "link")
                                } label: {
                                    chip("Copy link", icon: "doc.on.doc", u: u)
                                }
                                ShareLink(item: me.inviteText) {
                                    chip("Share", icon: "square.and.arrow.up", u: u)
                                }
                                .simultaneousGesture(TapGesture().onEnded { CardTapGuard.tapped() })
                            }
                            .buttonStyle(Pressable(scale: 0.9))
                            .padding(.top, 14 * u)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16 * u)
                }
            }
            .background(MochyCardFace.graphite)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func chip(_ title: String, icon: String, u: CGFloat) -> some View {
        HStack(spacing: 5 * u) {
            Image(systemName: icon).font(.system(size: 11 * u, weight: .semibold))
            Text(title).font(.inter(12 * u, .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 11 * u)
        .frame(height: 30 * u)
        .background(Color.white.opacity(0.12), in: Capsule())
    }
}
