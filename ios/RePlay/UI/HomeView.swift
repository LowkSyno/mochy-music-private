import SwiftUI

struct HomeView: View {
    @Binding var tab: AppTab
    @State private var shelves: [Shelf] = []
    @State private var loading = false
    @State private var problem: String?

    private var library: Library { Library.shared }
    private var social: Social { Social.shared }
    private var player: Player { Player.shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    header
                    DJCard()
                    if !social.listeningNow.isEmpty {
                        friendsPlaying
                    }
                    if !library.recent.isEmpty {
                        songShelf(title: "Jump back in", songs: Array(library.recent.prefix(15)), playsAsList: true)
                    }
                    PodcastHomeShelf()
                    if !library.liked.isEmpty {
                        likedMix
                    }
                    ForEach(shelves) { shelf in
                        shelfView(shelf)
                    }
                    if loading && shelves.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    }
                    if let problem, shelves.isEmpty {
                        VStack(spacing: 10) {
                            Text("Home didn't load").font(.headline)
                            Text(problem).font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                            Button("Try again") { Task { await load() } }
                                .buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(20)
                        .card()
                        .padding(.horizontal, 20)
                    }
                    Text("Re:Play · built on Mochy Music by realidkroo")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted.opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
                .padding(.vertical, 12)
            }
            .contentMargins(.bottom, 96, for: .scrollContent)
            .background(Theme.background.ignoresSafeArea())
            .refreshable { await load() }
            .task {
                if shelves.isEmpty { await load() }
            }
            .navigationDestination(for: MusicList.self) { list in
                MusicListView(list: list)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func load() async {
        loading = true
        problem = nil
        do {
            let fresh = try await YouTube.shared.home()
            withAnimation(.easeOut(duration: 0.3)) { shelves = fresh }
        } catch {
            problem = error.localizedDescription
        }
        loading = false
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        case 18..<23: return "Good evening"
        default: return "Late night vibes"
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting).font(.subheadline.weight(.medium)).foregroundStyle(Theme.muted)
                Text("Re:Play")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.gradient)
            }
            Spacer()
            Button {
                tab = .friends
            } label: {
                HStack(spacing: -10) {
                    ForEach(social.online.prefix(3)) { friend in
                        Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 32)
                            .overlay(Circle().stroke(Theme.background, lineWidth: 2))
                    }
                    ZStack {
                        Circle().fill(Theme.surfaceStrong).frame(width: 36, height: 36)
                        Image(systemName: "person.2.fill").font(.footnote).foregroundStyle(.white)
                    }
                    .padding(.leading, social.online.isEmpty ? 0 : 14)
                }
            }
            .buttonStyle(Pressable())
        }
        .padding(.horizontal, 20)
    }

    private var friendsPlaying: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Friends are playing", subtitle: "Tap to listen along")
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(social.listeningNow) { friend in
                        if let song = friend.listening {
                            Button {
                                FriendsActions.playAlong(friend)
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Artwork(url: song.artworkLarge, corner: 16)
                                        .frame(width: 140, height: 140)
                                        .overlay(alignment: .bottomLeading) {
                                            HStack(spacing: 6) {
                                                Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 26)
                                                EqualizerBars(color: .white)
                                            }
                                            .padding(6)
                                            .background(.ultraThinMaterial, in: Capsule())
                                            .padding(8)
                                        }
                                    Text(song.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(friend.profile.name).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                                .frame(width: 140)
                            }
                            .buttonStyle(Pressable())
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var likedMix: some View {
        Button {
            player.playAll(library.liked, shuffle: true)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.gradient)
                    Image(systemName: "heart.fill").font(.title2).foregroundStyle(.black.opacity(0.8))
                }
                .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Shuffle your likes").font(.headline)
                    Text("\(library.liked.count) songs you hearted").font(.subheadline).foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "shuffle").font(.headline).foregroundStyle(Theme.accent)
            }
            .padding(12)
            .card(20)
        }
        .buttonStyle(Pressable(scale: 0.97))
        .padding(.horizontal, 20)
    }

    private func songShelf(title: String, songs: [Song], playsAsList: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: title).padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(songs) { song in
                        SongCard(song: song) {
                            if playsAsList { player.play(song, in: songs) } else { player.play(song) }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func shelfView(_ shelf: Shelf) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: shelf.title).padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(shelf.items) { item in
                        switch item {
                        case .song(let song):
                            SongCard(song: song) { player.play(song) }
                        case .list(let list):
                            NavigationLink(value: list) {
                                ListCard(list: list)
                            }
                            .buttonStyle(Pressable())
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}

struct SongCard: View {
    let song: Song
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                Artwork(url: song.artworkLarge, corner: 14)
                    .frame(width: 140, height: 140)
                Text(song.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(song.artist).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .frame(width: 140, alignment: .leading)
            .foregroundStyle(.white)
        }
        .buttonStyle(Pressable())
        .contextMenu { SongMenuItems(song: song) }
    }
}

struct ListCard: View {
    let list: MusicList

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Artwork(url: list.artworkURL, corner: 14)
                .frame(width: 140, height: 140)
            Text(list.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(list.subtitle).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .frame(width: 140, alignment: .leading)
        .foregroundStyle(.white)
    }
}
