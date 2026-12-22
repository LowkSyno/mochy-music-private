import SwiftUI

/// One song in a list: tap to play, ••• for more.
struct SongRow: View {
    let song: Song
    /// off in lists that slide for their own thing (delete, reorder)
    var swipe = true
    let onTap: () -> Void

    private var player: Player { Player.shared }
    private var isCurrent: Bool { player.current?.id == song.id }

    var body: some View {
        HStack(spacing: 12) {
            Artwork(url: song.artworkSmall, corner: 8)
                .frame(width: 50, height: 50)
                .overlay {
                    if isCurrent {
                        ZStack {
                            Color.black.opacity(0.45)
                            EqualizerBars(color: .white, animating: player.isPlaying)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.inter(.body, .medium))
                    .foregroundStyle(isCurrent ? Theme.accent : Theme.ink)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    DownloadBadge(id: song.id)
                    Text(subtitle)
                        .font(.inter(.subheadline))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Menu {
                SongMenuItems(song: song)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.inter(.body, .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        // hold and drag onto the Library tab to save it
        .draggable(song) { SongDragPreview(song: song) }
        .contextMenu { SongMenuItems(song: song) }
        .songSwipe(song, enabled: swipe)
    }

    private var subtitle: String {
        [song.artist, song.durationText].filter { !$0.isEmpty }.joined(separator: " • ")
    }
}

struct SongMenuItems: View {
    let song: Song

    private var library: Library { Library.shared }

    var body: some View {
        Button { Player.shared.playNext(song) } label: {
            Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
        Button { Player.shared.addToQueue(song) } label: {
            Label("Add to queue", systemImage: "text.append")
        }
        AddToPlaylistMenu(songs: [song])
        DownloadMenuItem(song: song)
        Button { Player.shared.play(song) } label: {
            Label("Start radio", systemImage: "dot.radiowaves.left.and.right")
        }
        if !song.artist.isEmpty, !Podcasts.shared.isEpisode(song.id) {
            Button { ArtistPresenter.show(named: song.artist) } label: {
                Label("Go to artist", systemImage: "music.mic")
            }
        }
        if WakeAlarms.supported, !Podcasts.shared.isEpisode(song.id) {
            Button { WakeAlarmPresenter.show(song) } label: {
                Label("Wake me up with this", systemImage: "alarm")
            }
        }
        Button { library.toggleLike(song) } label: {
            if library.isLiked(song) {
                Label("Unlike", systemImage: "heart.slash")
            } else {
                Label("Like", systemImage: "heart")
            }
        }
        if let url = song.shareURL {
            ShareLink(item: url, message: Text("\(song.title) · \(song.artist)")) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }
}

/// An album or playlist from the home page.
struct MusicListView: View {
    let list: MusicList
    @State private var songs: [Song] = []
    @State private var loading = true
    @State private var problem: String?

    private var player: Player { Player.shared }

    /// "The Weeknd • 2016" → "The Weeknd"
    private var albumArtist: String? {
        let first = list.subtitle.components(separatedBy: " • ").first?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !first.isEmpty, !["Album", "Single", "EP"].contains(first), Int(first) == nil else { return songs.first?.artist }
        return first
    }

    var body: some View {
        Group {
            if AppStyle.shared.isSimple(.pages) { simplePage } else { plainPage }
        }
        .task {
            guard songs.isEmpty else { return }
            do {
                songs = try await YouTube.shared.songs(of: list)
            } catch {
                problem = error.localizedDescription
            }
            loading = false
        }
    }

    private var simplePage: some View {
        SimpleListPage(title: list.title, by: list.subtitle, openBy: {
            guard list.id.hasPrefix("MPRE"), let artist = albumArtist else { return }
            ArtistPresenter.show(named: artist)
        }, art: Song.sized(list.artwork, 1200), songs: songs, loading: loading, problem: problem,
           save: { SimpleKeep.save(list.title, songs) }) { menuItems }
    }

    @ViewBuilder
    private var menuItems: some View {
        Button {
            Library.shared.createPlaylist(list.title, with: songs)
        } label: {
            Label("Save as a playlist", systemImage: "square.and.arrow.down")
        }
        AddToPlaylistMenu(songs: songs, title: "Add all to a playlist")
        DownloadAllButton(songs: songs)
        Button { for song in songs.reversed() { player.playNext(song) } } label: {
            Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
    }

    private var plainPage: some View {
        List {
            VStack(spacing: 14) {
                Artwork(url: list.artworkURL, corner: 20)
                    .frame(width: 220, height: 220)
                    .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                VStack(spacing: 4) {
                    Text(list.title).font(.inter(.title2, .bold)).multilineTextAlignment(.center)
                    Text(list.subtitle).font(.inter(.subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        // an album's artist: tap to open their page
                        .onTapGesture {
                            guard list.id.hasPrefix("MPRE"), let artist = albumArtist else { return }
                            ArtistPresenter.show(named: artist)
                        }
                }
                HStack(spacing: 12) {
                    Button { player.playAll(songs) } label: {
                        Pill(title: "Play", icon: "play.fill", iconColor: .black, filled: true)
                    }
                    Button { player.playAll(songs, shuffle: true) } label: {
                        Pill(title: "Shuffle", icon: "shuffle")
                    }
                }
                .buttonStyle(Pressable())
                .disabled(songs.isEmpty)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            if loading {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if let problem {
                Text(problem).foregroundStyle(Theme.muted).listRowBackground(Color.clear)
            }
            ForEach(songs) { song in
                SongRow(song: song) { player.play(song, in: songs) }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .barRoom(20)
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    menuItems
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .disabled(songs.isEmpty)
            }
        }
    }
}

enum SongSource: Equatable {
    case liked, recent
    /// every song in the library
    case all
    /// one album's songs, by LibraryAlbum.id
    case album(String)
    /// what came over from one service, by ImportSource raw value
    case imported(String)
}

/// Liked songs or recently played, always up to date with the library.
struct SongsListView: View {
    let title: String
    let source: SongSource

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }
    private var songs: [Song] {
        switch source {
        case .liked: library.liked
        case .recent: library.recent
        case .all: LibraryContent.songs
        case .album(let id): LibraryContent.albums(in: LibraryContent.songs).first { $0.id == id }?.songs ?? []
        case .imported(let raw): ImportSource(rawValue: raw).map { LibraryContent.importedSongs(from: $0) } ?? []
        }
    }

    private var emptyText: String {
        switch source {
        case .liked: "Tap ♡ on a song and it lands here."
        case .recent: "Songs you play show up here."
        case .all, .album: "Like a song, save it or add it to a playlist and it lands here."
        case .imported: "Paste a playlist link in Library → Imported and its songs land here."
        }
    }

    var body: some View {
        if AppStyle.shared.isSimple(.pages) { simplePage } else { plainPage }
    }

    private var simplePage: some View {
        SimpleListPage(title: title, art: songs.first?.artworkLarge, songs: songs, empty: emptyText) {
            DownloadAllButton(songs: songs)
            AddToPlaylistMenu(songs: songs, title: "Add all to a playlist")
            if source == .recent {
                Button(role: .destructive) { library.clearRecent() } label: { Label("Clear", systemImage: "trash") }
            }
        }
    }

    private var plainPage: some View {
        List {
            if songs.isEmpty {
                Text(emptyText)
                    .foregroundStyle(Theme.muted)
                    .listRowBackground(Color.clear)
            } else {
                HStack(spacing: 12) {
                    Button { player.playAll(songs) } label: {
                        Pill(title: "Play", icon: "play.fill", iconColor: .black, filled: true)
                    }
                    Button { player.playAll(songs, shuffle: true) } label: {
                        Pill(title: "Shuffle", icon: "shuffle")
                    }
                    Spacer()
                }
                .buttonStyle(Pressable())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            ForEach(songs) { song in
                SongRow(song: song) { player.play(song, in: songs) }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .barRoom(20)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if source == .recent && !songs.isEmpty {
                    Button("Clear") { library.clearRecent() }
                } else if source == .liked && !songs.isEmpty {
                    Menu {
                        DownloadAllButton(songs: songs)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
    }
}

/// Mochy's page title: big and tight at the top left, your picture on the right
struct MochyPageHeader: View {
    let title: String
    /// the Simple look's: a little smaller and not so tight
    var calm = false

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.inter(calm ? 32 : 34, .bold))
                .tracking(calm ? -0.4 : -1.7)
                .foregroundStyle(Theme.ink)
            Spacer()
            if AppStyle.shared.isSimple(.bars) {
                ProfileDoor()
            } else {
                NavigationLink {
                    SettingsView()
                } label: {
                    ProfileBubble(size: 36)
                }
                .buttonStyle(Pressable())
            }
        }
        .padding(.top, 8)
    }
}

/// your picture, or a person in a grey circle before you've signed in
struct ProfileBubble: View {
    var size: CGFloat = 36

    var body: some View {
        let social = Social.shared
        if let me = social.me {
            Avatar(name: me.name, data: social.avatars[me.id], size: size)
        } else {
            // glass on iOS 26, so it shimmers over the home cover
            Image(systemName: "person")
                .font(.system(size: size * 0.42, weight: .medium))
                .foregroundStyle(Color(red: 0x9A / 255, green: 0x9A / 255, blue: 0xA0 / 255))
                .frame(width: size, height: size)
                .glassBubble(Circle(), fallback: Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1F / 255))
        }
    }
}
