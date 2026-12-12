import SwiftUI

extension MoodTile {
    /// YouTube's colour, darkened a little so white text always reads on it
    var swiftColor: Color {
        let r = Double((color >> 16) & 0xFF) / 255
        let g = Double((color >> 8) & 0xFF) / 255
        let b = Double(color & 0xFF) / 255
        return Color(red: r * 0.8, green: g * 0.8, blue: b * 0.8)
    }
}

/// Search with nothing typed: Charts and New releases, then every mood and genre as a coloured tile.
struct BrowseGrid: View {
    let sections: [MoodSection]
    let open: (BrowseTarget) -> Void

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Browse").font(.inter(.title2, .bold))
            HStack(spacing: 12) {
                bigTile(.charts, icon: "chart.line.uptrend.xyaxis", colors: [Theme.accent, Theme.accent2])
                bigTile(.newReleases, icon: "sparkles", colors: [.orange, .pink])
            }
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 12) {
                    Text(section.title).font(.inter(.headline))
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(section.tiles) { tile in
                            Button { open(.mood(tile)) } label: {
                                Text(tile.title)
                                    .font(.inter(.subheadline, .bold))
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                                    .padding(.horizontal, 14)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(LinearGradient(colors: [tile.swiftColor, tile.swiftColor.opacity(0.65)],
                                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                                    )
                            }
                            .buttonStyle(Pressable(scale: 0.96))
                        }
                    }
                }
            }
        }
    }

    private func bigTile(_ target: BrowseTarget, icon: String, colors: [Color]) -> some View {
        Button { open(target) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.inter(.title2, .bold))
                Text(target.title).font(.inter(.headline))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .bottomLeading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            )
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
