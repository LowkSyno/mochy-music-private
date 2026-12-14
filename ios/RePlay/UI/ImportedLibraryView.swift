import SwiftUI

/// Library → Imported, like the Android app's page: a card to import more, then what came over from each service,
/// as songs, playlists and albums, with a way to take a service's imports back out.
struct ImportedTab: View {
    @State private var importing = false
    @State private var managing = false

    /// the services the iPhone can import from, in Android's order
    static let services: [ImportSource] = [.spotify, .youtube, .appleMusic, .deezer]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                Haptics.tap()
                importing = true
            } label: {
                ImportHero()
            }
            .buttonStyle(Pressable(scale: 0.97))

            ImportedSectionTitle(text: "All music")
            LibraryCardGrid {
                ForEach(Self.services, id: \.self) { source in
                    let songs = LibraryContent.importedSongs(from: source)
                    NavigationLink {
                        SongsListView(title: source.name, source: .imported(source.rawValue)).darkPage()
                    } label: {
                        ImportedServiceCard(source: source, count: songs.count, covers: songs.prefix(4).compactMap(\.artworkSmall))
                    }
                }
            }

            ImportedSectionTitle(text: "Playlists")
            kindGrid(albums: false)

            ImportedSectionTitle(text: "Albums")
            kindGrid(albums: true)

            if Library.shared.playlists.contains(where: { $0.importedFrom != nil }) {
                NavigationLink {
                    ManageImportsView().darkPage()
                } label: {
                    Text("Manage imports")
                        .font(.inter(12, .semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 6)
                        .frame(minHeight: 30)
                        .background(Capsule().fill(LibraryLook.pill))
                }
                .buttonStyle(Pressable())
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
            }
        }
        .buttonStyle(Pressable(scale: 0.97))
        .sheet(isPresented: $importing) { PlaylistImportSheet().darkSheet() }
    }

    private func kindGrid(albums: Bool) -> some View {
        LibraryCardGrid {
            ForEach(Self.services, id: \.self) { source in
                let lists = LibraryContent.importedPlaylists(from: source, albums: albums)
                NavigationLink {
                    ImportedPlaylistsView(source: source, albums: albums).darkPage()
                } label: {
                    ImportedServiceCard(source: source, count: lists.count, covers: lists.prefix(2).flatMap(\.covers))
                }
            }
        }
    }
}

extension LibraryContent {
    /// every song brought over from one service, each once; nil for every service
    static func importedSongs(from source: ImportSource? = nil) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for playlist in Library.shared.playlists where playlist.importedFrom != nil {
            if let source, playlist.importedFrom != source.rawValue { continue }
            for song in playlist.songs where seen.insert(song.id).inserted {
                out.append(song)
            }
        }
        return out
    }

    static func importedPlaylists(from source: ImportSource, albums: Bool) -> [Playlist] {
        Library.shared.playlists.filter { $0.importedFrom == source.rawValue && ($0.importedAlbum ?? false) == albums }
    }
}

/// "Import your music here!" with the services' logos drifting past
private struct ImportHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let logos: [ImportProvider] = [.appleMusic, .tidal, .youtubeMusic, .spotify]
    private let tile: CGFloat = 54
    private let gap: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // an overlay, so the long row of logos never makes the card wider than the screen
            Color.clear
                .frame(height: tile)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .leading) {
                    TimelineView(.animation(paused: reduceMotion)) { context in
                        let cycle = CGFloat(logos.count) * (tile + gap)
                        let shift = reduceMotion ? 0 : CGFloat(context.date.timeIntervalSinceReferenceDate * 18)
                            .truncatingRemainder(dividingBy: cycle)
                        HStack(spacing: gap) {
                            ForEach(0..<(logos.count * 3), id: \.self) { i in
                                ProviderLogo(provider: logos[i % logos.count], size: tile)
                            }
                        }
                        .fixedSize()
                        .offset(x: -shift)
                    }
                }
                .clipped()
            Text("Import your music here!")
                .font(.inter(17, .bold))
                .tracking(-0.4)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(LibraryLook.tile))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Import your music")
        .accessibilityAddTraits(.isButton)
    }
}

private struct ImportedSectionTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.inter(12, .bold))
            .tracking(0.4)
            .foregroundStyle(LibraryLook.secondary)
            .padding(.top, 22)
            .padding(.bottom, 10)
    }
}

/// A half width card: the service's logo and name on top, the count big under it, covers in the corner
private struct ImportedServiceCard: View {
    let source: ImportSource
    let count: Int
    let covers: [URL]

    var body: some View {
        ZStack(alignment: .topLeading) {
            LibraryLook.tile
            LibraryCoverStack(covers: covers, tile: 46)
                .offset(x: 10, y: 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    SourceMark(source: source, size: 16)
                    Text(source.shortName)
                        .font(.inter(15, .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                }
                Text("\(count)")
                    .font(.inter(34, .bold))
                    .tracking(-1)
                    .foregroundStyle(LibraryLook.secondary)
                    .lineLimit(1)
            }
            .padding(.leading, 14)
            .padding(.top, 11)
            .padding(.trailing, 12)
        }
        .frame(height: 78)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(source.name), \(count)")
    }
}

extension ImportSource {
    /// "YouTube" fits a half card where "YouTube Music" doesn't
    var shortName: String { self == .youtube ? "YouTube" : name }
}

/// The playlists (or albums) that came over from one service
struct ImportedPlaylistsView: View {
    let source: ImportSource
    let albums: Bool

    var body: some View {
        let lists = LibraryContent.importedPlaylists(from: source, albums: albums)
        ScrollView {
            if lists.isEmpty {
                LibraryEmptyState(text: "Nothing imported from \(source.name) yet. Paste a link in Import your music.")
            } else {
                VStack(spacing: 10) {
                    ForEach(lists) { playlist in
                        NavigationLink {
                            PlaylistView(id: playlist.id)
                        } label: {
                            LibraryWideCard(title: playlist.name, count: playlist.songs.count, covers: playlist.covers)
                        }
                    }
                }
                .buttonStyle(Pressable(scale: 0.97))
                .padding(.horizontal, LibraryLook.padding)
                .padding(.top, 8)
            }
        }
        .barRoom(24)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(albums ? "\(source.shortName) albums" : "\(source.shortName) playlists")
    }
}

/// Manage imports: what came over from each service, and a way to take it all back out
struct ManageImportsView: View {
    @State private var removing: ImportSource?

    var body: some View {
        let library = Library.shared
        List {
            ForEach(ImportedTab.services, id: \.self) { source in
                let lists = library.playlists.filter { $0.importedFrom == source.rawValue }
                if !lists.isEmpty {
                    HStack(spacing: 12) {
                        SourceMark(source: source, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.name)
                                .font(.inter(15, .bold))
                                .foregroundStyle(.white)
                            Text(detail(lists, source: source))
                                .font(.inter(12, .medium))
                                .foregroundStyle(LibraryLook.secondary)
                        }
                        Spacer()
                        Button("Remove") { removing = source }
                            .font(.inter(13, .semibold))
                            .foregroundStyle(Color(red: 1, green: 0.45, blue: 0.45))
                            .buttonStyle(.plain)
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .barRoom(20)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Manage imports")
        .confirmationDialog(
            "Remove everything from \(removing?.name ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if let removing {
                    Haptics.tap()
                    library.deleteImports(from: removing)
                }
                removing = nil
            }
        } message: {
            Text("Everything you imported from \(removing?.name ?? "it") leaves your library, playlists included.")
        }
    }

    private func detail(_ lists: [Playlist], source: ImportSource) -> String {
        let songs = LibraryContent.importedSongs(from: source).count
        let albums = lists.filter { $0.importedAlbum ?? false }.count
        let playlists = lists.count - albums
        var parts = ["\(songs) \(songs == 1 ? "song" : "songs")"]
        if playlists > 0 { parts.append("\(playlists) \(playlists == 1 ? "playlist" : "playlists")") }
        if albums > 0 { parts.append("\(albums) \(albums == 1 ? "album" : "albums")") }
        return parts.joined(separator: " · ")
    }
}
