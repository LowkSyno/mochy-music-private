import SwiftUI
import UIKit

/// An artist: their photo, top songs, albums and singles, videos, and artists like them.
struct ArtistView: View {
    let artist: ArtistRef
    @State private var page: ArtistPage?
    @State private var problem: String?
    @State private var aboutOpen = false
    @State private var starting = false

    private var player: Player { Player.shared }
    private var name: String { page?.artist.name ?? artist.name }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                hero
                if let page {
                    content(page)
                } else if let problem {
                    VStack(spacing: 10) {
                        Text("This page didn't load").font(.inter(.headline))
                        Text(problem).font(.inter(.subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        Button("Try again") { Task { await load() } }.buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(20)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 20)
                }
            }
        }
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let url = URL(string: "https://music.youtube.com/channel/\(artist.id)") {
                    ShareLink(item: url, message: Text(name)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .task { await load() }
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { geo in
                AsyncImage(url: page?.bannerURL ?? artist.artworkURL, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Theme.gradient.opacity(0.3)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
            }
            LinearGradient(colors: [.clear, Theme.background.opacity(0.55), Theme.background],
                           startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                Text(name)
                    .font(.inter(42, .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                if let subtitle = page?.artist.subtitle ?? artist.subtitle {
                    Text(subtitle).font(.inter(.subheadline, .medium)).foregroundStyle(Color.white.opacity(0.75))
                }
                followButton.padding(.top, 6)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.bottom, 4)
        }
        .frame(height: 380)
    }

    private var followButton: some View {
        let following = FollowedArtists.shared.isFollowing(artist.id)
        return Button {
            // keep the square photo from search when there is one; the page's own photo is a wide banner
            FollowedArtists.shared.toggle(ArtistRef(id: artist.id, name: name, subtitle: page?.artist.subtitle ?? artist.subtitle,
                                                    thumbnail: artist.thumbnail ?? page?.artist.thumbnail))
        } label: {
            Text(following ? "Following" : "Follow")
                .font(.inter(.footnote, .bold))
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(Capsule().stroke(Color.white.opacity(following ? 0.35 : 0.8), lineWidth: 1.2))
                .foregroundStyle(.white)
        }
        .buttonStyle(Pressable())
    }

    @ViewBuilder private func content(_ page: ArtistPage) -> some View {
        HStack(spacing: 10) {
            Button { Task { await start(page, shuffle: false) } } label: {
                Pill(title: "Play", icon: "play.fill", iconColor: .black, filled: true)
            }
            Button { Task { await start(page, shuffle: true) } } label: {
                Pill(title: "Shuffle", icon: "shuffle")
            }
            Button { Task { await radio(page) } } label: {
                Pill(title: "Radio", icon: "dot.radiowaves.left.and.right")
            }
            if starting { ProgressView().padding(.leading, 4) }
        }
        .buttonStyle(Pressable())
        .disabled(page.topSongs.isEmpty || starting)
        .padding(.horizontal, 20)

        if !page.topSongs.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(title: "Top songs")
                    if let all = page.allSongs {
                        NavigationLink(value: all) {
                            Text("See all").font(.inter(.subheadline, .semibold)).foregroundStyle(Theme.accent)
                        }
                    }
                }
                let top = Array(page.topSongs.prefix(5))
                ForEach(top.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        Text("\(i + 1)")
                            .font(.inter(.subheadline, .bold).monospacedDigit())
                            .foregroundStyle(Theme.muted)
                            .frame(width: 18)
                        SongRow(song: top[i]) { player.play(top[i], in: page.topSongs) }
                    }
                    .padding(.vertical, 3)
                }
            }
            .padding(.horizontal, 20)
        }

        ForEach(page.shelves) { shelf in
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: shelf.title).padding(.horizontal, 20)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(shelf.items) { item in
                            switch item {
                            case .song(let song):
                                SongCard(song: song) { player.play(song) }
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

        if !page.similar.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Fans also like").padding(.horizontal, 20)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(page.similar) { other in
                            NavigationLink(value: other) { ArtistBubble(artist: other) }
                                .buttonStyle(Pressable())
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }

        if let about = page.about {
            VStack(alignment: .leading, spacing: 8) {
                Text("About").font(.inter(.headline))
                Text(about)
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(aboutOpen ? nil : 4)
                if !aboutOpen {
                    Text("More").font(.inter(.subheadline, .semibold)).foregroundStyle(Theme.accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .card()
            .padding(.horizontal, 20)
            .onTapGesture { withAnimation(.easeInOut(duration: 0.25)) { aboutOpen.toggle() } }
        }

        Text("From YouTube Music")
            .font(.inter(.caption2))
            .foregroundStyle(Theme.muted.opacity(0.6))
            .frame(maxWidth: .infinity)
    }

    private func load() async {
        problem = nil
        do {
            page = try await YouTube.shared.artist(artist.id)
        } catch {
            problem = error.localizedDescription
        }
    }

    /// Play / Shuffle: every song when YouTube has the full list, the top songs otherwise
    private func start(_ page: ArtistPage, shuffle: Bool) async {
        starting = true
        defer { starting = false }
        var songs = page.topSongs
        if let all = page.allSongs, let full = try? await YouTube.shared.songs(of: all), full.count > songs.count {
            songs = full
        }
        player.playAll(songs, shuffle: shuffle)
    }

    /// the artist's radio: their songs and songs like them, endlessly
    private func radio(_ page: ArtistPage) async {
        starting = true
        defer { starting = false }
        if let id = page.radioId, let songs = try? await YouTube.shared.mix(id), !songs.isEmpty {
            player.playAll(songs)
        } else if let first = page.topSongs.first {
            // a single song starts YouTube Music's radio after it
            player.play(first)
        }
    }
}

/// a round artist photo with the name under it
struct ArtistBubble: View {
    let artist: ArtistRef
    var size: CGFloat = 112

    var body: some View {
        VStack(spacing: 8) {
            Artwork(url: artist.artworkURL, corner: 0)
                .frame(width: size, height: size)
                .clipShape(Circle())
            Text(artist.name)
                .font(.inter(.subheadline, .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .frame(width: size)
    }
}

/// Where artist and album links go; every navigation stack that can show an artist registers these.
extension View {
    func musicDestinations() -> some View {
        navigationDestination(for: ArtistRef.self) { ArtistView(artist: $0) }
            .navigationDestination(for: MusicList.self) { MusicListView(list: $0) }
    }
}

/// what the player asks for when you tap the artist's name
struct ArtistLookup: Identifiable {
    let id = UUID()
    let name: String
}

/// The artist from the player: finds them by name, then shows their page in its own sheet.
struct ArtistSheet: View {
    let name: String
    @State private var artist: ArtistRef?
    @State private var missing = false

    var body: some View {
        NavigationStack {
            Group {
                if let artist {
                    ArtistView(artist: artist)
                } else if missing {
                    ContentUnavailableView("Couldn't find \(name)", systemImage: "person.crop.circle.badge.questionmark",
                                           description: Text("YouTube Music has no artist page by that name"))
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.background.ignoresSafeArea())
                }
            }
            .musicDestinations()
        }
        .task {
            guard artist == nil else { return }
            artist = await YouTube.shared.findArtist(named: name)
            missing = artist == nil
        }
    }
}

/// Opens an artist from anywhere (a song's menu, a list, the queue) on top of whatever is on screen.
@MainActor
enum ArtistPresenter {
    static func show(named name: String) {
        guard !name.isEmpty else { return }
        // let the menu that asked finish closing first
        Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            present(ArtistSheet(name: name))
        }
    }

    private static func present<V: View>(_ view: V) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
              var top = window.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let host = UIHostingController(rootView: view.preferredColorScheme(.dark))
        host.overrideUserInterfaceStyle = .dark
        host.view.backgroundColor = UIColor(Theme.background)
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 30
        }
        top.present(host, animated: true)
    }
}

/// Library → Artists: everyone you follow
struct FollowedArtistsView: View {
    private var following: FollowedArtists { FollowedArtists.shared }
    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 16)]

    var body: some View {
        ScrollView {
            if following.artists.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "music.mic").font(.system(size: 40)).foregroundStyle(Theme.gradient)
                    Text("No artists yet").font(.inter(.headline))
                    Text("Open an artist (search, or tap their name in the player) and tap Follow.")
                        .font(.inter(.subheadline))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(24)
                .card()
                .padding(20)
            } else {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(following.artists) { artist in
                        NavigationLink(value: artist) {
                            ArtistBubble(artist: artist, size: 100)
                        }
                        .buttonStyle(Pressable())
                        .contextMenu {
                            Button(role: .destructive) { following.toggle(artist) } label: {
                                Label("Unfollow", systemImage: "person.badge.minus")
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Artists")
    }
}
