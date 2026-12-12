import Combine
import CoreSpotlight
import SwiftUI

enum AppTab: String, Hashable {
    case home, search, friends, library
}

struct RootView: View {
    @State private var tab: AppTab = .home
    @State private var showReport = false
    // TEMP: screenshot check of the wallpaper looks; comes out next commit
    @State private var wallpaperCheck: Song?
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("rp.shakeToReport") private var shakeToReport = true

    private var player: Player { Player.shared }
    private var social: Social { Social.shared }

    var body: some View {
        @Bindable var playerState = Player.shared
        TabView(selection: $tab) {
            HomeView(tab: $tab)
                .miniPlayerSpace()
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(AppTab.home)
            SearchView()
                .miniPlayerSpace()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(AppTab.search)
            FriendsView()
                .miniPlayerSpace()
                .tabItem { Label("Friends", systemImage: "person.2.fill") }
                .tag(AppTab.friends)
                .badge(social.pendingIncoming.count)
            LibraryView()
                .miniPlayerSpace()
                .tabItem { Label("Library", systemImage: "square.stack.fill") }
                .tag(AppTab.library)
        }
        .tint(Theme.accent)
        .overlay(alignment: .bottom) {
            if player.current != nil {
                MiniPlayer()
                    .padding(.horizontal, 10)
                    .padding(.bottom, 56)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) {
            ToastView()
        }
        // what the DJ is saying, just above the mini player
        .overlay(alignment: .bottom) {
            DJCaptionView()
                .padding(.bottom, 132)
                .animation(.spring(duration: 0.35), value: DJ.shared.caption == nil)
        }
        .sheet(isPresented: $playerState.showFullPlayer) {
            PlayerView()
        }
        .fullScreenCover(item: $wallpaperCheck) { WallpaperCheckGrid(song: $0) }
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
        #if DEBUG
        // TEMP: the lyrics shot leaves a note so the next shot shows the wallpaper looks
        if ProcessInfo.processInfo.arguments.contains("-rpLyrics") {
            options.set(true, forKey: "rpCheckWallpaper")
        } else if options.bool(forKey: "rpCheckWallpaper") {
            options.removeObject(forKey: "rpCheckWallpaper")
            Task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                var song = Player.shared.current
                if song == nil { song = try? await YouTube.shared.search("blinding lights").first }
                wallpaperCheck = song
            }
        }
        #endif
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

/// Leaves room at the bottom of every tab so the mini player never hides the last row.
private struct MiniPlayerSpace: ViewModifier {
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if Player.shared.current != nil {
                Color.clear.frame(height: 66).allowsHitTesting(false)
            }
        }
    }
}

extension View {
    func miniPlayerSpace() -> some View { modifier(MiniPlayerSpace()) }
}

struct MiniPlayer: View {
    private var player: Player { Player.shared }

    var body: some View {
        if let song = player.current {
            HStack(spacing: 12) {
                Artwork(url: song.artworkSmall, corner: 10)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(song.artist).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Button {
                    player.toggle()
                } label: {
                    ZStack {
                        if player.isLoading {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title3)
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }
                    .frame(width: 40, height: 40)
                }
                .buttonStyle(Pressable(scale: 0.85))
                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill").font(.body).frame(width: 36, height: 40)
                }
                .buttonStyle(Pressable(scale: 0.85))
            }
            .foregroundStyle(.white)
            .padding(.leading, 8)
            .padding(.trailing, 6)
            .padding(.vertical, 8)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.25))
                }
            }
            .overlay(alignment: .bottom) {
                GeometryReader { geo in
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: geo.size.width * player.progress, height: 2)
                }
                .frame(height: 2)
                .padding(.horizontal, 16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
            .contentShape(Rectangle())
            .onTapGesture { player.showFullPlayer = true }
            .gesture(
                DragGesture(minimumDistance: 24).onEnded { drag in
                    if drag.translation.width < -60 {
                        player.next()
                    } else if drag.translation.width > 60 {
                        player.previous()
                    } else if drag.translation.height < -30 {
                        player.showFullPlayer = true
                    }
                }
            )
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
                        Text(emoji).font(.title2)
                    } else if let icon = toast.icon {
                        Image(systemName: icon).font(.headline).foregroundStyle(Theme.accent)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(toast.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                        if let detail = toast.detail {
                            Text(detail).font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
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
