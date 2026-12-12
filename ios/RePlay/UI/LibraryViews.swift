import SwiftUI

/// One song in a list: tap to play, ••• for more.
struct SongRow: View {
    let song: Song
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
                    .foregroundStyle(isCurrent ? Theme.accent : Color.white)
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
        .contextMenu { SongMenuItems(song: song) }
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
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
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
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .disabled(songs.isEmpty)
            }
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
}

enum SongSource {
    case liked, recent
}

/// Liked songs or recently played, always up to date with the library.
struct SongsListView: View {
    let title: String
    let source: SongSource

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }
    private var songs: [Song] { source == .liked ? library.liked : library.recent }

    var body: some View {
        List {
            if songs.isEmpty {
                Text(source == .liked ? "Tap ♡ on a song and it lands here." : "Songs you play show up here.")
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
                    .swipeActions {
                        if source == .liked {
                            Button(role: .destructive) { library.toggleLike(song) } label: {
                                Label("Unlike", systemImage: "heart.slash")
                            }
                        }
                    }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 20, for: .scrollContent)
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

struct LibraryView: View {
    private var library: Library { Library.shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    MochyPageHeader(title: "Library")
                        .padding(.horizontal, -4)
                        .padding(.bottom, 6)
                    NavigationLink {
                        StatsView()
                    } label: {
                        weekCard
                    }
                    NavigationLink {
                        SongsListView(title: "Liked songs", source: .liked)
                    } label: {
                        tile(icon: "heart.fill", title: "Liked songs", detail: "\(library.liked.count) songs", colors: [])
                    }
                    NavigationLink {
                        SongsListView(title: "Recently played", source: .recent)
                    } label: {
                        tile(icon: "clock.fill", title: "Recently played", detail: "\(library.recent.count) songs", colors: [])
                    }
                    NavigationLink {
                        DownloadsView()
                    } label: {
                        tile(icon: "arrow.down.circle.fill", title: "Downloads", detail: downloadsDetail, colors: [])
                    }
                    NavigationLink {
                        FollowedArtistsView()
                    } label: {
                        tile(icon: "music.mic", title: "Artists", detail: artistsDetail, colors: [])
                    }
                    NavigationLink {
                        PodcastsView()
                    } label: {
                        tile(icon: "mic.fill", title: "Podcasts", detail: podcastsDetail, colors: [])
                    }
                    PlaylistsSection()
                        .padding(.top, 10)
                        .padding(.bottom, 6)
                }
                .buttonStyle(Pressable(scale: 0.97))
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .contentMargins(.bottom, 20, for: .scrollContent)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Library")
            .musicDestinations()
        }
    }

    private var downloadsDetail: String {
        let downloads = Downloads.shared
        if downloads.savingCount > 0 { return "Saving \(downloads.savingCount) · plays without internet" }
        if downloads.songs.isEmpty { return "Songs that play without internet" }
        return "\(downloads.songs.count) songs · \(downloads.sizeText)"
    }

    private var artistsDetail: String {
        let count = FollowedArtists.shared.artists.count
        return count == 0 ? "Follow artists to keep them here" : "\(count) artist\(count == 1 ? "" : "s") you follow"
    }

    private var podcastsDetail: String {
        let podcasts = Podcasts.shared
        let fresh = podcasts.newEpisodes.filter { podcasts.isNew($0) && podcasts.progress[$0.id] == nil }.count
        if fresh > 0 { return "\(fresh) new episode\(fresh == 1 ? "" : "s")" }
        if podcasts.follows.isEmpty { return "Follow shows, resume episodes" }
        return "\(podcasts.follows.count) show\(podcasts.follows.count == 1 ? "" : "s") you follow"
    }

    private var weekCard: some View {
        let now = library.minutes()
        let before = library.minutes(weeksAgo: 1)
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("This week, you've been listening for").font(.inter(14, .semibold)).tracking(-0.4).foregroundStyle(Theme.label)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(now / 60)").font(.inter(44, .bold)).tracking(-2)
                    Text("h").font(.inter(20, .bold)).foregroundStyle(Theme.muted)
                    Text(":").font(.inter(44, .bold)).padding(.horizontal, 2)
                    Text(String(format: "%02d", now % 60)).font(.inter(44, .bold)).tracking(-2)
                    Text("m").font(.inter(20, .bold)).foregroundStyle(Theme.muted)
                }
                .foregroundStyle(.white)
            }
            Spacer()
            if before > 0 {
                Text(now >= before ? "▲ vs last week" : "▼ vs last week")
                    .font(.inter(.caption, .semibold))
                    .foregroundStyle(now >= before ? Color.green : Color.orange)
            }
            Image(systemName: "chevron.right").font(.inter(.footnote, .bold)).foregroundStyle(Theme.muted)
        }
        .padding(20)
        .card(26)
    }

    private func tile(icon: String, title: String, detail: String, colors: [Color]) -> some View {
        HStack(spacing: 14) {
            // Mochy keeps it grey: a soft glass square with a white icon
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.1))
                Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.inter(16, .semibold)).tracking(-0.5).foregroundStyle(.white)
                Text(detail).font(.inter(13, .medium)).tracking(-0.2).foregroundStyle(Theme.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.inter(.footnote, .bold)).foregroundStyle(Theme.muted)
        }
        .padding(12)
        .card(22)
    }
}

/// Mochy's page title: big and tight at the top left, your picture (Settings) on the right
struct MochyPageHeader: View {
    let title: String

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.inter(34, .bold))
                .tracking(-1.7)
                .foregroundStyle(.white)
            Spacer()
            NavigationLink {
                SettingsView()
            } label: {
                ProfileBubble(size: 36)
            }
            .buttonStyle(Pressable())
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
            ZStack {
                Circle().fill(Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1F / 255))
                Image(systemName: "person").font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(Color(red: 0x9A / 255, green: 0x9A / 255, blue: 0xA0 / 255))
            }
            .frame(width: size, height: size)
        }
    }
}
