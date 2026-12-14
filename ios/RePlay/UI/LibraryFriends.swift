import SwiftUI

// The Library's friends shelf: what your friends are playing right now (tap to play it too),
// your Blends, and a page of each friend's most played songs.

private struct LibraryFriendID: Identifiable {
    let id: String
}

/// "With friends" under the library cards. Only there once you're signed in and have friends.
struct LibraryFriendsShelf: View {
    @State private var opened: LibraryFriendID?

    private var social: Social { Social.shared }

    var body: some View {
        if social.state == .ready, !social.friends.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("With friends")
                        .font(.inter(20, .bold))
                        .tracking(-0.6)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if !social.listeningNow.isEmpty {
                        Text("\(social.listeningNow.count) listening")
                            .font(.inter(13, .medium))
                            .foregroundStyle(LibraryLook.secondary)
                    }
                }
                if !social.listeningNow.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(social.listeningNow) { friend in
                                if let song = friend.listening {
                                    FriendNowTile(friend: friend, song: song, avatar: social.avatars[friend.id]) {
                                        opened = LibraryFriendID(id: friend.id)
                                    }
                                }
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
                LibraryCardGrid {
                    NavigationLink {
                        FriendsPicksView().darkPage()
                    } label: {
                        LibraryCategoryCard(title: "Friends' picks", count: social.friends.count,
                                            covers: social.friends.prefix(4).compactMap { $0.listening?.artworkSmall })
                    }
                    NavigationLink {
                        LibraryBlendsView().darkPage()
                    } label: {
                        let blends = BlendStore.playlists
                        LibraryCategoryCard(title: "Blends", count: blends.count,
                                            covers: blends.prefix(2).flatMap(\.covers))
                    }
                }
                .buttonStyle(Pressable(scale: 0.97))
            }
            .padding(.top, 28)
            .sheet(item: $opened) { friend in
                FriendSheet(friendId: friend.id)
                    .darkSheet()
            }
        }
    }
}

/// One friend playing something: the cover, their picture tucked in its corner, then the song.
/// Tap plays it for you too; hold for their card.
private struct FriendNowTile: View {
    let friend: Friend
    let song: Song
    let avatar: Data?
    let openFriend: () -> Void

    private var player: Player { Player.shared }

    var body: some View {
        Button {
            Haptics.tap()
            player.play(song)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Artwork(url: song.artworkSmall, corner: 14)
                    .frame(width: 132, height: 132)
                    .overlay(alignment: .bottomLeading) {
                        Avatar(name: friend.profile.name, data: avatar, size: 34)
                            .padding(3)
                            .background(Circle().fill(Theme.background))
                            .offset(x: -6, y: 8)
                    }
                    .overlay(alignment: .topTrailing) {
                        if player.current?.id == song.id {
                            Image(systemName: "waveform")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(6)
                                .background(Circle().fill(.black.opacity(0.55)))
                                .padding(6)
                        }
                    }
                    .padding(.bottom, 6)
                Text(friend.profile.name)
                    .font(.inter(12, .semibold))
                    .foregroundStyle(LibraryLook.secondary)
                    .lineLimit(1)
                Text(song.title)
                    .font(.inter(14, .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.inter(12, .medium))
                    .foregroundStyle(LibraryLook.secondary)
                    .lineLimit(1)
            }
            .frame(width: 132, alignment: .leading)
        }
        .buttonStyle(Pressable())
        .contextMenu {
            Button { player.play(song) } label: { Label("Play \(song.title)", systemImage: "play.fill") }
            Button { openFriend() } label: { Label("Open \(friend.profile.name)", systemImage: "person.crop.circle") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(friend.profile.name) is listening to \(song.title) by \(song.artist)")
        .accessibilityHint("Plays it for you too")
    }
}

/// Library → Friends' picks: every friend's most played songs, a few each, newest friend first
struct FriendsPicksView: View {
    @State private var tastes: [String: [TasteSong]] = [:]
    @State private var loading = true
    @State private var failed = false

    private var social: Social { Social.shared }
    private var player: Player { Player.shared }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if loading {
                    ProgressView().tint(.white).frame(maxWidth: .infinity).padding(40)
                } else if failed {
                    LibraryEmptyState(text: "Couldn't reach your friends right now. Pull to try again.")
                } else if social.friends.allSatisfy({ (tastes[$0.id] ?? []).isEmpty }) {
                    LibraryEmptyState(text: "Your friends haven't played enough yet. Their top songs show up here.")
                } else {
                    ForEach(social.friends) { friend in
                        let songs = (tastes[friend.id] ?? []).prefix(8).map(\.song)
                        if !songs.isEmpty {
                            section(friend, songs: Array(songs))
                        }
                    }
                }
            }
            .padding(.horizontal, LibraryLook.padding)
            .padding(.top, 8)
        }
        .refreshable { await load() }
        .barRoom(24)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Friends' picks")
        .task { await load() }
    }

    private func section(_ friend: Friend, songs: [Song]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 30)
                Text(friend.profile.name)
                    .font(.inter(17, .bold))
                    .tracking(-0.4)
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    Haptics.tap()
                    if let first = songs.first { player.play(first, in: songs) }
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(.white))
                }
                .buttonStyle(Pressable())
                .accessibilityLabel("Play \(friend.profile.name)'s picks")
            }
            .padding(.top, 22)
            .padding(.bottom, 6)
            ForEach(songs) { song in
                SongRow(song: song) { player.play(song, in: songs) }
            }
        }
    }

    private func load() async {
        let ids = social.friends.map(\.id)
        if let got = await social.tastes(of: ids) {
            tastes = got
            failed = false
        } else if tastes.isEmpty {
            failed = true
        }
        loading = false
    }
}

/// Library → Blends: the Blends you saved, and a way to make a new one
struct LibraryBlendsView: View {
    @State private var makeBlend = false

    var body: some View {
        let blends = BlendStore.playlists
        ScrollView {
            VStack(spacing: 18) {
                if blends.isEmpty {
                    LibraryEmptyState(text: "Mix your taste with your friends'. A Blend you save gets fresh songs every day.")
                } else {
                    VStack(spacing: 10) {
                        ForEach(blends) { list in
                            NavigationLink {
                                PlaylistView(id: list.id)
                            } label: {
                                LibraryWideCard(title: list.name, count: list.songs.count, covers: list.covers)
                            }
                        }
                    }
                    .buttonStyle(Pressable(scale: 0.97))
                }
                LibraryManagePill(text: "Make a Blend") { makeBlend = true }
            }
            .padding(.horizontal, LibraryLook.padding)
            .padding(.top, 8)
        }
        .barRoom(24)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Blends")
        .sheet(isPresented: $makeBlend) { BlendPickerSheet() }
    }
}
