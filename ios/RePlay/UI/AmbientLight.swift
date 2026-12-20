import SwiftUI

/// Ambient light, like Android's: the playing song's colour glowing up from behind the player bar and washing in from
/// the top, over every page, the way a room takes on the light of a screen. With nothing playing the last song you
/// played keeps the room softly lit, and a grey cover gives a soft white light instead of none. It's one still
/// picture that only changes (with a slow fade) when the song does, so it costs nothing while you scroll.
/// Settings → Customisation.
struct AmbientLightView: View {
    static let key = "rp.ambientLight"
    /// act 2, like Android: how bright it is (0.4 soft to 1.8 bright, 1 the old look), whether it breathes slowly
    /// while music plays, and whether it dims on pause
    static let strengthKey = "rp.ambientStrength"
    static let breatheKey = "rp.ambientBreathe"
    static let dimPausedKey = "rp.ambientDimPaused"

    @AppStorage(Self.key) private var on = true
    @AppStorage(Self.strengthKey) private var brightness = 1.0
    @AppStorage(Self.breatheKey) private var breathe = true
    @AppStorage(Self.dimPausedKey) private var dimPaused = true
    @AppStorage(SmoothMode.key) private var smoothMode = false
    /// the slow breath: only the layer's see-through-ness moves, so the gradients aren't redrawn every frame
    @State private var breath = false
    /// the light coming up from the player bar, and the softer one washing in from the top
    @State private var low = Color.clear
    @State private var high = Color.clear
    /// full while a song plays; dimmer when it's the last song you played lighting the room
    @State private var strength: Double = 1

    private var player: Player { Player.shared }
    private var library: Library { Library.shared }

    /// what the light comes from: the playing song, or with nothing playing, the last one you played
    private var source: String? { player.current?.id ?? library.recent.first?.id }

    private var breathing: Bool { on && breathe && !smoothMode && player.isPlaying }
    /// paused music lights the room a little less
    private var pauseDim: Double { dimPaused && player.current != nil && !player.isPlaying ? 0.6 : 1 }

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)
            let k = min(max(brightness, 0.4), 1.8)
            ZStack {
                // up from the player bar: the strongest part, where the music "is"
                RadialGradient(stops: [.init(color: low.opacity(0.4 * k), location: 0),
                                       .init(color: low.opacity(0.12 * k), location: 0.5),
                                       .init(color: low.opacity(0), location: 1)],
                               center: UnitPoint(x: 0.5, y: (h + 70) / h), startRadius: 0, endRadius: w * 1.15)
                // a small bright core right under the bar, so it reads as light coming out of it
                RadialGradient(colors: [low.opacity(0.2 * k), low.opacity(0)],
                               center: UnitPoint(x: 0.5, y: (h + 10) / h), startRadius: 0, endRadius: w * 0.55)
                // the top of the room: a broad wash from the left corner and a fainter one from the right
                RadialGradient(colors: [high.opacity(0.2 * k), high.opacity(0)],
                               center: UnitPoint(x: 0.12, y: -50 / h), startRadius: 0, endRadius: w)
                RadialGradient(colors: [low.opacity(0.1 * k), low.opacity(0)],
                               center: UnitPoint(x: 0.95, y: -30 / h), startRadius: 0, endRadius: w * 0.7)
            }
            .opacity(strength)
        }
        .opacity(pauseDim)
        .animation(.easeInOut(duration: 0.8), value: pauseDim)
        .opacity(breath ? 0.7 : 1)
        .animation(breathing ? .easeInOut(duration: 4.5).repeatForever(autoreverses: true) : .easeInOut(duration: 0.8), value: breath)
        .onChange(of: breathing, initial: true) { _, now in breath = now }
        .blendMode(.screen)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .opacity(on ? 1 : 0)
        .task(id: source) { await pick() }
        .onChange(of: player.cover) { Task { await pick() } }
        .onChange(of: on) { Task { await pick() } }
    }

    private func pick() async {
        guard on else { return }
        var cover: UIImage?
        var playing = false
        if player.current != nil {
            cover = player.cover
            playing = true
        } else if let url = library.recent.first?.artworkSmall {
            let fetched = try? await URLSession.shared.data(from: url)
            cover = fetched.flatMap { UIImage(data: $0.0) }
        }
        // a song from an album dressed up in the ReEditor lights the room in that album's colours
        if let id = player.current?.id, let look = AlbumExtras.shared.look(forSong: id),
           let main = look.tertiaryColor ?? look.primaryColor ?? look.lyricsColor {
            let second = look.secondaryColor ?? look.backgroundColor ?? main
            withAnimation(.easeInOut(duration: 1.2)) {
                low = main
                high = second
                strength = 1
            }
            return
        }
        guard let cover else {
            withAnimation(.easeInOut(duration: 1.2)) { low = .clear; high = .clear }
            return
        }
        let (light, palette) = await Task.detached(priority: .utility) {
            (Covers.light(of: cover), Covers.palette(of: cover))
        }.value
        // a grey cover still gives off a soft white light instead of none at all
        let bottom = light.map { Color(hexString: $0) } ?? Color.white.opacity(0.55)
        let top = light == nil ? Color.white.opacity(0.4) : Color(hexString: palette.glow)
        withAnimation(.easeInOut(duration: 1.2)) {
            low = bottom
            high = top
            strength = playing ? 1 : 0.6
        }
    }
}
