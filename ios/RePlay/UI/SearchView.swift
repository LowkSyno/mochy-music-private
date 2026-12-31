import SwiftUI
import UIKit

/// the chips under the search field
enum SearchFilter: String, CaseIterable, Identifiable {
    case all = "All", songs = "Songs", videos = "Videos", artists = "Artists", albums = "Albums", playlists = "Playlists", yours = "Yours"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .all: return "sparkles"
        case .songs: return "music.note"
        case .videos: return "play.rectangle.fill"
        case .artists: return "person.fill"
        case .albums: return "square.stack.fill"
        case .playlists: return "music.note.list"
        case .yours: return "heart.fill"
        }
    }
}

struct SearchView: View {
    @State private var query = ""
    @State private var results: [Song] = []
    @State private var finds = SearchFinds()
    @State private var path = NavigationPath()
    @State private var moods: [MoodSection] = []
    @State private var suggestions: [String] = []
    @State private var searching = false
    @State private var problem: String?
    @State private var searched = ""
    /// the search that's on its way
    @State private var asked = ""
    @State private var typingTask: Task<Void, Never>?
    /// songs you already keep that match what's typed, found on the phone while you type
    @State private var mine: [Song] = []
    @State private var filter: SearchFilter = .all
    @State private var videos: [Song] = []
    @State private var videosFor = ""
    @State private var playlists: [MusicList] = []
    @State private var playlistsFor = ""
    /// the top artist's songs out of the results, for the big card: there from the start, so it never grows under your finger
    @State private var topSongs: [Song] = []
    /// a pasted YouTube link, turned into its song
    @State private var linkSong: Song?
    /// the top result's cover as light over the page
    @State private var tint: Color?
    @State private var scroll = SearchScroll()
    @State private var regulars: [YourArtist] = []
    /// pictures for your past searches
    @State private var faces: [String: URL] = [:]
    @State private var surprising = false
    @FocusState private var fieldFocused: Bool

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }
    private var typedNothing: Bool { query.trimmingCharacters(in: .whitespaces).isEmpty }
    private var folded: Bool { fieldFocused || !typedNothing }
    /// the results on hand are for what's in the field right now
    private var settled: Bool { !searched.isEmpty && Self.trim(searched) == Self.trim(query) }
    private static func trim(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack(path: $path) {
            page
                .lightPage()
                .toolbar(.hidden, for: .navigationBar)
                .navigationTitle("Search")
                .onChange(of: query) { _, text in typed(text) }
                .onChange(of: filter) { _, _ in
                    Haptics.tick()
                    loadMore()
                }
                .musicDestinations()
                .navigationDestination(for: BrowseTarget.self) { BrowseShelvesView(target: $0).darkPage() }
                .task {
                    if query.isEmpty, !showsTiles, let preset = UserDefaults.standard.string(forKey: "rpSearch") {
                        query = preset
                    }
                    await loadBrowse()
                }
        }
    }

    /// the field lies over the page, so it stays the same field (keyboard and all) when results take over
    private var page: some View {
        ZStack(alignment: .top) {
            light
            if typedNothing {
                browsePage.transition(.opacity)
            } else {
                resultsPage.transition(.opacity)
            }
            SearchTopBar(scroll: scroll, folded: folded, chips: !typedNothing, history: { fieldFocused = true }) {
                VStack(spacing: 10) {
                    fieldRow
                    if !typedNothing {
                        SearchChips(filter: $filter)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .padding(.top, 6)
            }
        }
        .animation(.easeOut(duration: 0.22), value: typedNothing)
        .paper(.search)
    }

    /// the build's screenshots of the Simple look show the tiles, not a search
    private var showsTiles: Bool {
        #if DEBUG && targetEnvironment(simulator)
        return ShotPlan.on
        #else
        return false
        #endif
    }

    /// the Simple look (Settings → Customisation → App style)
    private var simple: Bool { AppStyle.shared.isSimple(.search) }

    /// Re:Play's glow over the title, or the top result's own colour over its results
    private var light: some View {
        ZStack(alignment: .top) {
            if simple {
                EmptyView()
            } else if typedNothing {
                SearchAura().transition(.opacity)
            } else if let tint {
                LinearGradient(colors: [tint.opacity(0.42), tint.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 520)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .task(id: hero?.url) {
            let found = await CoverTint.of(hero?.url)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.5)) { tint = found }
        }
    }

    // MARK: - the field

    private var fieldRow: some View {
        HStack(spacing: 12) {
            searchField
            if folded {
                Button("Cancel") {
                    query = ""
                    fieldFocused = false
                }
                .font(.inter(15, .semibold))
                .foregroundStyle(Theme.ink)
                .buttonStyle(.plain)
                .fixedSize()
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.horizontal, SearchSide.now)
        .animation(.spring(response: 0.38, dampingFraction: 0.85), value: folded)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(fieldFocused ? Theme.ink : Theme.muted)
            TextField("", text: $query, prompt: Text("Songs, artists, lyrics, links…").foregroundStyle(SettingsLook.placeholder))
                .font(.inter(16, .medium))
                .tracking(-0.3)
                .foregroundStyle(Theme.ink)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($fieldFocused)
                .onSubmit { run(query) }
            if !query.isEmpty {
                Button {
                    query = ""
                    fieldFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            } else if fieldFocused {
                // iOS's own paste button: no "allow paste" question, handy for a YouTube link
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first else { return }
                    Task { @MainActor in query = text.trimmingCharacters(in: .whitespacesAndNewlines) }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.capsule)
                .controlSize(.mini)
                .tint(Color(white: 0.35))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: simple ? 44 : 50)
        .glassFill(Capsule(),
                   fallback: .look(UIColor(red: 0x1A / 255, green: 0x1A / 255, blue: 0x1D / 255, alpha: 1), .white),
                   lift: fieldFocused ? 0.12 : 0.07)
        .overlay(SearchRing(focused: fieldFocused, busy: searching))
        .shadow(color: Theme.accent.opacity(fieldFocused ? 0.25 : 0), radius: 16, y: 4)
        .animation(.easeOut(duration: 0.2), value: fieldFocused)
        .contentShape(Capsule())
        .onTapGesture { fieldFocused = true }
    }

    // MARK: - results

    private var resultsPage: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // two pages, never mixed: what you might mean while you type, then the whole answer at once
                if let song = linkSong {
                    linkResult(song)
                } else if filter == .yours {
                    yoursResults
                } else if settled {
                    finished
                } else {
                    typingResults
                }
            }
            .padding(.top, 116)
            .padding(.bottom, 30)
            .animation(.easeOut(duration: 0.25), value: searched)
            .animation(.easeOut(duration: 0.2), value: searching)
            .onGeometryChange(for: CGFloat.self) { proxy in
                (min(max(-proxy.frame(in: .named("searchScroll")).minY, 0), 80)).rounded()
            } action: { gone in
                scroll.gone = gone
            }
        }
        .coordinateSpace(name: "searchScroll")
        // each filter starts at its own top
        .id(filter)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .barRoom(20)
    }

    @ViewBuilder
    private var finished: some View {
        if let problem {
            problemCard(problem)
        } else {
            if finds.corrected != nil || finds.meant != nil {
                spelling
            }
            Group {
                switch filter {
                case .all: allResults
                case .songs: songsResults
                case .videos: videosResults
                case .artists: artistsResults
                case .albums: listsResults(finds.albums, none: "No albums for this one")
                case .playlists: playlistsResults
                case .yours: EmptyView()
                }
            }
            .opacity(searching ? 0.55 : 1)
            if !searching, results.isEmpty, finds.top == nil, filter == .all {
                nothingFound
            }
        }
    }

    /// while you type: how the words might go on, and what you already keep. No artist yet: half a name is a guess
    @ViewBuilder
    private var typingResults: some View {
        if !suggestions.isEmpty {
            suggestionList
                .padding(.bottom, 22)
        }
        if !mine.isEmpty {
            SearchHeading(title: "In your library")
            VStack(spacing: 2) {
                ForEach(mine.prefix(3)) { song in songRow(song, in: nil, from: mine) }
            }
        }
        if suggestions.isEmpty, mine.isEmpty {
            SearchSkeleton(big: filter == .all)
        }
    }

    private func linkResult(_ song: Song) -> some View {
        let hero = songHero(song, kind: "From your link")
        return Group {
            if simple {
                SimpleTopResult(hero: hero, open: { openHero(hero) }, play: { playHero(hero) }).padding(.horizontal, 24)
            } else {
                TopResultCard(hero: hero, songs: [], open: { openHero(hero) }, play: { playHero(hero) }, second: { secondHero(hero) },
                              playSong: { _ in })
                    .padding(.horizontal, 20)
            }
        }
    }

    /// YouTube changed the spelling (or thinks you should), said out loud, with a way back to your own words
    private var spelling: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let corrected = finds.corrected {
                Text("Showing results for ").font(.inter(14, .medium)).foregroundStyle(Theme.muted)
                    + Text(corrected).font(.inter(14, .bold)).foregroundStyle(Theme.ink)
                Button { run(query, exact: true) } label: {
                    Text("Search for “\(Self.trim(searched))” instead").font(.inter(14, .semibold)).foregroundStyle(Theme.accent)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if let meant = finds.meant {
                Button {
                    query = meant
                    run(meant)
                } label: {
                    (Text("Did you mean ").font(.inter(14, .medium)).foregroundStyle(Theme.muted)
                        + Text(meant).font(.inter(14, .bold)).foregroundStyle(Theme.ink))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    private var suggestionList: some View {
        VStack(spacing: 0) {
            ForEach(suggestions.prefix(6), id: \.self) { suggestion in
                HStack(spacing: 12) {
                    Button {
                        query = suggestion
                        fieldFocused = false
                        run(suggestion)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.muted)
                                .frame(width: 20)
                            marked(suggestion).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    // fills the field without searching yet, like Google's arrow
                    Button {
                        query = suggestion + " "
                        fieldFocused = true
                    } label: {
                        Image(systemName: "arrow.up.left")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 40, height: 46)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Put \(suggestion) in the field")
                }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.stroke))
        .padding(.horizontal, 20)
    }

    /// what you've typed in grey, what it adds in bold
    private func marked(_ suggestion: String) -> Text {
        let start = query.trimmingCharacters(in: .whitespaces)
        guard suggestion.lowercased().hasPrefix(start.lowercased()) else {
            return Text(suggestion).font(.inter(15, .semibold)).foregroundStyle(Theme.ink)
        }
        let same = Text(String(suggestion.prefix(start.count))).font(.inter(15, .medium)).foregroundStyle(Theme.muted)
        let more = Text(String(suggestion.dropFirst(start.count))).font(.inter(15, .bold)).foregroundStyle(Theme.ink)
        return same + more
    }

    private func problemCard(_ text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark").font(.system(size: 28, weight: .semibold)).foregroundStyle(Theme.muted)
            Text(text).font(.inter(14, .medium)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            Button { run(query) } label: {
                Text("Try again")
                    .font(.inter(14, .bold))
                    .foregroundStyle(Theme.onInk)
                    .padding(.horizontal, 20)
                    .frame(height: 40)
                    .background(Theme.ink, in: Capsule())
            }
            .buttonStyle(Pressable())
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    @ViewBuilder
    private var allResults: some View {
        if let hero, simple {
            SimpleTopResult(hero: hero, open: { openHero(hero) }, play: { playHero(hero) })
                .padding(.horizontal, 24)
                .padding(.bottom, 26)
        } else if let hero {
            TopResultCard(hero: hero, songs: topSongs,
                          open: { openHero(hero) }, play: { playHero(hero) }, second: { secondHero(hero) },
                          playSong: { play($0, in: topSongs) })
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
        }
        let shown = simple ? [] : topSongs
        // without an artist on top the first song is the card, and the card's own songs aren't listed twice
        let songs = results.dropFirst(finds.top == nil ? 1 : 0).filter { !shown.contains($0) }
        if !songs.isEmpty {
            SearchHeading(title: "Songs", more: { show(.songs) })
            songPages(Array(songs.prefix(16)))
                .padding(.bottom, 30)
        }
        if !finds.artists.isEmpty {
            SearchHeading(title: "Artists", more: { show(.artists) })
            sideways {
                ForEach(finds.artists) { artist in
                    Button { path.append(artist) } label: {
                        SearchArtist(name: artist.name, cover: artist.artworkURL, size: 100)
                    }
                    .buttonStyle(Pressable())
                    .leansAway()
                }
            }
        }
        if !finds.albums.isEmpty {
            SearchHeading(title: "Albums", more: { show(.albums) })
            sideways { cards(finds.albums) }
        }
        if !videos.isEmpty {
            SearchHeading(title: "Videos", more: { show(.videos) })
            sideways {
                ForEach(videos.prefix(8)) { video in
                    Button { play(video, in: nil) } label: { videoCard(video) }
                        .buttonStyle(Pressable())
                        .contextMenu { SongMenuItems(song: video) }
                        .leansAway()
                }
            }
        }
        if !allPlaylists.isEmpty {
            SearchHeading(title: "Playlists", more: { show(.playlists) })
            sideways { cards(Array(allPlaylists.prefix(10))) }
        }
        if !mine.isEmpty {
            SearchHeading(title: "In your library", more: { show(.yours) })
            VStack(spacing: 2) {
                ForEach(mine.prefix(3)) { song in songRow(song, in: nil, from: mine) }
            }
        }
    }

    private func show(_ picked: SearchFilter) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { filter = picked }
    }

    /// a row you swipe sideways
    private func sideways<Row: View>(@ViewBuilder _ row: () -> Row) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) { row() }
                .padding(.horizontal, 24)
        }
        .padding(.bottom, 30)
    }

    private func cards(_ lists: [MusicList]) -> some View {
        ForEach(lists) { list in
            Button { path.append(list) } label: { ListCard(list: list) }
                .buttonStyle(Pressable())
                .leansAway()
        }
    }

    /// songs four at a time, the next four a swipe away
    private func songPages(_ songs: [Song]) -> some View {
        let rows = Array(repeating: GridItem(.fixed(58), spacing: 4), count: min(songs.count, 4))
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: rows, spacing: 18) {
                ForEach(songs) { song in
                    SongRow(song: song, swipe: false) { play(song, in: nil) }
                        .containerRelativeFrame(.horizontal) { width, _ in min(width, 440) * 0.84 }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 24)
        }
        .scrollTargetBehavior(.viewAligned)
    }

    @ViewBuilder
    private var songsResults: some View {
        if !results.isEmpty {
            playButtons(results)
            VStack(spacing: 2) {
                ForEach(results) { song in songRow(song, in: nil) }
            }
        } else if !searching {
            emptyFilter("No songs for this one")
        }
    }

    @ViewBuilder
    private var videosResults: some View {
        if !videos.isEmpty {
            VStack(spacing: 22) {
                ForEach(videos) { video in
                    Button { play(video, in: nil) } label: { bigVideo(video) }
                        .buttonStyle(Pressable(scale: 0.98))
                        .contextMenu { SongMenuItems(song: video) }
                }
            }
        } else if videosFor == searched && !searched.isEmpty {
            emptyFilter("No videos for this one")
        } else if !(searching && results.isEmpty) {
            SearchSkeleton()
        }
    }

    @ViewBuilder
    private var artistsResults: some View {
        let all = ([finds.top].compactMap { $0 } + finds.artists).reduce(into: [ArtistRef]()) { list, artist in
            if !list.contains(where: { $0.id == artist.id }) { list.append(artist) }
        }
        if all.isEmpty {
            if !searching { emptyFilter("No artists for this one") }
        } else {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                ForEach(all) { artist in
                    Button { path.append(artist) } label: {
                        SearchArtist(name: artist.name, cover: artist.artworkURL, size: 96)
                    }
                    .buttonStyle(Pressable())
                }
            }
            .padding(.horizontal, 16)
        }
    }

    /// YouTube Music's own playlists first, then the ones people made
    private var allPlaylists: [MusicList] {
        var seen = Set<String>()
        return (playlists + finds.playlists).filter { seen.insert($0.id).inserted }
    }

    @ViewBuilder
    private var playlistsResults: some View {
        if allPlaylists.isEmpty && playlistsFor != searched {
            if !(searching && results.isEmpty) { SearchSkeleton() }
        } else {
            listsResults(allPlaylists, none: "No playlists for this one")
        }
    }

    @ViewBuilder
    private func listsResults(_ lists: [MusicList], none: String) -> some View {
        if lists.isEmpty {
            if !searching { emptyFilter(none) }
        } else {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                ForEach(lists) { list in
                    Button { path.append(list) } label: { ListCard(list: list) }
                        .buttonStyle(Pressable())
                }
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder
    private var yoursResults: some View {
        let kept = Self.inLibrary(query, limit: 40)
        if kept.isEmpty {
            emptyFilter("Nothing you keep matches this yet")
        } else {
            playButtons(kept)
            VStack(spacing: 2) {
                ForEach(kept) { song in songRow(song, in: kept) }
            }
        }
    }

    // MARK: - the top result

    /// the artist, or the song when no artist fits better
    private var hero: SearchHero? {
        if let song = linkSong { return songHero(song, kind: "From your link") }
        guard settled else { return nil }
        if let top = finds.top { return artistHero(top) }
        return results.first.map { songHero($0, kind: "Song") }
    }

    private func artistHero(_ artist: ArtistRef) -> SearchHero {
        SearchHero(url: artist.artworkURL, title: artist.name, kind: "Artist", detail: artist.subtitle ?? "", artist: artist)
    }

    private func open(_ artist: ArtistRef) {
        Library.shared.remember(search: settled ? searched : artist.name)
        path.append(artist)
    }

    private func songHero(_ song: Song, kind: String) -> SearchHero {
        let detail = [song.artist, song.durationText].filter { !$0.isEmpty }.joined(separator: " • ")
        return SearchHero(url: song.artworkLarge ?? song.artworkSmall, title: song.title, kind: kind, detail: detail, song: song)
    }

    private func openHero(_ hero: SearchHero) {
        if let artist = hero.artist {
            open(artist)
        } else if let song = hero.song {
            play(song, in: nil)
        }
    }

    private func playHero(_ hero: SearchHero) {
        if let artist = hero.artist { playArtist(artist) } else if let song = hero.song { play(song, in: nil) }
    }

    private func secondHero(_ hero: SearchHero) {
        if let artist = hero.artist {
            playArtist(artist, shuffle: true)
        } else if let song = hero.song {
            Haptics.tap()
            player.playNext(song)
            Toaster.shared.show("Playing next", detail: song.title, icon: "text.line.first.and.arrowtriangle.forward")
        }
    }

    // MARK: - rows and cards

    private func songRow(_ song: Song, in list: [Song]?, from row: [Song] = []) -> some View {
        SongRow(song: song, swipe: false) { play(song, in: list, from: row) }
            .padding(.leading, 24)
            .padding(.trailing, 14)
            .padding(.vertical, 3)
    }

    private func play(_ song: Song, in list: [Song]?, from row: [Song] = []) {
        // a pasted link isn't worth keeping as a search
        if linkSong == nil { Library.shared.remember(search: settled ? searched : query) }
        if let list { player.play(song, in: list) } else { player.playOne(song, from: row) }
    }

    private func playButtons(_ songs: [Song]) -> some View {
        HStack(spacing: 10) {
            Button { player.playAll(songs) } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.inter(15, .bold))
                    .foregroundStyle(Theme.onInk)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Theme.ink, in: Capsule())
            }
            Button { player.playAll(songs, shuffle: true) } label: {
                Label("Shuffle", systemImage: "shuffle")
                    .font(.inter(15, .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Theme.ink.opacity(0.1), in: Capsule())
            }
        }
        .buttonStyle(Pressable(scale: 0.96))
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .padding(.bottom, 14)
    }

    private func videoCard(_ video: Song) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            videoPicture(video, corner: 18)
                .frame(width: 236, height: 133)
            Text(video.title).font(.inter(14, .semibold)).tracking(-0.4).foregroundStyle(Theme.ink).lineLimit(1)
            Text(video.artist).font(.inter(12, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .frame(width: 236, alignment: .leading)
    }

    private func bigVideo(_ video: Song) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            videoPicture(video, corner: 24)
                .aspectRatio(16 / 9, contentMode: .fit)
            VStack(alignment: .leading, spacing: 3) {
                Text(video.title).font(.inter(16, .bold)).tracking(-0.4).foregroundStyle(Theme.ink).lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(video.artist).font(.inter(13, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 20)
        .contentShape(Rectangle())
    }

    private func videoPicture(_ video: Song, corner: CGFloat) -> some View {
        Color.clear
            .overlay { Artwork(url: video.artworkLarge ?? video.artworkSmall, corner: 0) }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.black.opacity(0.55), in: Circle())
                    .padding(10)
            }
            .overlay(alignment: .bottomTrailing) {
                if !video.durationText.isEmpty {
                    Text(video.durationText)
                        .font(.inter(11, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(10)
                }
            }
    }

    private func emptyFilter(_ text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: filter.icon).font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.muted)
            Text(text).font(.inter(15, .semibold)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }

    private var nothingFound: some View {
        VStack(spacing: 14) {
            Image(systemName: "waveform.badge.magnifyingglass")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 92, height: 92)
                .background(Theme.surface, in: Circle())
                .overlay(Circle().strokeBorder(Theme.stroke))
            Text("Nothing found for \"\(searched)\"")
                .font(.inter(20, .bold))
                .tracking(-0.6)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text("Check the spelling, try fewer words, or type a line of the lyrics.")
                .font(.inter(14, .medium))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            ForEach(suggestions.filter { $0.lowercased() != searched.lowercased() }.prefix(3), id: \.self) { suggestion in
                Button {
                    query = suggestion
                    run(suggestion)
                } label: {
                    Label(suggestion, systemImage: "arrow.turn.down.right")
                        .font(.inter(14, .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(Theme.surface, in: Capsule())
                }
                .buttonStyle(Pressable())
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 50)
        .frame(maxWidth: .infinity)
    }

    // MARK: - nothing typed

    /// nothing typed yet: your last searches, what's hot for you, the artists you play most, then every mood as a tile
    private var browsePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                // the Simple look keeps them behind the round button and the field
                if !library.searches.isEmpty, !simple || fieldFocused { recents }
                if !WhatsHot.shared.picks.isEmpty, !simple { spotlight }
                if !regulars.isEmpty, !simple { yourArtists }
                if simple {
                    SimpleBrowse(sections: moods, surprising: surprising, surprise: surprise) { path.append($0) }
                } else {
                    BrowseGrid(sections: moods, surprising: surprising, surprise: surprise) { path.append($0) }
                }
            }
            .padding(.top, simple ? (folded ? 70 : 124) : (folded ? 76 : 132))
            .animation(.spring(response: 0.4, dampingFraction: 0.86), value: folded)
            .animation(.easeOut(duration: 0.2), value: library.searches)
            .onGeometryChange(for: CGFloat.self) { proxy in
                (min(max(-proxy.frame(in: .named("searchScroll")).minY, 0), 80)).rounded()
            } action: { gone in
                scroll.gone = gone
            }
        }
        .coordinateSpace(name: "searchScroll")
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .barRoom(20)
        .onAppear { regulars = Self.yourArtists() }
        .task { await WhatsHot.shared.refresh() }
        .task(id: library.searches) { faces = Self.pictures(for: Array(library.searches.prefix(8))) }
    }

    private var recents: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchHeading(title: "Recent", action: "Clear", more: {
                for past in library.searches { library.forget(search: past) }
            })
            if simple {
                SimpleRecents(searches: Array(library.searches.prefix(8)), faces: faces, open: again, forget: { library.forget(search: $0) })
            } else {
                WrapLines(spacing: 8) {
                    ForEach(Array(library.searches.prefix(8)), id: \.self) { past in
                        RecentChip(text: past, cover: faces[past], open: { again(past) }, forget: { library.forget(search: past) })
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }

    private func again(_ past: String) {
        query = past
        run(past)
    }

    private var spotlight: some View {
        let picks = Array(WhatsHot.shared.picks.prefix(6))
        return VStack(alignment: .leading, spacing: 0) {
            SearchHeading(title: "Start here", note: WhatsHot.shared.personal ? "Hot right now, going by what you play" : "Hot right now")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(picks) { pick in
                        SearchSpotlight(pick: pick) { player.playOne(pick.song, from: picks.map(\.song)) }
                            .containerRelativeFrame(.horizontal) { width, _ in min(width, 440) * 0.84 }
                            .leansAway()
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 24)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    private var yourArtists: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchHeading(title: "Your artists")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(regulars) { artist in
                        Button {
                            query = artist.name
                            run(artist.name)
                        } label: {
                            SearchArtist(name: artist.name, cover: artist.cover)
                        }
                        .buttonStyle(Pressable())
                        .leansAway()
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }

    /// "Surprise me": a playlist out of any mood, shuffled
    private func surprise() {
        guard !surprising else { return }
        Haptics.thud()
        surprising = true
        Task {
            defer { surprising = false }
            let tiles = moods.flatMap(\.tiles).shuffled()
            for tile in tiles.prefix(3) {
                guard let result = try? await YouTube.shared.browse(.mood(tile)) else { continue }
                let lists: [MusicList] = result.shelves.flatMap(\.items).compactMap { (item: ShelfItem) -> MusicList? in
                    if case .list(let list) = item { return list }
                    return nil
                }
                guard let list = lists.randomElement(),
                      let songs = try? await YouTube.shared.songs(of: list), songs.count >= 5 else { continue }
                player.playAll(songs, shuffle: true)
                Toaster.shared.show(list.title, detail: "From \(tile.title)", icon: "dice.fill")
                return
            }
            Toaster.shared.show("No surprise this time", detail: "Try again in a moment", icon: "dice")
        }
    }

    /// the artists you play most, from your play counts, each with the cover of their song you play most
    struct YourArtist: Identifiable {
        let name: String
        let cover: URL?
        var id: String { name }
    }

    /// a cover for each past search that's an artist you play or a song you keep
    @MainActor private static func pictures(for searches: [String]) -> [String: URL] {
        var artists: [String: URL] = [:]
        for artist in yourArtists(limit: 300) { artists[artist.name.lowercased()] = artist.cover }
        var out: [String: URL] = [:]
        for past in searches {
            out[past] = artists[past.lowercased()] ?? inLibrary(past, limit: 1).first?.artworkSmall
        }
        return out
    }

    @MainActor private static func yourArtists(limit: Int = 12) -> [YourArtist] {
        var totals: [String: (plays: Int, best: Int, cover: URL?)] = [:]
        for stat in Library.shared.plays.values {
            let name = stat.song.artist.components(separatedBy: CharacterSet(charactersIn: ",&")).first?
                .trimmingCharacters(in: .whitespaces) ?? ""
            guard !name.isEmpty else { continue }
            var entry = totals[name] ?? (plays: 0, best: 0, cover: nil)
            entry.plays += stat.count
            if stat.count > entry.best {
                entry.best = stat.count
                entry.cover = stat.song.artworkSmall
            }
            totals[name] = entry
        }
        return totals.sorted { $0.value.plays > $1.value.plays }.prefix(limit).map { YourArtist(name: $0.key, cover: $0.value.cover) }
    }

    // searches by itself once you stop typing for a moment
    private func typed(_ text: String) {
        let trimmed = Self.trim(text)
        mine = Self.inLibrary(trimmed)
        // tapped a suggestion or a past search: that search is already on its way
        if searching, trimmed == asked, !trimmed.isEmpty { return }
        typingTask?.cancel()
        searching = false
        linkSong = nil
        // only a space more, or back to what was just searched: the results are still here
        if trimmed == Self.trim(searched), !trimmed.isEmpty, problem == nil { return }
        guard !trimmed.isEmpty else {
            results = []
            videos = []
            videosFor = ""
            playlists = []
            playlistsFor = ""
            topSongs = []
            filter = .all
            finds = SearchFinds()
            suggestions = []
            problem = nil
            searched = ""
            return
        }
        // a pasted YouTube link opens its song straight away
        if trimmed.lowercased().contains("youtu"), let id = ReClipStreams.videoId(in: trimmed) {
            typingTask = Task {
                guard let song = try? await YouTube.shared.song(id), !Task.isCancelled else { return }
                linkSong = song
                Haptics.tick()
            }
            return
        }
        typingTask = Task {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
            // suggestions and results load side by side now; results used to wait for the suggestions first
            let suggest = Task {
                let found = await YouTube.shared.suggestions(trimmed)
                // an answer that comes in late is for something you've typed past already
                guard !Task.isCancelled, let found, Self.trim(query) == trimmed else { return }
                withAnimation(.easeOut(duration: 0.15)) {
                    suggestions = found
                }
            }
            // The answer waits until you've really stopped; the keyboard's Search key doesn't. It's asked for a little
            // before that, so it's there (or nearly) by the time it's shown.
            try? await Task.sleep(nanoseconds: 220_000_000)
            if !Task.isCancelled { Task { _ = try? await YouTube.shared.searchAll(trimmed, sure: false) } }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else {
                suggest.cancel()
                return
            }
            await search(text, sure: false)
        }
    }

    /// Up to 4 kept songs (liked, playlists, downloads, recently played) where every typed word
    /// shows up in the title or artist, ignoring case and accents ("beyonce" finds "Beyoncé").
    /// Titles that start with what you typed come first.
    @MainActor private static func inLibrary(_ text: String, limit: Int = 4) -> [Song] {
        let fold: (String) -> String = { $0.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }
        let typed = fold(text)
        let words = typed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard typed.count >= 2, !words.isEmpty else { return [] }
        var seen = Set<String>()
        var starts: [Song] = []
        var rest: [Song] = []
        for song in LibraryContent.songs + Library.shared.recent where seen.insert(song.id).inserted {
            let title = fold(song.title)
            let hay = title + " " + fold(song.artist)
            guard words.allSatisfy({ hay.contains($0) }) else { continue }
            if title.hasPrefix(typed) { starts.append(song) } else { rest.append(song) }
            if starts.count >= limit { break }
        }
        return Array((starts + rest).prefix(limit))
    }

    /// `exact`: just as it's spelled
    private func run(_ text: String, exact: Bool = false) {
        typingTask?.cancel()
        Library.shared.remember(search: text)
        asked = Self.trim(text)
        searching = !asked.isEmpty
        typingTask = Task { await search(text, exact: exact) }
    }

    private func search(_ text: String, exact: Bool = false, sure: Bool = true) async {
        let trimmed = Self.trim(text)
        guard !trimmed.isEmpty else { return }
        asked = trimmed
        searching = true
        do {
            let found: (songs: [Song], finds: SearchFinds)
            do {
                found = try await YouTube.shared.searchAll(trimmed, exact: exact, sure: sure)
            } catch {
                guard !Task.isCancelled else { return }
                // one quiet retry before telling you it failed: a dropped answer on mobile data is the usual cause
                found = try await YouTube.shared.searchAll(trimmed, exact: exact, sure: sure)
            }
            // a newer search took over; it owns the spinner from here
            guard !Task.isCancelled else { return }
            let known = Set((LibraryContent.songs.prefix(1500) + Library.shared.recent).map { SearchRank.bare(ArtistParse.leadArtist($0.artist)) })
            let songs = SearchRank.order(found.songs, typed: found.finds.corrected ?? trimmed, known: known, sure: sure)
            withAnimation(.easeOut(duration: 0.25)) {
                problem = nil
                results = songs
                finds = found.finds
                topSongs = found.finds.top.map { SearchRank.songs(by: $0, in: songs, most: 3) } ?? []
                searched = trimmed
                searching = false
            }
            warmUp(found.finds)
            loadMore()
        } catch {
            guard !Task.isCancelled else { return }
            problem = "Search didn't work: \(error.localizedDescription)"
            results = []
            topSongs = []
            finds = SearchFinds()
            searched = trimmed
            searching = false
        }
    }

    /// what the picked filter shows on top of the songs, artists and albums
    private func loadMore() {
        if filter == .all || filter == .videos { loadVideos() }
        if filter == .playlists || (filter == .all && finds.playlists.isEmpty) { loadPlaylists() }
    }

    /// YouTube Music's playlists for what was searched, once per search
    private func loadPlaylists() {
        let text = searched.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, playlistsFor != searched else { return }
        let asked = searched
        Task {
            let found = (try? await YouTube.shared.searchPlaylists(text)) ?? []
            guard asked == searched else { return }
            playlists = found
            playlistsFor = asked
        }
    }

    /// the music videos for what was searched, once per search
    private func loadVideos() {
        let text = searched.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, videosFor != searched else { return }
        let asked = searched
        Task {
            let found = (try? await YouTube.shared.searchVideos(text)) ?? []
            guard asked == searched else { return }
            videos = found
            videosFor = asked
        }
    }

    /// the artist's top songs, from the Top result's buttons
    private func playArtist(_ artist: ArtistRef, shuffle: Bool = false) {
        Haptics.tap()
        Library.shared.remember(search: settled ? searched : artist.name)
        Task {
            guard let page = try? await YouTube.shared.artist(artist.id), !page.topSongs.isEmpty else {
                Toaster.shared.show("Couldn't load \(artist.name)", icon: "exclamationmark.triangle")
                return
            }
            player.playAll(shuffle ? await YouTube.shared.artistSongs(page) : page.topSongs, shuffle: shuffle)
        }
    }

    /// loads the top artist's page while you look at the results, so tapping it opens straight away
    private func warmUp(_ finds: SearchFinds) {
        AppLog.note("search: top artist \(finds.top != nil ? "yes" : "no"), \(finds.artists.count) more artists, \(finds.albums.count) albums")
        guard let top = finds.top else { return }
        let asked = searched
        Task {
            // only once you've stopped on these results, so typing doesn't load an artist page per letter
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard asked == searched else { return }
            if let page = try? await YouTube.shared.artist(top.id) {
                AppLog.note("artist page: \(page.topSongs.count) top songs, \(page.shelves.count) shelves (\(page.shelves.map(\.title).joined(separator: ", "))), \(page.similar.count) similar, all songs \(page.allSongs != nil ? "yes" : "no"), radio \(page.radioId != nil ? "yes" : "no")")
            } else {
                AppLog.note("artist page didn't load")
            }
        }
    }

    /// the Browse tiles, and Charts and New releases loaded ahead so they open straight away
    private func loadBrowse() async {
        guard moods.isEmpty, let sections = try? await YouTube.shared.moods() else { return }
        moods = sections
        AppLog.note("browse: \(sections.count) sections, \(sections.reduce(0) { $0 + $1.tiles.count }) tiles")
        for target in [BrowseTarget.charts, .newReleases] {
            let result = (try? await YouTube.shared.browse(target)) ?? BrowseResult()
            AppLog.note("\(target.title): \(result.shelves.count) shelves (\(result.shelves.map { "\($0.title) \($0.items.count)" }.joined(separator: ", "))), artists \(result.artists.map { "\($0.title) \($0.artists.count)" }.joined(separator: ", "))")
        }
    }
}
