import SwiftUI

struct HomeView: View {
    @Binding var tab: AppTab
    @State private var shelves: [Shelf] = []
    @State private var loading = false
    @State private var problem: String?
    @State private var scroll = HomeScroll()
    /// how many times Home was pulled down to refresh
    @State private var turn = 0

    private var library: Library { Library.shared }
    private var social: Social { Social.shared }
    private var player: Player { Player.shared }
    private var forYou: ForYou { ForYou.shared }

    var body: some View {
        NavigationStack {
            Group {
                if AppStyle.shared.isSimple(.home) { simplePage } else { bigPage }
            }
            .barRoom(20)
            .paper(.home)
            // drawn light while the app is (Settings -> Customisation), the cover at the top staying dark
            .lightPage()
            .task {
                if shelves.isEmpty { await load() }
            }
            // every time you come back to Home: made again if your listening has moved on
            .onAppear {
                Task { await ForYou.shared.refresh() }
                Task { await WhatsHot.shared.refresh() }
            }
            .musicDestinations()
            // the mood chips under the greeting open the same mood pages Search does
            .navigationDestination(for: BrowseTarget.self) { BrowseShelvesView(target: $0).darkPage() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    /// YouTube's rows, only the ones near your music
    private var near: [Shelf] { Taste.shared.near(shelves) }

    /// the big pictures at the top: yours first, YouTube's while there's nothing of yours to go by
    private var heroShelves: [Shelf] {
        var out: [Shelf] = []
        let hot = WhatsHot.shared
        if hot.personal, !hot.picks.isEmpty { out.append(Shelf(title: "What's hot", items: hot.picks.map { .song($0.song) })) }
        for row in forYou.rows where row.kind == .mix || row.kind == .because {
            out.append(Shelf(title: row.reason.map { "\($0) \(row.title)" } ?? row.title, items: row.songs.map { .song($0) }))
        }
        return out + near
    }

    /// Home in the Simple look
    private var simplePage: some View {
        ScrollView {
            SimpleHome(shelves: near, loading: loading, problem: problem, retry: { Task { await load() } })
        }
        .scrollIndicators(.hidden)
        // the phone's own spinner here, held until it's done; in a task of its own so a redraw can't cancel it
        .refreshable { await Task { await refreshAll() }.value }
    }

    /// Home as Re:Play draws it: the big cover, then the cards and rows
    private var bigPage: some View {
        ScrollView {
            HomeHero(tab: $tab, shelves: heroShelves, turn: turn)
                // pulled down, the cover stretches with your finger instead of leaving a gap
                .visualEffect { content, proxy in
                    let pull = max(proxy.frame(in: .named("homeScroll")).minY, 0)
                    return content.scaleEffect(1 + pull / max(proxy.size.height, 1), anchor: .bottom)
                }
                // how far it has scrolled away, for the top bar (rounded, so it isn't told every pixel)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    let frame = proxy.frame(in: .named("homeScroll"))
                    let gone = min(max(-frame.minY / max(frame.height, 1), 0), 1)
                    return (gone * 50).rounded() / 50
                } action: { gone in
                    scroll.progress = gone
                }
                .onGeometryChange(for: CGFloat.self) { proxy in
                    (max(proxy.frame(in: .named("homeScroll")).minY, 0) / 2).rounded() * 2
                } action: { pull in
                    scroll.pull = pull
                }
                // the rows tuck a little under the hero's black, like the Android app
                .padding(.bottom, -7)
            VStack(alignment: .leading, spacing: 30) {
                HomeReplayTop()
                VibeBar().padding(.horizontal, Theme.inset - 12)
                if DJ.shared.isOn {
                    DJCard().padding(.horizontal, Theme.inset - 16)
                }
                if !social.listeningNow.isEmpty {
                    friendsPlaying
                }
                HomeArtistsRow()
                if !library.recent.isEmpty {
                    songShelf(title: "Recently Played", songs: Array(library.recent.prefix(15)))
                }
                ForEach(forYou.rows(of: .mix)) { row in
                    ForYouShelf(row: row)
                }
                PodcastHomeShelf()
                // "Because you played …" rows dealt out between YouTube's own, like Spotify mixes them in
                let because: [ForYou.Row] = forYou.grown
                let near: [Shelf] = self.near
                ForEach(Array(near.enumerated()), id: \.element.id) { index, shelf in
                    if index % 2 == 0, let row = because[safe: index / 2] {
                        ForYouShelf(row: row)
                    }
                    shelfView(shelf)
                    if index == 2 {
                        ForEach(forYou.rows(of: .forgotten)) { row in
                            ForYouShelf(row: row)
                        }
                    }
                }
                // the rows there weren't enough of YouTube's to deal out between (offline, or still loading)
                let leftover: [ForYou.Row] = Array(because.dropFirst((near.count + 1) / 2))
                    + (near.count >= 3 ? [] : forYou.rows(of: .forgotten))
                ForEach(leftover) { row in
                    ForYouShelf(row: row)
                }
                if loading && shelves.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                }
                if let problem, shelves.isEmpty {
                    VStack(spacing: 10) {
                        Text("Home didn't load").font(.inter(.headline))
                        Text(problem).font(.inter(.subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        Button("Try again") { Task { await load() } }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(20)
                    .card()
                    .padding(.horizontal, Theme.inset - 16)
                }
                Text("Re:Play · built on Mochy Music by realidkroo")
                    .font(.inter(.caption2))
                    .foregroundStyle(Theme.muted.opacity(0.6))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            .padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded() } action: { width in
                let screen = UIScreen.main.bounds.width
                AppLog.note("home: rows \(Int(width)) wide on a \(Int(screen)) screen\(width > screen + 1 ? ", TOO WIDE" : "")")
            }
            // never wider than the screen: one row that is would push the whole page out over both edges
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .coordinateSpace(name: "homeScroll")
        .ignoresSafeArea(edges: .top)
        // the mark and your picture stay put over the page while it scrolls, the mark turning into "Home"
        .overlay(alignment: .top) {
            HomeTopBar(tab: $tab, scroll: scroll)
                .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .top) {
            HomeRefreshMark(scroll: scroll)
                .ignoresSafeArea(edges: .top)
        }
        .refreshable {
            // in a task of its own, and not waited for: iOS cancels this one as soon as the page redraws, and while
            // it's waited for the page stays pulled down, with the cover stretched past the screen. The ring over
            // the cover shows how it's going instead.
            Task { await refreshAll() }
        }
    }

    /// Pulled down: YouTube's rows, What's hot and your own rows all made again, with other songs in them.
    private func refreshAll() async {
        guard !scroll.refreshing else { return }
        Haptics.thud()
        withAnimation(.easeOut(duration: 0.2)) { scroll.refreshing = true }
        let started = Date()
        async let rows: Void = load()
        async let hot: Void = WhatsHot.shared.refresh(force: true)
        async let mine: Void = ForYou.shared.refresh(force: true)
        _ = await (rows, hot, mine)
        // long enough to see it happened, even on fast Wi-Fi
        let left = 0.8 - Date().timeIntervalSince(started)
        if left > 0 { try? await Task.sleep(for: .seconds(left)) }
        let worked = problem == nil
        withAnimation(.easeInOut(duration: 0.4)) {
            if worked { turn += 1 }
            scroll.refreshing = false
            scroll.done = worked
        }
        guard worked else {
            Toaster.shared.show("Couldn't refresh", detail: problem, icon: "wifi.exclamationmark")
            return
        }
        Haptics.success()
        Task {
            try? await Task.sleep(for: .seconds(1))
            withAnimation(.easeOut(duration: 0.3)) { scroll.done = false }
        }
    }

    private func load() async {
        loading = true
        problem = nil
        do {
            let fresh = try await YouTube.shared.home()
            withAnimation(.easeOut(duration: 0.3)) { shelves = fresh }
        } catch {
            problem = error.localizedDescription
        }
        loading = false
    }

    private var friendsPlaying: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: "Friends are playing")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(social.listeningNow) { friend in
                        if let song = friend.listening {
                            Button {
                                FriendsActions.playAlong(friend)
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Artwork(url: song.artworkLarge, corner: 16)
                                        .frame(width: 140, height: 140)
                                        .overlay(alignment: .bottomLeading) {
                                            HStack(spacing: 6) {
                                                Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 26)
                                                EqualizerBars(color: .white)
                                            }
                                            .padding(6)
                                            .glassPanel(Capsule())
                                            .padding(8)
                                        }
                                    Text(song.title).font(.inter(.subheadline, .semibold)).lineLimit(1)
                                    Text(friend.profile.name).font(.inter(.caption)).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                                .frame(width: 140)
                            }
                            .buttonStyle(Pressable())
                        }
                    }
                }
                .padding(.horizontal, Theme.inset)
            }
        }
    }

    private func songShelf(title: String, songs: [Song]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: HomeCard.spacing) {
                    ForEach(songs) { song in
                        SongCard(song: song) { player.playOne(song, from: songs) }
                    }
                }
                .padding(.horizontal, Theme.inset)
            }
        }
    }

    private func shelfView(_ shelf: Shelf) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: shelf.title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: HomeCard.spacing) {
                    ForEach(shelf.items) { item in
                        switch item {
                        case .song(let song):
                            SongCard(song: song) { player.play(song) }
                        case .list(let list):
                            NavigationLink(value: list) {
                                ListCard(list: list)
                            }
                            .buttonStyle(Pressable())
                        }
                    }
                }
                .padding(.horizontal, Theme.inset)
            }
        }
    }
}

/// One made-for-you row. "Because you played" ones say so over the title, with the song's tiny cover,
/// like Android's hero label; tapping a song in one of those plays the row from there.
struct ForYouShelf: View {
    let row: ForYou.Row

    private var player: Player { Player.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let reason = row.reason, let seed = row.seed {
                VStack(alignment: .leading, spacing: 5) {
                    Text(reason.uppercased())
                        .font(.inter(11, .semibold))
                        .tracking(0.4)
                        .foregroundStyle(Theme.muted)
                    HStack(spacing: 8) {
                        Artwork(url: seed.artworkSmall, corner: 5)
                            .frame(width: 22, height: 22)
                        Text(row.title)
                            .font(.inter(16, .bold))
                            .tracking(-0.96)
                            .foregroundStyle(Theme.label)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, Theme.inset)
                .padding(.bottom, 2)
                .accessibilityElement(children: .combine)
            } else {
                HomeSectionHeader(title: row.title)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: HomeCard.spacing) {
                    ForEach(row.songs) { song in
                        SongCard(song: song) {
                            // a row made around one song goes together, the others are a bit of everything
                            if row.seed == nil { player.playOne(song, from: row.songs) } else { player.play(song, in: row.songs) }
                        }
                    }
                }
                .padding(.horizontal, Theme.inset)
            }
        }
    }
}

struct SongCard: View {
    let song: Song
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                Artwork(url: song.artworkLarge, corner: HomeCard.corner)
                    .frame(width: HomeCard.size, height: HomeCard.size)
                    .padding(.bottom, 9)
                Text(song.title).font(.inter(14, .semibold)).tracking(-0.42).lineLimit(1)
                Text(song.artist).font(.inter(12, .medium)).tracking(-0.24).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .frame(width: HomeCard.size, alignment: .leading)
            .foregroundStyle(Theme.ink)
        }
        .buttonStyle(Pressable())
        .contextMenu { SongMenuItems(song: song) }
    }
}

struct ListCard: View {
    let list: MusicList
    /// a dressed-up page's own colours
    @Environment(\.albumInk) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Artwork(url: list.artworkURL, corner: HomeCard.corner)
                .frame(width: HomeCard.size, height: HomeCard.size)
                .padding(.bottom, 9)
            Text(list.title).font(.inter(14, .semibold)).tracking(-0.42).lineLimit(1)
            Text(list.subtitle).font(.inter(12, .medium)).tracking(-0.24).foregroundStyle(ink.primary.map { ink.secondary ?? $0.opacity(0.6) } ?? Theme.muted).lineLimit(1)
        }
        .frame(width: HomeCard.size, alignment: .leading)
        .foregroundStyle(ink.primary ?? Theme.ink)
    }
}

/// Home's cover cards, sized like the Android app's
enum HomeCard {
    static let size: CGFloat = 137
    static let corner: CGFloat = 22
    static let spacing: CGFloat = 15
}

/// "Recently Played": a row's title
struct HomeSectionHeader: View {
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.inter(20, .bold))
                .tracking(-0.7)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.inset)
        .padding(.bottom, 2)
    }
}
