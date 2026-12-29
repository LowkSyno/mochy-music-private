import SwiftUI
import UIKit

// The Library tab drawn like Android Re:Play's: big title, a "Search your library" field, the
// All / Downloaded / History pills, then the half width cards (Songs, Playlists, Albums,
// Artists) and the wide ones (Recently played, Liked, Podcasts), each with real covers tucked
// into its corner.

/// Android's library colours, so the cards match it exactly, each with its light one (white cards, the picked pill in ink)
enum LibraryLook {
    private static func rgb(_ r: Int, _ g: Int, _ b: Int) -> UIColor {
        UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    static let tile = Color.look(rgb(0x12, 0x12, 0x14), .white)
    static let tileHigh = Color.look(rgb(0x1C, 0x1C, 0x1F), rgb(0xED, 0xED, 0xF1))
    static let secondary = Color.look(rgb(0x9A, 0x9A, 0xA0), LightUi.muted)
    static let placeholder = Color.look(rgb(0x77, 0x77, 0x7D), rgb(0x9A, 0x9A, 0xA2))
    static let field = Color.look(rgb(0x14, 0x14, 0x16), .white)
    static let fieldFocused = Color.look(rgb(0x1E, 0x1E, 0x21), .white)
    static let chipTrack = Color.look(rgb(0x16, 0x16, 0x18), .white)
    static let chip = Color.look(rgb(0x23, 0x23, 0x26), .white)
    static let chipSelected = Color.look(rgb(0x3D, 0x3D, 0x41), LightUi.ink)
    static let pill = Color.look(rgb(0x2E, 0x2E, 0x31), .white)
    static let padding: CGFloat = 24
}

/// An album the library has songs from. YouTube doesn't hand us album ids for every song, so
/// these are grouped by the album name the songs carry.
struct LibraryAlbum: Identifiable, Hashable {
    var name: String
    var artist: String
    var songs: [Song]

    var id: String { name.lowercased() + "\u{1F}" + artist.lowercased() }
    var cover: URL? { songs.first?.artworkSmall }
}

/// What the library holds, worked out from the liked songs, playlists and downloads.
@MainActor
enum LibraryContent {
    /// every song you keep (liked, in a playlist or downloaded), each once
    static var songs: [Song] {
        let library = Library.shared
        var seen = Set<String>()
        var out: [Song] = []
        for song in library.liked + library.playlists.flatMap(\.songs) + Downloads.shared.songs
        where seen.insert(song.id).inserted {
            out.append(song)
        }
        return out
    }

    /// the songs grouped by album, in the order the songs first show up
    static func albums(in songs: [Song]) -> [LibraryAlbum] {
        var order: [String] = []
        var groups: [String: LibraryAlbum] = [:]
        for song in songs {
            guard let name = song.album?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { continue }
            let key = name.lowercased()
            if groups[key] == nil {
                order.append(key)
                groups[key] = LibraryAlbum(name: name, artist: song.artist, songs: [])
            }
            groups[key]?.songs.append(song)
        }
        return order.compactMap { groups[$0] }
    }
}

enum LibraryTab: String, CaseIterable, Identifiable {
    case all = "All"
    case downloaded = "Downloaded"
    case history = "History"
    case imported = "Imported"

    var id: String { rawValue }
}

struct LibraryView: View {
    @State private var tab: LibraryTab = .all
    @State private var query = ""
    @FocusState private var fieldFocused: Bool

    private var library: Library { Library.shared }
    private var downloads: Downloads { Downloads.shared }
    private var player: Player { Player.shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    MochyPageHeader(title: "Library", calm: AppStyle.shared.isSimple(.library))
                    searchField
                        .padding(.top, 14)
                    LibraryTabChips(selected: $tab)
                        .padding(.top, 20)
                        .padding(.bottom, 14)
                    if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                        searchResults
                    } else {
                        switch tab {
                        case .all: allTab
                        case .downloaded: downloadedTab
                        case .history: historyTab
                        case .imported: ImportedTab()
                        }
                    }
                }
                .padding(.horizontal, LibraryLook.padding)
                .padding(.top, 8)
            }
            .scrollDismissesKeyboard(.immediately)
            .barRoom(24)
            .paper(.library)
            // drawn light while the app is (Settings -> Customisation); the pages its cards open stay dark
            .lightPage()
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Library")
            .musicDestinations()
        }
    }

    // MARK: the field

    private var searchField: some View {
        HStack(spacing: 10) {
            TextField("", text: $query, prompt: Text(placeholder).foregroundStyle(LibraryLook.placeholder))
                .font(.inter(15, .medium))
                .tracking(-0.3)
                .foregroundStyle(Theme.ink)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($fieldFocused)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .glassFill(Capsule(), fallback: fieldFocused ? LibraryLook.fieldFocused : LibraryLook.field, lift: fieldFocused ? 0.1 : 0.05)
        .animation(.easeOut(duration: 0.2), value: fieldFocused)
        .contentShape(Capsule())
        .onTapGesture { fieldFocused = true }
    }

    private var placeholder: String {
        switch tab {
        case .all: "Search your library"
        case .downloaded: "Search your downloads"
        case .history: "Search your history"
        case .imported: "Search your imports"
        }
    }

    // MARK: All

    private var isEmpty: Bool {
        library.liked.isEmpty && library.playlists.isEmpty && library.recent.isEmpty
            && downloads.songs.isEmpty && FollowedArtists.shared.artists.isEmpty
    }

    @ViewBuilder
    private var allTab: some View {
        if isEmpty {
            VStack(spacing: 18) {
                LibraryEmptyState(text: "Nothing here yet. Like a song or make a playlist to fill your library.")
                LibraryManagePill(text: "Make a playlist") {
                    Prompts.shared.askNewPlaylist(with: [], from: "root")
                }
            }
            podcastsCard.padding(.top, 10)
        } else if AppStyle.shared.isSimple(.library) {
            SimpleLibraryList()
        } else {
            let songs = LibraryContent.songs
            let albums = LibraryContent.albums(in: songs)
            let artists = FollowedArtists.shared.artists
            LibraryHero(songs: songs, artists: Set(songs.map(\.artist)).count, albums: albums.count)
                .padding(.bottom, 14)
            LibraryShelves()
            VStack(spacing: 10) {
                LibraryCardGrid {
                    NavigationLink {
                        SongsListView(title: "Songs", source: .all).darkPage()
                    } label: {
                        LibraryCategoryCard(title: "Songs", count: songs.count, covers: songs.prefix(4).compactMap(\.artworkSmall))
                    }
                    NavigationLink {
                        LibraryPlaylistsView().darkPage()
                    } label: {
                        LibraryCategoryCard(title: "Playlists", count: library.playlists.count,
                                            covers: library.playlists.prefix(2).flatMap(\.covers))
                    }
                    NavigationLink {
                        LibraryAlbumsView().darkPage()
                    } label: {
                        LibraryCategoryCard(title: "Albums", count: albums.count, covers: albums.prefix(4).compactMap(\.cover))
                    }
                    NavigationLink {
                        FollowedArtistsView().darkPage()
                    } label: {
                        LibraryCategoryCard(title: "Artists", count: artists.count,
                                            covers: artists.prefix(4).compactMap(\.artworkURL), round: true)
                    }
                }
                NavigationLink {
                    SongsListView(title: "Recently played", source: .recent).darkPage()
                } label: {
                    LibraryWideCard(title: "Recently played", count: library.recent.count,
                                    covers: library.recent.prefix(4).compactMap(\.artworkSmall))
                }
                if !library.liked.isEmpty {
                    NavigationLink {
                        SongsListView(title: "Liked", source: .liked).darkPage()
                    } label: {
                        LibraryWideCard(title: "Liked", count: library.liked.count,
                                        covers: library.liked.prefix(4).compactMap(\.artworkSmall), likedArt: true)
                    }
                }
                podcastsCard
                if !AlbumExtras.shared.looks.isEmpty {
                    NavigationLink {
                        MyPagesView().darkPage()
                    } label: {
                        LibraryWideCard(title: "My pages", count: AlbumExtras.shared.looks.count,
                                        covers: AlbumExtras.shared.dressedPages().prefix(4).compactMap { Song.sized($0.cover, 200) })
                    }
                }
                NavigationLink {
                    MyFilesView().darkPage()
                } label: {
                    LibraryWideCard(title: "My files", count: MyFiles.shared.songs.isEmpty ? nil : MyFiles.shared.songs.count,
                                    covers: MyFiles.shared.songs.prefix(4).compactMap(\.artworkSmall))
                }
            }
            .buttonStyle(Pressable(scale: 0.97))
        }
        LibraryFriendsShelf()
    }

    // Android only shows this once you follow a show; here it's also the way into podcasts, so
    // it stays, just without a count
    private var podcastsCard: some View {
        let podcasts = Podcasts.shared
        let fresh = podcasts.newEpisodes.filter { podcasts.isNew($0) && podcasts.progress[$0.id] == nil }.count
        return NavigationLink {
            PodcastsView().darkPage()
        } label: {
            LibraryWideCard(title: fresh > 0 ? "Podcasts • \(fresh) new" : "Podcasts",
                            count: podcasts.follows.isEmpty ? nil : podcasts.follows.count,
                            covers: podcasts.follows.prefix(4).compactMap(\.artworkURL))
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    // MARK: Downloaded

    @ViewBuilder
    private var downloadedTab: some View {
        NavigationLink {
            DownloadsView().darkPage()
        } label: {
            LibraryWideCard(title: downloads.savingCount > 0 ? "Saving \(downloads.savingCount)" : "Manage downloads",
                            count: downloads.songs.count,
                            covers: downloads.songs.prefix(4).compactMap(\.artworkSmall))
        }
        .buttonStyle(Pressable(scale: 0.97))
        .padding(.bottom, 14)
        if downloads.songs.isEmpty {
            LibraryEmptyState(text: "Songs you download play without internet. Find them here.")
        } else {
            songList(downloads.songs)
        }
    }

    // MARK: History

    @ViewBuilder
    private var historyTab: some View {
        if library.recent.isEmpty {
            LibraryEmptyState(text: "Songs you play show up here.")
        } else {
            songList(library.recent)
            LibraryManagePill(text: "Clear history") { library.clearRecent() }
                .padding(.top, 18)
        }
    }

    // MARK: search

    @ViewBuilder
    private var searchResults: some View {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        let songs = searchPool.filter {
            $0.title.lowercased().contains(needle) || $0.artist.lowercased().contains(needle)
                || ($0.album?.lowercased().contains(needle) ?? false)
        }
        let playlists = tab == .all ? library.playlists.filter { $0.name.lowercased().contains(needle) } : []
        if songs.isEmpty && playlists.isEmpty {
            LibraryEmptyState(text: "Nothing in your library matches that.")
        } else {
            if !playlists.isEmpty {
                VStack(spacing: 10) {
                    ForEach(playlists) { playlist in
                        NavigationLink {
                            PlaylistView(id: playlist.id).darkPage()
                        } label: {
                            LibraryWideCard(title: playlist.name, count: playlist.songs.count, covers: playlist.covers)
                        }
                    }
                }
                .buttonStyle(Pressable(scale: 0.97))
                .padding(.bottom, 14)
            }
            songList(songs)
        }
    }

    /// the songs the field looks through: the open tab's
    private var searchPool: [Song] {
        switch tab {
        case .all: LibraryContent.songs
        case .downloaded: downloads.songs
        case .history: library.recent
        case .imported: LibraryContent.importedSongs()
        }
    }

    private func songList(_ songs: [Song]) -> some View {
        LazyVStack(spacing: 8) {
            HStack(spacing: 12) {
                Button { player.playAll(songs) } label: {
                    Pill(title: "Play", icon: "play.fill", iconColor: Theme.onInk, filled: true)
                }
                Button { player.playAll(songs, shuffle: true) } label: {
                    Pill(title: "Shuffle", icon: "shuffle")
                }
                Spacer()
            }
            .buttonStyle(Pressable())
            .padding(.bottom, 6)
            ForEach(songs) { song in
                SongRow(song: song) { player.play(song, in: songs) }
            }
        }
    }
}

// MARK: - the pills

/// All / Downloaded / History as small pills in a dark track, the picked one a step lighter
struct LibraryTabChips: View {
    @Binding var selected: LibraryTab

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            chips
        }
    }

    private var chips: some View {
        HStack(spacing: 4) {
            ForEach(LibraryTab.allCases) { tab in
                Button {
                    withAnimation(.easeOut(duration: 0.22)) { selected = tab }
                } label: {
                    Text(tab.rawValue)
                        .font(.inter(13, .semibold))
                        // the picked one white on its dark (or, on the light, near-black) pill
                        .foregroundStyle(tab == selected ? Color.white : Theme.ink.opacity(0.72))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .frame(minHeight: 28)
                        .background(Capsule().fill(chipFill(tab == selected)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .glassFill(Capsule(), fallback: LibraryLook.chipTrack, lift: 0.03)
    }

    // on glass the others go see-through and the picked one turns a light frosted white
    private func chipFill(_ picked: Bool) -> Color {
        if LiquidGlass.isOn { return picked ? Color.look(UIColor(white: 1, alpha: 0.16), LightUi.ink) : .clear }
        return picked ? LibraryLook.chipSelected : LibraryLook.chip
    }
}

// MARK: - the cards

/// Cards two to a row, the last one keeping its half width when it's alone
struct LibraryCardGrid<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            content
        }
    }
}

/// The big grey count every library card carries
private struct LibraryCount: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.inter(34, .bold))
            .tracking(-1)
            .foregroundStyle(LibraryLook.secondary)
            .lineLimit(1)
    }
}

private struct LibraryCardLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.inter(15, .bold))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
    }
}

/// One of the half width cards: the name on top, the count big under it, covers in the corner
struct LibraryCategoryCard: View {
    let title: String
    let count: Int
    let covers: [URL]
    var round = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            LibraryLook.tile
            LibraryCoverStack(covers: covers, tile: 46, round: round)
                .offset(x: 10, y: 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            VStack(alignment: .leading, spacing: 0) {
                LibraryCardLabel(text: title)
                LibraryCount(count: count)
            }
            .padding(.leading, 14)
            .padding(.top, 11)
            .padding(.trailing, 12)
        }
        .frame(height: 78)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// A full width card (Recently played, Liked, Podcasts): name and count at the bottom left,
/// bigger covers in the bottom right
struct LibraryWideCard: View {
    let title: String
    let count: Int?
    let covers: [URL]
    var likedArt = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LibraryLook.tile
            LibraryCoverStack(covers: covers, tile: 60, likedArt: likedArt)
                .offset(x: 10, y: 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            VStack(alignment: .leading, spacing: 0) {
                LibraryCardLabel(text: title)
                if let count { LibraryCount(count: count) }
            }
            .padding(.leading, 14)
            .padding(.bottom, 14)
            .padding(.trailing, 110)
        }
        .frame(height: 104)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Two real covers fanned into a card's corner: the back one faded and tilted left, the front
/// one tilted right. Liked swaps the front cover for its own heart art.
struct LibraryCoverStack: View {
    let covers: [URL]
    var tile: CGFloat = 46
    var round = false
    var likedArt = false

    var body: some View {
        let shown = Array(covers.prefix(2))
        let back = likedArt ? shown.first : shown.dropFirst().first
        let corner = round ? tile / 2 : tile * 0.22
        if !shown.isEmpty || likedArt {
            ZStack {
                if let back {
                    cover(back, corner: corner)
                        .opacity(0.55)
                        .rotationEffect(.degrees(round ? 0 : -9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Group {
                    if likedArt {
                        LikedCoverArt()
                            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                    } else if let front = shown.first {
                        cover(front, corner: corner)
                    }
                }
                .frame(width: tile, height: tile)
                .rotationEffect(.degrees(round ? 0 : 7))
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(width: tile * 1.55, height: tile)
        }
    }

    @ViewBuilder
    private func cover(_ url: URL, corner: CGFloat) -> some View {
        if round {
            Artwork(url: url, corner: 0)
                .frame(width: tile, height: tile)
                .clipShape(Circle())
        } else {
            Artwork(url: url, corner: corner)
                .frame(width: tile, height: tile)
        }
    }
}

/// Android's Liked cover: four soft colours blooming from the corners, darker at the edges,
/// an outlined heart on top
struct LikedCoverArt: View {
    private static let colors: [Color] = [
        Color(red: 0x6E / 255, green: 0x3F / 255, blue: 0x73 / 255),
        Color(red: 0x9B / 255, green: 0x6A / 255, blue: 0x80 / 255),
        Color(red: 0x8C / 255, green: 0x3B / 255, blue: 0x3E / 255),
        Color(red: 0x6B / 255, green: 0x74 / 255, blue: 0x38 / 255),
    ]
    private static let anchors: [UnitPoint] = [
        UnitPoint(x: 0.1, y: 0.08), UnitPoint(x: 0.94, y: 0.14),
        UnitPoint(x: 0.06, y: 0.9), UnitPoint(x: 0.92, y: 0.94),
    ]
    // the four averaged, under everything, so no corner is ever bare
    private static let base = Color(red: 0x80 / 255, green: 0x56 / 255, blue: 0x5A / 255)

    var body: some View {
        GeometryReader { geo in
            let side = max(geo.size.width, geo.size.height)
            ZStack {
                Self.base
                ForEach(0..<4, id: \.self) { i in
                    let c = Self.colors[i]
                    RadialGradient(stops: [
                        .init(color: c, location: 0),
                        .init(color: c.opacity(0.72), location: 0.36),
                        .init(color: c.opacity(0), location: 1),
                    ], center: Self.anchors[i], startRadius: 0, endRadius: side * 0.9)
                }
                RadialGradient(colors: [.clear, .clear, .black.opacity(0.22)],
                               center: .center, startRadius: 0, endRadius: side * 0.78)
                Image(systemName: "heart")
                    .font(.system(size: geo.size.width * 0.34, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
    }
}

/// The centred grey line a tab shows when it has nothing in it
struct LibraryEmptyState: View {
    var text = "Nothing to show"

    var body: some View {
        Text(text)
            .font(.inter(14, .medium))
            .foregroundStyle(LibraryLook.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 56)
    }
}

/// The small centred pill under a tab (Clear history, Make a playlist)
struct LibraryManagePill: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.inter(12, .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
                .frame(minHeight: 30)
                .glassFill(Capsule(), fallback: LibraryLook.pill, lift: 0.08)
        }
        .buttonStyle(Pressable())
        .frame(maxWidth: .infinity)
    }
}

// MARK: - the pages the cards open

/// Library → Playlists
struct LibraryPlaylistsView: View {
    var body: some View {
        ScrollView {
            PlaylistsSection()
                .padding(.horizontal, LibraryLook.padding)
                .padding(.top, 8)
        }
        .barRoom(24)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Playlists")
    }
}

/// Library → Albums: the albums your songs come from
struct LibraryAlbumsView: View {
    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        let albums = LibraryContent.albums(in: LibraryContent.songs)
        ScrollView {
            if albums.isEmpty {
                LibraryEmptyState(text: "Albums from the songs you like and save show up here.")
            } else {
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(albums) { album in
                        NavigationLink {
                            SongsListView(title: album.name, source: .album(album.id))
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Artwork(url: album.cover, corner: 12)
                                    .aspectRatio(1, contentMode: .fit)
                                Text(album.name).font(.inter(14, .semibold)).foregroundStyle(.white).lineLimit(1)
                                Text(album.artist).font(.inter(12, .medium)).foregroundStyle(LibraryLook.secondary).lineLimit(1)
                            }
                        }
                        .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, LibraryLook.padding)
                .padding(.top, 8)
            }
        }
        .barRoom(24)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Albums")
    }
}
