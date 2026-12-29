import SwiftUI
import UIKit

// The pieces a playlist's and an artist's page wear their ReEditor look with, the same ones the album page has.

/// The artwork at the top of a dressed page: it follows the list at 80% speed, stretches when pulled down, melts into the
/// page and carries its drawing and stickers.
struct DressedBackdrop: View {
    let look: AlbumLook
    let cover: UIImage?
    var motion: URL? = nil
    let band: CGFloat
    let page: Color
    /// the scroll view's coordinate space
    let space: String
    var live = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            if !look.fullPage { art }
            if !look.drawing.isEmpty { ReDrawing(lines: look.drawing).frame(height: band) }
            if !look.stickers.isEmpty { ReStickers(stickers: look.stickers).frame(height: band) }
        }
    }

    private var art: some View {
        GeometryReader { geo in
            let y = geo.frame(in: .named(space)).minY
            let pull = max(y, 0)
            let lifted = max(-y, 0)
            DressedArt(look: look, cover: cover, motion: reduceMotion ? nil : motion, band: band, live: live)
                .frame(width: geo.size.width, height: band + pull)
                .overlay {
                    LinearGradient(stops: [.init(color: .black.opacity(0.34), location: 0), .init(color: .clear, location: 0.24)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .reMelt(look, into: page)
                .opacity(1 - min(lifted / (band * 1.1), 1) * 0.6)
                .offset(y: -pull + lifted * 0.2)
        }
        .frame(height: band)
    }
}

/// the picture itself: your own artwork, or the page's cover with its moving one over it
struct DressedArt: View {
    let look: AlbumLook
    let cover: UIImage?
    var motion: URL? = nil
    let band: CGFloat
    var live = true
    @State private var moving = false

    var body: some View {
        ReCover(look: look, band: band, soft: cover, live: live) {
            ZStack {
                if look.hasOwnArt {
                    ReArtwork(look: look)
                } else if let cover {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else {
                    Color.white.opacity(0.05)
                }
                if let motion, look.motion, !look.hasOwnArt {
                    LoopingVideo(url: motion, onReady: { withAnimation(.easeOut(duration: 0.6)) { moving = true } }, onFail: { moving = false })
                        .opacity(moving ? 1 : 0)
                }
            }
        }
    }
}

/// what's behind a dressed page's songs: its colours, or its artwork when it fills the page
struct DressedBack: View {
    let look: AlbumLook
    let cover: UIImage?
    var motion: URL? = nil
    let band: CGFloat
    let page: Color

    var body: some View {
        ZStack {
            RePageBack(look: look, page: page)
            if look.fullPage {
                DressedArt(look: look, cover: cover, motion: motion, band: band)
                    .overlay {
                        LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: page.opacity(0.35), location: 0.45),
                                               .init(color: page.opacity(0.75), location: 1)], startPoint: .top, endPoint: .bottom)
                    }
            }
        }
        .ignoresSafeArea()
    }
}

/// what a page's colours are worked out from
@MainActor
struct PageLight {
    var page = Theme.night
    var accent: Color?

    init() {}
    init(of image: UIImage) {
        let ambient = Covers.ambient(of: image)
        page = ambient.map { Color(hexString: $0.page) } ?? Color(hexString: Covers.palette(of: image).deep)
        accent = ambient.map { Color(hexString: $0.accent) }
    }
}

/// A playlist's page: yours, or one from YouTube Music. The same page an album has, so it can be dressed up the same way.
struct PlaylistPage<MenuItems: View>: View {
    /// what its look is kept under
    let pageId: String
    let title: String
    let by: String
    let songs: [Song]
    var art: URL? = nil
    /// four covers in a square when there's no picture of its own
    var mosaic: [URL] = []
    var loading = false
    var problem: String? = nil
    var empty = "No songs here yet"
    /// takes a song out, for a playlist of your own
    var remove: ((Song) -> Void)? = nil
    var sort: (() -> Void)? = nil
    @ViewBuilder let menu: MenuItems

    @State private var cover: UIImage?
    @State private var light = PageLight()
    @State private var screenHeight: CGFloat = 820
    @State private var past = false
    @State private var searching = false
    @State private var query = ""
    @State private var customizing = false
    @State private var turns = 0.0
    @FocusState private var typing: Bool

    private var player: Player { Player.shared }
    private var key: String { RePageKind.playlist.key(pageId) }
    private var look: AlbumLook { AlbumExtras.shared.look(key) }
    private var page: Color { look.backgroundColor ?? light.page }
    private var band: CGFloat { screenHeight * 0.6 }
    private var ambient: Bool { look.tertiary != nil || light.accent != nil }
    private var shown: [Song] {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard searching, !words.isEmpty else { return songs }
        return songs.filter { $0.title.localizedCaseInsensitiveContains(words) || $0.artist.localizedCaseInsensitiveContains(words) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                head
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 24)
                } else if let words = note {
                    Text(words)
                        .font(.inter(14, .medium))
                        .foregroundStyle((look.primaryColor ?? .white).opacity(0.6))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(28)
                }
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, song in
                    AlbumTrackRow(song: song, showStars: false, number: index + 1, remove: taking(song)) {
                        player.play(song, in: shown)
                    }
                }
                if !songs.isEmpty { AlbumEndOfLine(count: shown.count, seconds: shown.reduce(0) { $0 + $1.duration }) }
                Color.clear.frame(height: 50)
            }
        }
        .coordinateSpace(name: "playlistPage")
        .scrollDismissesKeyboard(.immediately)
        .barRoom(20)
        .environment(\.albumInk, look.ink)
        .background { DressedBack(look: look, cover: cover, band: band, page: page) }
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            LinearGradient(colors: [page, page.opacity(0.85), page.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 70)
                .ignoresSafeArea(edges: .top)
                .opacity(past ? 1 : 0)
                .animation(.easeOut(duration: 0.25), value: past)
                .allowsHitTesting(false)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screenHeight = max($0, 500) }
        .navigationTitle(past ? title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if past { AlbumDockedTitle(title: title, look: look).transition(.scale(scale: 0.5, anchor: .bottom).combined(with: .opacity)) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    menu
                    Button { customizing = true } label: { Label("Open the ReEditor", systemImage: "wand.and.stars") }
                } label: { Image(systemName: "ellipsis") }
            }
        }
        .modifier(RePageTheme(look: look, songs: songs))
        .fullScreenCover(isPresented: $customizing, onDismiss: { AlbumExtras.shared.remember(songs: songs, of: key) }) {
            ReEditorSheet(albumId: key, title: title, cover: cover, songs: songs, artist: by, autoPage: light.page, autoButton: light.accent,
                          info: RePageInfo(key: key, pageId: pageId, kind: .playlist, title: title, by: by, cover: (art ?? mosaic.first)?.absoluteString))
        }
        .darkPage()
        .task(id: "\(art?.absoluteString ?? "")\(mosaic)") { await findCover() }
    }

    /// what's said instead of songs
    private var note: String? {
        if let problem { return problem }
        if songs.isEmpty { return empty }
        return shown.isEmpty ? "No songs match" : nil
    }

    private func taking(_ song: Song) -> (() -> Void)? {
        guard let remove else { return nil }
        return { remove(song) }
    }

    private var head: some View {
        VStack(alignment: look.stackSide, spacing: 0) {
            RePageTitle(title: title, look: look, band: band)
            if !by.isEmpty {
                Text(by)
                    .font(ReFonts.shared.font(look.bodyFont, size: 15) ?? .inter(15, .bold))
                    .foregroundStyle(look.secondaryColor ?? .white.opacity(0.88))
                    .lineLimit(1)
                    .padding(.top, 8)
            }
            if !look.hideChips, !songs.isEmpty {
                HStack(spacing: 6) {
                    AlbumChip(text: songs.count == 1 ? "1 song" : "\(songs.count) songs", icon: "music.note")
                    let minutes = songs.reduce(0) { $0 + $1.duration } / 60
                    if minutes > 0 { AlbumChip(text: minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m", icon: "timer") }
                }
                .padding(.top, 12)
            }
            buttons.padding(.top, 16)
            if searching { field.padding(.top, 12) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 36)
        .padding(.top, 110)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, minHeight: band * 0.975, alignment: Alignment(horizontal: look.stackSide, vertical: .bottom))
        .background(alignment: .top) {
            DressedBackdrop(look: look, cover: cover, band: band, page: page, space: "playlistPage", live: !past)
        }
        .onGeometryChange(for: Bool.self) { $0.frame(in: .named("playlistPage")).maxY < 120 } action: { now in
            guard now != past else { return }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { past = now }
        }
    }

    private var buttons: some View {
        HStack(spacing: 5) {
            Button { player.playAll(shown) } label: { RePlayLabel(look: look, auto: light.accent) }
                .buttonStyle(Pressable())
                .padding(.trailing, 4)
            AlbumCircleButton(icon: "shuffle", turns: turns, ambient: ambient, corner: look.buttonShape.corner) {
                withAnimation(.easeInOut(duration: 0.52)) { turns += 1 }
                player.playAll(shown, shuffle: true)
            }
            .accessibilityLabel("Shuffle")
            AlbumCircleButton(icon: searching ? "xmark" : "magnifyingglass", ambient: ambient, corner: look.buttonShape.corner) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    searching.toggle()
                    if !searching { query = "" }
                }
                typing = searching
            }
            .accessibilityLabel(searching ? "Close the search" : "Search this playlist")
            if let sort {
                AlbumCircleButton(icon: "arrow.up.arrow.down", ambient: ambient, corner: look.buttonShape.corner, action: sort)
                    .accessibilityLabel("Move or remove songs")
            }
            Spacer(minLength: 8)
            AlbumCircleButton(icon: "slider.horizontal.3", ambient: ambient, corner: look.buttonShape.corner) { customizing = true }
                .accessibilityLabel("Open the ReEditor")
        }
        .disabled(songs.isEmpty)
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
            TextField("", text: $query, prompt: Text("Search this playlist").foregroundStyle(.white.opacity(0.45)))
                .font(.inter(14, .medium))
                .focused($typing)
                .submitLabel(.search)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background(Capsule().fill(Color.white.opacity(0.1)))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func findCover() async {
        var found: UIImage?
        if let art {
            found = await ArtCache.shared.image(for: art)
        } else if mosaic.count >= 4 {
            var parts: [UIImage] = []
            for url in mosaic.prefix(4) {
                if let image = await ArtCache.shared.image(for: Song.sized(url.absoluteString, 600) ?? url) { parts.append(image) }
            }
            found = parts.count == 4 ? Self.square(parts) : parts.first
        } else if let first = mosaic.first {
            found = await ArtCache.shared.image(for: Song.sized(first.absoluteString, 1200) ?? first)
        }
        guard let found, !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.4)) {
            cover = found
            light = PageLight(of: found)
        }
    }

    /// four covers in one square picture
    private static func square(_ parts: [UIImage]) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let side: CGFloat = 1000
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            for (index, part) in parts.enumerated() {
                let spot = CGRect(x: CGFloat(index % 2) * side / 2, y: CGFloat(index / 2) * side / 2, width: side / 2, height: side / 2)
                let scale = max(spot.width / part.size.width, spot.height / part.size.height)
                let size = CGSize(width: part.size.width * scale, height: part.size.height * scale)
                context.cgContext.saveGState()
                context.cgContext.clip(to: spot)
                part.draw(in: CGRect(x: spot.midX - size.width / 2, y: spot.midY - size.height / 2, width: size.width, height: size.height))
                context.cgContext.restoreGState()
            }
        }
    }
}
