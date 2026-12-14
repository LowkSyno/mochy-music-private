import SwiftUI

// Re:Play's opening, like the Android app's: the launch screen's mark (same size, same spot, on the same
// black) holds still a moment while the app comes up under it, then flies up into Home's logo as the black
// melts away. Reduce Motion or Smooth mode just fade the black out.

/// while the opening plays, Home keeps its own logo hidden, so the flying mark is the only one until it lands
@MainActor
@Observable
final class LaunchState {
    static let shared = LaunchState()
    var markFlying = false
}

struct LaunchIntro: View {
    let done: () -> Void

    @State private var flying = false
    @State private var fading = false
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// the launch screen's mark size (LaunchMark.svg is drawn at 88pt)
    static let markSize: CGFloat = 88
    /// Home's logo
    static let homeMarkSize: CGFloat = 32

    var body: some View {
        GeometryReader { geo in
            let start = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            // Home's top bar: the logo's centre, the way HomeHero lays it out
            let end = CGPoint(x: Theme.inset - 2 + Self.homeMarkSize / 2, y: Screen.topInset + 8 + 18)
            ZStack {
                Color.black
                    .opacity(fading ? 0 : 1)
                Image("LaunchMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: Self.markSize, height: Self.markSize)
                    .scaleEffect(flying ? Self.homeMarkSize / Self.markSize : 1)
                    .position(flying ? end : start)
                    .opacity(landed ? 0 : 1)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(!fading)
        .accessibilityHidden(true)
        .task {
            LaunchState.shared.markFlying = true
            defer { LaunchState.shared.markFlying = false }
            // the app's first frames (home, the player coming back) land while the mark stands still
            try? await Task.sleep(nanoseconds: 450_000_000)
            if reduceMotion || SmoothMode.on {
                LaunchState.shared.markFlying = false
                withAnimation(.easeOut(duration: 0.3)) { fading = true; landed = true }
                try? await Task.sleep(nanoseconds: 320_000_000)
                done()
                return
            }
            // a gentle start and a long settle into the logo, the black going while it flies
            withAnimation(.timingCurve(0.3, 0, 0.1, 1, duration: 0.66)) { flying = true }
            withAnimation(.easeOut(duration: 0.5).delay(0.08)) { fading = true }
            try? await Task.sleep(nanoseconds: 680_000_000)
            // on the logo: Home's own takes over in the same frame
            landed = true
            LaunchState.shared.markFlying = false
            done()
        }
    }

    /// once per launch, and never when a screenshot run opened the app on a set page
    static var shouldPlay: Bool {
        let defaults = UserDefaults.standard
        return defaults.string(forKey: "rpTab") == nil && !defaults.bool(forKey: "rpOpenPlayer")
            && defaults.string(forKey: "rpSearch") == nil
    }
}
