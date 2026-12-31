import SwiftUI
import UIKit

// The artist page, copied from the Android app's ArtistScreen: the photo fills the top and slides
// away slower than the list (Apple Music's still and moving banner fade in over it when Apple has
// them), the name or Apple's logo of it, "Verified artist", subscribers and monthly audience, Play
// and ♡, a card with their latest release that swipes over to their bio, then top songs, albums,
// singles, videos, playlists, similar artists, the songs of theirs you have, and About.

/// how far the page sits in from the screen's edges, like Android's PlaylistInset
private let pageInset: CGFloat = 36

struct ArtistView: View {
    let artist: ArtistRef
    /// set when this page is the first thing in a sheet: the back button closes the sheet
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: ArtistPage?
    @State private var problem: String?
    /// Apple Music's art; set means Apple knows an artist by exactly this name
    @State private var appleArt: AppleArtistArt?
    @State private var logo: UIImage?
    @State private var logoAspect: Double = 1
    @State private var still: UIImage?
    @State private var photo: UIImage?
    @State private var motionReady = false
    @State private var tint: Color = Theme.background
    @State private var screenHeight: CGFloat = 820
    @State private var collapsed = false
    @State private var aboutOpen = false
    @State private var starting = false
    @State private var customizing = false
    @State private var accent: Color?

    private var player: Player { Player.shared }
    private var name: String { page?.artist.name ?? artist.name }
    /// what the ReEditor made of this page
    private var key: String { RePageKind.artist.key(artist.id) }
    private var look: AlbumLook { AlbumExtras.shared.look(key) }
    private var dressed: Bool { AlbumExtras.shared.looks[key] != nil }
    private var ink: Color { look.primaryColor ?? .white }
    private var ground: Color { look.backgroundColor ?? tint }
    /// the banner: 60% of the screen, like Android
    private var band: CGFloat { screenHeight * 0.6 }
    private var photoURL: URL? { Song.sized(page?.banner ?? artist.thumbnail, 1200) }
    /// with only YouTube's photo behind it, the round photo would just repeat the banner
    private var showsAvatar: Bool { still != nil || (motionReady && !reduceMotion) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if dressed { dressedHeader } else { header }
                    releasePager(reader).padding(.top, 20)
                    if let page {
                        shelves(page)
                        librarySongs
                        if let about = page.about {
                            aboutSection(about).padding(.top, 30).id("about")
                        }
                    } else if let problem {
                        VStack(spacing: 10) {
                            Text("This page didn't load").font(.inter(.headline))
                            Text(problem).font(.inter(.subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                            Button("Try again") { Task { await load() } }.buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(20)
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 28)
                    }
                    Color.clear.frame(height: 50)
                }
            }
            .coordinateSpace(name: "artistPage")
        }
        .barRoom(20)
        .environment(\.albumInk, dressed ? look.ink : AlbumInk())
        .background {
            if dressed {
                DressedBack(look: look, cover: still ?? photo, motion: reduceMotion ? nil : appleArt?.motion, band: band, page: ground)
            } else {
                tint.ignoresSafeArea()
            }
        }
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) { topBar }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screenHeight = max($0, 500) }
        .toolbar(.hidden, for: .navigationBar)
        .background(SwipeBackEnabler())
        .modifier(RePageTheme(look: look, songs: page?.topSongs ?? []))
        .fullScreenCover(isPresented: $customizing, onDismiss: { AlbumExtras.shared.remember(songs: page?.topSongs ?? [], of: key) }) {
            ReEditorSheet(albumId: key, title: name, cover: still ?? photo, songs: page?.topSongs ?? [], artist: stats, autoPage: tint, autoButton: accent,
                          motion: reduceMotion ? nil : appleArt?.motion,
                          info: RePageInfo(key: key, pageId: artist.id, kind: .artist, title: name, cover: artist.thumbnail ?? page?.artist.thumbnail),
                          logo: logo)
        }
        .task { if page == nil { await load() } }
        .task(id: name) { await loadAppleArt() }
        .task(id: photoURL) { await loadPhoto() }
    }

    // MARK: - the top

    private var topBar: some View {
        HStack(spacing: 0) {
            Button {
                if let onClose { onClose() } else { dismiss() }
            } label: {
                Image(systemName: onClose == nil ? "chevron.left" : "chevron.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ink)
                    .frame(width: 36, height: 36)
                    .glassBubble(Circle(), fallback: Color.black.opacity(0.3), interactive: false)
                    // a finger-sized spot to hit, bigger than the circle you see
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Pressable())
            .padding(.leading, -4)
            .accessibilityLabel(onClose == nil ? "Back" : "Close")
            Text(name)
                .font(.inter(19, .bold))
                .tracking(-0.76)
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .opacity(collapsed ? 1 : 0)
                .offset(y: collapsed ? 0 : 10)
            Spacer(minLength: 0)
            NavigationLink { ProfileView() } label: { ProfileBubble(size: 34) }
                .buttonStyle(Pressable())
                .accessibilityLabel("Your profile")
        }
        .padding(.horizontal, 24)
        .frame(height: 47)
        .padding(.top, 6)
        .background {
            // once the name has gone under it, the bar fills in with the page's colour, from behind the
            // clock down to just under the bar (sized by padding: ignoring the safe area left it too short)
            LinearGradient(stops: [.init(color: ground, location: 0), .init(color: ground, location: 0.7),
                                   .init(color: ground.opacity(0.9), location: 0.8), .init(color: ground.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -120)
                .padding(.bottom, -36)
                .opacity(collapsed ? 1 : 0)
                .animation(.easeOut(duration: 0.25), value: collapsed)
                .allowsHitTesting(false)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            avatar
            artistName.padding(.top, 14)
            if verified {
                verifiedBadge.padding(.top, 8).transition(.opacity)
            }
            if !stats.isEmpty {
                Text(stats)
                    .font(.inter(11, .semibold))
                    .tracking(-0.22)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .padding(.top, 4)
            }
            actions.padding(.top, 14)
        }
        .foregroundStyle(.white)
        .padding(.leading, pageInset - 3)
        .padding(.trailing, pageInset)
        .padding(.top, band * 0.45)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) { banner }
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.frame(in: .named("artistPage")).minY < -band * 0.62
        } action: { past in
            withAnimation(.spring(response: 0.42, dampingFraction: past ? 0.7 : 0.9)) { collapsed = past }
        }
    }

    /// the top of a page dressed up in the ReEditor: its own artwork, title, drawing and stickers, like an album's
    private var dressedHeader: some View {
        VStack(alignment: look.stackSide, spacing: 0) {
            RePageTitle(title: name, look: look, band: band, logo: logo)
            if !stats.isEmpty {
                Text(stats)
                    .font(ReFonts.shared.font(look.bodyFont, size: 12) ?? .inter(12, .semibold))
                    .foregroundStyle(look.secondaryColor ?? .white.opacity(0.8))
                    .lineLimit(1)
                    .padding(.top, 8)
            }
            actions.padding(.top, 16)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, pageInset)
        .padding(.top, 110)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, minHeight: band * 0.975, alignment: Alignment(horizontal: look.stackSide, vertical: .bottom))
        .background(alignment: .top) {
            DressedBackdrop(look: look, cover: still ?? photo, motion: appleArt?.motion, band: band, page: ground, space: "artistPage", live: !collapsed)
        }
        .onGeometryChange(for: Bool.self) { $0.frame(in: .named("artistPage")).maxY < 120 } action: { past in
            withAnimation(.spring(response: 0.42, dampingFraction: past ? 0.7 : 0.9)) { collapsed = past }
        }
    }

    /// YouTube's photo, then Apple's still and moving banner over it; follows the list at 80% speed
    private var banner: some View {
        GeometryReader { geo in
            let y = geo.frame(in: .named("artistPage")).minY
            let pull = max(y, 0)
            let lifted = max(-y, 0)
            let size = CGSize(width: geo.size.width, height: band + pull)
            let moving = appleArt?.motion != nil && motionReady && !reduceMotion
            ZStack {
                // the pictures fade right out once the video plays: the video can end up drawn under them,
                // and a picture over the top of it left a hard line across the banner
                ZStack {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFill()
                            .frame(width: size.width, height: size.height).clipped()
                    } else {
                        Color.white.opacity(0.04)
                    }
                    if let still {
                        Image(uiImage: still).resizable().scaledToFill()
                            .frame(width: size.width, height: size.height).clipped()
                            .transition(.opacity)
                    }
                }
                .opacity(moving ? 0 : 1)
                if let motion = appleArt?.motion, !reduceMotion {
                    LoopingVideo(url: motion, onReady: {
                        withAnimation(.easeOut(duration: 0.6)) { motionReady = true }
                    })
                    .frame(width: size.width, height: size.height)
                    .opacity(motionReady ? 1 : 0)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .overlay { scrims }
            .offset(y: -pull + lifted * 0.2)
        }
        .frame(height: band)
    }

    /// a little dim for the white text, darker under the clock, and the foot sinking into the page
    private var scrims: some View {
        ZStack {
            Color.black.opacity(0.14)
            LinearGradient(stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.3)],
                           startPoint: .top, endPoint: .bottom)
            LinearGradient(stops: [.init(color: tint.opacity(0), location: 0.42),
                                   .init(color: tint.opacity(0.55), location: 0.71),
                                   .init(color: tint.opacity(0.92), location: 0.9),
                                   .init(color: tint, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    @ViewBuilder private var avatar: some View {
        if showsAvatar {
            AsyncImage(url: Song.sized(artist.thumbnail ?? page?.artist.thumbnail, 544)) { phase in
                if case .success(let image) = phase { image.resizable().scaledToFill() } else { Color(white: 0.16) }
            }
            .frame(width: 96, height: 96)
            .clipShape(Circle())
            .transition(.opacity)
        } else {
            // its room stays, so the name doesn't jump when the circle arrives
            Color.clear.frame(width: 96, height: 96)
        }
    }

    /// Apple Music's logo of the name when it has one (fitted in 260 × 72), the name until then
    @ViewBuilder private var artistName: some View {
        if let logo {
            let aspect = min(max(logoAspect, 0.6), 12)
            let width = min(260, 72 * aspect)
            Image(uiImage: logo)
                .resizable()
                .scaledToFit()
                .frame(width: width, height: width / aspect, alignment: .bottomLeading)
                .accessibilityLabel(name)
                .accessibilityAddTraits(.isHeader)
                .transition(.opacity)
        } else {
            Text(name)
                .font(.inter(36, .bold))
                .tracking(-2.16)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .transition(.opacity)
        }
    }

    /// The check mark is for real artists only: Apple Music has to have them by exactly this name (almost everyone is on
    /// Apple through a distributor, so that alone isn't enough) and YouTube Music has to show a real following, 50K+
    /// subscribers or 250K+ monthly audience. SHADØWRE always has it.
    private var verified: Bool {
        if ArtistCheck.alwaysVerified(name) { return true }
        guard appleArt != nil else { return false }
        let subscribers = ArtistCheck.count(page?.subscribers) ?? 0
        let monthly = ArtistCheck.count(page?.monthly) ?? 0
        return subscribers >= 50_000 || monthly >= 250_000
    }

    private var verifiedBadge: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.seal.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color(red: 0.11, green: 0.11, blue: 0.11), Color(red: 0.49, green: 0.89, blue: 0.66))
                .font(.system(size: 20))
                .frame(width: 22, height: 22)
            Text("Verified artist")
                .font(.inter(15, .bold))
                .tracking(-0.6)
        }
        .accessibilityElement(children: .combine)
    }

    /// "40.5M subscribers · 251M monthly audience"
    private var stats: String {
        var parts: [String] = []
        if let subscribers = page?.subscribers?.trimmingCharacters(in: .whitespaces), !subscribers.isEmpty {
            let worded = subscribers.contains { $0.isLetter && !"KMBkmb".contains($0) }
            parts.append(worded ? subscribers : "\(subscribers) subscribers")
        }
        if let monthly = page?.monthly?.trimmingCharacters(in: .whitespaces), !monthly.isEmpty {
            parts.append(monthly.filter(\.isLetter).count > 2 ? monthly : "\(monthly) monthly listeners")
        }
        if parts.isEmpty, let subtitle = page?.artist.subtitle ?? artist.subtitle { parts.append(subtitle) }
        return parts.joined(separator: " · ")
    }

    private var actions: some View {
        let following = FollowedArtists.shared.isFollowing(artist.id)
        return HStack(spacing: 0) {
            Button { Task { await start(shuffle: false) } } label: {
                RePlayLabel(look: look, auto: dressed ? accent : nil)
            }
            .buttonStyle(Pressable())
            .disabled((page?.topSongs.isEmpty ?? true) || starting)
            Spacer().frame(width: 9)
            AlbumCircleButton(icon: following ? "heart.fill" : "heart", ambient: dressed, corner: look.buttonShape.corner) {
                // keep the square photo from search when there is one; the page's own photo is a wide banner
                FollowedArtists.shared.toggle(ArtistRef(id: artist.id, name: name, subtitle: page?.artist.subtitle ?? artist.subtitle,
                                                        thumbnail: artist.thumbnail ?? page?.artist.thumbnail))
            }
            .accessibilityLabel(following ? "Following" : "Follow")
            AlbumCircleButton(icon: "slider.horizontal.3", ambient: dressed, corner: look.buttonShape.corner) { customizing = true }
                .padding(.leading, 6)
                .accessibilityLabel("Open the ReEditor")
            if starting { ProgressView().padding(.leading, 10) }
        }
    }

    // MARK: - the latest release card, which swipes over to the bio

    private struct Release {
        let list: MusicList
        let label: String
        let kind: String
        let year: String?
    }

    /// their newest album or single: the newest year wins, albums before singles when it's a tie
    private var release: Release? {
        guard let page else { return nil }
        var candidates: [(list: MusicList, single: Bool, year: Int)] = []
        for (index, shelf) in page.shelves.filter(Self.isAlbumShelf).enumerated() {
            for item in shelf.items.prefix(8) {
                if case .list(let list) = item { candidates.append((list, index > 0, Self.year(list.subtitle) ?? 0)) }
            }
        }
        guard let best = candidates.enumerated().max(by: { a, b in
            a.element.year != b.element.year ? a.element.year < b.element.year : a.offset > b.offset
        })?.element else { return nil }
        let thisYear = Calendar.current.component(.year, from: Date())
        return Release(list: best.list, label: best.year >= thisYear ? "New release" : "Latest release",
                       kind: best.single ? "Single" : "Album", year: best.year > 0 ? String(best.year) : nil)
    }

    @ViewBuilder private func releasePager(_ reader: ScrollViewProxy) -> some View {
        let release = self.release
        let bio = page?.about
        let both = release != nil && bio != nil
        if release != nil || bio != nil {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    if let release {
                        releaseCard(release)
                            .containerRelativeFrame(.horizontal)
                    }
                    if let bio {
                        Button {
                            withAnimation(.easeInOut(duration: 0.45)) { reader.scrollTo("about", anchor: .top) }
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("About \(name)").font(.inter(13, .semibold)).tracking(-0.26).lineLimit(1)
                                Text(bio)
                                    .font(.inter(12, .medium))
                                    .lineSpacing(3)
                                    .foregroundStyle(ink.opacity(0.74))
                                    .lineLimit(3)
                                    .multilineTextAlignment(.leading)
                            }
                            .foregroundStyle(ink)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .artistCard()
                        }
                        .buttonStyle(Pressable(scale: 0.98))
                        .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.leading, pageInset - 3, for: .scrollContent)
            .contentMargins(.trailing, both ? 44 : pageInset - 3, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .defaultScrollAnchor(.leading)
        }
    }

    private func releaseCard(_ release: Release) -> some View {
        let saved = AlbumExtras.shared.savedPlaylist(for: release.list.id) != nil
        return ZStack(alignment: .bottomTrailing) {
            NavigationLink(value: release.list) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(release.label).font(.inter(13, .semibold)).tracking(-0.26).lineLimit(1)
                        Spacer()
                        if let year = release.year {
                            Text(year).font(.inter(11, .semibold)).foregroundStyle(ink.opacity(0.7))
                        }
                    }
                    HStack(spacing: 11) {
                        Artwork(url: release.list.artworkURL, corner: 9).frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(release.list.title).font(.inter(15, .bold)).tracking(-0.45).lineLimit(1)
                            Text(release.kind).font(.inter(11.5, .medium)).foregroundStyle(ink.opacity(0.6)).lineLimit(1)
                        }
                        Spacer(minLength: 78)
                    }
                }
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .artistCard()
            }
            .buttonStyle(Pressable(scale: 0.98))
            HStack(spacing: 4) {
                AlbumCircleButton(icon: "play.fill") { Task { await playRelease(release.list) } }
                    .accessibilityLabel("Play \(release.list.title)")
                AlbumCircleButton(icon: saved ? "checkmark" : "plus") { Task { await saveRelease(release.list) } }
                    .accessibilityLabel(saved ? "Saved" : "Save as a playlist")
            }
            .padding(.trailing, 14)
            .padding(.bottom, 18)
        }
    }

    // MARK: - shelves

    private static func isAlbumShelf(_ shelf: Shelf) -> Bool {
        if case .list(let list) = shelf.items.first { return list.id.hasPrefix("MPRE") }
        return false
    }

    private static func isPlaylistShelf(_ shelf: Shelf) -> Bool {
        if case .list(let list) = shelf.items.first { return !list.id.hasPrefix("MPRE") }
        return false
    }

    private static func isVideoShelf(_ shelf: Shelf) -> Bool {
        !shelf.items.isEmpty && shelf.items.allSatisfy { if case .song = $0 { true } else { false } }
    }

    private static func year(_ text: String) -> Int? {
        text.components(separatedBy: "•").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.first { $0 > 1900 && $0 < 2200 }
    }

    @ViewBuilder private func shelves(_ page: ArtistPage) -> some View {
        if !page.topSongs.isEmpty { topSongs(page) }
        let albums = page.shelves.filter(Self.isAlbumShelf)
        ForEach(Array(albums.enumerated()), id: \.element.id) { index, shelf in
            coverShelf(title: index == 0 ? "Albums" : index == 1 ? "Singles & EPs" : shelf.title, items: shelf.items)
        }
        ForEach(page.shelves.filter(Self.isVideoShelf)) { shelf in
            videoShelf(title: shelf.title.lowercased().contains("live") ? "Concert" : "Videos", songs: shelf.songs)
        }
        let playlists = page.shelves.filter(Self.isPlaylistShelf)
        ForEach(Array(playlists.enumerated()), id: \.element.id) { index, shelf in
            coverShelf(title: index == 0 ? "Featured on" : shelf.title, items: shelf.items)
        }
        if !page.similar.isEmpty {
            FeaturedArtistsRow(artists: page.similar, title: "Similar Artist", chevron: false).padding(.top, 30)
        }
        let others = page.shelves.filter { !Self.isAlbumShelf($0) && !Self.isPlaylistShelf($0) && !Self.isVideoShelf($0) }
        ForEach(others) { shelf in coverShelf(title: shelf.title, items: shelf.items) }
    }

    private func topSongs(_ page: ArtistPage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text("Top songs")
                    .font(.inter(16, .bold))
                    .tracking(-0.96)
                    .foregroundStyle(ink)
                Spacer()
                Menu {
                    Button { Task { await start(shuffle: true) } } label: { Label("Shuffle", systemImage: "shuffle") }
                    Button { Task { await radio(page) } } label: { Label("Start radio", systemImage: "dot.radiowaves.left.and.right") }
                    if let link = shareLink {
                        Button {
                            UIPasteboard.general.url = link
                            Toaster.shared.show("Link copied", icon: "link")
                        } label: { Label("Copy link", systemImage: "link") }
                        ShareLink(item: link, message: Text(name)) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                    BlockArtistButton(name: page.artist.name)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ink.opacity(0.78))
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                }
                if let all = page.allSongs {
                    NavigationLink(value: all) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(ink.opacity(0.6))
                            .frame(width: 30, height: 30)
                            .contentShape(Circle())
                    }
                    .accessibilityLabel("See all")
                }
            }
            .padding(.leading, pageInset)
            .padding(.trailing, pageInset - 6)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(54), spacing: 6), count: max(1, min(3, page.topSongs.count))),
                          spacing: 39) {
                    ForEach(page.topSongs) { song in
                        ArtistTrackRow(song: song) { player.play(song, in: page.topSongs) }
                            .containerRelativeFrame(.horizontal) { width, _ in
                                let screen = width + pageInset * 2
                                return screen * 0.475 >= 320 ? screen * 0.475 : screen * 0.76
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, pageInset, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .defaultScrollAnchor(.leading)
        }
        .padding(.top, 30)
    }

    private func coverShelf(title: String, items: [ShelfItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            AlbumSectionTitle(title: title, chevron: false)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: HomeCard.spacing) {
                    ForEach(items) { item in
                        switch item {
                        case .song(let song):
                            SongCard(song: song) { player.play(song) }
                        case .list(let list):
                            NavigationLink(value: list) { ListCard(list: list) }
                                .buttonStyle(Pressable())
                        }
                    }
                }
                .padding(.horizontal, pageInset)
            }
            .defaultScrollAnchor(.leading)
        }
        .padding(.top, 30)
    }

    private func videoShelf(title: String, songs: [Song]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            AlbumSectionTitle(title: title, chevron: false)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: HomeCard.spacing) {
                    ForEach(songs) { song in
                        Button {
                            // a video tile opens the player on the video, not just its sound
                            player.play(song)
                            VideoMode.shared.setOn(true)
                            player.showFullPlayer = true
                        } label: { ArtistVideoCard(song: song, artist: name) }
                            .buttonStyle(Pressable())
                            .contextMenu { SongMenuItems(song: song) }
                            .containerRelativeFrame(.horizontal) { width, _ in width - 14 }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, pageInset, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .defaultScrollAnchor(.leading)
        }
        .padding(.top, 30)
    }

    /// their songs you've liked, saved or downloaded
    @ViewBuilder private var librarySongs: some View {
        let mine = name.isEmpty ? [] : LibraryContent.songs.filter { $0.artist.localizedCaseInsensitiveContains(name) }
        if !mine.isEmpty {
            AlbumSectionTitle(title: "In your library", chevron: false)
                .padding(.top, 30)
                .padding(.bottom, 2)
            ForEach(Array(mine.prefix(5))) { song in
                AlbumTrackRow(song: song, showStars: false) { player.play(song, in: mine) }
            }
        }
    }

    private func aboutSection(_ bio: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("About \(name)")
                .font(.inter(21, .bold))
                .tracking(-0.84)
                .lineLimit(2)
            Text(bio)
                .font(.inter(13, .medium))
                .tracking(-0.13)
                .lineSpacing(5)
                .foregroundStyle(ink.opacity(0.82))
                .lineLimit(aboutOpen ? nil : 6)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { aboutOpen.toggle() } }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, pageInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var shareLink: URL? { URL(string: "https://music.youtube.com/channel/\(artist.id)") }

    // MARK: - loading and playing

    private func load() async {
        problem = nil
        do {
            let loaded = try await YouTube.shared.artist(artist.id)
            withAnimation(.easeOut(duration: 0.25)) { page = loaded }
        } catch {
            problem = error.localizedDescription
        }
    }

    /// the photo behind the page, and the page's colour taken from it until Apple's still arrives
    private func loadPhoto() async {
        guard let image = await Self.image(photoURL) else { return }
        withAnimation(.easeOut(duration: 0.3)) {
            photo = image
            if still == nil {
                tint = Self.tint(of: image)
                accent = PageLight(of: image).accent
            }
        }
    }

    /// Apple Music's art for this artist: the logo, the still, then the moving banner. When Apple has no clean
    /// logo, fanart.tv's HD one is used instead. Nothing changes when neither has anything.
    private func loadAppleArt() async {
        let art = await AppleMusicArt.shared.art(for: name)
        if let art {
            withAnimation(.easeOut(duration: 0.3)) { appleArt = art }
        }
        async let logoImage = Self.cutOutLogo(art?.logos ?? [])
        async let stillImage = Self.image(art?.still)
        var chosen = await logoImage
        if chosen == nil, let fan = await Fanart.shared.logo(for: name) {
            chosen = (fan.image, fan.aspect)
        }
        if let (loaded, aspect) = chosen {
            withAnimation(.easeOut(duration: 0.35)) {
                logoAspect = aspect
                logo = loaded
            }
        }
        if let loaded = await stillImage {
            withAnimation(.easeOut(duration: 0.45)) {
                still = loaded
                tint = Self.tint(of: loaded)
                accent = PageLight(of: loaded).accent
            }
        }
    }

    /// the first of Apple's logos that's really cut out; some only come as a picture on a solid box,
    /// and those would sit on the banner like a sticker, so the plain name shows instead
    private static func cutOutLogo(_ logos: [AppleArtistArt.Logo]) async -> (UIImage, Double)? {
        for candidate in logos {
            if let image = await image(candidate.url), isCutOut(image) { return (image, candidate.aspect) }
        }
        return nil
    }

    /// true when some of the picture is see-through (checked on a 24 × 24 copy)
    private static func isCutOut(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        switch cg.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: break
        }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drew = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.clear(CGRect(x: 0, y: 0, width: side, height: side))
            context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drew else { return false }
        let clear = stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] < 200 }.count
        // a real cut-out logo leaves plenty of gaps between the letters
        return clear >= side * side / 10
    }

    private static func image(_ url: URL?) async -> UIImage? {
        guard let url,
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return UIImage(data: data)
    }

    private static func tint(of image: UIImage) -> Color {
        Color(hexString: Covers.palette(of: image).deep)
    }

    /// Play / Shuffle: every song when YouTube has the full list, the top songs otherwise
    private func start(shuffle: Bool) async {
        guard let page else { return }
        starting = true
        defer { starting = false }
        if shuffle, let id = page.shuffleId, let songs = try? await YouTube.shared.mix(id), !songs.isEmpty {
            player.playAll(songs, shuffle: true)
            return
        }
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

    private func playRelease(_ list: MusicList) async {
        guard let album = try? await YouTube.shared.albumPage(list) else {
            Toaster.shared.show("That release didn't load", icon: "exclamationmark.circle")
            return
        }
        player.playAll(album.songs)
    }

    private func saveRelease(_ list: MusicList) async {
        guard let album = try? await YouTube.shared.albumPage(list) else {
            Toaster.shared.show("That release didn't load", icon: "exclamationmark.circle")
            return
        }
        AlbumExtras.shared.toggleSaved(album)
        let saved = AlbumExtras.shared.savedPlaylist(for: list.id) != nil
        Toaster.shared.show(saved ? "Saved as a playlist" : "Taken out of your playlists", icon: saved ? "checkmark" : "minus")
    }
}

private extension View {
    /// the rounded glassy card under the artist's buttons
    func artistCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return self
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .padding(.vertical, 12)
            .frame(height: 98)
            .background(shape.fill(Color.white.opacity(0.08)))
            .overlay(shape.stroke(Color.white.opacity(0.13), lineWidth: 1))
            .contentShape(shape)
    }
}

/// one of the artist's top songs: cover, title, album, •••
struct ArtistTrackRow: View {
    let song: Song
    let onTap: () -> Void
    @Environment(\.albumInk) private var ink

    private var player: Player { Player.shared }
    private var isCurrent: Bool { player.current?.id == song.id }

    var body: some View {
        HStack(spacing: 0) {
            Artwork(url: song.artworkSmall, corner: 12)
                .frame(width: 54, height: 54)
                .overlay {
                    if isCurrent {
                        ZStack {
                            Color.black.opacity(0.45)
                            EqualizerBars(color: .white, animating: player.isPlaying)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(ReFonts.shared.font(ink.bodyFont, size: 15) ?? .inter(15, .semibold))
                    .tracking(-0.45)
                    .foregroundStyle((ink.primary ?? .white).opacity(isCurrent ? 1 : 0.92))
                    .lineLimit(1)
                Text(song.album ?? song.artist)
                    .font(.inter(12, .medium))
                    .tracking(-0.24)
                    .foregroundStyle(ink.secondary ?? (ink.primary ?? .white).opacity(0.6))
                    .lineLimit(1)
            }
            .padding(.horizontal, 13)
            Spacer(minLength: 0)
            Menu {
                SongMenuItems(song: song)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle((ink.primary ?? .white).opacity(0.7))
                    .frame(width: 28, height: 44)
                    .contentShape(Rectangle())
            }
        }
        .frame(height: 54)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .contextMenu { SongMenuItems(song: song) }
        .songSwipe(song)
    }
}

/// a wide music video card: the 16:9 frame, the tidied title, artist · length
struct ArtistVideoCard: View {
    let song: Song
    let artist: String
    @Environment(\.albumInk) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.white.opacity(0.05)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(song.id)/hq720.jpg")) { phase in
                        if case .success(let image) = phase {
                            image.resizable().scaledToFill()
                        } else if case .failure = phase {
                            AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(song.id)/mqdefault.jpg")) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Color.clear
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.bottom, 9)
            Text(title).font(.inter(14, .semibold)).tracking(-0.42).lineLimit(1)
            Text([song.artist, song.durationText].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.inter(12, .medium))
                .tracking(-0.24)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
        .foregroundStyle(ink.primary ?? .white)
    }

    /// "The Weeknd - Blinding Lights (Official Video)" → "Blinding Lights"
    private var title: String {
        var text = song.title
        for lead in [artist + " - ", artist + " – "] where text.lowercased().hasPrefix(lead.lowercased()) {
            text = String(text.dropFirst(lead.count))
        }
        text = text.replacingOccurrences(of: #"\s*[\(\[](official\s+)?(music\s+)?(video|audio|visualizer|lyric video)[\)\]]"#,
                                         with: "", options: [.regularExpression, .caseInsensitive])
        return text.trimmingCharacters(in: .whitespaces).isEmpty ? song.title : text.trimmingCharacters(in: .whitespaces)
    }
}

/// Who gets the "Verified artist" check mark (see ArtistPageView.verified)
enum ArtistCheck {
    /// artists who always get the check mark, by name with spaces and symbols left out
    private static let always: Set<String> = ["shadøwre", "shadowre"]

    static func alwaysVerified(_ name: String) -> Bool {
        always.contains(name.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// "40.5M subscribers" → 40,500,000; "1,234" → 1,234; nil when there's no number
    static func count(_ text: String?) -> Double? {
        guard let text, let range = text.range(of: #"\d[\d,]*(\.\d+)?\s*[KMBkmb]?(?![A-Za-z])"#, options: .regularExpression) else { return nil }
        let match = String(text[range])
        guard var value = Double(match.filter { $0.isNumber || $0 == "." }) else { return nil }
        switch String(match.last ?? " ").uppercased() {
        case "K": value *= 1_000
        case "M": value *= 1_000_000
        case "B": value *= 1_000_000_000
        default: break
        }
        return value
    }
}
