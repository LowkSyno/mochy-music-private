import AVKit
import Combine
import MediaPlayer
import SwiftUI
import UIKit

/// The full screen player: the cover over a slowly moving blur of itself, like Re:Play's immersive player.
struct PlayerView: View {
    /// "LISTENING TOGETHER · ABC123" while you're in a room
    private var roomLabel: String? {
        guard let session = ListenTogether.shared.session else { return nil }
        if session.hosting {
            return session.listeners > 0 ? "HOSTING · \(session.listeners) LISTENING" : "HOSTING ROOM \(session.code)"
        }
        return session.hostName.isEmpty ? "ROOM \(session.code)" : "WITH \(session.hostName.uppercased())"
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showLyrics = UserDefaults.standard.bool(forKey: "rpLyrics")
    @State private var showQueue = false
    @State private var lyricCard: LyricShareRequest?
    @State private var wallpaper: Song?
    /// "Wrong video?": the song whose video you're picking
    @State private var videoPick: Song?
    /// "About this song": the song whose story and credits are open
    @State private var songInfo: Song?
    @State private var artistLookup: ArtistLookup?
    @State private var drift = false
    /// how far the player has been pulled down to close it
    @State private var pull: CGFloat = 0

    private var player: Player { Player.shared }
    private var library: Library { Library.shared }

    var body: some View {
        GeometryReader { geo in
            // the cover fills the top of the screen edge to edge, under the clock, like the Android app
            let top = geo.safeAreaInsets.top
            let coverHeight = (geo.size.height + top + geo.safeAreaInsets.bottom) * 0.56
            ZStack(alignment: .top) {
                background
                if let song = player.current {
                    if showLyrics {
                        VStack(spacing: 0) {
                            handle
                            lyricsHeader(song)
                            LyricsPanel(song: song, onShare: { line in
                                lyricCard = LyricShareRequest(song: song, line: line)
                            })
                            bottomCard
                        }
                        .transition(.opacity)
                    } else {
                        if VideoMode.shared.isOn, !player.isPodcast {
                            // the music video fills the whole screen behind everything, like on Android
                            VideoBackdrop()
                                .transition(.opacity)
                        }
                        cover(song, width: geo.size.width, height: coverHeight, top: top)
                            .padding(.top, -top)
                            .transition(.opacity)
                        VStack(spacing: 0) {
                            // the grabber (and the room you're in) over the cover; the song sits on the cover's fade
                            VStack(spacing: 0) {
                                handle
                                if let roomLabel {
                                    Text(roomLabel)
                                        .font(.inter(11, .bold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .glassPanel(Capsule())
                                        .padding(.top, 4)
                                }
                            }
                            .frame(height: max(60, coverHeight - top - 40), alignment: .top)
                            titleRow
                            scrubber
                                .padding(.top, 20)
                            Spacer(minLength: 8)
                            controls
                            Spacer(minLength: 8)
                            bottomCard
                        }
                        .frame(height: geo.size.height)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.35), value: showLyrics)
        }
        .offset(y: pull)
        .foregroundStyle(.white)
        .sheet(isPresented: $showQueue) {
            QueueView()
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $lyricCard) { request in
            LyricShareSheet(song: request.song, firstLine: request.line)
        }
        .sheet(item: $wallpaper) { song in
            WallpaperSheet(song: song)
        }
        .sheet(item: $videoPick) { song in
            VideoPickerSheet(song: song)
        }
        .sheet(item: $songInfo) { song in
            SongInfoSheet(song: song)
        }
        .sheet(item: $artistLookup) { lookup in
            ArtistSheet(name: lookup.name)
        }
        .newPlaylistPrompt(host: "player")
        .overlay(alignment: .top) {
            DJCaptionView()
                .padding(.top, 60)
                .animation(.spring(duration: 0.35), value: DJ.shared.caption == nil)
        }
        .onAppear {
            updatePalette()
            if player.openOnLyrics {
                player.openOnLyrics = false
                showLyrics = true
            }
        }
        .onChange(of: player.cover) { updatePalette() }
    }

    @State private var palette = Covers.Palette.plain

    private func updatePalette() {
        let fresh = player.cover.map { Covers.palette(of: $0) } ?? .plain
        withAnimation(.easeInOut(duration: 0.6)) { palette = fresh }
    }

    /// Like Android's flagship: the cover fades into a frosted, slowly drifting copy of itself, with a soft shade
    /// under the controls so white writing always reads. The cover's own colour sits underneath while it loads.
    private var background: some View {
        ZStack {
            Color(hexString: palette.deep)
            LinearGradient(colors: [Color(hexString: palette.tint).opacity(0.55), .clear], startPoint: .top, endPoint: .center)
            if let cover = player.cover {
                Rectangle()
                    .fill(Color.clear)
                    .overlay {
                        Image(uiImage: cover)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: showLyrics ? 70 : 54)
                            .scaleEffect(drift ? 1.5 : 1.25)
                            .opacity(showLyrics ? 0.75 : 0.85)
                            .animation(.easeInOut(duration: 14).repeatForever(autoreverses: true), value: drift)
                    }
                    .clipped()
                    .onAppear { drift = !reduceMotion && !SmoothMode.on }
            }
            // the controls' shade: clear at the top, a quarter black by the middle, then held
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.24), location: 0.46),
                                   .init(color: .black.opacity(0.24), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            Color.black.opacity(showLyrics ? 0.35 : 0.12)
        }
        .ignoresSafeArea()
    }

    /// the little grabber at the top; tap it (or pull down) to close
    private var handle: some View {
        Capsule()
            .fill(Color.white.opacity(0.4))
            .frame(width: 40, height: 5)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { dismiss() }
            .gesture(pullToClose)
    }

    /// drag down to close, the same feel as a sheet; measured on the screen so the moving player doesn't fight it
    private var pullToClose: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { pulling($0) }
            .onEnded { _ = letGo($0) }
    }

    private func pulling(_ drag: DragGesture.Value) {
        guard pull > 0 || drag.translation.height > abs(drag.translation.width) else { return }
        pull = max(0, drag.translation.height)
    }

    /// true when the drag was a pull (so it closed the player or sprang back), false for a sideways swipe
    private func letGo(_ drag: DragGesture.Value) -> Bool {
        guard pull > 0 else { return false }
        if drag.translation.height > 130 || drag.predictedEndTranslation.height > 320 {
            dismiss()
        } else {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { pull = 0 }
        }
        return true
    }

    private func cover(_ song: Song, width: CGFloat, height: CGFloat, top: CGFloat) -> some View {
        let video = VideoMode.shared
        // the song's music video, once it's playing, takes the cover's place
        let showsVideo = video.isOn && !player.isPodcast && video.look == .playing
        return ZStack {
            ZStack {
                if let image = player.cover {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Artwork(url: song.artworkLarge, corner: 0)
                }
                // Apple Music's moving cover (or another canvas), when there is one, fades in over the still
                if let moving = player.movingCover, !reduceMotion, !showsVideo {
                    MovingCoverLayer(url: moving, backup: player.movingCoverBackup).id(moving)
                }
            }
            .frame(width: width, height: height)
            // once the video plays the cover steps aside; the spot stays, for swiping songs
            .opacity(showsVideo ? 0 : 1)
            if video.isOn, !player.isPodcast {
                // the video itself, sharp and whole at its own shape, in the middle of the cover's spot with its
                // blur all round it, like Android, instead of zoomed in to fill the screen
                VideoSurface(fill: false)
                    .frame(width: width, height: width * 9 / 16)
                    // top and bottom melt into the glow, so a video with its own black bars (lots of them
                    // have) doesn't sit there as a hard box
                    .mask(
                        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                                               .init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .frame(width: width, height: max(height - top, 1))
                    .padding(.top, top)
                    .opacity(showsVideo ? 1 : 0)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .animation(.easeInOut(duration: 0.45), value: showsVideo)
        // fades into the colour below instead of ending on a hard edge; a video keeps more of itself before the fade
        .mask(
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: showsVideo ? 0.82 : 0.62),
                                   .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        )
        .contentShape(Rectangle())
        // sideways skips songs, down closes the player
        .gesture(
            DragGesture(minimumDistance: 12, coordinateSpace: .global).onChanged { pulling($0) }.onEnded { drag in
                if letGo(drag) { return }
                if drag.translation.width < -70 {
                    Haptics.tap()
                    player.next()
                } else if drag.translation.width > 70 {
                    Haptics.tap()
                    player.previous()
                }
            }
        )
        .id(song.id)
    }

    /// the lyrics page's top: a small cover with the song, tap it to go back to the big cover
    private func lyricsHeader(_ song: Song) -> some View {
        HStack(spacing: 12) {
            Artwork(url: song.artworkSmall, corner: 10)
                .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).font(.inter(17, .bold)).tracking(-0.7).lineLimit(1)
                Text(song.artist).font(.inter(14, .semibold)).tracking(-0.4).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 28)
        .padding(.top, 8)
        .contentShape(Rectangle())
        .onTapGesture { showLyrics = false }
        .gesture(pullToClose)
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(player.current?.title ?? "")
                    .font(.inter(22, .bold))
                    .tracking(-1.2)
                    .lineLimit(1)
                Text(player.current?.artist ?? "")
                    .font(.inter(15, .semibold))
                    .tracking(-0.45)
                    .foregroundStyle(Color.white.opacity(0.72))
                    .lineLimit(1)
                    // tap the artist to open their page
                    .onTapGesture {
                        guard let song = player.current, !player.isPodcast, !song.artist.isEmpty else { return }
                        artistLookup = ArtistLookup(name: song.artist)
                    }
            }
            Spacer(minLength: 8)
            if let song = player.current {
                let liked = library.isLiked(song)
                Button { library.toggleLike(song) } label: {
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .font(.system(size: 16, weight: .semibold))
                        .symbolEffect(.bounce, value: liked)
                        .frame(width: 36, height: 36)
                        .glassBubble(Circle())
                }
                .buttonStyle(Pressable(scale: 0.85))
                Menu {
                    if !player.isPodcast {
                        Section {
                            Button { songInfo = song } label: {
                                Label("About this song", systemImage: "info.circle")
                            }
                            Button { videoPick = song } label: {
                                Label("Wrong video?", systemImage: "film.stack")
                            }
                            if VideoMode.shared.isOn {
                                Picker(selection: Binding(get: { VideoMode.shared.quality },
                                                          set: { VideoMode.shared.setQuality($0) })) {
                                    ForEach(VideoMode.Quality.allCases) { quality in
                                        Text(quality.label).tag(quality)
                                    }
                                } label: {
                                    Label("Video quality", systemImage: "slider.horizontal.3")
                                }
                                .pickerStyle(.menu)
                            }
                        }
                    }
                    Section {
                        Menu {
                            if sleeping {
                                Button("Turn off sleep timer") { player.sleep(after: nil) }
                            }
                            Button(player.isPodcast ? "When this episode ends" : "When this song ends") { player.sleepAtEndOfSong() }
                            ForEach([10, 20, 30, 45, 60, 90], id: \.self) { minutes in
                                Button("\(minutes) minutes") { player.sleep(after: minutes) }
                            }
                        } label: {
                            Label(sleeping ? "Sleep timer is on" : "Sleep timer", systemImage: sleeping ? "moon.zzz.fill" : "moon.zzz")
                        }
                        if let url = song.shareURL {
                            ShareLink(item: url, message: Text("\(song.title) · \(song.artist)")) {
                                Label(player.isPodcast ? "Share episode" : "Share song", systemImage: "square.and.arrow.up")
                            }
                        }
                        if !player.isPodcast {
                            Button { lyricCard = LyricShareRequest(song: song, line: nil) } label: {
                                Label("Lyrics card", systemImage: "quote.bubble")
                            }
                        }
                        Button { wallpaper = song } label: {
                            Label("Make wallpaper", systemImage: "photo.on.rectangle.angled")
                        }
                    }
                    SongMenuItems(song: song)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 36, height: 36)
                        .glassBubble(Circle())
                }
            }
        }
        .padding(.horizontal, 32)
    }

    private var scrubber: some View { PlayerScrubber() }

    /// Android's flagship row: shuffle, back, play, forward, repeat (talk speed and 15/30 second skips for episodes),
    /// big and plain, no circles behind them
    private var controls: some View {
        HStack(spacing: 0) {
            if player.isPodcast {
                // talk speed: 1× → 1.25× → 1.5× → 2× → 0.8×
                slot {
                    Button { Podcasts.shared.nextSpeed() } label: {
                        Text(Self.speedLabel(Podcasts.shared.speed))
                            .font(.inter(15, .heavy).monospacedDigit())
                            .opacity(Podcasts.shared.speed == 1 ? 0.7 : 1)
                            .frame(width: 48, height: 48)
                    }
                }
                slot {
                    Button { player.skip(by: -15) } label: {
                        Image(systemName: "gobackward.15").font(.system(size: 30, weight: .semibold)).frame(width: 64, height: 64)
                    }
                }
            } else {
                slot {
                    Button { player.toggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 19, weight: .semibold))
                            .opacity(player.shuffled ? 1 : 0.5)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel(player.shuffled ? "Shuffle on" : "Shuffle off")
                }
                slot {
                    Button { player.previous() } label: {
                        Image(systemName: "backward.fill").font(.system(size: 36, weight: .bold)).frame(width: 64, height: 64)
                    }
                    .accessibilityLabel("Previous")
                }
            }
            slot {
                Button { player.toggle() } label: {
                    ZStack {
                        if player.isLoading {
                            ProgressView().tint(.white).scaleEffect(1.4)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 50, weight: .bold))
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }
                    .frame(width: 80, height: 80)
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            }
            if player.isPodcast {
                slot {
                    Button { player.skip(by: 30) } label: {
                        Image(systemName: "goforward.30").font(.system(size: 30, weight: .semibold)).frame(width: 64, height: 64)
                    }
                }
                slot {
                    // the next episode in the list
                    Button { player.next() } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .opacity(player.upNext.isEmpty ? 0.3 : 0.7)
                            .frame(width: 48, height: 48)
                    }
                    .disabled(player.upNext.isEmpty)
                }
            } else {
                slot {
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 36, weight: .bold)).frame(width: 64, height: 64)
                    }
                    .accessibilityLabel("Next")
                }
                slot {
                    Button { player.cycleRepeat() } label: {
                        Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 19, weight: .semibold))
                            .opacity(player.repeatMode == .off ? 0.5 : 1)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel(player.repeatMode == .off ? "Repeat off" : (player.repeatMode == .one ? "Repeat one" : "Repeat all"))
                }
            }
        }
        .padding(.horizontal, 22)
        .buttonStyle(Pressable(scale: 0.84))
    }

    /// one of the row's five equal slots, its button in the middle
    private func slot<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content().frame(maxWidth: .infinity)
    }

    private var sleeping: Bool { player.sleepAt != nil || player.sleepAtEnd }

    static func speedLabel(_ speed: Double) -> String {
        speed == speed.rounded() ? "\(Int(speed))×" : String(format: "%g×", speed)
    }

    /// Android's flagship bar: the phone's volume as a thin line, then where the music plays on the left and the
    /// lyrics and queue pill on the right
    private var bottomCard: some View {
        VStack(spacing: 16) {
            VolumeLine()
                .frame(height: 28)
            HStack(spacing: 12) {
                OutputPill()
                Spacer(minLength: 0)
                pagesPill
            }
        }
        .padding(.horizontal, 30)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    /// lyrics and queue in one pill; the open one a touch brighter
    private var pagesPill: some View {
        HStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { showLyrics.toggle() }
            } label: {
                pillHalf(icon: showLyrics ? "quote.bubble.fill" : "quote.bubble", title: "Lyrics", lit: showLyrics)
            }
            .accessibilityLabel(showLyrics ? "Hide lyrics" : "Lyrics")
            Rectangle()
                .fill(Color.white.opacity(0.18))
                .frame(width: 1, height: 14)
            Button { showQueue = true } label: {
                pillHalf(icon: "list.bullet", title: "Queue", lit: false)
            }
            .accessibilityLabel("Queue")
        }
        .glassBubble(Capsule(), fallback: Color.white.opacity(0.1), interactive: false)
        .clipShape(Capsule())
        .buttonStyle(Pressable(scale: 0.92))
    }

    private func pillHalf(icon: String, title: String, lit: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold))
            Text(title).font(.inter(12, .bold)).tracking(-0.3)
        }
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background(Color.white.opacity(lit ? 0.16 : 0))
        .contentShape(Rectangle())
    }
}

/// The phone's volume as a thin line with a speaker each side, like Android's flagship (and the iPhone's own
/// Control Center). iOS only lets apps move the volume through its own slider, so this is that slider, restyled.
private struct VolumeLine: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
            SystemVolumeSlider()
                .frame(height: 28)
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
        }
        .accessibilityElement(children: .contain)
    }
}

private struct SystemVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.setVolumeThumbImage(Self.thumb, for: .normal)
        view.setVolumeThumbImage(Self.thumb, for: .highlighted)
        if let slider = view.subviews.compactMap({ $0 as? UISlider }).first {
            slider.minimumTrackTintColor = .white
            slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.22)
        }
        return view
    }

    func updateUIView(_ view: MPVolumeView, context: Context) {}

    /// a small white dot to hold, so the line stays thin like Android's
    private static let thumb: UIImage = {
        let size = CGSize(width: 14, height: 14)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
        }
    }()
}

/// Where the music plays ("iPhone", "AirPods Pro", a speaker), tap it to pick another, like Android's output pill
private struct OutputPill: View {
    @State private var name = "iPhone"

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
            Text(name)
                .font(.inter(12, .bold))
                .tracking(-0.3)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(height: 32)
        .glassBubble(Capsule(), fallback: Color.white.opacity(0.1), interactive: false)
        // iOS's own picker sits on top, see-through, so a tap anywhere on the pill opens it
        .overlay { ClearRoutePicker() }
        .onAppear { name = OutputPill.currentName() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in
            Task { @MainActor in name = OutputPill.currentName() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playing on \(name)")
        .accessibilityAddTraits(.isButton)
    }

    private var icon: String {
        let lower = name.lowercased()
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("iphone") { return "iphone" }
        if lower.contains("car") { return "car.fill" }
        if lower.contains("tv") { return "appletv.fill" }
        return "hifispeaker.fill"
    }

    static func currentName() -> String {
        guard let output = AVAudioSession.sharedInstance().currentRoute.outputs.first else { return "iPhone" }
        if output.portType == .builtInSpeaker || output.portType == .builtInReceiver { return "iPhone" }
        return output.portName
    }
}

/// iOS's AirPlay picker with nothing drawn, so whatever's under it shows while it still takes the tap
private struct ClearRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .clear
        view.activeTintColor = .clear
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

/// The progress bar and times. Its own view, because it reads the song's position (twice a second) and only it needs
/// to redraw for that, not the whole player with its cover and background.
private struct PlayerScrubber: View {
    @State private var scrubbing: Double?
    private var player: Player { Player.shared }

    var body: some View {
        let total = max(player.duration, 1)
        let shown = scrubbing ?? player.position
        VStack(spacing: 6) {
            GeometryReader { geo in
                let fraction = max(0, min(1, shown / total))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.22))
                    Capsule().fill(Color.white)
                        .frame(width: max(14, fraction * geo.size.width))
                }
                .frame(height: scrubbing == nil ? 6 : 11)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            scrubbing = min(max(0, drag.location.x / max(geo.size.width, 1)), 1) * total
                        }
                        .onEnded { _ in
                            if let target = scrubbing { player.seek(to: target) }
                            scrubbing = nil
                        }
                )
            }
            .frame(height: 22)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: scrubbing == nil)
            HStack {
                Text(Song.clock(shown))
                Spacer()
                Text(Song.clock(player.duration))
            }
            .font(.inter(12, .medium).monospacedDigit())
            .foregroundStyle(Color.white.opacity(0.75))
        }
        .padding(.horizontal, 32)
    }
}

/// Lyrics that follow the song; tap a line to jump there, hold it to share it.
struct LyricsPanel: View {
    let song: Song
    /// hold a line → "Share as a card"
    var onShare: ((Int) -> Void)? = nil
    @State private var lines: [LyricLine] = []
    @State private var loading = true
    /// the line being sung, set by LyricsClock only when it moves on, so the lines aren't redrawn twice a second
    @State private var active: Int?

    private var player: Player { Player.shared }

    /// lines near the one being sung go softer, like Mochy's lyrics; ones further off are only dimmed, because a
    /// blur on every line of a long song made scrolling heavy
    private func blur(for id: Int) -> CGFloat {
        guard let active else { return 0 }
        let gap = abs(id - active)
        guard gap <= 8 else { return 0 }
        return min(CGFloat(gap) * 0.9, 3.5)
    }

    var body: some View {
        Group {
            if loading {
                ProgressView().tint(.white)
            } else if lines.isEmpty {
                VStack(spacing: 8) {
                    Text("🥀").font(.inter(.largeTitle))
                    Text("No lyrics for this one").foregroundStyle(Theme.muted)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(lines) { line in
                                Text(line.text.isEmpty ? "♪" : line.text)
                                    .font(.inter(30, .bold))
                                    .tracking(-1.2)
                                    .foregroundStyle(line.id == active || active == nil ? Color.white : Color.white.opacity(0.3))
                                    .blur(radius: blur(for: line.id))
                                    .scaleEffect(line.id == active ? 1.0 : 0.97, anchor: .leading)
                                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: active)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(line.id)
                                    .onTapGesture {
                                        if let time = line.time { player.seek(to: time) }
                                    }
                                    .contextMenu {
                                        if !line.text.isEmpty {
                                            Button { onShare?(line.id) } label: {
                                                Label("Share as a card", systemImage: "quote.bubble")
                                            }
                                            Button { UIPasteboard.general.string = line.text } label: {
                                                Label("Copy line", systemImage: "doc.on.doc")
                                            }
                                        }
                                    }
                            }
                        }
                        .padding(.vertical, 140)
                        .padding(.horizontal, 28)
                    }
                    .onChange(of: active) { _, id in
                        guard let id else { return }
                        withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
                .mask(
                    LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .top, endPoint: .bottom)
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LyricsClock(lines: lines, active: $active))
        .task(id: song.id) {
            loading = true
            active = nil
            lines = await Lyrics.shared.lines(for: song)
            loading = false
        }
    }
}

/// Reads the song's position (it changes twice a second) and only tells the lyrics when the line being sung changes,
/// so only this empty view redraws on every tick.
private struct LyricsClock: View {
    let lines: [LyricLine]
    @Binding var active: Int?

    var body: some View {
        let now: Double? = lines.first?.time == nil ? nil : Player.shared.position + 0.35
        let line = now.flatMap { now in lines.last(where: { ($0.time ?? 0) <= now })?.id }
        Color.clear
            .onAppear { active = line }
            .onChange(of: line) { _, fresh in active = fresh }
    }
}

struct QueueView: View {
    private var player: Player { Player.shared }

    var body: some View {
        NavigationStack {
            List {
                if let current = player.current {
                    Section("Now playing") {
                        SongRow(song: current, swipe: false) { player.toggle() }
                    }
                }
                Section(player.upNext.isEmpty ? "Nothing up next" : "Up next") {
                    ForEach(player.upNext) { song in
                        SongRow(song: song, swipe: false) { player.jump(to: song) }
                    }
                    .onDelete { offsets in
                        let doomed = offsets.compactMap { player.upNext[safe: $0] }
                        for song in doomed { player.remove(song) }
                    }
                    .onMove { source, destination in
                        player.moveUpNext(from: source, to: destination)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        AddToPlaylistMenu(songs: player.queue, title: "Save queue to a playlist")
                    } label: {
                        Image(systemName: "text.badge.plus")
                    }
                    .disabled(player.queue.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
        }
        .newPlaylistPrompt(host: "queue")
    }
}

/// Apple Music's moving cover, silent and looping, fading in once its first frame is ready
struct MovingCoverLayer: View {
    let url: URL
    var backup: URL? = nil
    @State private var ready = false

    var body: some View {
        LoopingVideo(url: url, fallback: backup, onReady: {
            withAnimation(.easeOut(duration: 0.7)) { ready = true }
        }, onFail: {
            // it wouldn't keep moving: the still cover rather than a frozen frame
            withAnimation(.easeOut(duration: 0.4)) { ready = false }
        })
        .opacity(ready ? 1 : 0)
        .allowsHitTesting(false)
    }
}
