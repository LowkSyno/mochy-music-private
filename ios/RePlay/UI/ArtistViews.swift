import SwiftUI
import UIKit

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
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
        .frame(width: size)
    }
}

/// Where artist and album links go; every navigation stack that can show an artist registers these.
extension View {
    func musicDestinations() -> some View {
        // these pages stay dark, also when a light page (Search) opened them
        navigationDestination(for: ArtistRef.self) { ArtistView(artist: $0).darkPage() }
            .navigationDestination(for: MusicList.self) { list in
                // albums get Mochy's big album page, playlists (and albums in the Simple look) the plain list
                Group {
                    if list.id.hasPrefix("MPRE") && !AppStyle.shared.isSimple(.pages) {
                        AlbumView(list: list)
                    } else {
                        MusicListView(list: list)
                    }
                }
                .darkPage()
            }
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
    /// opened by ArtistPresenter (UIKit) rather than a SwiftUI sheet, so it closes the UIKit way
    var presentedByUIKit = false
    @Environment(\.dismiss) private var dismiss
    @State private var artist: ArtistRef?
    @State private var missing = false

    var body: some View {
        NavigationStack {
            Group {
                if let artist {
                    ArtistView(artist: artist) {
                        if presentedByUIKit { ArtistPresenter.closeTop() } else { dismiss() }
                    }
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
        // a sheet covers the simple bars, so its pages keep their own back buttons
        .environment(\.underBars, false)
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
            present(ArtistSheet(name: name, presentedByUIKit: true))
        }
    }

    /// closes whatever sheet is on top (the artist sheet's back button)
    static func closeTop() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
              var top = window.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        guard top.presentingViewController != nil else { return }
        top.dismiss(animated: true)
    }

    static func present<V: View>(_ view: V) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
              var top = window.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let host = UIHostingController(rootView: view.preferredColorScheme(.dark))
        host.overrideUserInterfaceStyle = .dark
        host.view.backgroundColor = UIColor(Theme.night)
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
        .barRoom(20)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Artists")
    }
}
