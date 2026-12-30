import SwiftUI

// Home in the Simple look: your things in small tiles two to a row, a switch between what's for you, what's new and
// stations, then tall picture cards and plain rows of covers.

struct SimpleHome: View {
    let shelves: [Shelf]
    let loading: Bool
    let problem: String?
    let retry: () -> Void

    enum Kind: String, CaseIterable {
        case forYou = "For you", new = "New", stations = "Stations"
    }

    /// how far the cards sit in from the screen's edges, and the words a little further
    static let side: CGFloat = 16
    static let words: CGFloat = 21

    @State private var kind: Kind = .forYou

    var body: some View {
        // not a lazy one: your picture opens pages, and those can't hang off a lazy stack
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Home")
                    .font(.inter(32, .bold))
                    .tracking(-0.4)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                ProfileDoor(size: 36)
            }
            .padding(.horizontal, Self.words)
            .padding(.bottom, 14)
            SimpleHomeTiles().padding(.horizontal, Self.side)
            if DJ.shared.isOn { DJCard().padding(.horizontal, Self.side).padding(.top, 14) }
            SimpleSwitch(kind: $kind)
                .padding(.horizontal, Self.side)
                .padding(.top, 26)
                .padding(.bottom, 14)
            switch kind {
            case .forYou: SimpleForYou(shelves: shelves, loading: loading, problem: problem, retry: retry)
            case .new: SimpleNew()
            case .stations: SimpleStations()
            }
            Text("Re:Play · built on Mochy Music by realidkroo")
                .font(.inter(.caption2))
                .foregroundStyle(Theme.muted.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.top, 30)
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
        .animation(.easeOut(duration: 0.2), value: kind)
    }
}

/// For you, New and Stations in one outlined pill, the picked one filled
private struct SimpleSwitch: View {
    @Binding var kind: SimpleHome.Kind
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SimpleHome.Kind.allCases, id: \.self) { item in
                let on = item == kind
                Button {
                    Haptics.tick()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) { kind = item }
                } label: {
                    Text(item.rawValue)
                        .font(.inter(13, .semibold))
                        .foregroundStyle(on ? Theme.onInk : Theme.ink.opacity(0.62))
                        .padding(.horizontal, 13)
                        .frame(height: 30)
                        .background {
                            if on { Capsule().fill(Theme.ink).matchedGeometryEffect(id: "pill", in: pill) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Theme.ink.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.12), lineWidth: 1))
    }
}

// MARK: - for you

private struct SimpleForYou: View {
    let shelves: [Shelf]
    let loading: Bool
    let problem: String?
    let retry: () -> Void

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }
    private var forYou: ForYou { ForYou.shared }

    /// the playlists of a row that has a few of them
    private func lists(_ shelf: Shelf) -> [MusicList] {
        shelf.items.compactMap { if case .list(let list) = $0 { return list } else { return nil } }
    }

    var body: some View {
        let mixes = forYou.rows(of: .mix) + forYou.rows(of: .because)
        // somebody new has no mixes yet: YouTube's first row of playlists takes the big cards
        let big = mixes.isEmpty ? shelves.first { lists($0).count >= 3 } : nil
        LazyVStack(alignment: .leading, spacing: 30) {
            if !mixes.isEmpty {
                SimpleRow(title: "Playlists made for you") {
                    ForEach(mixes) { row in
                        NavigationLink {
                            SimpleMixPage(title: name(row), row: row).darkPage()
                        } label: {
                            SimpleTallCard(title: name(row), detail: artists(row.songs), cover: cover(row))
                        }
                        .buttonStyle(Pressable(scale: 0.97))
                    }
                }
            } else if let big {
                SimpleRow(title: big.title) { SimpleTallLists(lists: lists(big)) }
            }
            let stars = WhatsHot.shared.stars.map(\.artist)
            if !stars.isEmpty {
                SimpleRow(title: "Stations for you") {
                    ForEach(stars) { SimpleStationCard(artist: $0, width: SimpleTallCard.width * 0.84) }
                }
            }
            friends
            if !library.recent.isEmpty {
                let recent = Array(library.recent.prefix(15))
                SimpleRow(title: "Recently played") { SimpleSongs(songs: recent) }
            }
            let hot = Array(WhatsHot.shared.picks.prefix(12)).map(\.song)
            if !hot.isEmpty {
                SimpleRow(title: "Hot right now") { SimpleSongs(songs: hot) }
            }
            PodcastHomeShelf()
            ForEach(shelves.filter { $0.id != big?.id }) { shelf in
                SimpleRow(title: shelf.title) { SimpleShelfItems(items: shelf.items) }
            }
            ForEach(forYou.rows(of: .forgotten)) { row in
                SimpleRow(title: row.title) { SimpleSongs(songs: row.songs) }
            }
            state
            VibeBar().padding(.horizontal, SimpleHome.side)
        }
    }

    /// "The Weeknd mix" for one that grew out of a song, its own name otherwise
    private func name(_ row: ForYou.Row) -> String {
        guard let seed = row.seed else { return row.title }
        let artist = ArtistParse.leadArtist(seed.artist)
        return artist.isEmpty ? seed.title : "\(artist) mix"
    }

    /// each card its own picture: the song it grew out of, or the first one in it
    private func cover(_ row: ForYou.Row) -> URL? { row.seed?.artworkLarge ?? row.songs.first?.artworkLarge }

    private func artists(_ songs: [Song]) -> String {
        var names: [String] = []
        for song in songs {
            let name = ArtistParse.leadArtist(song.artist)
            if !name.isEmpty, !names.contains(name) { names.append(name) }
            if names.count == 4 { break }
        }
        return names.isEmpty ? "" : names.joined(separator: ", ") + " and more"
    }

    @ViewBuilder
    private var friends: some View {
        let listening = Social.shared.listeningNow
        if !listening.isEmpty {
            SimpleRow(title: "Friends are playing") {
                ForEach(listening) { friend in
                    if let song = friend.listening {
                        Button { FriendsActions.playAlong(friend) } label: {
                            SimpleCard(title: song.title, detail: friend.profile.name, cover: song.artworkLarge)
                        }
                        .buttonStyle(Pressable())
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var state: some View {
        if loading && shelves.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 10)
        }
        if let problem, shelves.isEmpty {
            VStack(spacing: 10) {
                Text("Home didn't load").font(.inter(.headline)).foregroundStyle(Theme.ink)
                Text(problem).font(.inter(.subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                Button("Try again", action: retry).buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, SimpleHome.side)
        }
    }
}

// MARK: - new

/// what your artists just put out, then YouTube Music's new releases
private struct SimpleNew: View {
    @State private var shelves: [Shelf] = []
    @State private var loading = true

    var body: some View {
        let fresh = WhatsHot.shared.picks.filter { $0.kind == .fresh }.map(\.song)
        LazyVStack(alignment: .leading, spacing: 30) {
            if !fresh.isEmpty {
                SimpleRow(title: "New from your artists") { SimpleSongs(songs: fresh) }
            }
            ForEach(Array(shelves.enumerated()), id: \.element.id) { index, shelf in
                let lists = shelf.items.compactMap { (item: ShelfItem) -> MusicList? in
                    if case .list(let list) = item { return list }
                    return nil
                }
                SimpleRow(title: shelf.title) {
                    if index == 0 && lists.count >= 3 {
                        SimpleTallLists(lists: lists)
                    } else {
                        SimpleShelfItems(items: shelf.items)
                    }
                }
            }
            if loading {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
            } else if fresh.isEmpty && shelves.isEmpty {
                SimpleHomeNote(text: "Nothing new right now. Try again in a bit.")
            }
        }
        .task {
            guard shelves.isEmpty else { return }
            shelves = (try? await YouTube.shared.browse(.newReleases))?.shelves ?? []
            loading = false
        }
    }
}

// MARK: - stations

/// the DJ, a station for each artist you play or follow, and one for each of your songs
private struct SimpleStations: View {
    private var player: Player { Player.shared }

    private var artists: [ArtistRef] {
        var seen = Set<String>()
        return (WhatsHot.shared.stars.map(\.artist) + FollowedArtists.shared.artists).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        let artists = self.artists
        let songs = Array(Library.shared.recent.prefix(15))
        VStack(alignment: .leading, spacing: 30) {
            if !DJ.shared.isOn { SimpleDJRow().padding(.horizontal, SimpleHome.side) }
            if !artists.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SimpleRowTitle(title: "Artist stations")
                    GeometryReader { geo in
                        let width = (geo.size.width - SimpleHome.side * 2 - 12) / 2
                        LazyVGrid(columns: [GridItem(.fixed(width), spacing: 12), GridItem(.fixed(width))], spacing: 12) {
                            ForEach(artists.prefix(12)) { SimpleStationCard(artist: $0, width: width) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    // two to a row, as tall as they're wide
                    .aspectRatio(CGSize(width: 2, height: Double((min(artists.count, 12) + 1) / 2)), contentMode: .fit)
                }
            }
            if !songs.isEmpty {
                SimpleRow(title: "From a song", note: "Plays it, then keeps going with songs like it") {
                    ForEach(songs) { song in
                        Button { player.play(song) } label: {
                            SimpleCard(title: song.title, detail: "Station", cover: song.artworkLarge)
                        }
                        .buttonStyle(Pressable())
                        .contextMenu { SongMenuItems(song: song) }
                    }
                }
            }
            if artists.isEmpty && songs.isEmpty {
                SimpleHomeNote(text: "Play a few songs and your stations show up here.")
            }
        }
    }
}

/// a square card that plays an artist's radio
private struct SimpleStationCard: View {
    let artist: ArtistRef
    let width: CGFloat
    @State private var starting = false

    var body: some View {
        Button {
            guard !starting else { return }
            Haptics.tap()
            starting = true
            Task {
                await play()
                starting = false
            }
        } label: {
            SimpleTallCard(title: artist.name, detail: "Station", cover: artist.artworkURL, size: width, ratio: 1)
                .overlay {
                    if starting { ProgressView().tint(.white).controlSize(.large) }
                }
        }
        .buttonStyle(Pressable(scale: 0.97))
        .accessibilityLabel("\(artist.name) station")
        .contextMenu {
            Button { ArtistPresenter.show(named: artist.name) } label: { Label("Go to artist", systemImage: "music.mic") }
        }
    }

    private func play() async {
        guard let page = try? await YouTube.shared.artist(artist.id) else {
            Toaster.shared.show("Couldn't start \(artist.name)'s station", icon: "exclamationmark.triangle")
            return
        }
        if let id = page.radioId, let songs = try? await YouTube.shared.mix(id), !songs.isEmpty {
            Player.shared.playAll(songs)
        } else if let first = page.topSongs.first {
            Player.shared.play(first)
        } else {
            Toaster.shared.show("Couldn't start \(artist.name)'s station", icon: "exclamationmark.triangle")
        }
    }
}

private struct SimpleHomeNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.inter(14, .medium))
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 40)
            .padding(.vertical, 40)
    }
}

// MARK: - rows and cards

private struct SimpleRowTitle: View {
    let title: String
    var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.inter(20, .semibold)).tracking(-0.2).foregroundStyle(Theme.ink)
            if let note {
                Text(note).font(.inter(12, .medium)).foregroundStyle(Theme.muted)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, SimpleHome.words)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// a title and a row of covers you swipe sideways
struct SimpleRow<Cards: View>: View {
    let title: String
    var note: String?
    @ViewBuilder var cards: Cards

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            SimpleRowTitle(title: title, note: note)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) { cards }
                    .padding(.horizontal, SimpleHome.side)
            }
        }
    }
}

struct SimpleCard: View {
    let title: String
    let detail: String
    let cover: URL?

    static let size: CGFloat = 146

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Artwork(url: cover, corner: 10)
                .frame(width: Self.size, height: Self.size)
                .padding(.bottom, 6)
            Text(title).font(.inter(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            Text(detail).font(.inter(12, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .frame(width: Self.size, alignment: .leading)
    }
}

/// a picture card with its name on it, over a shade of the picture's own colour
struct SimpleTallCard: View {
    let title: String
    let detail: String
    let cover: URL?
    var size: CGFloat = SimpleTallCard.width
    /// wide over tall; 1 is a square one
    var ratio: CGFloat = 0.75

    static var width: CGFloat { min(UIScreen.main.bounds.width * 0.53, 240) }

    @State private var tint: Color?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let foot = Color(uiColor: UIColor(tint ?? Color(white: 0.4)).calm { s, _ in (min(s, 0.7), 0.24) })
        Artwork(url: cover, corner: 0)
            .frame(width: size, height: size / ratio)
            .overlay {
                LinearGradient(stops: [.init(color: foot.opacity(0), location: 0.42), .init(color: foot.opacity(0.65), location: 0.72),
                                       .init(color: foot.opacity(0.95), location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.inter(ratio < 0.9 ? 22 : 18, .semibold))
                        .tracking(-0.2)
                        .lineLimit(2)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.inter(11.5, .medium))
                            .foregroundStyle(Color.white.opacity(0.72))
                            .lineLimit(3)
                    }
                }
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .padding(11)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .contentShape(shape)
            .task(id: cover) {
                let found = await CoverTint.of(cover)
                guard !Task.isCancelled else { return }
                tint = found
            }
    }
}

private struct SimpleTallLists: View {
    let lists: [MusicList]

    var body: some View {
        ForEach(lists) { list in
            NavigationLink(value: list) {
                SimpleTallCard(title: list.title, detail: list.subtitle, cover: Song.sized(list.artwork, 720))
            }
            .buttonStyle(Pressable(scale: 0.97))
        }
    }
}

private struct SimpleSongs: View {
    let songs: [Song]

    var body: some View {
        ForEach(songs) { song in
            Button { Player.shared.playOne(song, from: songs) } label: {
                SimpleCard(title: song.title, detail: song.artist, cover: song.artworkLarge)
            }
            .buttonStyle(Pressable())
            .contextMenu { SongMenuItems(song: song) }
        }
    }
}

private struct SimpleShelfItems: View {
    let items: [ShelfItem]

    var body: some View {
        ForEach(items) { item in
            switch item {
            case .song(let song):
                Button { Player.shared.play(song) } label: {
                    SimpleCard(title: song.title, detail: song.artist, cover: song.artworkLarge)
                }
                .buttonStyle(Pressable())
                .contextMenu { SongMenuItems(song: song) }
            case .list(let list):
                NavigationLink(value: list) {
                    SimpleCard(title: list.title, detail: list.subtitle, cover: list.artworkURL)
                }
                .buttonStyle(Pressable())
            }
        }
    }
}

/// up to eight of your things: the liked songs, your playlists, then what you played last
private struct SimpleHomeTiles: View {
    private var library: Library { Library.shared }
    private var player: Player { Player.shared }

    var body: some View {
        let playlists = Array(library.playlists.prefix(3))
        let taken = playlists.count + (library.liked.isEmpty ? 0 : 1)
        let recent = Array(library.recent.prefix(max(8 - taken, 0)))
        let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
        LazyVGrid(columns: columns, spacing: 6) {
            if !library.liked.isEmpty {
                NavigationLink {
                    SongsListView(title: "Liked", source: .liked).darkPage()
                } label: {
                    tile("Liked songs") { LikedCoverArt() }
                }
            }
            ForEach(playlists) { playlist in
                NavigationLink {
                    PlaylistView(id: playlist.id).darkPage()
                } label: {
                    tile(playlist.name) { PlaylistMosaic(playlist: playlist, corner: 0) }
                }
            }
            ForEach(recent) { song in
                Button {
                    Haptics.tap()
                    player.playOne(song, from: library.recent)
                } label: {
                    tile(song.title, on: player.current?.id == song.id) { Artwork(url: song.artworkSmall, corner: 0) }
                }
                .contextMenu { SongMenuItems(song: song) }
            }
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    private func tile<Cover: View>(_ name: String, on: Bool = false, @ViewBuilder cover: () -> Cover) -> some View {
        HStack(spacing: 10) {
            cover()
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(name)
                .font(.inter(12.5, .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if on { EqualizerBars(color: Theme.ink, animating: player.isPlaying) }
        }
        .padding(.trailing, 8)
        .frame(height: 54)
        .background(Theme.surfaceStrong)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// the DJ in one line: the big Home starts it from the cover at the top
private struct SimpleDJRow: View {
    private var dj: DJ { DJ.shared }

    var body: some View {
        Button {
            Task {
                if let problem = await dj.start() {
                    Toaster.shared.show(problem, icon: "headphones")
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "headphones").font(.system(size: 17, weight: .semibold)).frame(width: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Start your DJ").font(.inter(14, .semibold))
                    Text("A set from what you listen to").font(.inter(12, .medium)).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                if dj.starting { ProgressView() } else { Image(systemName: "play.fill").font(.system(size: 14, weight: .bold)) }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(height: 58)
            .background(Theme.surfaceStrong, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressable(scale: 0.98))
        .disabled(dj.starting)
    }
}
