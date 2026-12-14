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
    @State private var intro = LaunchIntro.shouldPlay
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("rp.shakeToReport") private var shakeToReport = true

    private var player: Player { Player.shared }
    private var social: Social { Social.shared }

    var body: some View {
        @Bindable var playerState = Player.shared
        TabView(selection: $tab) {
            HomeView(tab: $tab)
                .bottomBarSpace()
                .tag(AppTab.home)
            SearchView()
                .bottomBarSpace()
                .tag(AppTab.search)
            LibraryView()
                .bottomBarSpace()
                .tag(AppTab.library)
            FriendsView()
                .bottomBarSpace()
                .tag(AppTab.friends)
            NavigationStack { ProfileView() }
                .bottomBarSpace()
                .tag(AppTab.settings)
        }
        .tint(Theme.accent)
        // the playing song's colour lighting the room, under the floating glass (Settings → Customisation)
        .overlay { AmbientLightView() }
        // Mochy's floating glass: the mini player riding on the tab bar
        .overlay {
            GeometryReader { geo in
                // one sheet of glass on iOS 26, so the mini player melts up out of the bar
                // (spacing under the 8pt gap, so they only blend while moving, not sitting still)
                GlassGroup(spacing: 4) {
                    VStack(spacing: 8) {
                        if player.current != nil {
                            MiniPlayer()
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                        MochyTabBar(tab: $tab, friendsBadge: social.pendingIncoming.count)
                    }
                }
                .padding(.horizontal, 22)
                // tucked a little into the home indicator's space, like the Android bar
                .padding(.bottom, geo.safeAreaInsets.bottom > 0 ? -8 : 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .animation(.spring(response: 0.42, dampingFraction: 0.86), value: player.current == nil)
            }
        }
        .overlay(alignment: .top) {
            ToastView()
        }
        // the opening: the launch screen's mark flying into Home's logo
        .overlay {
            if intro {
                LaunchIntro { intro = false }
            }
        }
        // what the DJ is saying, just above the mini player
        .overlay(alignment: .bottom) {
            DJCaptionView()
                .padding(.bottom, player.current == nil ? 72 : 144)
                .animation(.spring(duration: 0.35), value: DJ.shared.caption == nil)
        }
        // full screen like the Android player; pull it down to close
        .fullScreenCover(isPresented: $playerState.showFullPlayer) {
            PlayerView()
                .presentationBackground(.clear)
        }
        .sheet(isPresented: $showReport) {
            ReportSheet()
        }
        .newPlaylistPrompt(host: "root")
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                BackgroundRefresh.schedule()
            }
            if phase == .active {
                Task { await Social.shared.appBecameActive() }
                // the live lyrics card can only be put up while the app is on screen
                LiveLyrics.shared.appCameForward()
                // downloads pause in the background; pick them back up
                Downloads.shared.resume()
                // your taste for friends' Blends, and saved Blends mixed again once a day
                Task {
                    await Tastes.upload()
                    await BlendStore.refreshSaved()
                    // new episodes of the shows you follow (at most every 3 hours)
                    await Podcasts.shared.refreshFollows()
                }
            }
        }
        .task {
            applyLaunchOptions()
            // an icon shortcut that opened the app from closed
            quickAction(QuickActions.shared.requested)
            await Social.shared.start()
            await Tastes.upload()
            await BlendStore.refreshSaved()
            await Podcasts.shared.refreshFollows()
        }
    }

    // only for the automatic screenshots: `-rpTab search`, `-rpPlaySearch "song"`, `-rpOpenPlayer YES`
    private func applyLaunchOptions() {
        let options = UserDefaults.standard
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
    func body(content: Content) -> some View {
        content
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: Player.shared.current != nil ? 134 : 62)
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
        let bars: CGFloat = Player.shared.current != nil ? 134 : 62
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
    func mochyGlass<S: InsettableShape>(_ shape: S) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.tint(Color.black.opacity(0.2)).interactive(), in: shape)
                .overlay { TiltSheen(shape: shape) }
        } else {
            mochyFrost(shape)
                .overlay { TiltSheen(shape: shape) }
        }
    }

    private func mochyFrost<S: InsettableShape>(_ shape: S) -> some View {
        background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(Color.black.opacity(0.34))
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

/// The floating tab bar: icons only, the tab you're on lit up with a soft pill that slides between them.
struct MochyTabBar: View {
    @Binding var tab: AppTab
    var friendsBadge = 0
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { item in
                let lit = item == tab
                Button {
                    if !lit { Haptics.tap() }
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.8)) { tab = item }
                } label: {
                    ZStack {
                        if lit {
                            Capsule()
                                .fill(Color.white.opacity(0.13))
                                .matchedGeometryEffect(id: "pill", in: pill)
                                .padding(.vertical, 7)
                        }
                        Image(lit ? item.litIcon : item.icon)
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: item.iconSize, height: item.iconSize)
                            .foregroundStyle(Color.white.opacity(lit ? 1 : 0.7))
                            .overlay(alignment: .topTrailing) {
                                if item == .friends && friendsBadge > 0 {
                                    Circle().fill(Color.white).frame(width: 8, height: 8).offset(x: 5, y: -3)
                                }
                            }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Pressable(scale: 0.85))
                .accessibilityLabel(item.title)
            }
        }
        .padding(.horizontal, 7)
        .frame(height: 64)
        .mochyGlass(Capsule())
    }
}

struct MiniPlayer: View {
    private var player: Player { Player.shared }
    /// how far it's been pulled down; far enough closes the song
    @State private var pull: CGFloat = 0

    var body: some View {
        if let song = player.current {
            HStack(spacing: 12) {
                Artwork(url: song.artworkSmall, corner: 14)
                    .frame(width: 48, height: 48)
                    // the music video, small, when one is playing along
                    .overlay {
                        if VideoMode.shared.isOn && VideoMode.shared.look == .playing && !player.isPodcast {
                            VideoSurface()
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                                .font(.system(size: 22, weight: .bold))
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }
                    .frame(width: 36, height: 36)
                }
                .buttonStyle(Pressable(scale: 0.8))
                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 19, weight: .bold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(Pressable(scale: 0.8))
            }
            .foregroundStyle(.white)
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .frame(height: 64)
            .mochyGlass(Capsule())
            .contentShape(Capsule())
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
