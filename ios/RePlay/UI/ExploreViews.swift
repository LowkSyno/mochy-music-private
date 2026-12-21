import SwiftUI

/// Search with nothing typed: Charts and New releases big, something random, then every mood and genre as a bright tile.
struct BrowseGrid: View {
    let sections: [MoodSection]
    /// true while Surprise me is looking for something
    let surprising: Bool
    let surprise: () -> Void
    let open: (BrowseTarget) -> Void

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private var covers: MoodCovers { MoodCovers.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            VStack(alignment: .leading, spacing: 0) {
                SearchHeading(title: "Explore")
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        tile(.charts, color: 0xFF4F6BED, height: 132, icon: "chart.line.uptrend.xyaxis")
                        tile(.newReleases, color: 0xFFE0567F, height: 132, icon: "sparkles")
                    }
                    if !sections.isEmpty { surpriseBar }
                }
                .padding(.horizontal, 24)
            }
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 0) {
                    SearchHeading(title: section.title)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(section.tiles) { mood in
                            tile(.mood(mood), color: mood.color)
                        }
                    }
                    .padding(.horizontal, 24)
                }
            }
        }
        .task(id: sections.count) {
            let targets: [BrowseTarget] = [.charts, .newReleases] + sections.flatMap { $0.tiles.map { BrowseTarget.mood($0) } }
            await covers.load(targets)
        }
    }

    private var surpriseBar: some View {
        Button(action: surprise) {
            HStack(spacing: 14) {
                Image(systemName: "dice.fill")
                    .font(.system(size: 20, weight: .bold))
                    .symbolEffect(.pulse, isActive: surprising)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.2), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Surprise me").font(.inter(17, .bold)).tracking(-0.5)
                    Text(surprising ? "Finding something…" : "Plays a random playlist").font(.inter(13, .medium)).opacity(0.8)
                }
                Spacer(minLength: 0)
                if surprising { ProgressView().tint(.white) } else { Image(systemName: "play.fill").font(.system(size: 15, weight: .bold)) }
            }
            .foregroundStyle(.white)
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .frame(height: 72)
            .background(LinearGradient(colors: [Color(red: 0.42, green: 0.25, blue: 0.85), Color(red: 0.8, green: 0.3, blue: 0.5)],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    private func tile(_ target: BrowseTarget, color: UInt32, height: CGFloat = 98, icon: String? = nil) -> some View {
        Button { open(target) } label: {
            MoodTileView(title: target.title, color: color, covers: covers.covers[target] ?? [], height: height, icon: icon)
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
        .barRoom(20)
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
