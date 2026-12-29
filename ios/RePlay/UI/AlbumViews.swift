import PhotosUI
import SwiftUI
import UIKit

// The album page, copied from the Android app's AlbumScreen: the cover fills the top of the screen
// and slides away slower than the list, the title sits on it, then the chips, Play and the round
// buttons, the songs with stars and a heart, the "end of line" receipt, the artists on it and
// more albums. Its title can be dressed up (a font or a picture) and songs can get 1 to 5 stars,
// both kept on this phone only.

/// how far the page sits in from the screen's edges, like Android's PlaylistInset
private let albumInset: CGFloat = 36

struct AlbumView: View {
    let list: MusicList
    @State private var page: AlbumPage?
    @State private var problem: String?
    @State private var moreBy: [MusicList] = []
    @State private var cover: UIImage?
    @State private var tint: Color = Theme.background
    /// the Play button's colour, taken from the cover; nil until the cover is in
    @State private var accent: Color?
    /// the album's moving cover, and the page colours from its first frame, used once it plays
    @State private var motion: URL?
    @State private var motionReady = false
    @State private var motionTint: Color?
    @State private var motionAccent: Color?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var screenHeight: CGFloat = 820
    @State private var aboutOpen = false
    @State private var searching = false
    @State private var query = ""
    @State private var customizing = false
    @State private var turns = 0.0
    /// the cover has scrolled away: the top gets a fade and the bar gets the album's name
    @State private var scrolledPast = false
    @FocusState private var searchFocused: Bool

    private var player: Player { Player.shared }
    private var extras: AlbumExtras { AlbumExtras.shared }

    private var look: AlbumLook { extras.look(list.id) }
    /// the page's colour: the one picked in the ReEditor, or the one taken from the cover
    private var pageTint: Color { look.backgroundColor ?? tint }
    /// Play's colour: the ReEditor's button colour, or the cover's
    private var buttonTint: Color? { look.tertiaryColor ?? accent }

    private var songs: [Song] { page?.songs ?? [] }
    /// the songs, narrowed down by the search box
    private var shown: [Song] {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard searching, !words.isEmpty else { return songs }
        return songs.filter { $0.title.localizedCaseInsensitiveContains(words) || $0.artist.localizedCaseInsensitiveContains(words) }
    }
    private var playingHere: Bool {
        guard let id = player.current?.id else { return false }
        return songs.contains { $0.id == id }
    }
    /// the cover band: 60% of the screen, like Android
    private var band: CGFloat { screenHeight * 0.6 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if let page {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, song in
                        AlbumTrackRow(song: song, number: index + 1) { player.play(song, in: shown) }
                    }
                    if shown.isEmpty {
                        Text("No songs match")
                            .font(.inter(14, .medium))
                            .foregroundStyle(.white.opacity(0.55))
                            .padding(.horizontal, albumInset)
                            .padding(.vertical, 12)
                    }
                    below(page)
                } else if let problem {
                    VStack(spacing: 10) {
                        Text("This album didn't load").font(.inter(.headline))
                        Text(problem).font(.inter(.subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        Button("Try again") { Task { await load() } }.buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(20)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 24)
                }
                Color.clear.frame(height: 50)
            }
        }
        .coordinateSpace(name: "albumPage")
        .scrollDismissesKeyboard(.immediately)
        .barRoom(20)
        .environment(\.albumInk, look.ink)
        .background {
            ZStack {
                RePageBack(look: look, page: pageTint)
                // the artwork stays put behind the whole page, the songs scrolling over it
                if look.fullPage { fullPageArt }
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            // once the cover is gone, the songs slide under a soft fade instead of under the clock
            LinearGradient(colors: [pageTint, pageTint.opacity(0.85), pageTint.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 70)
                .ignoresSafeArea(edges: .top)
                .opacity(scrolledPast ? 1 : 0)
                .animation(.easeOut(duration: 0.25), value: scrolledPast)
                .allowsHitTesting(false)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screenHeight = max($0, 500) }
        .navigationTitle(scrolledPast ? (page?.title ?? list.title) : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            // once the title scrolls away it docks in the bar, shrunk: the logo itself when the page has one
            ToolbarItem(placement: .principal) {
                if scrolledPast {
                    AlbumDockedTitle(title: page?.title ?? list.title, look: look)
                        .transition(.scale(scale: 0.5, anchor: .bottom).combined(with: .opacity))
                }
            }
            ToolbarItem(placement: .topBarTrailing) { moreMenu }
        }
        .modifier(RePageTheme(look: look, songs: songs))
        // full screen, so dragging on the page's copy can't pull the editor down
        .fullScreenCover(isPresented: $customizing, onDismiss: {
            if let page { extras.remember(songs: page.songs, of: list.id) }
        }) {
            ReEditorSheet(albumId: list.id, title: page?.title ?? list.title, cover: cover, songs: songs, artist: fallbackArtist,
                          autoPage: tint, autoButton: accent, motion: reduceMotion ? nil : motion,
                          info: RePageInfo(key: list.id, pageId: list.id, kind: .album, title: page?.title ?? list.title, by: fallbackArtist, cover: list.artwork))
        }
        .task {
            await loadCover(Song.sized(list.artwork, 1200))
        }
        .task {
            guard page == nil else { return }
            await load()
        }
        .task(id: page?.id) {
            await loadMotion()
        }
    }

    // MARK: - the top: cover, title, artists, chips and buttons

    private var header: some View {
        VStack(alignment: look.stackSide, spacing: 0) {
            AlbumTitleView(title: page?.title ?? list.title, look: look, band: band)
            creators.padding(.top, 8)
            if let about = page?.about {
                Text(about)
                    .font(ReFonts.shared.font(look.bodyFont, size: 12) ?? .inter(12, .medium))
                    .lineSpacing(4)
                    .foregroundStyle(look.secondaryColor ?? .white.opacity(0.74))
                    .lineLimit(aboutOpen ? nil : 2)
                    .multilineTextAlignment(look.textSide)
                    .padding(.top, 10)
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.25)) { aboutOpen.toggle() } }
            }
            if let page, !look.hideChips {
                chips(page).padding(.top, 12)
            }
            buttons.padding(.top, 16)
            if searching {
                searchField.padding(.top, 12)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, albumInset)
        .padding(.top, 110)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, minHeight: band * 0.975, alignment: Alignment(horizontal: look.stackSide, vertical: .bottom))
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                if !look.fullPage { backdrop }
                if !look.drawing.isEmpty { ReDrawing(lines: look.drawing).frame(height: band) }
                if !look.stickers.isEmpty { ReStickers(stickers: look.stickers).frame(height: band) }
            }
        }
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.frame(in: .named("albumPage")).maxY < 120
        } action: { past in
            guard past != scrolledPast else { return }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { scrolledPast = past }
        }
    }

    /// the cover behind the top of the page: follows the list at 80% speed, stretches when pulled down
    private var backdrop: some View {
        GeometryReader { geo in
            let y = geo.frame(in: .named("albumPage")).minY
            let pull = max(y, 0)
            let lifted = max(-y, 0)
            ReCover(look: look, band: band, soft: cover, live: !scrolledPast) {
                artwork
                // the moving cover fades in over the photo once its first frame is up
                if let motion, !reduceMotion, look.motion, !look.hasOwnArt {
                    LoopingVideo(url: motion, onReady: {
                        withAnimation(.easeOut(duration: 0.6)) {
                            motionReady = true
                            if let motionTint { tint = motionTint }
                            if let motionAccent { accent = motionAccent }
                        }
                    }, onFail: {
                        withAnimation(.easeOut(duration: 0.3)) { motionReady = false }
                    })
                    .opacity(motionReady ? 1 : 0)
                }
            }
            .frame(width: geo.size.width, height: band + pull)
            .overlay {
                // a dark top for the status bar and back button, and the bottom melting into the page
                LinearGradient(stops: [.init(color: .black.opacity(0.34), location: 0), .init(color: .clear, location: 0.24)],
                               startPoint: .top, endPoint: .bottom)
            }
            .reMelt(look, into: pageTint)
            .opacity(1 - min(lifted / (band * 1.1), 1) * 0.6)
            .offset(y: -pull + lifted * 0.2)
        }
        .frame(height: band)
    }

    /// the album's cover, or your own artwork from the ReEditor
    @ViewBuilder private var artwork: some View {
        if look.hasOwnArt {
            ReArtwork(look: look)
        } else if let cover {
            Image(uiImage: cover).resizable().scaledToFill()
        } else {
            AsyncImage(url: list.artworkURL) { phase in
                if case .success(let image) = phase { image.resizable().scaledToFill() } else { Color.white.opacity(0.04) }
            }
        }
    }

    /// "Full page": the artwork fills the screen behind everything, dimmed so the songs read over it
    private var fullPageArt: some View {
        GeometryReader { geo in
            ReCover(look: look, band: band, soft: cover) {
                artwork
                if let motion, !reduceMotion, look.motion, !look.hasOwnArt {
                    LoopingVideo(url: motion, onReady: {}, onFail: {})
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0),
                                       .init(color: pageTint.opacity(0.35), location: 0.45),
                                       .init(color: pageTint.opacity(0.75), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }

    private var creators: some View {
        let artists = page?.artists ?? []
        let names = artists.isEmpty ? fallbackArtist : artists.map(\.name).joined(separator: ", ")
        let faces = Array(artists.compactMap { $0.thumbnail }.prefix(3))
        let row = HStack(spacing: 7) {
            if !faces.isEmpty {
                ZStack(alignment: .leading) {
                    ForEach(Array(faces.enumerated()), id: \.offset) { index, face in
                        AsyncImage(url: Song.sized(face, 96)) { phase in
                            if case .success(let image) = phase { image.resizable().scaledToFill() } else { Color(white: 0.3) }
                        }
                        .frame(width: 16, height: 16)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1))
                        .offset(x: CGFloat(index) * 11)
                    }
                }
                .frame(width: 16 + CGFloat(faces.count - 1) * 11, alignment: .leading)
            }
            Text(names)
                .font(ReFonts.shared.font(look.bodyFont, size: 15) ?? .inter(15, .bold))
                .tracking(look.bodyFont == nil ? -0.6 : 0)
                .foregroundStyle(look.secondaryColor ?? .white.opacity(0.88))
                .lineLimit(1)
        }
        return Group {
            if let main = artists.first, !main.id.isEmpty {
                NavigationLink(value: main) { row }.buttonStyle(.plain)
            } else {
                row.onTapGesture { ArtistPresenter.show(named: ArtistParse.leadArtist(names)) }
            }
        }
    }

    /// "The Weeknd • 2016" from the card that opened the page, until the page loads
    private var fallbackArtist: String {
        list.subtitle.components(separatedBy: "•")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !["Album", "Single", "EP"].contains($0) && Int($0) == nil } ?? ""
    }

    private func chips(_ page: AlbumPage) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if let year = page.year { AlbumChip(text: year) }
                AlbumChip(text: page.songs.count == 1 ? "1 song" : "\(page.songs.count) songs", icon: "music.note")
                if let length = lengthText(page) { AlbumChip(text: length, icon: "timer") }
                if page.explicit { AlbumChip(text: "Explicit", icon: "e.square.fill") }
            }
        }
        .scrollClipDisabled()
    }

    /// "52m" or "1h 3m"
    private func lengthText(_ page: AlbumPage) -> String? {
        var minutes = page.seconds / 60
        if minutes == 0, let line = page.lengthLine {
            // "14 songs • 52 minutes" or "1 hour, 3 minutes"
            let numbers = line.components(separatedBy: "•").last ?? ""
            let hours = numbers.range(of: #"(\d+) hour"#, options: .regularExpression).flatMap { Int(numbers[$0].filter(\.isNumber)) } ?? 0
            let mins = numbers.range(of: #"(\d+) minute"#, options: .regularExpression).flatMap { Int(numbers[$0].filter(\.isNumber)) } ?? 0
            minutes = hours * 60 + mins
        }
        guard minutes > 0 else { return nil }
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }

    private var buttons: some View {
        let saved = page.flatMap { extras.savedPlaylist(for: $0.id) } != nil
        return HStack(spacing: 0) {
            Button { player.playAll(shown) } label: {
                RePlayLabel(look: look, auto: accent)
            }
            .buttonStyle(Pressable())
            .disabled(songs.isEmpty)
            Spacer().frame(width: 9)
            AlbumCircleButton(icon: "shuffle", turns: turns, ambient: buttonTint != nil, corner: look.buttonShape.corner) {
                withAnimation(.easeInOut(duration: 0.52)) { turns += 1 }
                player.playAll(shown, shuffle: true)
            }
            .disabled(songs.isEmpty)
            Spacer().frame(width: 4)
            AlbumCircleButton(icon: searching ? "xmark" : "magnifyingglass", ambient: buttonTint != nil, corner: look.buttonShape.corner) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    searching.toggle()
                    if !searching { query = "" }
                }
                searchFocused = searching
            }
            .disabled(songs.isEmpty)
            Spacer().frame(width: 4)
            AlbumCircleButton(icon: saved ? "bookmark.fill" : "bookmark", ambient: buttonTint != nil, corner: look.buttonShape.corner) {
                guard let page else { return }
                extras.toggleSaved(page)
                Toaster.shared.show(extras.savedPlaylist(for: page.id) != nil ? "Saved as a playlist" : "Taken out of your playlists",
                                    icon: saved ? "bookmark.slash" : "bookmark.fill")
            }
            .disabled(songs.isEmpty)
            Spacer(minLength: 8)
            if playingHere {
                AlbumCircleButton(icon: "quote.bubble", ambient: buttonTint != nil, corner: look.buttonShape.corner) {
                    player.openOnLyrics = true
                    player.showFullPlayer = true
                }
                .transition(.scale.combined(with: .opacity))
                Spacer().frame(width: 4)
            }
            AlbumCircleButton(icon: "slider.horizontal.3", ambient: buttonTint != nil, corner: look.buttonShape.corner) { customizing = true }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: playingHere)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
            TextField("", text: $query, prompt: Text("Search this album").foregroundStyle(.white.opacity(0.45)))
                .font(.inter(14, .medium))
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background(Capsule().fill(Color.white.opacity(0.10)))
        .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // MARK: - under the songs

    @ViewBuilder private func below(_ page: AlbumPage) -> some View {
        AlbumEndOfLine(count: shown.count, seconds: shown.reduce(0) { $0 + $1.duration })
        if !page.featured.isEmpty {
            FeaturedArtistsRow(artists: page.featured).padding(.top, 25)
        }
        if !moreBy.isEmpty {
            AlbumShelfSection(title: page.mainArtist.map { "More by \($0.name)" } ?? "More by this artist",
                              lists: moreBy, artist: page.mainArtist)
        }
        if !page.otherVersions.isEmpty {
            AlbumShelfSection(title: "Other versions", lists: page.otherVersions)
        }
        if !page.releasesForYou.isEmpty {
            AlbumShelfSection(title: "Releases for you", lists: page.releasesForYou)
        }
    }

    private var moreMenu: some View {
        Menu {
            Button {
                Library.shared.createPlaylist(page?.title ?? list.title, with: songs)
            } label: {
                Label("Save as a playlist", systemImage: "square.and.arrow.down")
            }
            AddToPlaylistMenu(songs: songs, title: "Add all to a playlist")
            DownloadAllButton(songs: songs)
            Button { for song in songs.reversed() { player.playNext(song) } } label: {
                Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button { customizing = true } label: {
                Label("Open the ReEditor", systemImage: "wand.and.stars")
            }
            if let url = URL(string: "https://music.youtube.com/browse/\(list.id)") {
                ShareLink(item: url, message: Text(page?.title ?? list.title)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .disabled(songs.isEmpty)
    }

    // MARK: - loading

    private func load() async {
        problem = nil
        do {
            let loaded = try await YouTube.shared.albumPage(list)
            withAnimation(.easeOut(duration: 0.25)) { page = loaded }
            // a dressed-up album's songs sing their lyrics in its font and colour
            extras.remember(songs: loaded.songs, of: list.id)
            if cover == nil { await loadCover(loaded.coverURL) }
            if let main = loaded.mainArtist, !main.id.isEmpty, let artist = try? await YouTube.shared.artist(main.id) {
                let more = AlbumParse.moreBy(artist, except: loaded.id)
                withAnimation(.easeOut(duration: 0.25)) { moreBy = more }
            }
            // no words about the album on YouTube: Apple Music's editors' notes, when Apple has them
            if loaded.about == nil, let artist = loaded.artists.first?.name,
               let notes = await AppleMusicArt.shared.albumNotes(album: loaded.title, artist: artist) {
                withAnimation(.easeOut(duration: 0.25)) { page?.about = notes }
            }
        } catch {
            problem = error.localizedDescription
        }
    }

    /// The album's moving cover (Apple Music's motion art), when it has one: the tall one fits the top of the page best.
    /// The page's colours come from the loop's own still, so the moving cover melts into the page too. Off with Low Power
    /// Mode, Reduce Motion or "Moving covers" switched off in Settings.
    private func loadMotion() async {
        guard motion == nil, let page, !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled,
              UserDefaults.standard.object(forKey: Player.movingCoversKey) as? Bool ?? true else { return }
        let artist = page.mainArtist?.name ?? page.artists.first?.name ?? fallbackArtist
        guard !artist.isEmpty else { return }
        var found: URL?
        var still: URL?
        if let apple = await AppleMusicArt.shared.motion(title: page.title, album: page.title, artist: artist) {
            found = apple.tall ?? apple.square
            still = apple.tall != nil ? apple.tallPreview : apple.preview
        }
        if found == nil { found = await CanvasSources.albumLoop(album: page.title, artist: artist) }
        guard let found, !Task.isCancelled else { return }
        if let still, let (data, response) = try? await URLSession.shared.data(from: still),
           (response as? HTTPURLResponse)?.statusCode == 200,
           let image = UIImage(data: data), let ambient = Covers.ambient(of: image) {
            motionTint = Color(hexString: ambient.page)
            motionAccent = Color(hexString: ambient.accent)
        }
        guard !Task.isCancelled else { return }
        motion = found
        AppLog.note("album page: moving cover")
    }

    /// the big cover, and the page's colour taken from it
    private func loadCover(_ url: URL?) async {
        guard let url, cover == nil,
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let image = UIImage(data: data) else { return }
        // ambient light: the page takes the colour along the cover's bottom, the Play button a soft one from the cover
        let ambient = Covers.ambient(of: image)
        let pageColor = ambient.map { Color(hexString: $0.page) } ?? Color(hexString: Covers.palette(of: image).deep)
        withAnimation(.easeOut(duration: 0.45)) {
            cover = image
            // once the moving cover plays, the page keeps the colours of its frame instead
            if !motionReady {
                tint = pageColor
                accent = ambient.map { Color(hexString: $0.accent) }
            }
        }
    }
}

// MARK: - pieces

/// the album's title: plain, in a picked font (a built-in or one from Files), or a picked picture (still or moving)
struct AlbumTitleView: View {
    let title: String
    let look: AlbumLook
    /// how tall the artwork is, for a title moved by hand; 0 keeps it in its place
    var band: CGFloat = 0

    var body: some View {
        Group {
            switch look.mode {
            case .normal:
                plain
            case .font:
                ReLetters(look: look, text: Text(title),
                          font: ReFonts.shared.font(look.titleFontKey, size: 34 * look.size) ?? look.font.font(34 * look.size),
                          spacing: 2 * look.size)
            case .image:
                logo
            }
        }
        .rotationEffect(.degrees(look.titleTilt))
        .modifier(ReTitlePlace(look: look, band: band))
    }

    @ViewBuilder private var logo: some View {
        let height = 84 * look.size
        if look.logoFrame != .none, look.hasLogo {
            ReCutIn(look: look, height: height) { logoArt(height: height) }
        } else {
            logoArt(height: height)
        }
    }

    @ViewBuilder private func logoArt(height: CGFloat) -> some View {
        if let id = look.logoVideo {
            ReClipVideo(videoId: id, start: look.logoTrimStart, end: look.logoTrimEnd, fill: false, blend: look.logoBlend)
                .frame(maxWidth: .infinity)
                .frame(height: height)
        } else if look.logoMoving, let data = AlbumExtras.shared.mediaData(look.imageFile) {
            AnimatedPicture(data: data, key: "logo-\(look.imageFile ?? "")", fill: false)
                .frame(maxWidth: .infinity, maxHeight: height)
                .frame(height: height)
                .blendMode(blendMode)
        } else if let picture = AlbumExtras.shared.picture(look.imageFile) {
            Image(uiImage: picture)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: height, alignment: look.frameSide)
                .blendMode(blendMode)
        } else {
            plain
        }
    }

    /// "No black" lets the page show through a logo's black, "No white" through its white
    private var blendMode: BlendMode {
        switch look.logoBlend {
        case .none: .normal
        case .noBlack: .screen
        case .noWhite: .multiply
        }
    }

    private var plain: some View {
        ReLetters(look: look, text: Text(title), font: .inter(24 * (look.mode == .normal ? look.size : 1), .bold), tracking: -1.44)
    }
}

extension AlbumLook.TitleFont {
    func font(_ size: CGFloat) -> Font {
        switch self {
        case .display: .custom("Futura-CondensedExtraBold", size: size)
        case .heavy: .inter(size, .black)
        case .serif: .system(size: size, weight: .bold, design: .serif)
        case .mono: .system(size: size, weight: .regular, design: .monospaced)
        case .script: .custom("SnellRoundhand-Bold", size: size)
        }
    }
}

/// a small rounded tag: the year, the song count, the length, Explicit
/// the title once it has docked in the bar: the logo shrunk to fit, or the name in the page's title font
struct AlbumDockedTitle: View {
    let title: String
    let look: AlbumLook

    var body: some View {
        Group {
            if look.mode == .image, look.hasLogo {
                AlbumTitleView(title: title, look: shrunk)
            } else if look.mode == .font {
                Text(title)
                    .font(ReFonts.shared.font(look.titleFontKey, size: 17) ?? look.font.font(17))
                    .lineLimit(1)
            } else {
                Text(title)
                    .font(.inter(16, .bold))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(look.primaryColor ?? .white)
        .frame(maxWidth: 200, maxHeight: 36)
        .accessibilityLabel(title)
    }

    /// a logo about 34 points tall
    private var shrunk: AlbumLook {
        var l = look
        l.size = 0.4
        l.titleTilt = 0
        return l
    }
}

struct AlbumChip: View {
    let text: String
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold)).frame(width: 12, height: 12)
            }
            Text(text).font(.inter(11, .semibold))
        }
        .foregroundStyle(Theme.ink.opacity(0.62))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.ink.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.ink.opacity(0.10), lineWidth: 1))
    }
}

/// a round light button next to Play; shuffle spins once when tapped. On a page lit by its cover (`ambient`) it's
/// see-through instead, so the cover's colour shows through it.
struct AlbumCircleButton: View {
    let icon: String
    var turns: Double = 0
    var ambient = false
    /// how round its corners are; 17 is a circle
    var corner: CGFloat = 17
    let action: () -> Void
    @Environment(\.albumInk) private var ink

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ambient ? ink.primary ?? .white : Theme.pillInk)
                .rotationEffect(.degrees(turns * 360))
                .frame(width: 33, height: 33)
                .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(ambient ? (ink.primary ?? .white).opacity(0.13) : Theme.pillFill))
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressable(scale: 0.9))
    }
}

/// one song on the album page: cover, title, "Artist • 3:41", stars, ♡ and •••
struct AlbumTrackRow: View {
    let song: Song
    var showStars = true
    /// its place on the album, for the ReEditor's "Numbers"
    var number: Int? = nil
    /// takes it out of the playlist it's in
    var remove: (() -> Void)? = nil
    let onTap: () -> Void

    @Environment(\.albumInk) private var ink
    private var player: Player { Player.shared }
    private var library: Library { Library.shared }
    private var isCurrent: Bool { player.current?.id == song.id }
    private static let liked = Color(red: 0.95, green: 0.26, blue: 0.32)

    var body: some View {
        let isLiked = library.isLiked(song)
        HStack(spacing: 12) {
            front
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(ReFonts.shared.font(ink.bodyFont, size: 14) ?? .inter(14, .semibold))
                    .tracking(ink.bodyFont == nil ? -0.4 : 0)
                    .foregroundStyle(ink.primary ?? .white)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    DownloadBadge(id: song.id)
                    Text(subtitle)
                        .font(ReFonts.shared.font(ink.bodyFont, size: 11.5) ?? .inter(11.5, .medium))
                        .foregroundStyle(ink.secondary ?? .white.opacity(0.55))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if showStars, !ink.hideStars { AlbumStars(songId: song.id) }
            Button { library.toggleLike(song) } label: {
                Image(systemName: isLiked ? "heart.fill" : "heart")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isLiked ? Self.liked : (ink.primary ?? .white).opacity(0.8))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Pressable(scale: 0.85))
            Menu {
                menuItems
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle((ink.primary ?? .white).opacity(0.7))
                    .frame(width: 30, height: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.leading, albumInset)
        .padding(.trailing, 16)
        .padding(.vertical, ink.rows == .cards ? 7 : 1)
        .background {
            if ink.rows == .cards {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill((ink.primary ?? .white).opacity(isCurrent ? 0.16 : 0.07))
                    .padding(.leading, albumInset - 12)
                    .padding(.trailing, 12)
                    .padding(.vertical, 3)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .contextMenu { menuItems }
        .songSwipe(song)
    }

    @ViewBuilder private var menuItems: some View {
        SongMenuItems(song: song)
        if let remove {
            Divider()
            Button("Remove from this playlist", systemImage: "minus.circle", role: .destructive, action: remove)
        }
    }

    /// what the row starts with: the cover, its number, or nothing (the bars still show while it plays)
    @ViewBuilder private var front: some View {
        switch ink.rows {
        case .covers, .cards:
            Artwork(url: song.artworkSmall, corner: 9)
                .frame(width: 39, height: 39)
                .overlay {
                    if isCurrent {
                        ZStack {
                            Color.black.opacity(0.45)
                            EqualizerBars(color: .white, animating: player.isPlaying)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
        case .numbers:
            Group {
                if isCurrent {
                    EqualizerBars(color: ink.primary ?? .white, animating: player.isPlaying)
                } else {
                    Text(number.map(String.init) ?? "")
                        .font(ReFonts.shared.font(ink.bodyFont, size: 20) ?? .inter(20, .black))
                        .foregroundStyle((ink.primary ?? .white).opacity(0.45))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .frame(width: 32, height: 39)
        case .words:
            if isCurrent { EqualizerBars(color: ink.primary ?? .white, animating: player.isPlaying).frame(width: 22, height: 39) }
        }
    }

    private var subtitle: String {
        [song.artist, song.durationText].filter { !$0.isEmpty }.joined(separator: " • ")
    }
}

/// five small stars: tap one to rate up to it, tap the same one again to clear
struct AlbumStars: View {
    let songId: String

    var body: some View {
        let stars = AlbumExtras.shared.stars[songId] ?? 0
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: "star.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(i <= stars ? 0.92 : 0.22))
                    .frame(width: 13, height: 36)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        UISelectionFeedbackGenerator().selectionChanged()
                        AlbumExtras.shared.rate(songId, stars == i ? 0 : i)
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stars) of 5 stars")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: AlbumExtras.shared.rate(songId, min(stars + 1, 5))
            case .decrement: AlbumExtras.shared.rate(songId, stars - 1)
            @unknown default: break
            }
        }
    }
}

/// ── 14 SONGS ── END OF LINE ── 52 MINUTES ──
struct AlbumEndOfLine: View {
    let count: Int
    let seconds: Int
    @Environment(\.albumInk) private var look
    private var ink: Color { look.primary ?? .white }

    var body: some View {
        HStack(spacing: 10) {
            Text(count == 1 ? "1 SONG" : "\(count) SONGS")
                .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                .foregroundStyle(ink.opacity(0.6))
            rule
            Text("END OF LINE")
                .font(.system(size: 10, design: .monospaced))
                .tracking(4.2)
                .foregroundStyle(ink.opacity(0.78))
            rule
            Text("\(max(Int((Double(seconds) / 60).rounded()), seconds > 0 ? 1 : 0)) MINUTES")
                .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                .foregroundStyle(ink.opacity(0.6))
        }
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, albumInset)
        .padding(.top, 26)
        .padding(.bottom, 4)
    }

    private var rule: some View {
        Rectangle().fill(ink.opacity(0.24)).frame(height: 1)
    }
}

/// a quiet section title with a chevron, like Android's PlaylistSectionTitle
struct AlbumSectionTitle: View {
    let title: String
    var chevron = true
    @Environment(\.albumInk) private var ink

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(ReFonts.shared.font(ink.bodyFont, size: 16) ?? .inter(16, .bold))
                .tracking(ink.bodyFont == nil ? -0.96 : 0)
                .foregroundStyle(ink.primary ?? .white)
                .lineLimit(1)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, albumInset)
    }
}

/// "More by …", "Other versions", "Releases for you"
struct AlbumShelfSection: View {
    let title: String
    let lists: [MusicList]
    var artist: ArtistRef? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let artist, !artist.id.isEmpty {
                NavigationLink(value: artist) { AlbumSectionTitle(title: title) }.buttonStyle(.plain)
            } else {
                AlbumSectionTitle(title: title)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: HomeCard.spacing) {
                    ForEach(lists) { list in
                        NavigationLink(value: list) { ListCard(list: list) }
                            .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, albumInset)
            }
        }
        .padding(.top, 28)
        .padding(.bottom, 8)
    }
}

/// everyone singing on the album, most songs first
struct FeaturedArtistsRow: View {
    let artists: [ArtistRef]
    var title = "Featured Artist"
    var chevron = true

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            AlbumSectionTitle(title: title, chevron: chevron)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 15) {
                    ForEach(artists) { artist in
                        NavigationLink(value: artist) { FeaturedArtistBubble(artist: artist) }
                            .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, albumInset)
            }
        }
    }
}

struct FeaturedArtistBubble: View {
    let artist: ArtistRef
    @Environment(\.albumInk) private var ink
    @State private var looked: String?

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().fill(Color(white: 0.16))
                Text(String(artist.name.first ?? "?").uppercased())
                    .font(.inter(30, .bold))
                    .foregroundStyle(.white.opacity(0.45))
                AsyncImage(url: Song.sized(artist.thumbnail ?? looked, 600), transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
                    if case .success(let image) = phase { image.resizable().scaledToFill() }
                }
            }
            .frame(width: 95, height: 95)
            .clipShape(Circle())
            Text(artist.name)
                .font(.inter(13, .semibold))
                .foregroundStyle(ink.primary ?? .white)
                .lineLimit(1)
        }
        .frame(width: 95)
        .task(id: artist.id) {
            // YouTube's album page has no photos of the other singers, so their own page lends one
            guard artist.thumbnail == nil, looked == nil, !artist.id.isEmpty else { return }
            looked = try? await YouTube.shared.artist(artist.id).artist.thumbnail
        }
    }
}
