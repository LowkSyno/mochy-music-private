import SwiftUI

/// Ambient light, like Android's: the playing song's colour glowing up from behind the player bar and faintly from the
/// top corner, over every page, the way a room takes on the light of a screen. It's one still picture that only
/// changes (with a slow fade) when the song does, so it costs nothing while you scroll. Settings → Customisation.
struct AmbientLightView: View {
    static let key = "rp.ambientLight"

    @AppStorage(Self.key) private var on = true
    @State private var glow = Color.clear

    private var player: Player { Player.shared }

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)
            ZStack {
                // up from the player bar: the strongest part, where the music "is"
                RadialGradient(stops: [.init(color: glow.opacity(0.34), location: 0),
                                       .init(color: glow.opacity(0.1), location: 0.55),
                                       .init(color: glow.opacity(0), location: 1)],
                               center: UnitPoint(x: 0.5, y: (h + 60) / h), startRadius: 0, endRadius: w * 1.05)
                // a fainter wash at the top corner, so the light reads as filling the room
                RadialGradient(colors: [glow.opacity(0.16), glow.opacity(0)],
                               center: UnitPoint(x: 0.1, y: -40 / h), startRadius: 0, endRadius: w * 0.9)
            }
        }
        .blendMode(.screen)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .opacity(on ? 1 : 0)
        .task(id: player.current?.id) { await pick() }
        .onChange(of: player.cover) { Task { await pick() } }
    }

    private func pick() async {
        guard on, let cover = player.cover, player.current != nil else {
            withAnimation(.easeInOut(duration: 1.2)) { glow = .clear }
            return
        }
        let light = await Task.detached(priority: .utility) { Covers.light(of: cover) }.value
        withAnimation(.easeInOut(duration: 1.2)) {
            glow = light.map { Color(hexString: $0) } ?? .clear
        }
    }
}
