import SwiftUI

// The first thing a new install shows, all on one screen. A phone comes up showing both looks, half and half, light runs
// down the middle and it comes apart into two. The one you tap steps forward and the page takes on its light; taking it
// shrinks it into the corner while "Bring your playlists" comes in under it; and at the end it grows until you're in it.
// Android's LookStep.kt, with the playlists on the same page.

struct WelcomeView: View {
    let done: () -> Void

    private enum Step { case style, playlists }

    @State private var step: Step = .style
    @State private var rise: CGFloat = 0
    @State private var seam: CGFloat = 0
    @State private var split: CGFloat = 0
    /// true for Simple, nil until one is tapped
    @State private var picked: Bool?
    @State private var leaving = false
    @State private var gone = false
    @State private var importing: ImportEntry?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// how many playlists were brought over, counted from the library itself
    private var brought: Int { Library.shared.playlists.filter { $0.importedFrom != nil }.count }

    var body: some View {
        GeometryReader { geo in
            let place = WelcomePlaces(size: geo.size, top: geo.safeAreaInsets.top)
            ZStack {
                WelcomeLight(strength: light)
                    .ignoresSafeArea()
                    .opacity(gone ? 0 : 1)
                if step == .style {
                    styleWords
                        .opacity(Double(split))
                        .transition(.opacity)
                } else {
                    playlistPage
                        .opacity(leaving ? 0 : 1)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                phone(simple: false, place)
                phone(simple: true, place)
                WelcomeSeam(seam: seam, split: split)
                    .frame(width: place.phone.width, height: place.phone.height)
                    .position(place.middle)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .foregroundStyle(.white)
        .darkPage()
        // VoiceOver stays on this screen instead of wandering into the app behind it
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .sheet(item: $importing) { entry in
            PlaylistImportSheet(entry: entry).darkSheet()
        }
        .task { await open() }
    }

    private var light: Double {
        guard let picked else { return 0.35 * Double(rise) }
        return picked ? 0 : 1
    }

    // MARK: - the phones

    private func phone(simple: Bool, _ place: WelcomePlaces) -> some View {
        let mine = picked == simple
        let other = picked != nil && !mine
        let spot = place.spot(simple: simple, mine: mine, other: other, small: step == .playlists, leaving: leaving, split: split, rise: rise)
        return LookPhone(simple: simple, moving: !(step == .playlists && other))
            .overlay {
                // in the shade while the other one is in front
                RoundedRectangle(cornerRadius: place.phone.width * 0.14, style: .continuous)
                    .fill(Color.black.opacity(other ? 0.55 : 0))
            }
            .frame(width: place.phone.width, height: place.phone.height)
            // until they come apart each is only its own half of the one phone
            .clipShape(WelcomeHalf(right: simple, open: min(split * 2.2, 1)))
            .contentShape(Rectangle())
            .onTapGesture { tap(simple) }
            .allowsHitTesting(step == .style)
            .accessibilityElement()
            .accessibilityLabel(simple ? "Simple. Plain, flat and quick to read" : "Re:Play. Big cards, moving colours and glass")
            .accessibilityAddTraits(mine ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { tap(simple) }
            .accessibilityHidden(step != .style)
            .rotationEffect(.degrees(spot.turn))
            .scaleEffect(spot.scale)
            .position(spot.centre)
            .opacity(gone || (step == .playlists && other) ? 0 : 1)
            .zIndex(mine ? 2 : 1)
    }

    private func tap(_ simple: Bool) {
        guard step == .style, split > 0.5, picked != simple else { return }
        Haptics.tap()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) { picked = simple }
    }

    // MARK: - picking the look

    private var styleWords: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Pick your style").font(.inter(34, .bold)).tracking(-1.2)
                Text("You can change it any time in Settings.")
                    .font(.inter(17, .semibold))
                    .foregroundStyle(Color.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 26)
            Spacer(minLength: 0)
            VStack(spacing: 4) {
                Text(picked.map { $0 ? "Simple" : "Re:Play" } ?? "Tap the one you like")
                    .font(.inter(21, .bold))
                    .tracking(-0.6)
                Text(picked.map { $0 ? "Plain, flat and quick to read" : "Big cards, moving colours and glass" } ?? " ")
                    .font(.inter(14, .semibold))
                    .foregroundStyle(Color.white.opacity(0.7))
            }
            .contentTransition(.opacity)
            .padding(.bottom, 16)
            WelcomeButton(title: picked.map { $0 ? "Use Simple" : "Use Re:Play" } ?? "Next", filled: true, action: take)
                .disabled(picked == nil)
                .opacity(picked == nil ? 0.35 : 1)
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 14)
        .frame(maxWidth: 560)
    }

    private func take() {
        guard let picked, step == .style else { return }
        Haptics.thud()
        // the app behind this turns into it now, so it's ready when this opens up onto it
        AppStyle.shared.setAll(simple: picked)
        withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .spring(response: 0.62, dampingFraction: 0.84)) { step = .playlists }
    }

    // MARK: - bringing the playlists

    private var playlistPage: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Bring your playlists").font(.inter(26, .bold)).tracking(-0.9)
                Text("Pick the app they're in and they come with you.")
                    .font(.inter(14, .semibold))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: WelcomePlaces.smallHeight, alignment: .leading)
            // beside the little phone
            .padding(.leading, WelcomePlaces.smallHeight * LookArt.aspect + 18)
            .padding(.top, WelcomePlaces.smallTop)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach([ImportProvider.spotify, .appleMusic, .youtubeMusic]) { provider in
                        source(provider.name, provider.detail, { ProviderLogo(provider: provider, size: 44) }) { importing = .provider(provider) }
                    }
                    source("Paste a playlist link", "Spotify, Apple Music, YouTube or Deezer. No sign-in needed", {
                        Image(systemName: "link")
                            .font(.system(size: 18, weight: .bold))
                            .frame(width: 44, height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.14)))
                    }) { importing = .link }
                    if brought > 0 {
                        Label(brought == 1 ? "1 playlist is in your library" : "\(brought) playlists are in your library", systemImage: "checkmark.circle.fill")
                            .font(.inter(15, .bold))
                            .padding(.top, 8)
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
                .padding(.top, 24)
                .padding(.bottom, 12)
                .animation(.easeOut(duration: 0.25), value: brought)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            Text("You can do this later too: Library, then Playlists.")
                .font(.inter(12, .medium))
                .foregroundStyle(Color.white.opacity(0.55))
                .padding(.bottom, 12)
            WelcomeButton(title: brought > 0 ? "Start listening" : "Skip for now", filled: brought > 0) { Task { await leave() } }
        }
        .padding(.horizontal, WelcomePlaces.smallSide)
        .padding(.bottom, 14)
        .frame(maxWidth: 560)
    }

    private func source<Logo: View>(_ name: String, _ detail: String, @ViewBuilder _ logo: () -> Logo, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 14) {
                logo()
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.inter(16, .bold))
                    Text(detail)
                        .font(.inter(12, .medium))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.09)))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    // MARK: - coming in and going out

    private func open() async {
        #if DEBUG && targetEnvironment(simulator)
        // the build's pictures: one of each half, held still
        if let shot = ShotPlan.welcome {
            rise = 1
            seam = 1
            split = 1
            picked = false
            step = shot == .playlists ? .playlists : .style
            return
        }
        #endif
        if reduceMotion {
            seam = 1
            split = 1
            withAnimation(.easeOut(duration: 0.3)) { rise = 1 }
            return
        }
        // each part starts when the one before it has landed
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(.spring(response: 0.6, dampingFraction: 0.74)) { rise = 1 }
        try? await Task.sleep(for: .milliseconds(720))
        withAnimation(.timingCurve(0.5, 0, 0.4, 1, duration: 0.6)) { seam = 1 }
        try? await Task.sleep(for: .milliseconds(610))
        Haptics.thud()
        withAnimation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.76)) { split = 1 }
    }

    private func leave() async {
        guard !leaving else { return }
        Haptics.success()
        FirstOpen.finished()
        if !reduceMotion {
            withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: 0.6)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(430))
        }
        withAnimation(.easeOut(duration: 0.3)) { gone = true; leaving = true }
        try? await Task.sleep(for: .milliseconds(310))
        done()
    }
}

/// where everything on the welcome screen sits
private struct WelcomePlaces {
    static let smallHeight: CGFloat = 104
    static let smallTop: CGFloat = 18
    static let smallSide: CGFloat = 24

    let size: CGSize
    let phone: CGSize
    let middle: CGPoint

    init(size: CGSize, top: CGFloat) {
        self.size = size
        // two side by side with the front one a little bigger, or as tall as there's room for between the words
        let room = max(size.height - 250, 160)
        let width = min(size.width * 0.41, room * 0.88 * LookArt.aspect, 230)
        phone = CGSize(width: width, height: width / LookArt.aspect)
        middle = CGPoint(x: size.width / 2, y: 112 + room / 2)
    }

    struct Spot {
        var centre: CGPoint
        var scale: CGFloat = 1
        var turn: Double = 0
    }

    func spot(simple: Bool, mine: Bool, other: Bool, small: Bool, leaving: Bool, split: CGFloat, rise: CGFloat) -> Spot {
        let side: CGFloat = simple ? 1 : -1
        if small && mine {
            if leaving {
                // over everything, until you're in it
                return Spot(centre: CGPoint(x: size.width / 2, y: size.height / 2), scale: size.height / phone.height * 1.3)
            }
            let width = Self.smallHeight * LookArt.aspect
            // the words are held to 560 across on a big screen, and it stays beside them
            let edge = max((size.width - 560) / 2, 0) + Self.smallSide
            return Spot(centre: CGPoint(x: edge + width / 2, y: Self.smallTop + Self.smallHeight / 2), scale: Self.smallHeight / phone.height)
        }
        if small {
            return Spot(centre: CGPoint(x: middle.x + side * size.width, y: middle.y), scale: 0.88, turn: Double(side) * 8)
        }
        // side by side, the picked one coming in toward the middle and the other making room
        let apart: CGFloat = mine ? 0.34 : other ? 0.62 : 0.56
        let below: CGFloat = (1 - rise) * size.height + (other ? phone.height * 0.03 : 0)
        let lean: Double = mine ? 0 : other ? 8 : 6
        return Spot(centre: CGPoint(x: middle.x + side * phone.width * apart * split, y: middle.y + below),
                    scale: mine ? 1.08 : other ? 0.88 : 1, turn: Double(side) * lean * Double(split))
    }
}

/// one half of the phone, opening up to all of it
private struct WelcomeHalf: Shape {
    let right: Bool
    var open: CGFloat

    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let hidden = rect.width / 2 * (1 - min(max(open, 0), 1))
        return Path(CGRect(x: rect.minX + (right ? hidden : 0), y: rect.minY, width: rect.width - hidden, height: rect.height))
    }
}

/// the light that runs down the middle and cuts it in two, and the ring of it as they come apart
private struct WelcomeSeam: View {
    let seam: CGFloat
    let split: CGFloat

    var body: some View {
        GeometryReader { geo in
            let fade = Double(max(1 - split * 1.6, 0)) * (seam > 0 ? 1 : 0)
            ZStack(alignment: .top) {
                LinearGradient(colors: [.clear, .white.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 32, height: geo.size.height * seam)
                Rectangle().fill(Color.white).frame(width: 2, height: geo.size.height * seam)
                Circle()
                    .fill(RadialGradient(colors: [.white, .clear], center: .center, startRadius: 0, endRadius: 26))
                    .frame(width: 52, height: 52)
                    .offset(y: geo.size.height * seam - 26)
                    .opacity(seam < 1 ? 1 : 0)
                Circle()
                    .strokeBorder(Color.white.opacity(0.5), lineWidth: 5)
                    .frame(width: geo.size.width, height: geo.size.width)
                    .scaleEffect(0.3 + split * 2.6)
                    .frame(maxHeight: .infinity)
                    .opacity(split > 0 ? 1 : 0)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .opacity(fade)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// the page, with Re:Play's three lights drifting over it as strong as `strength`
private struct WelcomeLight: View {
    let strength: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LookArt.page
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || strength == 0)) { context in
                let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1100)
                Canvas { canvas, size in
                    let a = CGFloat(time * 2 * .pi / 11)
                    let spots: [(CGFloat, CGFloat, Double)] = [
                        (0.2 + 0.1 * cos(a), 0.34 + 0.05 * sin(a), 0.5),
                        (0.85 + 0.08 * sin(a), 0.5 + 0.06 * cos(a), 0.4),
                        (0.45 + 0.15 * cos(a + 2), 0.95, 0.28),
                    ]
                    let reach = max(size.width, size.height) * 0.55
                    for (index, spot) in spots.enumerated() {
                        let centre = CGPoint(x: size.width * spot.0, y: size.height * spot.1)
                        let color = LookArt.glows[index]
                        let paint = Gradient(colors: [color.opacity(spot.2), color.opacity(0)])
                        let box = CGRect(x: centre.x - reach, y: centre.y - reach, width: reach * 2, height: reach * 2)
                        canvas.fill(Path(ellipseIn: box), with: .radialGradient(paint, center: centre, startRadius: 0, endRadius: reach))
                    }
                }
            }
            .opacity(strength)
        }
        .animation(.easeInOut(duration: 0.6), value: strength)
        .accessibilityHidden(true)
    }
}

private struct WelcomeButton: View {
    let title: String
    let filled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.inter(16, .bold))
                .foregroundStyle(filled ? Color.black : Color.white)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Capsule().fill(filled ? Color.white : Color.white.opacity(0.14)))
                .contentShape(Capsule())
        }
        .buttonStyle(Pressable(scale: 0.97))
    }
}
