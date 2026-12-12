import SwiftUI

/// Search with nothing typed: Charts and New releases, then every mood and genre as a Mochy tile with two covers.
struct BrowseGrid: View {
    let sections: [MoodSection]
    let open: (BrowseTarget) -> Void

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    private var covers: MoodCovers { MoodCovers.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchSectionTitle(title: "Charts & new music")
            LazyVGrid(columns: columns, spacing: 10) {
                tile(.charts, color: 0xFF4F6BED)
                tile(.newReleases, color: 0xFFE0567F)
            }
            .padding(.bottom, 30)
            ForEach(sections) { section in
                SearchSectionTitle(title: section.title)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(section.tiles) { mood in
                        tile(.mood(mood), color: mood.color)
                    }
                }
                .padding(.bottom, 30)
            }
        }
        .task(id: sections.count) {
            let targets: [BrowseTarget] = [.charts, .newReleases] + sections.flatMap { $0.tiles.map { BrowseTarget.mood($0) } }
            await covers.load(targets)
        }
    }

    private func tile(_ target: BrowseTarget, color: UInt32) -> some View {
        Button { open(target) } label: {
            MoodTileView(title: target.title, color: color, covers: covers.covers[target] ?? [])
        }
        .buttonStyle(Pressable(scale: 0.96))
    }
}

/// The shelves behind a Browse tile: charts, new albums, or the playlists for a mood.
struct BrowseShelvesView: View {
    let target: BrowseTarget
    @State private var shelves: [Shelf] = []
    @State private var artists: [ArtistShelf] = []
    @State private var loading = true
    @State private var problem: String?

    private var player: Player { Player.shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if loading && shelves.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                }
                if let problem, shelves.isEmpty {
                    Text(problem).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(.top, 40)
                }
                if !loading && problem == nil && shelves.isEmpty && artists.isEmpty {
                    Text("Nothing here right now 🥀").foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(.top, 40)
                }
                ForEach(artists) { row in
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: row.title).padding(.horizontal, 20)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 16) {
                                ForEach(row.artists.indices, id: \.self) { i in
                                    NavigationLink(value: row.artists[i]) {
                                        ArtistBubble(artist: row.artists[i], size: 104)
                                            .overlay(alignment: .topLeading) {
                                                Text("\(i + 1)")
                                                    .font(.inter(.caption, .heavy))
                                                    .foregroundStyle(.black)
                                                    .frame(width: 26, height: 26)
                                                    .background(Circle().fill(Color.white))
                                            }
                                    }
                                    .buttonStyle(Pressable())
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }
                ForEach(shelves) { shelf in
                    shelfView(shelf)
                }
            }
            .padding(.vertical, 12)
        }
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(target.title)
        .task {
            guard shelves.isEmpty && artists.isEmpty else { return }
            do {
                let result = try await YouTube.shared.browse(target)
                shelves = result.shelves
                artists = result.artists
            } catch {
                problem = error.localizedDescription
            }
            loading = false
        }
    }

    private func shelfView(_ shelf: Shelf) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(title: shelf.title)
                if !shelf.songs.isEmpty {
                    Button { player.playAll(shelf.songs) } label: {
                        Image(systemName: "play.fill")
                            .font(.inter(.footnote, .bold))
                            .foregroundStyle(.black)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Theme.gradient))
                    }
                    .buttonStyle(Pressable())
                }
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(shelf.items) { item in
                        switch item {
                        case .song(let song):
                            SongCard(song: song) { player.play(song, in: shelf.songs) }
                        case .list(let list):
                            NavigationLink(value: list) { ListCard(list: list) }
                                .buttonStyle(Pressable())
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}
