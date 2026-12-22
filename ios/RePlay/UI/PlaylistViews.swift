import Observation
import SwiftUI

/// "New playlist" asks for a name with a small alert. Menus live inside sheets too, so the alert is
/// shown by whichever screen the menu was opened from (the "host"), never by one hidden behind a sheet.
@MainActor
@Observable
final class Prompts {
    static let shared = Prompts()
    /// songs going into the new playlist; nil when nothing is being asked
    var newPlaylist: [Song]?
    var host = "root"

    private init() {}

    func askNewPlaylist(with songs: [Song], from host: String) {
        self.host = host
        newPlaylist = songs
    }
}

private struct PromptHostKey: EnvironmentKey {
    static let defaultValue = "root"
}

extension EnvironmentValues {
    var promptHost: String {
        get { self[PromptHostKey.self] }
        set { self[PromptHostKey.self] = newValue }
    }
}

private struct NewPlaylistPrompt: ViewModifier {
    let host: String
    @State private var name = ""

    private var prompts: Prompts { Prompts.shared }

    func body(content: Content) -> some View {
        content
            .environment(\.promptHost, host)
            .alert("New playlist", isPresented: Binding(
                get: { prompts.newPlaylist != nil && prompts.host == host },
                set: { if !$0 { prompts.newPlaylist = nil } }
            )) {
                TextField("Name", text: $name)
                Button("Create") {
                    let songs = prompts.newPlaylist ?? []
                    Library.shared.createPlaylist(name, with: songs)
                    name = ""
                    prompts.newPlaylist = nil
                }
                Button("Cancel", role: .cancel) {
                    name = ""
                    prompts.newPlaylist = nil
                }
            } message: {
                let count = prompts.newPlaylist?.count ?? 0
                Text(count == 0 ? "Give it a name" : count == 1 ? "Starts with this song" : "Starts with these \(count) songs")
            }
    }
}

extension View {
    /// lets song menus inside this screen ask for a new playlist's name
    func newPlaylistPrompt(host: String) -> some View { modifier(NewPlaylistPrompt(host: host)) }
}

/// The "Add to playlist" submenu for a song's ••• menu.
struct AddToPlaylistMenu: View {
    let songs: [Song]
    var title = "Add to playlist"
    @Environment(\.promptHost) private var host

    private var library: Library { Library.shared }

    var body: some View {
        Menu {
            Button {
                Prompts.shared.askNewPlaylist(with: songs, from: host)
            } label: {
                Label("New playlist…", systemImage: "plus")
            }
            if !library.playlists.isEmpty {
                Divider()
                ForEach(library.playlists) { playlist in
                    Button(playlist.name) {
                        for song in songs { library.add(song, to: playlist.id) }
                    }
                }
            }
        } label: {
            Label(title, systemImage: "text.badge.plus")
        }
    }
}

/// Up to four covers in a square, or a gradient with a note for an empty playlist.
struct PlaylistMosaic: View {
    let playlist: Playlist
    var corner: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            let covers = playlist.covers
            ZStack {
                if covers.count >= 4 {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            Artwork(url: covers[0], corner: 0).frame(width: half, height: half)
                            Artwork(url: covers[1], corner: 0).frame(width: half, height: half)
                        }
                        HStack(spacing: 0) {
                            Artwork(url: covers[2], corner: 0).frame(width: half, height: half)
                            Artwork(url: covers[3], corner: 0).frame(width: half, height: half)
                        }
                    }
                } else if let first = covers.first {
                    Artwork(url: first, corner: 0)
                } else {
                    LinearGradient(colors: [Theme.accent2, Theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note.list")
                        .font(.inter(geo.size.width * 0.32, .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            .frame(width: geo.size.width, height: geo.size.width)
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// One of your playlists: play, shuffle, reorder, swipe to remove, rename or delete.
struct PlaylistView: View {
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmDelete = false
    /// the Simple look's page for moving songs about and taking them out
    @State private var sorting = false

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }

    var body: some View {
        Group {
            if let playlist = library.playlist(id) {
                Group {
                    if !AppStyle.shared.isSimple(.pages) {
                        list(playlist)
                    } else if sorting {
                        sorter(playlist)
                    } else {
                        simplePage(playlist)
                    }
                }
                .alert("Rename playlist", isPresented: $renaming) {
                    TextField("Name", text: $newName)
                    Button("Save") { library.rename(id, to: newName) }
                    Button("Cancel", role: .cancel) {}
                }
                .confirmationDialog("Delete \(playlist.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete playlist", role: .destructive) {
                        dismiss()
                        library.deletePlaylist(id)
                    }
                } message: {
                    Text("The songs stay on YouTube Music, only this list goes.")
                }
            } else {
                Text("This playlist is gone").foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.background.ignoresSafeArea())
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func list(_ playlist: Playlist) -> some View {
        List {
            VStack(spacing: 14) {
                PlaylistMosaic(playlist: playlist, corner: 22)
                    .frame(width: 210, height: 210)
                    .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                VStack(spacing: 4) {
                    Text(playlist.name).font(.inter(.title2, .bold)).multilineTextAlignment(.center)
                    Text(playlist.detail).font(.inter(.subheadline)).foregroundStyle(Theme.muted)
                }
                HStack(spacing: 12) {
                    Button { player.playAll(playlist.songs) } label: {
                        Pill(title: "Play", icon: "play.fill", iconColor: .black, filled: true)
                    }
                    Button { player.playAll(playlist.songs, shuffle: true) } label: {
                        Pill(title: "Shuffle", icon: "shuffle")
                    }
                }
                .buttonStyle(Pressable())
                .disabled(playlist.songs.isEmpty)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            if playlist.songs.isEmpty {
                Text("Add songs from any song's ••• menu → Add to playlist.")
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            ForEach(playlist.songs) { song in
                SongRow(song: song, swipe: false) { player.play(song, in: playlist.songs) }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
            }
            .onDelete { library.removeSongs(at: $0, from: id) }
            .onMove { library.moveSongs(in: id, from: $0, to: $1) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .barRoom(20)
        .background(Theme.background.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !playlist.songs.isEmpty { EditButton() }
                Menu {
                    menuItems(playlist)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }

    @ViewBuilder
    private func menuItems(_ playlist: Playlist) -> some View {
        Button {
            newName = playlist.name
            renaming = true
        } label: {
            Label("Rename", systemImage: "pencil")
        }
        if !playlist.songs.isEmpty {
            Button { for song in playlist.songs.reversed() { player.playNext(song) } } label: {
                Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            DownloadAllButton(songs: playlist.songs, title: "Download playlist")
        }
        Button(role: .destructive) { confirmDelete = true } label: {
            Label("Delete playlist", systemImage: "trash")
        }
    }

    private func simplePage(_ playlist: Playlist) -> some View {
        SimpleListPage(title: playlist.name, art: playlist.songs.first?.artworkLarge, songs: playlist.songs,
                       empty: "Add songs from any song's ••• menu → Add to playlist.") {
            if !playlist.songs.isEmpty {
                Button { sorting = true } label: { Label("Move or remove songs", systemImage: "arrow.up.arrow.down") }
            }
            menuItems(playlist)
        }
    }

    /// drag a song to move it, or take it out with the red button
    private func sorter(_ playlist: Playlist) -> some View {
        List {
            ForEach(playlist.songs) { song in
                SongRow(song: song, swipe: false) {}
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .onDelete { library.removeSongs(at: $0, from: id) }
            .onMove { library.moveSongs(in: id, from: $0, to: $1) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
        .barRoom(20)
        .paper(.pages)
        .navigationTitle(playlist.name)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { sorting = false }.font(.inter(.body, .semibold))
            }
        }
    }
}

/// The playlists part of the Library tab.
struct PlaylistsSection: View {
    private var library: Library { Library.shared }
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(title: "Your playlists")
                // bring one over from another app by its link
                Button {
                    importing = true
                } label: {
                    Image(systemName: "arrow.down.circle")
                        .font(.inter(.headline))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.surfaceStrong))
                }
                .buttonStyle(Pressable(scale: 0.85))
                .accessibilityLabel("Import a playlist")
                Button {
                    Prompts.shared.askNewPlaylist(with: [], from: "root")
                } label: {
                    Image(systemName: "plus")
                        .font(.inter(.headline))
                        .foregroundStyle(.black)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.gradient))
                }
                .buttonStyle(Pressable(scale: 0.85))
            }
            if library.playlists.isEmpty {
                Button {
                    Prompts.shared.askNewPlaylist(with: [], from: "root")
                } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceStrong)
                            Image(systemName: "plus").font(.inter(.title3)).foregroundStyle(.white)
                        }
                        .frame(width: 54, height: 54)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Make your first playlist").font(.inter(.headline)).foregroundStyle(.white)
                            Text("Then add songs from any ••• menu").font(.inter(.subheadline)).foregroundStyle(Theme.muted)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .card(20)
                }
                Button {
                    importing = true
                } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceStrong)
                            Image(systemName: "arrow.down.circle").font(.inter(.title3)).foregroundStyle(.white)
                        }
                        .frame(width: 54, height: 54)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Bring one over from another app").font(.inter(.headline)).foregroundStyle(.white)
                            Text("Spotify, Apple Music, YouTube or Deezer").font(.inter(.subheadline)).foregroundStyle(Theme.muted)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .card(20)
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 16) {
                    ForEach(library.playlists) { playlist in
                        NavigationLink {
                            PlaylistView(id: playlist.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                PlaylistMosaic(playlist: playlist, corner: 16)
                                Text(playlist.name).font(.inter(.subheadline, .semibold)).foregroundStyle(.white).lineLimit(1)
                                Text(playlist.detail).font(.inter(.caption)).foregroundStyle(Theme.muted).lineLimit(1)
                            }
                        }
                        .contextMenu {
                            Button { Player.shared.playAll(playlist.songs) } label: { Label("Play", systemImage: "play.fill") }
                            Button { Player.shared.playAll(playlist.songs, shuffle: true) } label: { Label("Shuffle", systemImage: "shuffle") }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $importing) { PlaylistImportSheet() }
    }
}
