import SwiftUI

// Home in the Simple look: hello, your things in small tiles two to a row, then plain rows of covers. The same songs and
// rows as the big one, just without the pictures that fill the screen.

struct SimpleHome<Friends: View>: View {
    let shelves: [Shelf]
    let loading: Bool
    let problem: String?
    let retry: () -> Void
    /// the friends row, the same one the big Home has
    @ViewBuilder var friends: Friends

    static var side: CGFloat { 16 }

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }
    private var forYou: ForYou { ForYou.shared }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 16) {
                hello
                SimpleHomeTiles()
                SimpleDJRow()
            }
            .padding(.horizontal, Self.side)
            if !Social.shared.listeningNow.isEmpty { friends }
            if !library.recent.isEmpty {
                let recent = Array(library.recent.prefix(15))
                SimpleRow(title: "Recently played") { songs(recent, list: true) }
            }
            ForEach(forYou.rows(of: .mix)) { row in
                SimpleRow(title: row.title) { songs(row.songs, list: true) }
            }
            hot
            PodcastHomeShelf()
            ForEach(forYou.rows(of: .because)) { row in
                SimpleRow(title: row.seed?.title ?? row.title, note: row.reason) { songs(row.songs, list: true) }
            }
            ForEach(shelves) { shelf in
                SimpleRow(title: shelf.title) { items(shelf.items) }
            }
            ForEach(forYou.rows(of: .forgotten)) { row in
                SimpleRow(title: row.title) { songs(row.songs, list: true) }
            }
            state
            VibeBar().padding(.horizontal, Self.side)
            Text("Re:Play · built on Mochy Music by realidkroo")
                .font(.inter(.caption2))
                .foregroundStyle(Theme.muted.opacity(0.6))
                .frame(maxWidth: .infinity)
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private var hello: some View {
        HStack {
            Text(ReplayGreeting.greeting(Calendar.current.component(.hour, from: Date())))
                .font(.inter(24, .bold))
                .tracking(-0.6)
                .foregroundStyle(Theme.ink)
            Spacer()
            NavigationLink {
                SettingsView()
            } label: {
                ProfileBubble(size: 34)
            }
            .buttonStyle(Pressable())
            .accessibilityLabel("Settings")
        }
    }

    @ViewBuilder
    private var hot: some View {
        let picks = Array(WhatsHot.shared.picks.prefix(12)).map(\.song)
        if !picks.isEmpty {
            SimpleRow(title: "Hot right now") { songs(picks, list: true) }
        }
    }

    @ViewBuilder
    private var state: some View {
        if loading && shelves.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 10)
        }
        if let problem, shelves.isEmpty {
            VStack(spacing: 10) {
                Text("Home didn't load").font(.inter(.headline)).foregroundStyle(Theme.ink)
                Text(problem).font(.inter(.subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                Button("Try again", action: retry).buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Self.side)
        }
    }

    private func songs(_ songs: [Song], list: Bool) -> some View {
        ForEach(songs) { song in
            Button {
                if list { player.play(song, in: songs) } else { player.play(song) }
            } label: {
                SimpleCard(title: song.title, detail: song.artist, cover: song.artworkLarge)
            }
            .buttonStyle(Pressable())
            .contextMenu { SongMenuItems(song: song) }
        }
    }

    private func items(_ items: [ShelfItem]) -> some View {
        ForEach(items) { item in
            switch item {
            case .song(let song):
                Button { player.play(song) } label: {
                    SimpleCard(title: song.title, detail: song.artist, cover: song.artworkLarge)
                }
                .buttonStyle(Pressable())
                .contextMenu { SongMenuItems(song: song) }
            case .list(let list):
                NavigationLink(value: list) {
                    SimpleCard(title: list.title, detail: list.subtitle, cover: list.artworkURL)
                }
                .buttonStyle(Pressable())
            }
        }
    }
}

/// a title and a row of covers you swipe sideways
struct SimpleRow<Cards: View>: View {
    let title: String
    var note: String?
    @ViewBuilder var cards: Cards

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let note {
                    Text(note).font(.inter(12, .medium)).foregroundStyle(Theme.muted)
                }
                Text(title).font(.inter(20, .bold)).tracking(-0.5).foregroundStyle(Theme.ink)
            }
            .lineLimit(1)
            .padding(.horizontal, 16)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) { cards }
                    .padding(.horizontal, 16)
            }
        }
    }
}

struct SimpleCard: View {
    let title: String
    let detail: String
    let cover: URL?

    static let size: CGFloat = 146

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Artwork(url: cover, corner: 4)
                .frame(width: Self.size, height: Self.size)
                .padding(.bottom, 6)
            Text(title).font(.inter(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            Text(detail).font(.inter(12, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .frame(width: Self.size, alignment: .leading)
    }
}

/// up to eight of your things: the liked songs, your playlists, then what you played last
private struct SimpleHomeTiles: View {
    private var library: Library { Library.shared }
    private var player: Player { Player.shared }

    var body: some View {
        let playlists = Array(library.playlists.prefix(3))
        let taken = playlists.count + (library.liked.isEmpty ? 0 : 1)
        let recent = Array(library.recent.prefix(max(8 - taken, 0)))
        let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        LazyVGrid(columns: columns, spacing: 8) {
            if !library.liked.isEmpty {
                NavigationLink {
                    SongsListView(title: "Liked", source: .liked).darkPage()
                } label: {
                    tile("Liked songs") { LikedCoverArt() }
                }
            }
            ForEach(playlists) { playlist in
                NavigationLink {
                    PlaylistView(id: playlist.id).darkPage()
                } label: {
                    tile(playlist.name) { PlaylistMosaic(playlist: playlist, corner: 0) }
                }
            }
            ForEach(recent) { song in
                Button {
                    Haptics.tap()
                    player.play(song, in: library.recent)
                } label: {
                    tile(song.title, on: player.current?.id == song.id) { Artwork(url: song.artworkSmall, corner: 0) }
                }
                .contextMenu { SongMenuItems(song: song) }
            }
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    private func tile<Cover: View>(_ name: String, on: Bool = false, @ViewBuilder cover: () -> Cover) -> some View {
        HStack(spacing: 8) {
            cover()
                .frame(width: 54, height: 54)
                .clipped()
            Text(name)
                .font(.inter(13, .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if on { EqualizerBars(color: Theme.ink, animating: player.isPlaying) }
        }
        .padding(.trailing, 8)
        .frame(height: 54)
        .background(Theme.surfaceStrong)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// the DJ in one line: the big Home starts it from the cover at the top
private struct SimpleDJRow: View {
    private var dj: DJ { DJ.shared }

    var body: some View {
        if dj.isOn {
            DJCard()
        } else {
            Button {
                Task {
                    if let problem = await dj.start() {
                        Toaster.shared.show(problem, icon: "headphones")
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "headphones").font(.system(size: 17, weight: .semibold)).frame(width: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Start your DJ").font(.inter(14, .semibold))
                        Text("A set from what you listen to").font(.inter(12, .medium)).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                    if dj.starting { ProgressView() } else { Image(systemName: "play.fill").font(.system(size: 14, weight: .bold)) }
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(height: 54)
                .background(Theme.surfaceStrong, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(Pressable(scale: 0.98))
            .disabled(dj.starting)
        }
    }
}
