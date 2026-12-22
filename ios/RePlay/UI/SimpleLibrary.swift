import SwiftUI

// The Library's All tab in the Simple look: a few chips, then everything in one plain list instead of cards.

struct SimpleLibraryList: View {
    enum Kind: String, CaseIterable, Identifiable {
        case playlists = "Playlists", albums = "Albums", artists = "Artists"
        var id: String { rawValue }
    }

    @State private var kind: Kind?
    @State private var importing = false

    private var library: Library { Library.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            chips.padding(.bottom, 8)
            if kind == nil { own }
            if kind == nil || kind == .playlists { playlists }
            if kind == .albums || kind == nil { albums }
            if kind == .artists || kind == nil { artists }
        }
        .buttonStyle(Pressable(scale: 0.98))
        .sheet(isPresented: $importing) { PlaylistImportSheet().darkSheet() }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ForEach(Kind.allCases) { item in
                let on = kind == item
                Button {
                    Haptics.tick()
                    withAnimation(.easeOut(duration: 0.2)) { kind = on ? nil : item }
                } label: {
                    Text(item.rawValue)
                        .font(.inter(13, .semibold))
                        .foregroundStyle(on ? Theme.onInk : Theme.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(on ? Theme.ink : Theme.surfaceStrong))
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
            Menu {
                Button { Prompts.shared.askNewPlaylist(with: [], from: "root") } label: { Label("New playlist", systemImage: "plus") }
                Button { importing = true } label: { Label("Bring one from another app", systemImage: "arrow.down.circle") }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Add a playlist")
        }
    }

    /// the lists every library has
    @ViewBuilder
    private var own: some View {
        NavigationLink { SongsListView(title: "Liked", source: .liked).darkPage() } label: {
            SimpleLibraryRow(title: "Liked songs", detail: count(library.liked.count, "song")) { LikedCoverArt() }
        }
        NavigationLink { SongsListView(title: "Songs", source: .all).darkPage() } label: {
            icon("Songs", count(LibraryContent.songs.count, "song"), "music.note")
        }
        NavigationLink { SongsListView(title: "Recently played", source: .recent).darkPage() } label: {
            icon("Recently played", count(library.recent.count, "song"), "clock")
        }
        NavigationLink { PodcastsView().darkPage() } label: {
            icon("Podcasts", Podcasts.shared.follows.isEmpty ? "Shows you follow" : count(Podcasts.shared.follows.count, "show"), "mic")
        }
        NavigationLink { MyFilesView().darkPage() } label: {
            icon("My files", MyFiles.shared.songs.isEmpty ? "Songs from the Files app" : count(MyFiles.shared.songs.count, "song"), "folder")
        }
    }

    @ViewBuilder
    private var playlists: some View {
        ForEach(library.playlists) { playlist in
            NavigationLink { PlaylistView(id: playlist.id).darkPage() } label: {
                SimpleLibraryRow(title: playlist.name, detail: "Playlist • \(count(playlist.songs.count, "song"))") {
                    PlaylistMosaic(playlist: playlist, corner: 0)
                }
            }
        }
        if kind == .playlists && library.playlists.isEmpty {
            Button { importing = true } label: { icon("Bring your playlists", "From Spotify, Apple Music or YouTube Music", "arrow.down.circle") }
        }
    }

    @ViewBuilder
    private var albums: some View {
        let all = LibraryContent.albums(in: LibraryContent.songs)
        ForEach(all.prefix(kind == .albums ? 500 : 20)) { album in
            NavigationLink { SongsListView(title: album.name, source: .album(album.id)).darkPage() } label: {
                SimpleLibraryRow(title: album.name, detail: "Album • \(album.artist)") { Artwork(url: album.cover, corner: 0) }
            }
        }
        if kind == .albums && all.isEmpty { LibraryEmptyState(text: "Albums from the songs you like and save show up here.") }
    }

    @ViewBuilder
    private var artists: some View {
        let all = FollowedArtists.shared.artists
        ForEach(all) { artist in
            NavigationLink(value: artist) {
                SimpleLibraryRow(title: artist.name, detail: "Artist", round: true) { Artwork(url: artist.artworkURL, corner: 0) }
            }
        }
        if kind == .artists && all.isEmpty { LibraryEmptyState(text: "Artists you follow show up here.") }
    }

    private func icon(_ title: String, _ detail: String, _ name: String) -> some View {
        SimpleLibraryRow(title: title, detail: detail) {
            Theme.surfaceStrong.overlay {
                Image(systemName: name).font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.ink)
            }
        }
    }

    private func count(_ number: Int, _ word: String) -> String { number == 1 ? "1 \(word)" : "\(number) \(word)s" }
}

private struct SimpleLibraryRow<Cover: View>: View {
    let title: String
    let detail: String
    var round = false
    @ViewBuilder var cover: Cover

    var body: some View {
        HStack(spacing: 12) {
            cover
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: round ? 28 : 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.inter(15, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(detail).font(.inter(13, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
