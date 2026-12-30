import SwiftUI

// Part 3: the Library glow-up. Under the hero card, two shelves with big covers you can flick through: your
// playlists (plus a tile to make a new one) and the songs you played last, one tap to play.

struct LibraryShelves: View {
    private var library: Library { Library.shared }
    private var player: Player { Player.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            WrappedBanner().padding(.horizontal, 16)
            shelf("Your playlists") {
                Button {
                    Haptics.tap()
                    Prompts.shared.askNewPlaylist(with: [], from: "root")
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LibraryLook.tile)
                            .frame(width: 128, height: 128)
                            .overlay {
                                Image(systemName: "plus")
                                    .font(.system(size: 28, weight: .semibold))
                                    .foregroundStyle(Theme.ink.opacity(0.7))
                            }
                        Text("New playlist").font(.inter(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                        Text(" ").font(.inter(11, .medium))
                    }
                    .frame(width: 128, alignment: .leading)
                }
                ForEach(library.playlists.prefix(12)) { playlist in
                    NavigationLink {
                        PlaylistView(id: playlist.id).darkPage()
                    } label: {
                        tile(title: playlist.name, detail: "\(playlist.songs.count) songs", covers: playlist.covers)
                    }
                }
            }
            if !library.recent.isEmpty {
                shelf("Played lately") {
                    let recent = Array(library.recent.prefix(12))
                    ForEach(recent) { song in
                        Button {
                            player.playOne(song, from: recent)
                        } label: {
                            tile(title: song.title, detail: song.artist, covers: song.artworkLarge.map { [$0] } ?? [])
                        }
                        .contextMenu { SongMenuItems(song: song) }
                    }
                }
            }
        }
        .padding(.bottom, 18)
    }

    private func shelf<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.inter(19, .bold))
                .tracking(-0.6)
                .foregroundStyle(Theme.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) { content() }
                    .buttonStyle(Pressable(scale: 0.95))
            }
            // the shelf runs to the screen's edges while its first tile lines up with the page
            .padding(.horizontal, -LibraryLook.padding)
            .contentMargins(.horizontal, LibraryLook.padding, for: .scrollContent)
        }
    }

    /// a big cover (or four in a square for a playlist), a name and a line under it
    private func tile(title: String, detail: String, covers: [URL]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if covers.count >= 4 {
                    let grid = [GridItem(.fixed(64), spacing: 0), GridItem(.fixed(64), spacing: 0)]
                    LazyVGrid(columns: grid, spacing: 0) {
                        ForEach(Array(covers.prefix(4).enumerated()), id: \.offset) { _, url in
                            Artwork(url: url, corner: 0).frame(width: 64, height: 64)
                        }
                    }
                } else if let first = covers.first {
                    Artwork(url: first, corner: 0)
                } else {
                    LibraryLook.tile.overlay {
                        Image(systemName: "music.note").font(.system(size: 26)).foregroundStyle(Theme.muted)
                    }
                }
            }
            .frame(width: 128, height: 128)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.bottom, 4)
            Text(title).font(.inter(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            Text(detail).font(.inter(11, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .frame(width: 128, alignment: .leading)
        .contentShape(Rectangle())
    }
}
