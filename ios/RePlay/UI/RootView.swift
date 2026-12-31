import Combine
import CoreSpotlight
import SwiftUI

/// the tabs, in the Android app's order
enum AppTab: String, Hashable, CaseIterable {
    case home, search, library, friends, settings

    var title: String {
        switch self {
        case .home: return "Home"
        case .search: return "Search"
        case .library: return "Library"
        case .friends: return "Friends"
        case .settings: return "Settings"
        }
    }

    /// Mochy's own tab icons: an outline, and a filled one for the tab you're on
    var icon: String {
        switch self {
        case .home: return "navHome"
        case .search: return "navSearch"
        case .library: return "navLibrary"
        case .friends: return "navFriends"
        case .settings: return "navLogo"
        }
    }

    var litIcon: String { icon + "Fill" }

    var iconSize: CGFloat { self == .home || self == .search ? 22 : 24 }
}

struct RootView: View {
    @State private var tab: AppTab = .home
    @State private var showReport = false
    @State private var intro = LaunchIntro.shouldPlay && !FirstOpen.asks
    /// a new install picks its look and brings its playlists before anything else
    @State private var welcome = FirstOpen.asks
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("rp.shakeToReport") private var shakeToReport = true

    private var player: Player { Player.shared }
    private var social: Social { Social.shared }
    /// the bar folded into a button beside the mini player, while you scroll down with a song on
    private var small: Bool { BarShrink.shared.small && player.current != nil }

    // in a few pieces: as one long chain it's more than the compiler can work out
    private var tabs: some View {
        TabView(selection: $tab) {
            HomeView(tab: $tab)
                .environment(\.underBars, true)
                .bottomBarSpace()
                .tag(AppTab.home)
            SearchView()
                .environment(\.underBars, true)
                .bottomBarSpace()
                .tag(AppTab.search)
            LibraryView()
                .environment(\.underBars, true)
                .bottomBarSpace()
                .tag(AppTab.library)
            friendsTab
                .bottomBarSpace()
                .tag(AppTab.friends)
            NavigationStack { ProfileView() }
                .bottomBarSpace()
                .tag(AppTab.settings)
        }
        .tint(Theme.accent)
        // the playing song's colour lighting the room, under the floating glass (Settings → Customisation)
        .overlay {
            if !AppStyle.shared.isSimple(.effects) { AmbientLightView() }
        }
        // Mochy's floating glass: the mini player riding on the tab bar
        .overlay {
            if AppStyle.shared.isSimple(.bars) { dockedBar } else { floatingBar }
        }
        .overlay(alignment: .top) {
            ToastView()
        }
        #if DEBUG && targetEnvironment(simulator)
        .overlay { ShotOverlay() }
        #endif
        // the opening: the launch screen's mark flying into Home's logo
        .overlay {
            if intro {
                LaunchIntro { intro = false }
            }
        }
        .overlay {
            if welcome {
                WelcomeView { welcome = false }
            }
        }
        // what the DJ is saying, just above the mini player
        .overlay(alignment: .bottom) {
            DJCaptionView()
                .padding(.bottom, player.current == nil ? 72 : small ? 66 : 144)
                .animation(.spring(duration: 0.35), value: DJ.shared.caption == nil)
        }
    }

    @ViewBuilder
    private var friendsTab: some View {
        #if DEBUG && targetEnvironment(simulator)
        if ShotPlan.on { ShotListPage().environment(\.underBars, true) } else { FriendsView() }
        #else
        FriendsView()
        #endif
    }

    /// the Simple look's tabs and mini player
    private var dockedBar: some View {
        SimpleBars(tab: $tab)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            // a keyboard covers it instead of pushing it up the page
            .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    /// Mochy's floating glass at the bottom
    private var floatingBar: some View {
        GeometryReader { geo in
            // one sheet of glass on iOS 26, so the mini player melts up out of the bar
            // (spacing under the 8pt gap, so they only blend while moving, not sitting still)
            GlassGroup(spacing: 4) {
                ZStack(alignment: .bottomLeading) {
                    if player.current != nil {
                        // sits on the bar; folded, it drops down next to the round button
                        MiniPlayer(small: small)
                            .padding(.leading, small ? MochyTabBar.smallSize + 8 : 0)
                            .padding(.bottom, small ? 0 : 72)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    MochyTabBar(tab: $tab, friendsBadge: social.pendingIncoming.count, small: small)
                }
            }
            .padding(.horizontal, 22)
            // tucked a little into the home indicator's space, like the Android bar
            .padding(.bottom, geo.safeAreaInsets.bottom > 0 ? -8 : 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: player.current == nil)
        }
    }

    private var guessing: Binding<Bool> { Binding(get: { GuessGame.shared.presented }, set: { GuessGame.shared.presented = $0 }) }
    private var updating: Binding<Bool> { Binding(get: { AppUpdate.shared.presented && !welcome && !intro }, set: { AppUpdate.shared.presented = $0 }) }
    private var sharing: Binding<Bool> { Binding(get: { TapShare.shared.presented }, set: { TapShare.shared.presented = $0 }) }

    /// the tabs with everything that opens over them
    private var covered: some View {
        @Bindable var playerState = Player.shared
        return tabs
        // full screen like the Android player; pull it down to close
        .fullScreenCover(isPresented: $playerState.showFullPlayer) {
            PlayerView()
                .presentationBackground(.clear)
                .darkSheet()
        }
        .onChange(of: tab) { BarShrink.shared.grow() }
        .onChange(of: TabDoor.shared.wanted) { _, wanted in
            guard let wanted else { return }
            tab = wanted
            TabDoor.shared.wanted = nil
        }
        .onChange(of: player.current == nil) { BarShrink.shared.grow() }
        .background {
            Color.clear.fullScreenCover(isPresented: guessing) {
                GuessGameView().darkSheet()
            }
        }
        .background {
            Color.clear.sheet(isPresented: updating) {
                UpdateSheet().darkSheet()
            }
        }
        .sheet(isPresented: sharing) {
            TapShareSheet()
        }
        .sheet(isPresented: $showReport) {
            ReportSheet()
                .darkSheet()
        }
        .newPlaylistPrompt(host: "root")
    }

    var body: some View {
        covered
        .onOpenURL { open($0) }
        // a liked song or playlist tapped in the home screen's search
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String {
                Spotlight.open(id)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
            if shakeToReport && !showReport { showReport = true }
        }
        .onChange(of: QuickActions.shared.requested) { _, type in quickAction(type) }
        .onChange(of: scenePhase) { _, phase in moved(to: phase) }
        .task {
            BarShrink.shared.attach()
            applyLaunchOptions()
            // an icon shortcut that opened the app from closed
            quickAction(QuickActions.shared.requested)
            PlaylistImport.shared.carryOn()
            Task { await AppUpdate.shared.check() }
            await Social.shared.start()
            await Tastes.upload()
            await BlendStore.refreshSaved()
            await Podcasts.shared.refreshFollows()
        }
    }

    private func moved(to phase: ScenePhase) {
        if phase == .background {
            BackgroundRefresh.schedule()
        }
        if phase == .active {
            BarShrink.shared.attach()
            ProxyHub.shared.appCameForward()
            Task { await Social.shared.appBecameActive() }
            // the live lyrics card can only be put up while the app is on screen
            LiveLyrics.shared.appCameForward()
            DiscordPresence.shared.appCameForward()
            Task { await AppUpdate.shared.check() }
            // downloads pause in the background; pick them back up
            Downloads.shared.resume()
            PlaylistImport.shared.carryOn()
            // your taste for friends' Blends, and saved Blends mixed again once a day
            Task {
                await Tastes.upload()
                await BlendStore.refreshSaved()
                // new episodes of the shows you follow (at most every 3 hours)
                await Podcasts.shared.refreshFollows()
            }
        }
    }

    // only for the automatic screenshots: `-rpTab search`, `-rpPlaySearch "song"`, `-rpOpenPlayer YES`
    private func applyLaunchOptions() {
        let options = UserDefaults.standard
        #if DEBUG && targetEnvironment(simulator)
        ShotPlan.fill()
        ShotPlan.openPlayer()
        // Home photographed with a song on: the bar folded, as if you'd scrolled
        if options.string(forKey: "rpTab") == "home", options.string(forKey: "rpPlaySearch") == nil {
            Task {
                try? await Task.sleep(for: .seconds(7))
                if Player.shared.current != nil { BarShrink.shared.fold() }
            }
        }
        #endif
        if let raw = options.string(forKey: "rpTab"), let picked = AppTab(rawValue: raw) { tab = picked }
        if let query = options.string(forKey: "rpPlaySearch") {
            Task {
                guard let first = try? await YouTube.shared.search(query).first else { return }
                Player.shared.play(first)
                if options.bool(forKey: "rpOpenPlayer") { Player.shared.showFullPlayer = true }
            }
        }
    }

    /// a widget, an icon shortcut or a link asked for this
    private func run(_ command: PlaybackCommand) {
        Task {
            if let problem = await PlaybackBridge.answer?(command) {
                Toaster.shared.show(problem, icon: "exclamationmark.circle")
            }
        }
    }

    /// touch and hold the app icon → one of these
    private func quickAction(_ type: String?) {
        guard let type else { return }
        QuickActions.shared.requested = nil
        switch type {
        case "com.replay.music.search": tab = .search
        case "com.replay.music.shuffle": run(.shuffleLikes)
        case "com.replay.music.dj": run(.startDJ)
        case "com.replay.music.podcast": run(.continuePodcast)
        default: break
        }
    }

    /// replay://add/RP-ABCDE, from a friend's QR code or invite link; replay://player, from the live lyrics card
    private func open(_ url: URL) {
        if url.scheme == "replay", url.host == "player" {
            if player.current != nil { Player.shared.showFullPlayer = true }
            return
        }
        // replay://quick/dj and friends: a widget tap that opened the app instead of running its button
        if url.scheme == "replay", url.host == "quick", let action = url.pathComponents.last(where: { $0 != "/" }) {
            let commands: [String: PlaybackCommand] = [
                "likes": .shuffleLikes, "dj": .startDJ, "podcast": .continuePodcast, "playPause": .toggle, "next": .next,
            ]
            guard let command = commands[action] else { return }
            run(command)
            return
        }
        // replay://jam/ABC123, a listen together invite
        if url.scheme == "replay", url.host == "jam", let code = url.pathComponents.last(where: { $0 != "/" }) {
            tab = .friends
            Task {
                if Social.shared.state != .ready { await Social.shared.start() }
                if let problem = await ListenTogether.shared.join(code) {
                    Toaster.shared.show("Couldn't join", detail: problem, icon: "person.2.slash")
                }
            }
            return
        }
        // replay://guess/ABC12, a Guess the Song invite
        if url.scheme == "replay", url.host == "guess", let code = url.pathComponents.last(where: { $0 != "/" }) {
            Task {
                if Social.shared.state != .ready { await Social.shared.start() }
                if let problem = await GuessGame.shared.join(code) {
                    Toaster.shared.show("Couldn't join", detail: problem, icon: "music.note")
                } else {
                    GuessGame.shared.presented = true
                }
            }
            return
        }
        guard url.scheme == "replay", url.host == "add",
              let code = url.pathComponents.last(where: { $0 != "/" }), !code.isEmpty else { return }
        tab = .friends
        Task {
            if Social.shared.state != .ready { await Social.shared.start() }
            if let problem = await Social.shared.addFriend(code) {
                Toaster.shared.show("Couldn't add \(code)", detail: problem, icon: "person.crop.circle.badge.exclamationmark")
            } else {
                Toaster.shared.show("Friend request sent", detail: code, emoji: "👋")
            }
        }
    }
}

/// Leaves room at the bottom of every tab so the floating bar and mini player never hide the last row,
/// and puts the stock tab bar away for good.
private struct BottomBarSpace: ViewModifier {
    /// how much the tabs take, and the mini player when there's a song
    @MainActor static var height: CGFloat {
        let playing = Player.shared.current != nil
        if AppStyle.shared.isSimple(.bars) { return SimpleBars.room(playing: playing) }
        return playing ? 134 : 62
    }

    func body(content: Content) -> some View {
        content
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: BottomBarSpace.height)
                    .allowsHitTesting(false)
            }
    }
}

/// For pages opened inside a tab: when the room the tab leaves for the floating bar and mini player doesn't reach
/// the page (Settings' last row ended up under them), the page leaves that room itself. Where it does reach, this
/// adds nothing.
private struct BarRoom: ViewModifier {
    var extra: CGFloat
    @State private var safeBottom: CGFloat = 0

    func body(content: Content) -> some View {
        let bars: CGFloat = BottomBarSpace.height
        content
            .contentMargins(.bottom, extra + (safeBottom >= bars ? 0 : bars), for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
    }
}

extension View {
    func bottomBarSpace() -> some View { modifier(BottomBarSpace()) }

    /// space under a scrolling page so its last row clears the floating bar and mini player
    func barRoom(_ extra: CGFloat = 20) -> some View { modifier(BarRoom(extra: extra)) }

    /// Mochy's floating chrome. On iOS 26 and newer it's Apple's real Liquid Glass, a touch darker so
    /// the white icons stay easy to read over bright covers; before that, dark frosted glass with a
    /// fine light edge and a soft shadow
    /// The light on its rim moves as you tip the phone, like Android's glass bars.
    @ViewBuilder
    /// `shade` is how dark the glass is made: white icons need some over a light page.
    func mochyGlass<S: InsettableShape>(_ shape: S, shade: Double = 0.2) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.tint(Color.black.opacity(shade)).interactive(), in: shape)
                .overlay { TiltSheen(shape: shape) }
        } else {
            mochyFrost(shape, shade: shade + 0.14)
                .overlay { TiltSheen(shape: shape) }
        }
    }

    private func mochyFrost<S: InsettableShape>(_ shape: S, shade: Double) -> some View {
        background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(Color.black.opacity(shade))
            }
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            )
        )
        .shadow(color: .black.opacity(0.38), radius: 18, y: 8)
    }
}

/// The light catching the floating glass's edge. It sits up and a little to the left, and slides round the
/// rim as the phone tips (it settles back once you hold still), like Android's glass bars and Apple's own.
/// The motion sensor only runs while the app is on screen, and never in Smooth mode.
struct TiltSheen<S: InsettableShape>: View {
    let shape: S

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SmoothMode.key) private var smooth = false
    @State private var visible = false
    @State private var listening = false

    private var tilt: DeviceTilt { DeviceTilt.shared }
    private var wanted: Bool { visible && scenePhase == .active && !smooth && !reduceMotion }

    var body: some View {
        // in half degree steps, so a phone jittering in the hand doesn't redraw the bar for nothing
        let rx = (tilt.rotationX * 2).rounded() / 2
        let ry = (tilt.rotationY * 2).rounded() / 2
        var x = -0.45 + ry / 14 * 0.9
        var y = -0.89 + rx / 14 * 0.7
        let length = max((x * x + y * y).squareRoot(), 0.001)
        x /= length
        y /= length
        return shape
            .strokeBorder(
                LinearGradient(stops: [.init(color: .white.opacity(0.5), location: 0),
                                       .init(color: .white.opacity(0.1), location: 0.4),
                                       .init(color: .white.opacity(0.02), location: 0.7),
                                       .init(color: .white.opacity(0.18), location: 1)],
                               startPoint: UnitPoint(x: 0.5 + x * 0.5, y: 0.5 + y * 0.5),
                               endPoint: UnitPoint(x: 0.5 - x * 0.5, y: 0.5 - y * 0.5)),
                lineWidth: 1
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { visible = true; follow() }
            .onDisappear { visible = false; follow() }
            .onChange(of: scenePhase) { follow() }
            .onChange(of: smooth) { follow() }
            .onChange(of: reduceMotion) { follow() }
    }

    /// starts or stops the motion sensor so it only runs while this can be seen
    private func follow() {
        if wanted && !listening {
            listening = true
            tilt.start()
        } else if !wanted && listening {
            listening = false
            tilt.stop()
        }
    }
}

/// The floating tab bar, like Android's: icons only, with the lit tab's pill as one shape that stretches from tab to
/// tab (its front edge springs over faster than its back one, so it reaches for the tab and settles in). A finger on
/// the bar lifts the pill under it; drag sideways and the pill follows your finger and picks the tab you let go on.
/// A plain tap picks the tab under your finger.
struct MochyTabBar: View {
    @Binding var tab: AppTab
    var friendsBadge: Int
    /// folded into one round button showing the tab you're on; a tap opens it again
    var small: Bool
    /// which tabs are on it, how tall it is, its icons' colour and how clear the ones you're not on are: the Simple
    /// look has a small one with three
    let tabs: [AppTab]
    let height: CGFloat
    let ink: Color
    let quiet: Double
    let shade: Double

    static let smallSize: CGFloat = 54

    @State private var pill = NavPill()
    @State private var barWidth: CGFloat = 0
    @State private var touch: Touch?
    @State private var pressed: AppTab?
    /// true while the pill is still moving, so the bar only redraws every frame while it has to
    @State private var moving = false
    @State private var settle: Task<Void, Never>?
    @GestureState private var holding = false
    /// a song being carried over the Library tab
    @State private var dropOver = false

    init(tab: Binding<AppTab>, friendsBadge: Int = 0, small: Bool = false, tabs: [AppTab] = AppTab.allCases,
         height: CGFloat = 64, ink: Color = .white, quiet: Double = 0.7, shade: Double = 0.2) {
        _tab = tab
        self.friendsBadge = friendsBadge
        self.small = small
        self.tabs = tabs
        self.height = height
        self.ink = ink
        self.quiet = quiet
        self.shade = shade
    }

    /// a finger on the bar: whether it has started dragging, and the tab it was last over (for the tick you feel)
    private struct Touch {
        var dragging = false
        var over: Int
    }

    var body: some View {
        // both inside the glass: iOS 26 draws a group's glass over whatever is laid on top of it afterwards, which hid
        // the round button's icon and kept its taps
        ZStack {
            row
            if small { roundButton }
        }
        .frame(minWidth: 0, maxWidth: small ? Self.smallSize : .infinity)
        .frame(height: small ? Self.smallSize : height)
        .mochyGlass(Capsule(), shade: shade)
        .onAppear { pill.snap(to: Double(index(of: tab))) }
        .onChange(of: tab) { _, now in
            // the tab changed from somewhere else (a link, a shortcut, Home's buttons): the pill follows it over
            guard touch == nil else { return }
            pill.move(to: Double(index(of: now)))
            kick()
        }
        .onChange(of: holding) { _, held in
            // the system took the touch away without the finger lifting: put the pill back where it belongs
            if !held && touch != nil {
                touch = nil
                pressed = nil
                pill.lift(to: 0)
                pill.move(to: Double(index(of: tab)))
                kick()
            }
        }
    }

    /// folded: the tab you're on; a tap opens the whole bar again
    private var roundButton: some View {
        Button {
            Haptics.tap()
            BarShrink.shared.grow()
        } label: {
            Image(tab.litIcon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: tab.iconSize, height: tab.iconSize)
                .foregroundStyle(.white)
                .overlay(alignment: .topTrailing) {
                    if friendsBadge > 0 {
                        Circle().fill(Color.white).frame(width: 8, height: 8).offset(x: 5, y: -3)
                    }
                }
                .frame(width: Self.smallSize, height: Self.smallSize)
                .contentShape(Circle())
        }
        .buttonStyle(Pressable(scale: 0.85))
        .accessibilityLabel("Show all tabs")
        .transition(.scale(scale: 0.5).combined(with: .opacity))
    }

    /// all the tabs
    private var row: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { item in
                icon(item)
            }
        }
        .padding(.horizontal, NavPill.rowPadding)
        .frame(height: height)
        .background {
            TimelineView(.animation(minimumInterval: nil, paused: !moving)) { context in
                pillShape(at: moving ? context.date : .distantFuture)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .contentShape(Capsule())
        .gesture(drag)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            // squeezed while it folds: the pill keeps its place for when it opens
            if !small { barWidth = width }
        }
        .opacity(small ? 0 : 1)
        .allowsHitTesting(!small)
        .accessibilityHidden(small)
    }

    private func icon(_ item: AppTab) -> some View {
        let lit = item == tab
        return Image(lit ? item.litIcon : item.icon)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: item.iconSize, height: item.iconSize)
            .foregroundStyle(ink.opacity(lit ? 1 : quiet))
            .overlay(alignment: .topTrailing) {
                if item == .friends && friendsBadge > 0 {
                    Circle().fill(Color.white).frame(width: 8, height: 8).offset(x: 5, y: -3)
                }
            }
            // squishes under a press, like Android's tabs
            .scaleEffect(pressed == item ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: pressed == item)
            // a song carried over the Library tab: it swells and glows, and says what letting go does
            .scaleEffect(item == .library && dropOver ? 1.3 : 1)
            .background {
                if item == .library && dropOver {
                    Circle().fill(Color.white.opacity(0.22)).frame(width: 48, height: 48).blur(radius: 2)
                }
            }
            .overlay(alignment: .top) {
                if item == .library && dropOver {
                    Text("Save")
                        .font(.inter(12, .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(Capsule().fill(Color.white))
                        .fixedSize()
                        .offset(y: -40)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: dropOver)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .dropDestination(for: Song.self) { songs, _ in
                guard item == .library else { return false }
                Haptics.tap()
                return DragToLibrary.save(songs)
            } isTargeted: { over in
                guard item == .library else { return }
                if over && !dropOver { Haptics.tick() }
                dropOver = over
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(lit ? .isSelected : [])
            .accessibilityAction { pick(item) }
    }

    /// the lit tab's pill where its springs have it right now; lifted, it swells a little past its slot and brightens
    private func pillShape(at now: Date) -> some View {
        let slot = max(barWidth - NavPill.rowPadding * 2, 0) / CGFloat(tabs.count)
        let start = CGFloat(pill.start.value(at: now))
        let end = CGFloat(pill.end.value(at: now))
        // kept as two number types on purpose: Swift can't pick between them when one sum mixes both
        let lift = max(pill.lift.value(at: now), 0)
        let grow = CGFloat(lift * 3)
        let left = NavPill.rowPadding + min(start, end) * slot + 2 - grow
        let right = NavPill.rowPadding + (max(start, end) + 1) * slot - 2 + grow
        return Capsule()
            .fill(Color.white.opacity(0.12 * (1 + 0.7 * lift)))
            .frame(width: max(right - left, 0), height: (height < 60 ? height - 8 : 48) + grow * 2)
            .offset(x: left)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            // on a page that isn't one of these tabs (Friends, in the Simple look) nothing is lit
            .opacity(barWidth > 0 && tabs.contains(tab) ? 1 : 0)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($holding) { _, state, _ in state = true }
            .onChanged { value in
                if touch == nil {
                    // a finger came down: the pill rises under it and leans toward it
                    let over = slotIndex(value.startLocation.x)
                    touch = Touch(over: over)
                    pressed = tabs[over]
                    pill.lift(to: 1)
                    pill.move(to: tabAt(value.startLocation.x))
                    kick()
                }
                guard var now = touch else { return }
                if !now.dragging && abs(value.translation.width) > 8 {
                    // sideways: the pill takes over from the tab it started on
                    now.dragging = true
                    pressed = nil
                }
                if now.dragging {
                    let at = tabAt(value.location.x)
                    pill.move(to: at)
                    kick()
                    let over = Int(at.rounded())
                    if over != now.over {
                        now.over = over
                        Haptics.tick()
                    }
                }
                touch = now
            }
            .onEnded { value in
                let dragged = touch?.dragging ?? false
                touch = nil
                pressed = nil
                pill.lift(to: 0)
                // a finger that slid up off the bar without going sideways changes nothing
                let slidOff = !dragged && abs(value.translation.height) > 40
                let target = slidOff ? index(of: tab) : Int(tabAt(value.location.x).rounded())
                pill.move(to: Double(target))
                kick()
                if !slidOff { pick(tabs[target]) }
            }
    }

    private func pick(_ item: AppTab) {
        if item != tab { Haptics.tap() }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.8)) { tab = item }
    }

    private func index(of item: AppTab) -> Int { tabs.firstIndex(of: item) ?? 0 }

    /// where a finger is, in tabs: the middle of the first tab is 0, the middle of the last is the last tab's number
    private func tabAt(_ x: CGFloat) -> Double {
        let slot = max(barWidth - NavPill.rowPadding * 2, 1) / CGFloat(tabs.count)
        let at = Double((x - NavPill.rowPadding) / slot - 0.5)
        return min(max(at, 0), Double(tabs.count - 1))
    }

    /// the tab whose slot a finger is in
    private func slotIndex(_ x: CGFloat) -> Int { Int(tabAt(x).rounded()) }

    /// keeps the bar redrawing every frame until the pill has settled, then lets it rest
    private func kick() {
        let until = pill.settledAt
        moving = true
        settle?.cancel()
        settle = Task { @MainActor in
            let wait = until.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64((wait + 0.03) * 1_000_000_000)) }
            if !Task.isCancelled { moving = false }
        }
    }
}

/// Where the lit tab's pill is, in tabs (0 is the first): its back and front edges, and how far a finger has lifted
/// it. Android's NavPill.kt, with the same springs.
private struct NavPill {
    static let rowPadding: CGFloat = 6
    static let lead = SpringTrack.Feel(damping: 0.82, stiffness: 700)
    static let trail = SpringTrack.Feel(damping: 0.82, stiffness: 320)
    /// rising under a finger overshoots a touch, like a drop being picked up; settling back is softer
    static let rise = SpringTrack.Feel(damping: 0.55, stiffness: 420)
    static let fall = SpringTrack.Feel(damping: 0.7, stiffness: 300)

    var start = SpringTrack(0)
    var end = SpringTrack(0)
    var lift = SpringTrack(0)

    var settledAt: Date { max(start.settledAt, end.settledAt, lift.settledAt) }

    mutating func snap(to index: Double) {
        start = SpringTrack(index)
        end = SpringTrack(index)
    }

    /// the front edge goes faster than the back, so the pill stretches toward the tab and settles into it
    mutating func move(to target: Double) {
        let now = Date()
        if start.target == target && end.target == target { return }
        let right = target > (start.value(at: now) + end.value(at: now)) / 2
        start.aim(at: target, feel: right ? Self.trail : Self.lead, now: now)
        end.aim(at: target, feel: right ? Self.lead : Self.trail, now: now)
    }

    mutating func lift(to value: Double) {
        guard lift.target != value else { return }
        lift.aim(at: value, feel: value > 0 ? Self.rise : Self.fall, now: Date())
    }
}

/// One number riding a damped spring (Android's damping ratio and stiffness, mass 1) that can be sent somewhere new
/// mid-flight and keeps its speed when it is. It's worked out from the clock, so reading it changes nothing.
/// The nav pill and the player's seek bar use it.
struct SpringTrack {
    struct Feel {
        var damping: Double
        var stiffness: Double
    }

    private(set) var target: Double
    /// when it stops moving
    private(set) var settledAt = Date.distantPast
    /// how far from the target it was at `since`, and its speed then (per second)
    private var offset: Double = 0
    private var speed: Double = 0
    private var since = Date.distantPast
    private var feel = Feel(damping: 0.9, stiffness: 300)

    init(_ value: Double) { target = value }

    func value(at now: Date) -> Double { target + state(at: now).offset }

    mutating func aim(at newTarget: Double, feel newFeel: Feel, now: Date) {
        let (y, v) = state(at: now)
        let current = target + y
        target = newTarget
        offset = current - newTarget
        speed = v
        since = now
        feel = newFeel
        let (w, z, wd) = Self.shape(newFeel)
        // the swing's biggest size; once its decay brings that under a thousandth it's still
        let size = abs(offset) + abs((speed + z * w * offset) / wd)
        settledAt = size < 0.001 ? now : now.addingTimeInterval(log(size / 0.001) / (z * w))
    }

    private func state(at now: Date) -> (offset: Double, speed: Double) {
        if now >= settledAt { return (0, 0) }
        let t = max(now.timeIntervalSince(since), 0)
        let (w, z, wd) = Self.shape(feel)
        let c1 = offset
        let c2 = (speed + z * w * offset) / wd
        let decay = exp(-z * w * t)
        let c = cos(wd * t)
        let s = sin(wd * t)
        let y = decay * (c1 * c + c2 * s)
        let v = decay * ((-z * w * c1 + wd * c2) * c + (-z * w * c2 - wd * c1) * s)
        return (y, v)
    }

    /// natural frequency, damping ratio (kept just under 1 so the maths stays the bouncy kind) and the frequency it swings at
    private static func shape(_ feel: Feel) -> (Double, Double, Double) {
        let w = max(feel.stiffness, 1).squareRoot()
        let z = min(max(feel.damping, 0.05), 0.999)
        return (w, z, w * (1 - z * z).squareRoot())
    }
}

struct MiniPlayer: View {
    /// slimmer, beside the folded tab bar
    var small = false

    private var player: Player { Player.shared }
    /// how far it's been pulled down; far enough closes the song
    @State private var pull: CGFloat = 0

    var body: some View {
        if let song = player.current {
            HStack(spacing: 12) {
                Artwork(url: song.artworkSmall, corner: small ? 20 : 14)
                    .frame(width: small ? 40 : 48, height: small ? 40 : 48)
                    // the music video, small, when one is playing along
                    .overlay {
                        if VideoMode.shared.isOn && VideoMode.shared.look == .playing && !player.isPodcast {
                            VideoSurface()
                                .clipShape(RoundedRectangle(cornerRadius: small ? 20 : 14, style: .continuous))
                                .allowsHitTesting(false)
                        }
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title)
                        .font(.inter(15, .semibold))
                        .tracking(-0.4)
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.inter(13, .medium))
                        .tracking(-0.2)
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // long titles fade out before the buttons instead of ending in "…" right against them
                .mask(
                    LinearGradient(stops: [.init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                )
                Button {
                    player.toggle()
                } label: {
                    ZStack {
                        if player.isLoading {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: small ? 15 : 22, weight: .bold))
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }
                    .frame(width: 36, height: 36)
                    // folded, the button wears how far the song is
                    .overlay {
                        if small { MiniProgressRing().transition(.opacity) }
                    }
                }
                .buttonStyle(Pressable(scale: 0.8))
                if !small {
                    Button {
                        player.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 19, weight: .bold))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(Pressable(scale: 0.8))
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .foregroundStyle(.white)
            .padding(.leading, small ? 7 : 8)
            .padding(.trailing, small ? 9 : 12)
            .frame(height: small ? MochyTabBar.smallSize : 64)
            .mochyGlass(Capsule())
            .contentShape(Capsule())
            // the music video keeps playing small here once the full player is swiped away
            .background {
                if VideoMode.shared.isOn && !player.isPodcast {
                    VideoWatcher()
                }
            }
            .offset(y: pull)
            .opacity(1 - Double(min(pull / 140, 0.6)))
            .onTapGesture { player.showFullPlayer = true }
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onChanged { drag in
                        // a clearly downward pull drags the mini player down with the finger
                        let down = drag.translation.height
                        pull = down > 0 && abs(down) > abs(drag.translation.width) * 2 ? down : 0
                    }
                    .onEnded { drag in
                        let down = drag.translation.height
                        if down > 70, abs(down) > abs(drag.translation.width) * 2 {
                            // pulled down far enough, like Android: the song closes
                            Haptics.thud()
                            withAnimation(.easeIn(duration: 0.2)) { pull = 160 }
                            Task {
                                try? await Task.sleep(for: .milliseconds(200))
                                player.close()
                                pull = 0
                            }
                            return
                        }
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { pull = 0 }
                        if drag.translation.width < -60 {
                            player.next()
                        } else if drag.translation.width > 60 {
                            player.previous()
                        } else if drag.translation.height < -30 {
                            player.showFullPlayer = true
                        }
                    }
            )
            .accessibilityAction(named: "Close the song") { player.close() }
        }
    }
}

/// how far the song is, round the play button; on its own so only this redraws as the song plays
private struct MiniProgressRing: View {
    private var player: Player { Player.shared }

    var body: some View {
        let done = player.duration > 0 ? min(max(player.position / player.duration, 0), 1) : 0
        Circle()
            .stroke(Color.white.opacity(0.18), lineWidth: 2.5)
            .overlay {
                Circle()
                    .trim(from: 0, to: CGFloat(done))
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .accessibilityHidden(true)
    }
}

struct ToastView: View {
    private var toaster: Toaster { Toaster.shared }

    var body: some View {
        ZStack {
            if let toast = toaster.current {
                HStack(spacing: 10) {
                    if let emoji = toast.emoji {
                        Text(emoji).font(.inter(.title2))
                    } else if let icon = toast.icon {
                        Image(systemName: icon).font(.inter(.headline)).foregroundStyle(Theme.accent)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(toast.title).font(.inter(.subheadline, .semibold)).lineLimit(2)
                        if let detail = toast.detail {
                            Text(detail).font(.inter(.caption)).foregroundStyle(Theme.muted).lineLimit(2)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .glassPanel(Capsule(), stroke: Theme.stroke)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                .padding(.horizontal, 24)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(toast.id)
                .onTapGesture { toaster.dismiss() }
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: toaster.current)
    }
}

#if DEBUG && targetEnvironment(simulator)
/// for the build's screenshots only: the ReEditor on a made-up playlist, then that playlist wearing a look
private struct ShotOverlay: View {
    @State private var cover: UIImage?

    private func quarter<Page: View>(_ size: CGSize, @ViewBuilder page: () -> Page) -> some View {
        NavigationStack { page() }
            .frame(width: size.width, height: size.height)
            .scaleEffect(0.5)
            .frame(width: size.width / 2, height: size.height / 2)
            .clipped()
    }

    var body: some View {
        if let page = ShotPlan.page, let list = Library.shared.playlists.first {
            let key = RePageKind.playlist.key(list.id)
            ZStack {
                Color.black.ignoresSafeArea()
                if page == .playlist {
                    // four pages in one picture
                    GeometryReader { box in
                        let size = box.size
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                quarter(size) { PlaylistView(id: list.id) }
                                quarter(size) { DiscordView() }
                            }
                            HStack(spacing: 0) {
                                quarter(size) { MovingCheckView() }
                                quarter(size) { SettingsGroupPage(group: .integrations) }
                            }
                        }
                    }
                    .ignoresSafeArea()
                } else if let cover {
                    ReEditorSheet(albumId: key, title: list.name, cover: cover, songs: list.songs, autoPage: PageLight(of: cover).page,
                                  autoButton: PageLight(of: cover).accent,
                                  info: RePageInfo(key: key, pageId: list.id, kind: .playlist, title: list.name))
                }
            }
            .task {
                guard let song = list.songs.first, let url = song.artworkLarge, let image = await ArtCache.shared.image(for: url) else { return }
                if page == .playlist {
                    AlbumExtras.shared.setLook(ReStyle.makeover(from: RePalette.colors(of: image), onto: Self.drawn, turn: 3, artist: false), for: key)
                } else {
                    AlbumExtras.shared.setLook(Self.drawn, for: key)
                }
                cover = image
            }
        }
    }

    /// a wave in neon and a turning star
    private static var drawn: AlbumLook {
        var look = AlbumLook()
        look.drawing = [ReStroke(points: (0..<40).flatMap { [0.12 + Double($0) * 0.0195, 0.24 + 0.05 * sin(Double($0) / 3)] }, color: 0xFFFF_4FD8, size: 7, brush: .neon)]
        var star = ReSticker(kind: .symbol, value: "star.fill")
        star.x = 0.8
        star.y = 0.36
        star.color = 0xFFFF_D23F
        star.move = .spin
        look.stickers = [star]
        return look
    }
}

private struct ShotListPage: View {
    @State private var list: MusicList?

    var body: some View {
        NavigationStack {
            if let list { MusicListView(list: list).darkPage() }
        }
        .task {
            let shelves = (try? await YouTube.shared.home()) ?? []
            list = shelves.flatMap(\.items).lazy.compactMap { (item: ShelfItem) -> MusicList? in
                if case .list(let list) = item { return list }
                return nil
            }.first
        }
    }
}
#endif
