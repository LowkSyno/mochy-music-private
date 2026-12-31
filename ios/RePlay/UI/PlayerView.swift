import AVKit
import Combine
import MediaPlayer
import SwiftUI
import UIKit

/// The full screen player, laid out like Android's flagship: the cover (or the music video) edge to edge at the top,
/// fading into a blur of itself; the song with its format badge, like and menu; the wavy seek bar with the time left;
/// three big buttons drawn from the design's own shapes; and at the bottom a deck of two faint glass cards, the line
/// being sung in front and the next song peeking from behind. Swipe the deck up to swap the cards, tap it to open
/// that page (lyrics or the queue) right in the player.
struct PlayerView: View {
    enum Page: Equatable {
        case main, lyrics, queue
    }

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
    @State private var page: Page = UserDefaults.standard.bool(forKey: "rpLyrics") ? .lyrics : .main
    @State private var lyricCard: LyricShareRequest?
    @State private var wallpaper: Song?
    /// "Wrong video?": the song whose video you're picking
    @State private var videoPick: Song?
    /// the music video full screen and sideways, lyrics in the corner
    @State private var landscape = false
    /// "Wrong lyrics?": the song whose lyrics you're picking
    @State private var lyricsPick: Song?
    @State private var karaoke = false
    /// "About this song": the song whose story and credits are open
    @State private var songInfo: Song?
    @State private var tapShare = false
    @State private var artistLookup: ArtistLookup?
    @State private var drift = false
    /// how far the player has been pulled down to close it
    @State private var pull: CGFloat = 0
    /// counts up to open iOS's AirPlay picker from the menu
    @State private var pickOutput = 0
    @State private var menuOpen = false
    @State private var menuAfter: PlayerMenuAction?
    @State private var palette = Covers.Palette.plain
    /// One-hand mode: a shorter cover, the song and its buttons lower, a close button by your thumb
    @AppStorage(PlayerView.oneHandKey) private var oneHand = false
    static let oneHandKey = "rp.oneHand"
    /// the Simple look (Settings → Customisation → App style)
    private var look: PlayerLook { PlayerLooks.shared.now }
    /// the players side by side, after holding the cover
    @State private var switching = false
    /// "Save or use cover"
    @State private var coverOptions: Song?
    /// where Melt's words start, from the top of the safe part of the screen
    @State private var meltWords: CGFloat = 0
    @AppStorage(MeltPrefs.lyricKey) private var meltLyric = false
    @AppStorage(MeltPrefs.volumeKey) private var meltVolume = false
    @AppStorage(MeltPrefs.friendsKey) private var meltFriends = true
    @AppStorage(MeltPrefs.restKey) private var meltRest = true
    /// Melt's buttons are out of the way, so a canvas has the page to itself
    @State private var rested = false
    /// sent away by a tap on the picture: then they stay away until the next tap, paused or not
    @State private var restAsked = false
    /// Melt's own menu, the card by the ⋯
    @State private var cardOpen = false
    /// counts your taps, so the wait starts over with each
    @State private var meltTouches = 0
    /// where this song's canvas goes in the Simple look, once its shape is known
    @State private var canvasSpot: SimpleCanvas?
    /// the canvas filling the page right now
    @State private var canvasMoving: URL?

    private var player: Player { Player.shared }
    private var library: Library { Library.shared }

    var body: some View {
        doors(
            Group {
                switch look {
                case .simple: simpleLayout
                case .melt: meltLayout
                case .replay: flagshipLayout
                }
            }
            .offset(y: pull)
            .foregroundStyle(.white)
            .background {
                HiddenRoutePicker(ask: pickOutput)
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        )
    }

    /// Simple: everything in one column, with the lyrics or the queue taking the cover's place when they're open
    private var simpleLayout: some View {
        VStack(spacing: 0) {
            if let song = player.current {
                ZStack(alignment: .top) {
                    switch page {
                    case .main: simpleTop(song).transition(.opacity)
                    case .lyrics: lyricsPage(song).transition(.opacity)
                    case .queue: queuePage(song).transition(.opacity)
                    }
                }
                .frame(maxHeight: .infinity)
                SimpleTransport()
                    .padding(.top, 14)
                WavySeekBar(accent: .white, side: SimplePlayerLook.side, flat: true)
                    .padding(.top, 18)
                SimplePlayerFoot(page: $page, pickOutput: { pickOutput += 1 }) { simpleMenuButton(song) }
                    .padding(.top, 8)
                    .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.25), value: page)
        .background { simpleBackground }
        .task(id: player.movingCover) { await placeCanvas() }
    }

    /// Melt: the cover edge to edge melting into its own colours, the words and buttons on those. Everything sits at its own
    /// part of the page's height, so it's laid out the same on every iPhone.
    private var meltLayout: some View {
        let ink = MeltInk(accent: palette.accent)
        return GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            let full = geo.size.height + top + geo.safeAreaInsets.bottom
            let place = MeltPlace(full: full, top: top, width: geo.size.width)
            // with the buttons away the title waits at the foot of the page
            let drop = rested ? max(geo.size.height - 58 - (place.above - place.underHead - 42), 0) : 0
            if let song = player.current {
                VStack(spacing: 0) {
                    ZStack(alignment: .top) {
                        switch page {
                        case .main: meltTop(song, ink: ink, place: place, drop: drop).transition(.opacity)
                        case .lyrics: lyricsPage(song).transition(.opacity)
                        case .queue: queuePage(song).transition(.opacity)
                        }
                    }
                    .frame(height: place.above)
                    .zIndex(1)
                    meltControls(song, ink: ink, place: place, width: geo.size.width)
                        .opacity(rested ? 0 : 1)
                        .offset(y: rested ? 90 : 0)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                .simultaneousGesture(TapGesture().onEnded { meltTouches += 1 })
                .overlay { if rested { meltWaker } }
                .overlay { meltCard(song, width: geo.size.width) }
                .coordinateSpace(name: "melt")
                .background(alignment: .top) {
                    MeltPicture(song: song, words: meltWords + top + drop, size: CGSize(width: geo.size.width, height: full),
                                pageCanvas: pageCanvas, coverCanvas: coverCanvas, showsVideo: showsMusicVideo, covered: page != .main, filled: rested) { moving in
                        canvasMoving = moving ? pageCanvas : nil
                    }
                    .offset(y: -top)
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: page)
        .task(id: player.movingCover) { await placeCanvas() }
        .task(id: "\(meltMayRest) \(meltTouches)") {
            guard meltMayRest else {
                if !restAsked { wakeMelt() }
                return
            }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.6)) { rested = true }
        }
        // the next song is always introduced with its buttons, and nothing stays away over a picture that stopped moving
        .onChange(of: player.current?.id) { wakeMelt() }
        .onChange(of: meltCanFill) { _, can in if !can { wakeMelt() } }
    }

    /// something moves up there: a canvas, a moving cover or the music video
    private var meltCanFill: Bool {
        page == .main && (coverCanvas != nil || showsMusicVideo || (pageCanvas != nil && canvasMoving == pageCanvas))
    }

    /// a tap on the moving picture gives it the whole page
    private func fillMelt() {
        guard meltCanFill, !rested, !switching, !cardOpen else { return }
        Haptics.tap()
        restAsked = true
        withAnimation(.easeInOut(duration: 0.45)) { rested = true }
    }

    @ViewBuilder
    private func meltCard(_ song: Song, width: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            if cardOpen {
                Color.black.opacity(0.34)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { closeCard() }
                    .accessibilityLabel("Close the menu")
                    .accessibilityAddTraits(.isButton)
                    .transition(.opacity)
                MeltMenuCard(song: song, run: { action in
                    closeCard()
                    menuAfter = action
                    runMenuAction()
                }, tools: {
                    closeCard()
                    menuOpen = true
                }, close: { closeCard() })
                .frame(width: min(max(width * 0.62, 256), 300))
                .padding(.trailing, 12)
                .padding(.bottom, 4)
                .padding(.top, 8)
                .transition(.scale(scale: 0.4, anchor: .bottomTrailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    private func closeCard() {
        withAnimation(.easeOut(duration: 0.17)) { cardOpen = false }
    }

    private func meltControls(_ song: Song, ink: MeltInk, place: MeltPlace, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            MeltSeekBar(ink: ink, song: song, side: place.side)
                .frame(height: MeltPlace.line)
            MeltTransport(ink: ink, width: width)
                .padding(.top, place.overButtons)
            ZStack {
                if meltVolume { MeltVolume(ink: ink, side: place.side) }
            }
            .frame(height: place.overFoot)
            MeltFoot(page: $page, song: song, ink: ink, width: width, gap: place.overName, showsFriends: meltFriends,
                     pickOutput: { pickOutput += 1 })
        }
    }

    /// over the buttons while they're away: a tap brings them back and never presses one you can't see
    private var meltWaker: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { wakeMelt() }
            .gesture(coverSwipe)
            // the title, the star and the menu at the foot still work
            .padding(.bottom, 60)
            .accessibilityElement()
            .accessibilityLabel("Show the buttons")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { wakeMelt() }
    }

    /// only over a canvas that fills the page and really moves, with nothing open, and never with VoiceOver on
    private var meltMayRest: Bool {
        guard meltRest, page == .main, player.isPlaying, let canvasMoving, canvasMoving == pageCanvas else { return false }
        return !menuOpen && !cardOpen && !switching && coverOptions == nil && !UIAccessibility.isVoiceOverRunning
    }

    private func wakeMelt() {
        guard rested else { return }
        restAsked = false
        withAnimation(.easeInOut(duration: 0.4)) { rested = false }
        meltTouches += 1
    }

    private func meltTop(_ song: Song, ink: MeltInk, place: MeltPlace, drop: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                // nothing to see on the cover: a tap at the very top still closes the player
                Color.clear
                    .frame(height: 28)
                    .contentShape(Rectangle())
                    .onTapGesture { dismiss() }
                    .gesture(pullToClose)
                    .accessibilityElement()
                    .accessibilityLabel("Close the player")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { dismiss() }
                if sleeping {
                    Menu { sleepChoices } label: { MeltGlyph(icon: "moon.fill", size: 17, tint: ink.ink, dot: true) }
                        .accessibilityLabel("Sleep timer is on")
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 14)
                }
            }
            if let roomLabel {
                Text(roomLabel).font(.inter(11, .bold)).foregroundStyle(ink.ink).lineLimit(1)
            }
            // the picture itself: swipe it for other songs, pull it down to close, hold it for the other players
            Color.clear
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { fillMelt() }
                .gesture(coverSwipe)
                .simultaneousGesture(holdToSwitch)
                .accessibilityElement()
                .accessibilityLabel("Cover of \(song.title)")
                .accessibilityAction(named: "Switch player") { switching = true }
            MeltHead(song: song, ink: ink, width: place.width, openArtist: {
                guard !player.isPodcast, !song.artist.isEmpty else { return }
                artistLookup = ArtistLookup(name: song.artist)
            }, openInfo: {
                if !player.isPodcast { songInfo = song }
            }) { meltMenuButton(song, ink: ink) }
            .animation(.easeInOut(duration: 0.3), value: song.id)
            .offset(y: drop)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("melt")).minY } action: { meltWords = $0 }
            ZStack {
                if meltLyric, !player.isPodcast {
                    MeltLyricLine(song: song, ink: ink, side: place.side) { open(.lyrics) }
                }
            }
            .frame(height: place.underHead)
            .opacity(drop > 0 ? 0 : 1)
        }
    }

    @ViewBuilder
    private func meltMenuButton(_ song: Song, ink: MeltInk) -> some View {
        if player.isPodcast {
            Menu { playerMenu(song) } label: { MeltGlyph(icon: "ellipsis", size: 18, tint: ink.ink, room: MeltLook.headButton) }
                .accessibilityLabel("More")
        } else {
            MeltButton(icon: "ellipsis", label: "More", size: 18, tint: ink.ink, room: MeltLook.headButton) {
                Haptics.tap()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { cardOpen = true }
            }
        }
    }

    /// hold the cover and the players come up side by side
    private var holdToSwitch: some Gesture {
        LongPressGesture(minimumDuration: 0.45).onEnded { _ in
            guard pull == 0 else { return }
            Haptics.thud()
            switching = true
        }
    }

    private var simpleBackground: some View {
        ZStack {
            SimplePlayerBackground(tint: Color(hexString: palette.tint))
            if let link = pageCanvas {
                SimpleCanvasPage(url: link, backup: player.movingCoverBackup) { moving in
                    canvasMoving = moving ? link : nil
                }
                .id(link)
                // lyrics and the queue are read on the plain colour
                .opacity(page == .main ? 1 : 0)
                .animation(.easeInOut(duration: 0.3), value: page)
            }
        }
    }

    /// a canvas that fills the page behind the buttons, unless the music video is playing
    private var pageCanvas: URL? {
        guard case .page(let link) = canvasSpot, link == player.movingCover, !reduceMotion, !showsMusicVideo else { return nil }
        return link
    }

    /// a canvas that moves inside the square cover
    private var coverCanvas: URL? {
        guard case .cover(let link) = canvasSpot, player.movingCover != nil, !reduceMotion, !showsMusicVideo,
              link == player.movingCover || link == player.movingCoverSquare else { return nil }
        return link
    }

    private var showsMusicVideo: Bool {
        VideoMode.shared.isOn && !player.isPodcast && VideoMode.shared.look == .playing
    }

    private func placeCanvas() async {
        canvasMoving = nil
        guard let link = player.movingCover else {
            canvasSpot = nil
            return
        }
        if let square = player.movingCoverSquare {
            canvasSpot = .cover(square)
            return
        }
        canvasSpot = nil
        let fills = await SimpleCanvas.fillsPage(link)
        if !Task.isCancelled { canvasSpot = fills ? .page(link) : .cover(link) }
    }

    /// the canvas is moving behind everything, so the big cover steps aside and a small one sits by the title
    private var canvasBehind: Bool { pageCanvas != nil && canvasMoving == pageCanvas }

    private func simpleTop(_ song: Song) -> some View {
        VStack(spacing: 0) {
            SimplePlayerHeader(room: roomLabel) { dismiss() }
                .contentShape(Rectangle())
                .gesture(pullToClose)
            SimplePlayerCover(song: song, canvas: coverCanvas, hidden: canvasBehind)
                .gesture(coverSwipe)
                .simultaneousGesture(holdToSwitch)
                .padding(.horizontal, SimplePlayerLook.coverSide)
                .padding(.top, 10)
                .padding(.bottom, 20)
                .frame(maxWidth: 560, maxHeight: .infinity)
            SimplePlayerTitle(song: song, showsCover: canvasBehind, openArtist: {
                guard !player.isPodcast, !song.artist.isEmpty else { return }
                artistLookup = ArtistLookup(name: song.artist)
            }, openInfo: {
                if !player.isPodcast { songInfo = song }
            })
        }
    }

    @ViewBuilder
    private func simpleMenuButton(_ song: Song) -> some View {
        if player.isPodcast {
            Menu { playerMenu(song) } label: { SimpleGlyph(icon: "ellipsis", opacity: 0.8) }
                .accessibilityLabel("More")
        } else {
            Button {
                Haptics.tap()
                menuOpen = true
            } label: { SimpleGlyph(icon: "ellipsis", opacity: 0.8) }
            .buttonStyle(Pressable(scale: 0.85))
            .accessibilityLabel("More")
        }
    }

    private var flagshipLayout: some View {
        GeometryReader { geo in
            // the cover fills the top of the screen edge to edge, under the clock, like the Android app
            let top = geo.safeAreaInsets.top
            let bottom = geo.safeAreaInsets.bottom
            let full = geo.size.height + top + bottom
            let coverHeight = full * (oneHand ? 0.44 : 0.56)
            let layout = FlagshipLayout(width: geo.size.width, fullHeight: full, bottomInset: bottom)
            ZStack(alignment: .top) {
                background
                if let song = player.current {
                    if VideoMode.shared.isOn, !player.isPodcast {
                        // the music video's blur fills the whole screen behind everything, like on Android
                        VideoBackdrop()
                    }
                    if page == .main {
                        cover(song, width: geo.size.width, height: coverHeight, top: top)
                            .padding(.top, -top)
                            .transition(.opacity)
                    }
                    VStack(spacing: 0) {
                        ZStack(alignment: .top) {
                            switch page {
                            case .main:
                                mainTop
                                    .transition(.opacity)
                            case .lyrics:
                                lyricsPage(song)
                                    .transition(.opacity)
                            case .queue:
                                queuePage(song)
                                    .transition(.opacity)
                            }
                        }
                        .frame(maxHeight: .infinity)
                        WavySeekBar(accent: Color(hexString: palette.accent))
                            .padding(.top, 10)
                        // the buttons sit halfway between the seek bar and the deck, as Android works it out
                        Color.clear
                            .frame(height: oneHand ? min(layout.gap, 14) : layout.gap)
                        FlagshipTransport(width: geo.size.width)
                            .frame(height: layout.transportHeight)
                    }
                    .padding(.bottom, max(layout.deckHeight + layout.gap - bottom, 0))
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: page)
            // the deck sits right on the screen's bottom edge, its cards running off it
            .overlay(alignment: .bottom) {
                if let song = player.current {
                    PlayerDeck(page: $page, song: song, lift: layout.deckLift, onPull: pulling, onLetGo: letGo)
                        .frame(height: layout.deckHeight)
                        .padding(.horizontal, 26)
                        .offset(y: bottom)
                }
            }
        }
    }

    /// every page and sheet that opens over the player, the same for both looks
    private func doors<Content: View>(_ content: Content) -> some View {
        content
        .sheet(item: $lyricCard) { request in
            LyricShareSheet(song: request.song, firstLine: request.line)
        }
        .sheet(item: $wallpaper) { song in
            WallpaperSheet(song: song)
        }
        .sheet(item: $videoPick) { song in
            VideoPickerSheet(song: song)
        }
        .sheet(item: $lyricsPick) { song in
            LyricsPickerSheet(song: song).darkSheet()
        }
        .fullScreenCover(isPresented: $karaoke) {
            KaraokeView()
        }
        .fullScreenCover(isPresented: $landscape) {
            LandscapeVideoView()
        }
        // turn the phone sideways while the music video plays and it goes full screen, like on Android
        .onAppear { UIDevice.current.beginGeneratingDeviceOrientationNotifications() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            guard !landscape, VideoMode.shared.look == .playing,
                  LandscapeVideoView.angle(for: UIDevice.current.orientation) != nil else { return }
            landscape = true
        }
        .sheet(item: $songInfo) { song in
            SongInfoSheet(song: song)
        }
        .modifier(PlayerExtraDoors(switching: $switching, coverOptions: $coverOptions, closed: runMenuAction) { menuAfter = .wallpaper })
        .sheet(isPresented: $tapShare) {
            TapShareSheet()
        }
        .sheet(isPresented: $menuOpen, onDismiss: runMenuAction) {
            if let song = player.current {
                PlayerMenuSheet(song: song) { action in
                    menuAfter = action
                    menuOpen = false
                }
            }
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
            #if DEBUG && targetEnvironment(simulator)
            Task {
                try? await Task.sleep(for: .seconds(3))
                if ShotPlan.switching { switching = true }
                if ShotPlan.meltCard { cardOpen = true }
                if ShotPlan.savesCover { coverOptions = player.current }
            }
            #endif
            if PlayerLooks.shared.shouldTell() {
                Toaster.shared.show("New: switch players", detail: "Hold the cover to pick another one", icon: "hand.tap")
            }
            if player.openOnLyrics {
                player.openOnLyrics = false
                page = .lyrics
            }
        }
        .onChange(of: player.cover) { updatePalette() }
        .onChange(of: player.current == nil) { _, gone in
            if gone { page = .main }
        }
    }

    private func updatePalette() {
        let fresh = player.cover.map { Covers.palette(of: $0) } ?? .plain
        withAnimation(.easeInOut(duration: 0.6)) { palette = fresh }
    }

    private func open(_ target: Page) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { page = target }
    }

    /// Like Android's flagship: the cover fades into a frosted, slowly drifting copy of itself, with a soft shade
    /// under the controls so white writing always reads. The cover's own colour sits underneath while it loads.
    private var background: some View {
        let paged = page != .main
        return ZStack {
            Color(hexString: palette.deep)
            LinearGradient(colors: [Color(hexString: palette.tint).opacity(0.55), .clear], startPoint: .top, endPoint: .center)
            if let cover = player.cover {
                Rectangle()
                    .fill(Color.clear)
                    .overlay {
                        Image(uiImage: cover)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: paged ? 70 : 54)
                            .scaleEffect(drift ? 1.5 : 1.25)
                            .opacity(paged ? 0.75 : 0.85)
                            .animation(.easeInOut(duration: 14).repeatForever(autoreverses: true), value: drift)
                    }
                    .clipped()
                    .onAppear { drift = !reduceMotion && !SmoothMode.on }
            }
            // the controls' shade: clear at the top, a quarter black by the middle, then held
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.24), location: 0.46),
                                   .init(color: .black.opacity(0.24), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            Color.black.opacity(paged ? 0.35 : 0.12)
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
                // the video itself, filling the cover's whole spot edge to edge (the sides cut off, black bars
                // baked into the video zoomed away) and fading into its own blur under the controls
                VideoSurface(fill: true)
                    .frame(width: width, height: height)
                    .opacity(showsVideo ? 1 : 0)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .animation(.easeInOut(duration: 0.45), value: showsVideo)
        // fades into the colour below instead of ending on a hard edge; a video keeps more of itself before the fade
        .mask(
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: showsVideo ? 0.7 : 0.62),
                                   .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        )
        .contentShape(Rectangle())
        .gesture(coverSwipe)
        .simultaneousGesture(holdToSwitch)
        .accessibilityAction(named: "Switch player") { switching = true }
        .id(song.id)
    }

    /// sideways skips songs, down closes the player
    private var coverSwipe: some Gesture {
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
    }

    // MARK: - the main look

    /// the grabber (and the room you're in) over the cover; the song sits on the cover's fade, right over the seek bar
    private var mainTop: some View {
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
            if oneHand {
                // the whole empty space over the song pulls the player closed, no reaching for the top
                Color.clear
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(pullToClose)
                    .simultaneousGesture(holdToSwitch)
            } else {
                Spacer(minLength: 0)
            }
            titleRow
        }
    }

    /// Android's song row: the title in bold with the stream's format in a thin outlined badge, the artist under it,
    /// and two round buttons on the right, like and the menu
    private var titleRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(player.current?.title ?? "")
                        .font(.inter(22, .bold))
                        .tracking(-1.1)
                        .lineLimit(1)
                        .frame(height: 28)
                    if !player.isPodcast {
                        Button {
                            Haptics.tap()
                            StreamInfoDoor.shared.open = true
                        } label: {
                            FormatBadge(text: player.quality).contentShape(Rectangle().inset(by: -8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens stream info")
                    }
                }
                Text(player.current?.artist ?? "")
                    .font(.inter(16, .semibold))
                    .tracking(-0.8)
                    .foregroundStyle(Color.white.opacity(0.7))
                    .lineLimit(1)
                    .frame(height: 24)
                    // tap the artist to open their page
                    .onTapGesture {
                        guard let song = player.current, !player.isPodcast, !song.artist.isEmpty else { return }
                        artistLookup = ArtistLookup(name: song.artist)
                    }
            }
            .contentShape(Rectangle())
            // the song's story and credits, like Android's song details
            .onTapGesture {
                guard let song = player.current, !player.isPodcast else { return }
                songInfo = song
            }
            Spacer(minLength: 8)
            if let song = player.current {
                HStack(spacing: 7) {
                    if oneHand {
                        Button { dismiss() } label: { RoundIcon(systemName: "chevron.down") }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Close player")
                    }
                    likeButton(song)
                    menuButton(song)
                }
            }
        }
        .padding(.horizontal, 32)
    }

    private func likeButton(_ song: Song) -> some View {
        let liked = library.isLiked(song)
        return Button { library.toggleLike(song) } label: {
            RoundIcon(systemName: liked ? "heart.fill" : "heart", lit: liked)
                .symbolEffect(.bounce, value: liked)
        }
        .buttonStyle(Pressable(scale: 0.85))
        .accessibilityLabel(liked ? "Unlike" : "Like")
    }

    /// lyrics out of time or the wrong ones: nudge them, or pick another source's
    private func lyricsMenu(_ song: Song) -> some View {
        let prefs = LyricsPrefs.shared
        let offset = prefs.offset(song.id)
        return Menu {
            Button { karaoke = true } label: {
                Label("Karaoke", systemImage: "music.mic")
            }
            Button { lyricsPick = song } label: {
                Label("Wrong lyrics? Pick others", systemImage: "text.badge.checkmark")
            }
            Section(offset == 0 ? "Timing" : String(format: "Timing %+.1fs", offset)) {
                Button { prefs.nudge(song.id, by: 0.5) } label: {
                    Label("Lyrics are late", systemImage: "backward")
                }
                Button { prefs.nudge(song.id, by: -0.5) } label: {
                    Label("Lyrics are early", systemImage: "forward")
                }
                if offset != 0 {
                    Button { prefs.reset(song.id) } label: {
                        Label("Reset timing", systemImage: "arrow.uturn.backward")
                    }
                }
            }
        } label: {
            RoundIcon(systemName: "quote.bubble", lit: offset != 0 || Lyrics.picked(for: song.id) != nil)
        }
        .accessibilityLabel("Lyrics options")
    }

    /// songs open the menu sheet (the glowing card and quick tiles); podcasts keep their short pop-up menu
    @ViewBuilder
    private func menuButton(_ song: Song) -> some View {
        if player.isPodcast {
            Menu {
                playerMenu(song)
            } label: {
                RoundIcon(systemName: "chevron.up", tint: 0.9)
            }
            .accessibilityLabel("More")
        } else {
            Button {
                Haptics.tap()
                menuOpen = true
            } label: {
                RoundIcon(systemName: "chevron.up", tint: 0.9)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("More")
        }
    }

    /// what the menu sheet asked for, once it has closed (a page can't open while the sheet is still up)
    private func runMenuAction() {
        guard let action = menuAfter, let song = player.current else { return }
        menuAfter = nil
        switch action {
        case .about: songInfo = song
        case .lyricsCard: lyricCard = LyricShareRequest(song: song, line: nil)
        case .wallpaper: wallpaper = song
        case .cover: coverOptions = song
        case .looks: switching = true
        case .streamInfo: StreamInfoDoor.shared.open = true
        case .karaoke: karaoke = true
        case .wrongVideo: videoPick = song
        case .fullVideo: landscape = true
        case .artist: ArtistPresenter.show(named: song.artist)
        case .wakeUp: WakeAlarmPresenter.show(song)
        case .canvas: CanvasPickerPresenter.show(song)
        case .tapShare:
            TapShare.shared.open(song)
            tapShare = true
        }
    }

    @ViewBuilder
    private func playerMenu(_ song: Song) -> some View {
        if player.isPodcast {
            podcastMenu(song)
        } else {
            songMenu(song)
        }
    }

    /// The song's menu, kept short: the things used most as two rows of icons on top, then a few rows, and the rest
    /// tucked into Video and More so it doesn't scroll off the screen.
    @ViewBuilder
    private func songMenu(_ song: Song) -> some View {
        let library = Library.shared
        ControlGroup {
            Button { player.toggleShuffle() } label: {
                Label(player.shuffled ? ShuffleWords.now(player) : "Shuffle", systemImage: player.shuffled && player.smartShuffle ? "sparkles" : "shuffle")
            }
            Button { player.cycleRepeat() } label: {
                Label(shortRepeatTitle, systemImage: player.repeatMode == .one ? "repeat.1" : "repeat")
            }
            Button { pickOutput += 1 } label: {
                Label("Play on", systemImage: "airplayaudio")
            }
        }
        ControlGroup {
            Button { library.toggleLike(song) } label: {
                Label(library.isLiked(song) ? "Liked" : "Like", systemImage: library.isLiked(song) ? "heart.fill" : "heart")
            }
            if let url = song.shareURL {
                ShareLink(item: url, message: Text("\(song.title) · \(song.artist)")) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
            Button { songInfo = song } label: {
                Label("About", systemImage: "info.circle")
            }
            Button {
                TapShare.shared.open(song)
                tapShare = true
            } label: {
                Label("Tap to share", systemImage: "iphone.radiowaves.left.and.right")
            }
        }
        Section {
            AddToPlaylistMenu(songs: [song])
            DownloadMenuItem(song: song)
            if !song.artist.isEmpty {
                Button { ArtistPresenter.show(named: song.artist) } label: {
                    Label("Go to artist", systemImage: "music.mic")
                }
            }
            sleepMenu
        }
        Section {
            Button { karaoke = true } label: {
                Label("Karaoke", systemImage: "music.mic")
            }
            // 8D audio: the song circles around your head
            Toggle(isOn: Binding(get: { EightD.shared.isOn }, set: { EightD.shared.setOn($0) })) {
                Label(EightD.shared.isOn && !EightD.shared.reachesSong ? "8D audio (not on this song)" : "8D audio",
                      systemImage: "arrow.triangle.2.circlepath")
            }
            Button { CanvasPickerPresenter.show(song) } label: {
                Label("Find a canvas", systemImage: "sparkles.rectangle.stack")
            }
            videoMenu(song)
        }
        Menu {
            Button { player.playNext(song) } label: {
                Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button { player.addToQueue(song) } label: {
                Label("Add to queue", systemImage: "text.append")
            }
            Button { player.play(song) } label: {
                Label("Start radio", systemImage: "dot.radiowaves.left.and.right")
            }
            Button { lyricCard = LyricShareRequest(song: song, line: nil) } label: {
                Label("Lyrics card", systemImage: "quote.bubble")
            }
            Button { wallpaper = song } label: {
                Label("Make wallpaper", systemImage: "photo.on.rectangle.angled")
            }
            if WakeAlarms.supported {
                Button { WakeAlarmPresenter.show(song) } label: {
                    Label("Wake me up with this", systemImage: "alarm")
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }

    /// the video bits in one place: full screen, the right video, and its quality
    @ViewBuilder
    private func videoMenu(_ song: Song) -> some View {
        Menu {
            if VideoMode.shared.isOn {
                Button { landscape = true } label: {
                    Label("Full screen video", systemImage: "rectangle.landscape.rotate")
                }
            }
            Button { videoPick = song } label: {
                Label("Wrong video?", systemImage: "film.stack")
            }
            if VideoMode.shared.isOn {
                // the sizes this video comes in, with the one really playing ticked
                Picker(selection: Binding(get: { VideoMode.shared.shownQuality },
                                          set: { VideoMode.shared.setQuality($0) })) {
                    ForEach(VideoMode.shared.qualityChoices) { quality in
                        Text(VideoMode.shared.label(for: quality)).tag(quality)
                    }
                } label: {
                    Label("Video quality", systemImage: "slider.horizontal.3")
                }
                .pickerStyle(.menu)
            }
        } label: {
            Label("Video", systemImage: "play.rectangle")
        }
    }

    private var sleepMenu: some View {
        Menu { sleepChoices } label: {
            Label(sleeping ? "Sleep timer is on" : "Sleep timer", systemImage: sleeping ? "moon.zzz.fill" : "moon.zzz")
        }
    }

    @ViewBuilder private var sleepChoices: some View {
        if sleeping {
            Button("Turn off sleep timer") { player.sleep(after: nil) }
        }
        Button(player.isPodcast ? "When this episode ends" : "When this song ends") { player.sleepAtEndOfSong() }
        ForEach([10, 20, 30, 45, 60, 90], id: \.self) { minutes in
            Button("\(minutes) minutes") { player.sleep(after: minutes) }
        }
    }

    /// a podcast episode's menu, as before
    @ViewBuilder
    private func podcastMenu(_ song: Song) -> some View {
        Section {
            // talk speed: 1× → 1.25× → 1.5× → 2× → 0.8×
            Button { Podcasts.shared.nextSpeed() } label: {
                Label("Speed \(Self.speedLabel(Podcasts.shared.speed))", systemImage: "gauge.with.dots.needle.33percent")
            }
            if !player.upNext.isEmpty {
                Button { player.next() } label: {
                    Label("Next episode", systemImage: "forward.end")
                }
            }
            Button { pickOutput += 1 } label: {
                Label("Play on…", systemImage: "airplayaudio")
            }
        }
        Section {
            sleepMenu
            if let url = song.shareURL {
                ShareLink(item: url, message: Text("\(song.title) · \(song.artist)")) {
                    Label("Share episode", systemImage: "square.and.arrow.up")
                }
            }
            Button { wallpaper = song } label: {
                Label("Make wallpaper", systemImage: "photo.on.rectangle.angled")
            }
        }
        SongMenuItems(song: song)
    }

    private var shortRepeatTitle: String {
        switch player.repeatMode {
        case .off: return "Repeat"
        case .all: return "All"
        case .one: return "One"
        }
    }

    private var repeatTitle: String {
        switch player.repeatMode {
        case .off: return "Repeat"
        case .all: return "Repeating all"
        case .one: return "Repeating this song"
        }
    }

    private var sleeping: Bool { player.sleepAt != nil || player.sleepAtEnd }

    static func speedLabel(_ speed: Double) -> String {
        speed == speed.rounded() ? "\(Int(speed))×" : String(format: "%g×", speed)
    }

    // MARK: - the pages

    /// a page's top: the song small, tap it to go back to the big cover; its own buttons on the right
    private func pageHeader<Trailing: View>(_ song: Song, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 16) {
                Artwork(url: song.artworkSmall, corner: 12)
                    .frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.inter(19, .bold))
                        .tracking(-0.95)
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.inter(15, .semibold))
                        .tracking(-0.75)
                        .foregroundStyle(Color.white.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { open(.main) }
            .gesture(pullToClose)
            HStack(spacing: 7) {
                trailing()
            }
        }
        .padding(.leading, 28)
        .padding(.trailing, 26)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
    }

    private func lyricsPage(_ song: Song) -> some View {
        VStack(spacing: 0) {
            handle
            pageHeader(song) {
                lyricsMenu(song)
                menuButton(song)
            }
            LyricsPanel(song: song, onShare: { line in
                lyricCard = LyricShareRequest(song: song, line: line)
            })
        }
    }

    private func queuePage(_ song: Song) -> some View {
        VStack(spacing: 0) {
            handle
            pageHeader(song) {
                if !player.isPodcast {
                    Button { player.toggleShuffle() } label: {
                        RoundIcon(systemName: "shuffle", lit: player.shuffled)
                            .overlay(alignment: .topTrailing) { if player.shuffled, player.smartShuffle { SmartSpark() } }
                    }
                    .buttonStyle(Pressable(scale: 0.85))
                    .accessibilityLabel(ShuffleWords.now(player))
                    Button { player.cycleRepeat() } label: {
                        RoundIcon(systemName: player.repeatMode == .one ? "repeat.1" : "repeat", lit: player.repeatMode != .off)
                    }
                    .buttonStyle(Pressable(scale: 0.85))
                    .accessibilityLabel(repeatTitle)
                }
            }
            QueuePage()
        }
    }
}

/// two more pages over the player, kept apart so the big list of them stays quick to build
private struct PlayerExtraDoors: ViewModifier {
    @Binding var switching: Bool
    @Binding var coverOptions: Song?
    let closed: () -> Void
    let wantsWallpaper: () -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $switching) { PlayerLookSheet() }
            .sheet(isPresented: Binding(get: { StreamInfoDoor.shared.open }, set: { StreamInfoDoor.shared.open = $0 })) { StreamInfoSheet() }
            .sheet(item: $coverOptions, onDismiss: closed) { song in
                CoverSheet(song: song) {
                    wantsWallpaper()
                    coverOptions = nil
                }
            }
    }
}

/// Where the flagship puts things, worked out from the screen the way Android does: the deck on the bottom edge,
/// the buttons halfway between it and the seek bar, the song just over the seek bar.
private struct FlagshipLayout {
    /// extra height under the deck's words so they clear the home indicator (Android's gesture bar is lower)
    let deckLift: CGFloat
    let deckHeight: CGFloat
    let gap: CGFloat
    let transportHeight: CGFloat

    init(width: CGFloat, fullHeight: CGFloat, bottomInset: CGFloat) {
        deckLift = max(bottomInset - 26, 0)
        deckHeight = PlayerDeck.cardHeight + PlayerDeck.peek + deckLift
        // Android: (screen × 0.19 − 37 − what's below + 30 + 64) ÷ 2
        gap = max((fullHeight * 0.19 + 57 - deckHeight) / 2, 20)
        transportHeight = max(min(76, width * 0.27), 36)
    }
}

/// the little spark that marks Smart Shuffle and the songs it added
struct SmartSpark: View {
    var body: some View {
        Image(systemName: "sparkle")
            .font(.system(size: 10, weight: .black))
            .foregroundStyle(Theme.accent)
    }
}

/// what the shuffle button is set to, in words
enum ShuffleWords {
    @MainActor static func now(_ player: Player) -> String {
        player.shuffled ? (player.smartShuffle ? "Smart Shuffle on" : "Shuffle on") : "Shuffle off"
    }
}

/// a round button face: white at 15% (30% when it's on), the icon a little see-through, like Android's
private struct RoundIcon: View {
    let systemName: String
    var lit = false
    var tint: Double = 0.85

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.white.opacity(lit ? 1 : tint))
            .frame(width: 34, height: 34)
            .background(Circle().fill(Color.white.opacity(lit ? 0.3 : 0.15)))
            .contentShape(Circle())
    }
}

/// the stream's format in a thin outlined box after the title, like Android's
private struct FormatBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.inter(10, .medium))
            .foregroundStyle(Color.white.opacity(0.55))
            .padding(.horizontal, 5.8)
            .frame(height: 20)
            .overlay(
                RoundedRectangle(cornerRadius: 6.2, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.55), lineWidth: 1.25)
            )
            .fixedSize()
            .accessibilityLabel("Format \(text)")
    }
}

/// iOS's AirPlay picker kept out of sight; the menu's "Play on…" presses its button for you
struct HiddenRoutePicker: UIViewRepresentable {
    let ask: Int

    final class Coordinator {
        var asked = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = false
        view.alpha = 0.02
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {
        guard ask != context.coordinator.asked else { return }
        context.coordinator.asked = ask
        DispatchQueue.main.async {
            view.subviews.compactMap { $0 as? UIButton }.first?.sendActions(for: .touchUpInside)
        }
    }
}

// MARK: - seek bar

/// Android's Material 3 Expressive seek bar: the part already played ripples in the song's colour (it lies flat while
/// paused, loading or held), a round thumb sits on the end of it, and the rest is a faint flat line. Under it the time
/// played on the left and the time left on the right. Hold it and it gets a touch thicker; drag to scrub.
private struct WavySeekBar: View {
    var accent: Color
    /// how far the track sits in from the screen's edges
    var side: CGFloat = 32
    /// a plain straight line instead of the wave
    var flat = false

    @State private var scrubbing: Double?
    /// how far the bar has opened under a finger (0 to 1), and how much it waves (0 flat, 1 full)
    @State private var open = SpringTrack(0)
    @State private var wave = SpringTrack(1)
    /// keeps the frame clock running while either of those is still moving
    @State private var moving = false
    @State private var settle: Task<Void, Never>?
    @State private var width: CGFloat = 1

    private var player: Player { Player.shared }
    private static let pressFeel = SpringTrack.Feel(damping: 0.72, stiffness: 520)
    /// roughly Android's 320 ms ease for the wave flattening out
    private static let waveFeel = SpringTrack.Feel(damping: 1, stiffness: 150)
    /// room past each end of the track for the thumb (its biggest radius is 9)
    private static let overhang: CGFloat = 10

    var body: some View {
        let total = max(player.duration, 1)
        let waving = !flat && player.isPlaying && !player.isLoading && scrubbing == nil
        VStack(spacing: 0) {
            // the plain line has its times over it
            if flat { times }
            TimelineView(.animation(minimumInterval: nil, paused: !(waving || moving))) { context in
                let now = moving || waving ? context.date : Date.distantFuture
                Canvas { canvas, size in
                    let shown = scrubbing ?? player.exactPosition
                    draw(in: &canvas, size: size, fraction: min(max(shown / total, 0), 1), now: now)
                }
                // a little wider than the track, so the round thumb stays whole at either end
                .padding(.horizontal, -Self.overhang)
            }
            .frame(height: 28)
            .padding(.horizontal, side)
            .onGeometryChange(for: CGFloat.self) { [side] in max($0.size.width - side * 2, 1) } action: { width = $0 }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if scrubbing == nil {
                            open.aim(at: 1, feel: Self.pressFeel, now: Date())
                            kick()
                        }
                        let x = drag.location.x - side
                        scrubbing = Double(min(max(x / width, 0), 1)) * total
                    }
                    .onEnded { _ in
                        if let target = scrubbing { player.seek(to: target) }
                        scrubbing = nil
                        open.aim(at: 0, feel: Self.pressFeel, now: Date())
                        kick()
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Song position")
            .accessibilityValue("\(Song.clock(player.position)) of \(Song.clock(player.duration))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: player.seek(to: min(player.position + 10, max(player.duration - 1, 0)))
                case .decrement: player.seek(to: max(player.position - 10, 0))
                @unknown default: break
                }
            }
            if !flat { times }
        }
        .onAppear { wave = SpringTrack(waving ? 1 : 0) }
        .onChange(of: waving) { _, now in
            wave.aim(at: now ? 1 : 0, feel: Self.waveFeel, now: Date())
            kick()
        }
    }

    private var times: some View {
        let shown = scrubbing ?? player.position
        let known = player.duration > 0
        return HStack {
            Text(player.isLoading && !known ? "Loading" : Song.clock(shown))
            Spacer()
            Text(known ? "-" + Song.clock(max(player.duration - shown, 0)) : "")
        }
        .font(.inter(12, .semibold).monospacedDigit())
        .tracking(-0.6)
        .foregroundStyle(Color.white.opacity(scrubbing == nil ? 0.85 : 1))
        .padding(.horizontal, flat ? side : side + 4)
        .frame(height: 16)
        .accessibilityHidden(true)
    }

    private func draw(in canvas: inout GraphicsContext, size: CGSize, fraction: Double, now: Date) {
        // the canvas reaches past the track on both sides; draw from the track's own start
        canvas.translateBy(x: Self.overhang, y: 0)
        let track = max(size.width - Self.overhang * 2, 0)
        let y = size.height / 2
        let held = CGFloat(min(max(open.value(at: now), 0), 1.2))
        let stroke = 4 + 2 * held
        let amplitude = 3.5 * CGFloat(min(max(wave.value(at: now), 0), 1))
        let wavelength: CGFloat = 22
        let thumbGap: CGFloat = 9
        let usable = max(track - thumbGap, 0)
        let x = usable * CGFloat(fraction)
        // the wave runs along with the clock: one wavelength every 0.7 s
        let phase = CGFloat(now == .distantFuture ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4)
        if x > 0.5 {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            var px: CGFloat = 0
            while px < x {
                let t = px / wavelength + phase * 2
                path.addLine(to: CGPoint(x: px, y: y + sin(t * 2 * .pi) * amplitude))
                px += 2
            }
            path.addLine(to: CGPoint(x: x, y: y + sin((x / wavelength + phase * 2) * 2 * .pi) * amplitude))
            canvas.stroke(path, with: .color(accent), style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round))
        }
        if x < track {
            var rest = Path()
            rest.move(to: CGPoint(x: min(x + thumbGap, track), y: y))
            rest.addLine(to: CGPoint(x: track, y: y))
            canvas.stroke(rest, with: .color(Color.white.opacity(0.24)), style: StrokeStyle(lineWidth: stroke, lineCap: .round))
        }
        if flat {
            // a small upright pill instead of a ball
            let grip = CGSize(width: 5 + 2 * held, height: 14 + 4 * held)
            canvas.fill(Path(roundedRect: CGRect(x: x - grip.width / 2, y: y - grip.height / 2, width: grip.width, height: grip.height),
                             cornerRadius: grip.width / 2), with: .color(accent))
            return
        }
        let radius = 7 + 2 * held
        canvas.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: .color(accent))
    }

    /// keeps the bar drawing every frame until the press and the wave have settled
    private func kick() {
        let until = max(open.settledAt, wave.settledAt)
        moving = true
        settle?.cancel()
        settle = Task { @MainActor in
            let wait = until.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64((wait + 0.03) * 1_000_000_000)) }
            if !Task.isCancelled { moving = false }
        }
    }
}

// MARK: - transport

/// Android's flagship buttons: back, play and forward at the design's spots (21.5%, 50% and 78.5% across), drawn from
/// the design's own shapes with nothing round them. Play and pause squeeze small, swap and bounce back; a skip sends its
/// front triangle running off while a new one grows in behind. Episodes get 15 and 30 second skips round play instead.
private struct FlagshipTransport: View {
    let width: CGFloat

    @State private var showsPause = false
    @State private var squash: CGFloat = 1
    @State private var backCycle = 0
    @State private var nextCycle = 0
    @State private var backPhase: Double = 0
    @State private var nextPhase: Double = 0

    private var player: Player { Player.shared }

    var body: some View {
        // one unit of every shape is the screen's width over 1172, the design's phone width
        let unit = min(max(width / 1172, 0.18), 0.42)
        let touch = max(min(76, width * 0.27), 36)
        let canGoOn = player.index + 1 < player.queue.count || player.repeatMode == .all
        ZStack {
            if player.isPodcast {
                skipSeconds(-15, icon: "gobackward.15", touch: touch)
                    .position(x: width * 0.215, y: touch / 2)
            } else {
                Button {
                    step(back: true)
                    player.previous()
                } label: {
                    SkipGlyph(position: backPhase, target: backCycle, unit: unit, backwards: true)
                        .frame(width: touch, height: touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TransportPress())
                .accessibilityLabel("Previous")
                .position(x: width * 0.215, y: touch / 2)
            }
            Button { player.toggle() } label: {
                PlayGlyph(pause: showsPause, unit: unit)
                    .scaleEffect(squash)
                    .frame(width: touch, height: touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TransportPress())
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .position(x: width * 0.5, y: touch / 2)
            if player.isPodcast {
                skipSeconds(30, icon: "goforward.30", touch: touch)
                    .position(x: width * 0.785, y: touch / 2)
            } else {
                Button {
                    step(back: false)
                    player.next()
                } label: {
                    SkipGlyph(position: nextPhase, target: nextCycle, unit: unit, backwards: false)
                        .frame(width: touch, height: touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TransportPress())
                .opacity(canGoOn ? 1 : 0.36)
                .disabled(!canGoOn)
                .accessibilityLabel("Next")
                .position(x: width * 0.785, y: touch / 2)
            }
        }
        .frame(width: width, height: touch)
        .onAppear { showsPause = player.isPlaying }
        .onChange(of: player.isPlaying) { _, _ in swapGlyph() }
    }

    /// play and pause swapping: the glyph squeezes small, swaps while it's tiny, then bounces back past full size
    private func swapGlyph() {
        withAnimation(.easeIn(duration: 0.11)) {
            squash = 0.5
        } completion: {
            showsPause = Player.shared.isPlaying
            withAnimation(.spring(response: 0.31, dampingFraction: 0.34)) { squash = 1 }
        }
    }

    /// one step of a skip button's cycle; quick presses run together
    private func step(back: Bool) {
        if back {
            backCycle += 1
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { backPhase = Double(backCycle) }
        } else {
            nextCycle += 1
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { nextPhase = Double(nextCycle) }
        }
    }

    private func skipSeconds(_ seconds: Double, icon: String, touch: CGFloat) -> some View {
        Button { player.skip(by: seconds) } label: {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .semibold))
                .frame(width: touch, height: touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(TransportPress())
        .accessibilityLabel(seconds < 0 ? "Back 15 seconds" : "Forward 30 seconds")
    }
}

/// shrinks a little under the finger and springs back, like Android's flagship buttons
struct TransportPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.54), value: configuration.isPressed)
    }
}

/// The flagship's shapes, in the design's own units (moved to the origin, as Android's vector files have them).
enum TransportShapes {
    static let playSize = CGSize(width: 119.25, height: 131.26)
    /// the design centres the play triangle by eye, a little right of its box's middle
    static let playShift: CGFloat = 12.88
    static let skipSize = CGSize(width: 96.32, height: 116.66)
    /// how far apart a skip button's two triangles sit, and the pair's whole width
    static let skipStep: CGFloat = 61
    static let pairWidth: CGFloat = 157.32

    static let play: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 108.75, y: 47.4435))
        p.addCurve(to: CGPoint(x: 108.75, y: 83.8165), control1: CGPoint(x: 122.75, y: 55.5264), control2: CGPoint(x: 122.75, y: 75.7336))
        p.addLine(to: CGPoint(x: 31.5, y: 128.417))
        p.addCurve(to: CGPoint(x: 0, y: 110.23), control1: CGPoint(x: 17.5, y: 136.5), control2: CGPoint(x: 0, y: 126.396))
        p.addLine(to: CGPoint(x: 0, y: 21.0297))
        p.addCurve(to: CGPoint(x: 31.5, y: 2.8432), control1: CGPoint(x: 0, y: 4.8639), control2: CGPoint(x: 17.5, y: -5.23975))
        p.closeSubpath()
        return p
    }()

    static let skip: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 89.517, y: 45.7706))
        p.addCurve(to: CGPoint(x: 89.517, y: 70.8894), control1: CGPoint(x: 98.582, y: 51.69), control2: CGPoint(x: 98.582, y: 64.97))
        p.addLine(to: CGPoint(x: 23.201, y: 114.194))
        p.addCurve(to: CGPoint(x: 0, y: 101.634), control1: CGPoint(x: 13.224, y: 120.709), control2: CGPoint(x: 0, y: 113.55))
        p.addLine(to: CGPoint(x: 0, y: 15.0258))
        p.addCurve(to: CGPoint(x: 23.201, y: 2.4664), control1: CGPoint(x: 0, y: 3.11), control2: CGPoint(x: 13.224, y: -4.0486))
        p.closeSubpath()
        return p
    }()
}

/// one set of button shapes in its own units; pause is given as parts of play's height, its rounding as a part of a bar
struct GlyphShapes {
    let play: Path
    let playSize: CGSize
    let playShift: CGFloat
    let skip: Path
    let skipSize: CGSize
    let skipStep: CGFloat
    let pairWidth: CGFloat
    let pauseWidth: CGFloat
    let pauseHeight: CGFloat
    let pauseGap: CGFloat
    let pauseRound: CGFloat

    static let usual = GlyphShapes(play: TransportShapes.play, playSize: TransportShapes.playSize, playShift: TransportShapes.playShift,
                                   skip: TransportShapes.skip, skipSize: TransportShapes.skipSize, skipStep: TransportShapes.skipStep,
                                   pairWidth: TransportShapes.pairWidth, pauseWidth: 0.29, pauseHeight: 0.86, pauseGap: 0.145, pauseRound: 0.5)

    /// Melt's own: crisper triangles that touch, and two flat bars with small corners
    static let melt = GlyphShapes(play: soft([(0, 0), (78, 45), (0, 90)], 9), playSize: CGSize(width: 78, height: 90), playShift: 6,
                                  skip: soft([(-3, -3), (59, 31), (-3, 65)], 11), skipSize: CGSize(width: 56, height: 62), skipStep: 54,
                                  pairWidth: 110, pauseWidth: 0.335, pauseHeight: 0.97, pauseGap: 0.135, pauseRound: 0.22)

    /// a shape with straight sides, its corners rounded off
    private static func soft(_ points: [(CGFloat, CGFloat)], _ round: CGFloat) -> Path {
        var path = Path()
        let spots = points.map { CGPoint(x: $0.0, y: $0.1) }
        for (i, corner) in spots.enumerated() {
            func toward(_ other: CGPoint) -> CGPoint {
                let dx = other.x - corner.x, dy = other.y - corner.y
                let far = (dx * dx + dy * dy).squareRoot()
                let part = min(round, far / 2) / far
                return CGPoint(x: corner.x + dx * part, y: corner.y + dy * part)
            }
            let from = toward(spots[(i + spots.count - 1) % spots.count])
            if i == 0 { path.move(to: from) } else { path.addLine(to: from) }
            path.addQuadCurve(to: toward(spots[(i + 1) % spots.count]), control: corner)
        }
        path.closeSubpath()
        return path
    }
}

/// play (the design's rounded triangle) or pause (two thick bars with round ends), centred on the button
struct PlayGlyph: View {
    let pause: Bool
    let unit: CGFloat
    var color: Color = .white
    var shapes = GlyphShapes.usual

    var body: some View {
        Canvas { context, size in
            let cx = size.width / 2
            let cy = size.height / 2
            let playHeight = shapes.playSize.height * unit
            if pause {
                let barW = playHeight * shapes.pauseWidth
                let barH = playHeight * shapes.pauseHeight
                let gap = playHeight * shapes.pauseGap
                let left = CGRect(x: cx - gap / 2 - barW, y: cy - barH / 2, width: barW, height: barH)
                let right = CGRect(x: cx + gap / 2, y: cy - barH / 2, width: barW, height: barH)
                context.fill(Path(roundedRect: left, cornerRadius: barW * shapes.pauseRound), with: .color(color))
                context.fill(Path(roundedRect: right, cornerRadius: barW * shapes.pauseRound), with: .color(color))
            } else {
                let w = shapes.playSize.width * unit
                var c = context
                c.translateBy(x: cx + shapes.playShift * unit - w / 2, y: cy - playHeight / 2)
                c.scaleBy(x: unit, y: unit)
                c.fill(shapes.play, with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A skip button's two triangles at a point in its cycle: the front one runs off and shrinks away, the back one
/// slides into its place and a new one grows in behind. `position` springs one step on per press.
struct SkipGlyph: View, Animatable {
    var position: Double
    var target: Int
    let unit: CGFloat
    let backwards: Bool
    var color: Color = .white
    var shapes = GlyphShapes.usual

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        // how far into the newest step it is; a long way behind, it plays the steps it's still catching up on
        let into = position - Double(target - 1)
        let phase = into >= 0 ? into : position - position.rounded(.down)
        let f = CGFloat(max(phase, 0))
        let gone = min(f, 1)
        return Canvas { context, size in
            let w = shapes.skipSize.width * unit
            let h = shapes.skipSize.height * unit
            let step = shapes.skipStep * unit
            let left = size.width / 2 - shapes.pairWidth * unit / 2
            let top = size.height / 2 - h / 2
            var base = context
            if backwards {
                base.translateBy(x: size.width, y: 0)
                base.scaleBy(x: -1, y: 1)
            }
            func triangle(x: CGFloat, scale: CGFloat, alpha: CGFloat) {
                guard scale > 0.001, alpha > 0.001 else { return }
                var c = base
                c.opacity = Double(alpha)
                c.translateBy(x: x + w / 2, y: top + h / 2)
                c.scaleBy(x: scale, y: scale)
                c.translateBy(x: -w / 2, y: -h / 2)
                c.scaleBy(x: unit, y: unit)
                c.fill(shapes.skip, with: .color(color))
            }
            // the new one, growing out of nothing where the back one was
            triangle(x: left, scale: f, alpha: min(max(f * 2.5, 0), 1))
            // the back one sliding forward into the front's place, a touch past it on the bounce
            triangle(x: left + step * f, scale: 1, alpha: 1)
            // the front one running ahead as it shrinks and fades away
            if gone < 1 {
                triangle(x: left + step + step * 0.8 * gone, scale: 1 - gone, alpha: 1 - gone)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - the deck

/// Android's flagship deck: two faint glass cards on the bottom edge, their bodies running off the screen, one in front
/// and the other peeking over it. The lyric card shows the line being sung, the queue card the next song. Swipe up to
/// swap them, tap to open the one in front; with lyrics open the queue card comes forward, and the other way round.
private struct PlayerDeck: View {
    static let cardHeight: CGFloat = 46
    static let peek: CGFloat = 7

    @Binding var page: PlayerView.Page
    let song: Song
    /// extra height under the words so they clear the home indicator
    let lift: CGFloat
    let onPull: (DragGesture.Value) -> Void
    let onLetGo: (DragGesture.Value) -> Bool

    /// 0: the lyric card in front, 1: the queue card in front
    @State private var flip: CGFloat = 0
    @State private var drag: DeckDrag = .undecided

    private enum DeckDrag: Equatable {
        case undecided, flipping(from: CGFloat), pulling, ignored
    }

    /// how far the queue card is in front: forward while lyrics are open, back while the queue is
    private var queueFront: CGFloat {
        switch page {
        case .lyrics: return 1
        case .queue: return 0
        case .main: return flip
        }
    }

    var body: some View {
        let q = queueFront
        let slot = Self.cardHeight + lift
        ZStack(alignment: .bottom) {
            DeckCard(front: 1 - q, height: slot, content: DeckLyricTicker(song: song).padding(.horizontal, 18))
                .zIndex(q < 0.5 ? 1 : 0)
            DeckCard(front: q, height: slot, content: DeckNextSong().padding(.horizontal, 14))
                .zIndex(q >= 0.5 ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.tap()
            open(q >= 0.5 ? .queue : .lyrics)
        }
        .gesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .onChanged { value in changed(value) }
                .onEnded { value in ended(value) }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(q >= 0.5 ? "Next song" : "Lyrics")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open(q >= 0.5 ? .queue : .lyrics) }
        .accessibilityAction(named: "Lyrics") { open(.lyrics) }
        .accessibilityAction(named: "Queue") { open(.queue) }
    }

    private func open(_ target: PlayerView.Page) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { page = target }
    }

    // only an upward drag swaps the cards; a downward one is left to close the player
    private func changed(_ value: DragGesture.Value) {
        let dx = value.translation.width
        let dy = value.translation.height
        if drag == .undecided {
            if dy < 0 && abs(dy) > abs(dx) {
                drag = page == .main ? .flipping(from: flip) : .ignored
            } else if dy > 0 && dy > abs(dx) {
                drag = .pulling
            } else {
                drag = .ignored
            }
        }
        switch drag {
        case .flipping(let from):
            let fraction = min(max(-dy / 70, 0), 1)
            flip = from < 0.5 ? fraction : 1 - fraction
        case .pulling:
            onPull(value)
        default:
            break
        }
    }

    private func ended(_ value: DragGesture.Value) {
        switch drag {
        case .flipping(let from):
            let travelled = -value.translation.height
            let speed = -value.velocity.height / 70
            let swap = travelled >= 70 * 0.35 || speed > 1.8
            let target: CGFloat = swap ? (from < 0.5 ? 1 : 0) : (from < 0.5 ? 0 : 1)
            if swap { Haptics.tap() }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) { flip = target }
        case .pulling:
            _ = onLetGo(value)
        default:
            break
        }
        drag = .undecided
    }
}

/// One card of the deck. `front` is how far it's in front (1) or behind (0): behind, it's a little smaller, drawn in
/// from the sides and raised to peek over the front one, and only the strip that shows over it is drawn so the faint
/// glass doesn't double up. Its words fade out as it goes behind.
private struct DeckCard<Content: View>: View, Animatable {
    var front: CGFloat
    let height: CGFloat
    let content: Content

    var animatableData: CGFloat {
        get { front }
        set { front = newValue }
    }

    var body: some View {
        let f = min(max(front, 0), 1)
        let scale = 0.94 + 0.06 * f
        let other = 1 - f
        // each card's top sits its own height above the bottom, raised by the peek
        let thisTop = height * scale + PlayerDeck.peek * (1 - f)
        let otherTop = height * (0.94 + 0.06 * other) + PlayerDeck.peek * (1 - other)
        let exposed = (thisTop - otherTop) / scale
        // the body runs on past the screen's bottom edge, so there's no line along the bottom
        let length = height + 160
        let shown = exposed > 0 ? min(exposed, length) : length
        // the same amount as a Double, for see-through-ness (a sum can't mix the two kinds of number)
        let glass = Double(f)
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.012 + 0.013 * glass))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.04 + 0.04 * glass), lineWidth: 1.15)
                )
                .padding(.horizontal, 10 * (1 - f))
                .frame(height: length)
                .frame(height: shown, alignment: .top)
                .clipped()
                .frame(height: height, alignment: .top)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: PlayerDeck.cardHeight)
                .opacity(glass * glass * (3 - 2 * glass))
        }
        .frame(height: height, alignment: .top)
        .scaleEffect(scale, anchor: .bottom)
        .offset(y: -PlayerDeck.peek * (1 - f))
    }
}

/// What the lyric card shows: the line being sung, dots in a long instrumental gap, the lyrics still loading, or none.
private enum TickerSlot: Hashable {
    case loading, empty, dots(Int), line(Int), end(Int), plain(Int)

    static func at(_ now: Double, in lines: [LyricLine], loaded: Bool) -> TickerSlot {
        guard let first = lines.first else { return loaded ? .empty : .loading }
        // lyrics with no timing: their first line, a little dim
        guard let firstTime = first.time else {
            return .plain(lines.firstIndex(where: { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }) ?? 0)
        }
        guard let i = lines.lastIndex(where: { ($0.time ?? 0) <= now }) else {
            return firstTime >= 4 ? .dots(-1) : .line(0)
        }
        if lines[i].text.trimmingCharacters(in: .whitespaces).isEmpty { return .dots(i) }
        if i == lines.count - 1, now > (lines[i].time ?? 0) + 5 { return .end(i) }
        return .line(i)
    }
}

/// The deck's lyric card: the line being sung in bold white, rolling up to the next as the song moves on; a long line
/// slides along as it's sung. Android's MiniLyricsTicker.
private struct DeckLyricTicker: View {
    let song: Song
    @State private var lines: [LyricLine] = []
    @State private var loaded = false

    var body: some View {
        let slot = TickerSlot.at(Player.shared.position + 0.35, in: lines, loaded: loaded)
        ZStack(alignment: .leading) {
            face(slot)
                .id(slot)
                .transition(.asymmetric(insertion: .offset(y: PlayerDeck.cardHeight).combined(with: .opacity),
                                        removal: .offset(y: -PlayerDeck.cardHeight).combined(with: .opacity)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // lines rolling in and out stay inside the card
        .clipped()
        .animation(.spring(response: 0.44, dampingFraction: 0.86), value: slot)
        .task(id: song.id) {
            loaded = false
            lines = []
            let found = await Lyrics.shared.lines(for: song)
            lines = found
            loaded = true
        }
    }

    @ViewBuilder
    private func face(_ slot: TickerSlot) -> some View {
        switch slot {
        case .loading:
            TickerDots(start: nil, end: nil)
        case .empty:
            Text("No lyrics for this song")
                .font(.inter(16, .semibold))
                .tracking(-0.8)
                .foregroundStyle(Color.white.opacity(0.55))
                .lineLimit(1)
        case .dots(let i):
            TickerDots(start: i < 0 ? 0 : lines[safe: i]?.time, end: lines[safe: i + 1]?.time)
        case .line(let i), .end(let i), .plain(let i):
            let line = lines[safe: i]
            let start = line?.time ?? 0
            let end = lines[safe: i + 1]?.time ?? start + 5
            TickerLine(text: line?.text ?? "", start: start, end: end, dim: slot != .line(i))
        }
    }
}

/// one lyric line on the card; one too long for it slides along as it's sung, its cut edges fading
private struct TickerLine: View {
    let text: String
    let start: Double
    let end: Double
    var dim = false

    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0

    var body: some View {
        let overflow = max(textWidth - boxWidth, 0)
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: overflow <= 0 || !Player.shared.isPlaying)) { _ in
            let through = (Player.shared.exactPosition - start) / max(end - start, 0.5)
            let eased = min(max((through - 0.1) / 0.75, 0), 1)
            let x = overflow * CGFloat(eased * eased * (3 - 2 * eased))
            let leftFade = overflow > 0 ? Double(min(x / 18, 1)) : 0
            let rightFade = overflow > 0 ? Double(min((overflow - x) / 18, 1)) : 0
            // the card's own width sets the size; the line sits on top of it, so a long one can't push the card wider
            // (and run off its edge) — it's cut at the edges and slides along instead
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .leading) {
                    Text(text)
                        .font(.inter(17, .bold))
                        .tracking(-0.85)
                        .foregroundStyle(Color.white.opacity(dim ? 0.55 : 1))
                        .lineLimit(1)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
                        .offset(x: -x)
                }
                .clipped()
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [Color.black.opacity(1 - leftFade), .black], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 18)
                        Rectangle()
                        LinearGradient(colors: [.black, Color.black.opacity(1 - rightFade)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 18)
                    }
                }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { boxWidth = $0 }
        .accessibilityLabel(text)
    }
}

/// Three dots: while the lyrics load they breathe in turn; in an instrumental gap they light up one by one as it passes,
/// like Android's interlude dots
private struct TickerDots: View {
    let start: Double?
    let end: Double?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !Player.shared.isPlaying && start != nil)) { context in
            let progress: Double? = {
                guard let start, let end, end > start else { return nil }
                return min(max((Player.shared.exactPosition - start) / (end - start), 0), 1)
            }()
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { k in
                    let lit: Double = {
                        if let progress { return min(max(progress * 3 - Double(k), 0), 1) }
                        // loading: a soft wave running across them
                        return (sin(t * 4 - Double(k) * 0.9) + 1) / 2
                    }()
                    Circle()
                        .fill(Color.white.opacity(0.3 + 0.7 * lit))
                        .frame(width: 8, height: 8)
                        .scaleEffect(CGFloat(0.8 + 0.25 * lit))
                }
            }
        }
        .accessibilityLabel(start == nil ? "Loading lyrics" : "Instrumental")
    }
}

/// The deck's queue card: the next song's cover, "Next Song" and its title and artist
private struct DeckNextSong: View {
    var body: some View {
        let next = Player.shared.upNext.first
        HStack(spacing: 8) {
            Group {
                if let next {
                    Artwork(url: next.artworkSmall, corner: 8.4)
                } else {
                    RoundedRectangle(cornerRadius: 8.4, style: .continuous).fill(Color.white.opacity(0.1))
                }
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text("Next Song")
                    .font(.inter(11, .semibold))
                    .tracking(-0.55)
                    .foregroundStyle(Color.white.opacity(0.5))
                    .frame(height: 12, alignment: .leading)
                Text(next.map { [$0.title, $0.artist].filter { !$0.isEmpty }.joined(separator: " - ") } ?? "End of queue")
                    .font(.inter(14, .semibold))
                    .tracking(-0.7)
                    .foregroundStyle(Color.white.opacity(next == nil ? 0.55 : 1))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // its right edge fades, softening a long title where it's cut
            .mask(
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.85),
                                       .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            )
        }
    }
}

// MARK: - the queue page

/// The queue as a page of the player, like Android's: what you've played (with Clear), what's playing, and what comes
/// next, each under its own heading. Tap a song to play it, swipe right to play it next, left to take it out, and hold
/// and drag to move it.
private struct QueuePage: View {
    /// Edit shows iOS's own reorder handles, for when holding a row to drag it isn't handy
    @State private var editing: EditMode = .inactive

    private var player: Player { Player.shared }

    /// a song in the queue with a name that stays the same while it moves, even when the same song is in twice
    private struct Item: Identifiable {
        let id: String
        let song: Song
        let spot: Int
    }

    private var items: [Item] {
        var seen: [String: Int] = [:]
        return player.queue.enumerated().map { spot, song in
            let count = seen[song.id, default: 0]
            seen[song.id] = count + 1
            return Item(id: "\(song.id)#\(count)", song: song, spot: spot)
        }
    }

    var body: some View {
        let all = items
        let history = Array(all.prefix(player.index))
        let next = Array(all.dropFirst(player.index + 1))
        // autoplay may only carry on after the list's own last songs
        let radio = next.first.map { player.autoPicked.contains($0.song.id) } ?? false
        ScrollViewReader { proxy in
            List {
                if !history.isEmpty {
                    heading("History") {
                        Button {
                            withAnimation(.easeInOut(duration: 0.3)) { player.clearHistory() }
                        } label: {
                            chip("Clear")
                        }
                        .buttonStyle(Pressable(scale: 0.92))
                    }
                    ForEach(history) { item in
                        row(item, dimmed: true)
                    }
                }
                if let current = all[safe: player.index] {
                    heading("Now playing") { EmptyView() }
                    row(current, playing: true)
                        .id("now")
                }
                if next.isEmpty {
                    Text("Nothing else queued")
                        .font(.inter(15, .semibold))
                        .tracking(-0.75)
                        .foregroundStyle(Color.white.opacity(0.55))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    heading(radio ? "Autoplay" : "Next in queue", subtitle: radio ? "Similar songs" : player.isRadio ? "Then similar songs" : nil) {
                        HStack(spacing: 8) {
                            Menu {
                                AddToPlaylistMenu(songs: player.queue, title: "Save queue to a playlist")
                                Button {
                                    SavedQueues.shared.save(player.queue)
                                } label: {
                                    Label("Save this queue", systemImage: "tray.and.arrow.down")
                                }
                                SavedQueuesMenu()
                            } label: {
                                chip("Save")
                            }
                            Button {
                                withAnimation { editing = editing.isEditing ? .inactive : .active }
                            } label: {
                                chip(editing.isEditing ? "Done" : "Edit")
                            }
                            .buttonStyle(Pressable(scale: 0.92))
                        }
                    }
                    ForEach(next) { item in
                        row(item, movable: true)
                            .contextMenu {
                                Button { player.play(at: item.spot) } label: { Label("Play now", systemImage: "play.fill") }
                                Button { Haptics.tick(); player.playNext(item.song) } label: {
                                    Label("Play after this one", systemImage: "text.line.first.and.arrowtriangle.forward")
                                }
                                Button { Haptics.tick(); withAnimation { player.moveToEnd(at: item.spot - player.index - 1) } } label: {
                                    Label("Move to the end", systemImage: "text.line.last.and.arrowtriangle.forward")
                                }
                                Button(role: .destructive) { withAnimation { player.removeUpNext(at: item.spot - player.index - 1) } } label: {
                                    Label("Remove", systemImage: "minus.circle")
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    player.playNext(item.song)
                                } label: {
                                    Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
                                }
                                .tint(Color(white: 0.32))
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    withAnimation { player.removeUpNext(at: item.spot - player.index - 1) }
                                } label: {
                                    Label("Remove", systemImage: "minus.circle")
                                }
                            }
                    }
                    .onMove { source, destination in
                        Haptics.thud()
                        player.moveUpNext(from: source, to: destination)
                    }
                }
                Color.clear
                    .frame(height: 24)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .environment(\.editMode, $editing)
            // soft edges where the list runs under the header and down into the controls
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: 18)
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 36)
                }
            }
            .onAppear {
                // straight to what's playing, past what's been played
                if player.index > 0 { proxy.scrollTo("now", anchor: .top) }
            }
        }
    }

    private func heading<Trailing: View>(_ title: String, subtitle: String? = nil,
                                         @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.inter(17, .bold))
                    .tracking(-0.85)
                if let subtitle {
                    Text(subtitle)
                        .font(.inter(13, .semibold))
                        .tracking(-0.65)
                        .foregroundStyle(Color.white.opacity(0.6))
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .moveDisabled(true)
    }

    private func chip(_ title: String) -> some View {
        Text(title)
            .font(.inter(13, .semibold))
            .tracking(-0.65)
            .foregroundStyle(Color.white.opacity(0.85))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Capsule().fill(Color.white.opacity(0.12)))
    }

    private func row(_ item: Item, playing: Bool = false, dimmed: Bool = false, movable: Bool = false) -> some View {
        HStack(spacing: 12) {
            Artwork(url: item.song.artworkSmall, corner: 8)
                .frame(width: 44, height: 44)
                .overlay {
                    if playing {
                        ZStack {
                            Color.black.opacity(0.45)
                            EqualizerBars(color: .white, animating: player.isPlaying)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.song.title)
                    .font(.inter(15, .semibold))
                    .tracking(-0.75)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if player.suggested.contains(item.song.id) {
                        SmartSpark().accessibilityLabel("Suggested by Smart Shuffle")
                    }
                    Text(item.song.artist)
                        .font(.inter(13, .semibold))
                        .tracking(-0.65)
                        .foregroundStyle(Color.white.opacity(0.6))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if movable && !editing.isEditing {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .frame(width: 22)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 24)
        .frame(height: 60)
        .background {
            if playing {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.07))
                    .padding(.horizontal, 10)
            }
        }
        .opacity(dimmed ? 0.6 : 1)
        .contentShape(Rectangle())
        .onTapGesture {
            if playing {
                player.toggle()
            } else {
                Haptics.tap()
                player.play(at: item.spot)
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .moveDisabled(!movable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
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
    /// Settings → Playback → Lyrics font; empty keeps the app's own
    @AppStorage(LyricsFont.key) private var lyricsFont = ""

    private var player: Player { Player.shared }
    /// a song from an album dressed up in the ReEditor sings in that album's lyrics font and colour
    private var albumLook: AlbumLook? { AlbumExtras.shared.look(forSong: song.id) }
    private var fontKey: String? { albumLook?.lyricsFont ?? (lyricsFont.isEmpty ? nil : lyricsFont) }
    private var sung: Color { albumLook?.lyricsColor ?? .white }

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
                    ReGlyph(systemName: "text.quote", colors: [Color(red: 1, green: 0.42, blue: 0.55), Color(red: 0.55, green: 0.42, blue: 1)])
                    Text("No lyrics for this one").foregroundStyle(Theme.muted)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(lines) { line in
                                Text(line.text.isEmpty ? "♪" : line.text)
                                    .font(ReFonts.shared.font(fontKey, size: 30) ?? .inter(30, .bold))
                                    .tracking(fontKey == nil ? -1.2 : 0)
                                    .foregroundStyle(line.id == active ? sung : (active == nil ? Color.white : Color.white.opacity(0.3)))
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
        .background(LyricsClock(lines: lines, offset: LyricsPrefs.shared.offset(song.id), active: $active))
        .task(id: "\(song.id)#\(LyricsPrefs.shared.version)") {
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
    /// the song's own timing fix from the lyrics menu
    var offset: Double = 0
    @Binding var active: Int?

    var body: some View {
        let now: Double? = lines.first?.time == nil ? nil : Player.shared.position + 0.35 + offset
        let line = now.flatMap { now in lines.last(where: { ($0.time ?? 0) <= now })?.id }
        Color.clear
            .onAppear { active = line }
            .onChange(of: line) { _, fresh in active = fresh }
    }
}

/// Apple Music's moving cover, silent and looping, fading in once its first frame is ready
struct MovingCoverLayer: View {
    let url: URL
    var backup: URL? = nil
    /// told when it starts moving, and when it stopped for good
    var onMoving: ((Bool) -> Void)?
    @State private var ready = false

    var body: some View {
        LoopingVideo(url: url, fallback: backup, onReady: {
            withAnimation(.easeOut(duration: 0.7)) {
                ready = true
                onMoving?(true)
            }
        }, onFail: {
            // it wouldn't keep moving: the still cover rather than a frozen frame
            withAnimation(.easeOut(duration: 0.4)) {
                ready = false
                onMoving?(false)
            }
        })
        .opacity(ready ? 1 : 0)
        .allowsHitTesting(false)
    }
}
