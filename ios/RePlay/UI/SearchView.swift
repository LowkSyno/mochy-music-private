import SwiftUI
import UIKit

/// the chips under the search field
enum SearchFilter: String, CaseIterable, Identifiable {
    case all = "All", songs = "Songs", videos = "Videos", artists = "Artists", albums = "Albums", yours = "Yours"
    var id: String { rawValue }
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
    @State private var typingTask: Task<Void, Never>?
    /// songs you already keep that match what's typed, found on the phone while you type
    @State private var mine: [Song] = []
    @State private var filter: SearchFilter = .all
    @State private var videos: [Song] = []
    @State private var videosFor = ""
    /// a pasted YouTube link, turned into its song
    @State private var linkSong: Song?
    @FocusState private var fieldFocused: Bool

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }
    private var typedNothing: Bool { query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                // Mochy's top: the big title, then a round search field
                MochyPageHeader(title: "Search")
                    .padding(.horizontal, 24)
                    .background(alignment: .topLeading) { SearchAura().allowsHitTesting(false) }
                searchField
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, typedNothing ? 8 : 4)
                if typedNothing {
                    browsePage
                } else {
                    filterChips
                        .padding(.bottom, 6)
                    resultsPage
                }
            }
            .background(Theme.background.ignoresSafeArea())
            // drawn light while the app is (Settings -> Customisation); what it opens stays dark
            .lightPage()
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Search")
            .onChange(of: query) { _, text in typed(text) }
            .onChange(of: filter) { _, picked in
                Haptics.tick()
                if picked == .videos || picked == .all { loadVideos() }
            }
            .musicDestinations()
            .navigationDestination(for: BrowseTarget.self) { BrowseShelvesView(target: $0).darkPage() }
            .task {
                if query.isEmpty, let preset = UserDefaults.standard.string(forKey: "rpSearch") {
                    query = preset
                }
                await loadBrowse()
            }
        }
    }

    // MARK: - results

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchFilter.allCases) { chip in
                    let on = filter == chip
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { filter = chip }
                    } label: {
                        Text(chip.rawValue)
                            .font(.inter(14, .semibold))
                            .tracking(-0.3)
                            .foregroundStyle(on ? Color.white : Theme.ink)
                            .padding(.horizontal, 16)
                            .frame(height: 34)
                            .background {
                                if on { Capsule().fill(Theme.gradient).shadow(color: Theme.accent.opacity(0.4), radius: 8, y: 3) }
                                else { Capsule().fill(Theme.ink.opacity(0.08)) }
                            }
                    }
                    .buttonStyle(Pressable(scale: 0.94))
                }
            }
            .padding(.horizontal, 24)
        }
    }

    private var resultsPage: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !suggestions.isEmpty && searched != query {
                    suggestionList
                        .padding(.bottom, 14)
                }
                if let problem {
                    Text(problem).font(.inter(14, .medium)).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 24).padding(.vertical, 10)
                }
                switch filter {
                case .all: allResults
                case .songs: songsResults
                case .videos: videosResults
                case .artists: artistsResults
                case .albums: albumsResults
                case .yours: yoursResults
                }
                if searching && results.isEmpty && linkSong == nil {
                    loadingRows
                }
                if !searching && results.isEmpty && finds.top == nil && problem == nil && searched == query && !searched.isEmpty {
                    nothingFound
                }
            }
            .padding(.bottom, 30)
            .animation(.easeOut(duration: 0.25), value: searched)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .barRoom(20)
    }

    private var suggestionList: some View {
        VStack(spacing: 0) {
            ForEach(suggestions.prefix(6), id: \.self) { suggestion in
                HStack(spacing: 14) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 22)
                    Text(suggestion)
                        .font(.inter(15, .medium))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    // fills the field without searching yet, like Google's arrow
                    Button {
                        query = suggestion + " "
                        fieldFocused = true
                    } label: {
                        Image(systemName: "arrow.up.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 24)
                .frame(height: 44)
                .contentShape(Rectangle())
                .onTapGesture {
                    query = suggestion
                    run(suggestion)
                }
            }
        }
    }

    @ViewBuilder
    private var allResults: some View {
        if let hero = heroCard {
            sectionTitle("Top result")
            hero
                .padding(.horizontal, 20)
                .padding(.bottom, 26)
        }
        let songs = linkSong == nil ? Array(results.dropFirst(finds.top == nil ? 1 : 0)) : results
        if !songs.isEmpty {
            sectionTitle("Songs", more: songs.count > 4 ? seeAllSongs : nil)
            VStack(spacing: 2) {
                ForEach(songs.prefix(4)) { song in songRow(song, in: songs) }
            }
            .padding(.bottom, 24)
        }
        if !finds.artists.isEmpty {
            sectionTitle("Artists", more: { filter = .artists })
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(finds.artists) { artist in
                        Button { path.append(artist) } label: { ArtistBubble(artist: artist, size: 104) }
                            .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 24)
        }
        if !finds.albums.isEmpty {
            sectionTitle("Albums", more: { filter = .albums })
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(finds.albums) { album in
                        Button { path.append(album) } label: { ListCard(list: album) }
                            .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 24)
        }
        if !videos.isEmpty {
            sectionTitle("Videos", more: { filter = .videos })
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(videos.prefix(8)) { video in
                        Button { player.play(video) } label: { videoCard(video) }
                            .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 24)
        }
        if !mine.isEmpty {
            sectionTitle("In your library", more: { filter = .yours })
            VStack(spacing: 2) {
                ForEach(mine.prefix(3)) { song in songRow(song, in: mine) }
            }
        }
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
            VStack(spacing: 10) {
                ForEach(videos) { video in
                    Button { player.play(video) } label: {
                        HStack(spacing: 12) {
                            Artwork(url: video.artworkSmall, corner: 10)
                                .aspectRatio(16 / 9, contentMode: .fill)
                                .frame(width: 136, height: 77)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(video.title).font(.inter(14, .semibold)).foregroundStyle(Theme.ink).lineLimit(2)
                                Text(video.artist).font(.inter(12, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 24)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Pressable(scale: 0.98))
                    .contextMenu { SongMenuItems(song: video) }
                }
            }
        } else if videosFor == searched && !searched.isEmpty {
            emptyFilter("No videos for this one")
        } else {
            loadingRows
        }
    }

    @ViewBuilder
    private var artistsResults: some View {
        let all = ([finds.top].compactMap { $0 } + finds.artists).reduce(into: [ArtistRef]()) { list, artist in
            if !list.contains(where: { $0.id == artist.id }) { list.append(artist) }
        }
        if all.isEmpty {
            emptyFilter("No artists for this one")
        } else {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                ForEach(all) { artist in
                    Button { path.append(artist) } label: { ArtistBubble(artist: artist, size: 100) }
                        .buttonStyle(Pressable())
                }
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder
    private var albumsResults: some View {
        if finds.albums.isEmpty {
            emptyFilter("No albums for this one")
        } else {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                ForEach(finds.albums) { album in
                    Button { path.append(album) } label: { ListCard(list: album) }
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

    /// Spotify's big "Top result": the artist (or the song) on its own blurred cover, with a play button
    private var heroCard: AnyView? {
        if let song = linkSong {
            return AnyView(TopResultCard(url: song.artworkLarge ?? song.artworkSmall, title: song.title, kind: "From your link",
                                         detail: song.artist, round: false,
                                         open: { player.play(song) }, play: { player.play(song) }))
        }
        if let top = finds.top {
            return AnyView(TopResultCard(url: top.artworkURL, title: top.name, kind: "Artist", detail: top.subtitle ?? "",
                                         round: true,
                                         open: {
                                             Library.shared.remember(search: searched)
                                             path.append(top)
                                         },
                                         play: { playArtist(top) }))
        }
        if let song = results.first {
            return AnyView(TopResultCard(url: song.artworkLarge ?? song.artworkSmall, title: song.title, kind: "Song",
                                         detail: song.artist, round: false,
                                         open: { play(song, in: nil) }, play: { play(song, in: nil) }))
        }
        return nil
    }

    private func seeAllSongs() { filter = .songs }

    private func sectionTitle(_ title: String, more: (() -> Void)? = nil) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Capsule().fill(Theme.gradient).frame(width: 4, height: 18)
            Text(title)
                .font(.inter(21, .bold))
                .tracking(-0.8)
                .foregroundStyle(Theme.ink)
            Spacer()
            if let more {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { more() }
                } label: {
                    Text("See all").font(.inter(13, .semibold)).foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
    }

    private func songRow(_ song: Song, in list: [Song]?) -> some View {
        SongRow(song: song, swipe: false) { play(song, in: list) }
            .padding(.leading, 24)
            .padding(.trailing, 14)
            .padding(.vertical, 3)
    }

    private func play(_ song: Song, in list: [Song]?) {
        Library.shared.remember(search: searched.isEmpty ? query : searched)
        if let list { player.play(song, in: list) } else { player.play(song) }
    }

    private func playButtons(_ songs: [Song]) -> some View {
        HStack(spacing: 10) {
            Button { player.playAll(songs) } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.inter(15, .bold))
                    .foregroundStyle(Theme.background)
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
            Artwork(url: video.artworkSmall, corner: 14)
                .aspectRatio(16 / 9, contentMode: .fill)
                .frame(width: 220, height: 124)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(.black.opacity(0.55), in: Circle())
                        .padding(8)
                }
            Text(video.title).font(.inter(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            Text(video.artist).font(.inter(12, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .frame(width: 220, alignment: .leading)
    }

    private var loadingRows: some View {
        VStack(spacing: 14) {
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 8).fill(Theme.ink.opacity(0.07)).frame(width: 50, height: 50)
                    VStack(alignment: .leading, spacing: 7) {
                        Capsule().fill(Theme.ink.opacity(0.07)).frame(width: 170, height: 11)
                        Capsule().fill(Theme.ink.opacity(0.05)).frame(width: 110, height: 9)
                    }
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .transition(.opacity)
    }

    private func emptyFilter(_ text: String) -> some View {
        Text(text)
            .font(.inter(15, .medium))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
    }

    private var nothingFound: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.badge.magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(Theme.muted)
            Text("Nothing found for \"\(searched)\"")
                .font(.inter(17, .bold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text("Check the spelling, try fewer words, or search the lyrics you remember.")
                .font(.inter(14, .medium))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            ForEach(suggestions.filter { $0.lowercased() != searched.lowercased() }.prefix(3), id: \.self) { suggestion in
                Button {
                    query = suggestion
                    run(suggestion)
                } label: {
                    Label("Try \"\(suggestion)\"", systemImage: "arrow.turn.down.right")
                        .font(.inter(14, .semibold))
                        .foregroundStyle(Theme.ink)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 50)
        .frame(maxWidth: .infinity)
    }

    // MARK: - nothing typed

    /// nothing typed yet: your last searches, the artists you play most, then Charts and every mood as Mochy tiles
    private var browsePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !library.searches.isEmpty {
                    HStack(alignment: .firstTextBaseline) {
                        SearchSectionTitle(title: "Recent searches")
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) {
                                for past in library.searches { library.forget(search: past) }
                            }
                        } label: {
                            Text("Clear").font(.inter(13, .semibold)).foregroundStyle(Theme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                    VStack(spacing: 8) {
                        ForEach(Array(library.searches.prefix(5)), id: \.self) { past in
                            recentRow(past)
                        }
                    }
                    .padding(.bottom, 30)
                }
                let artists = Self.yourArtists()
                if !artists.isEmpty {
                    SearchSectionTitle(title: "Your artists")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 14) {
                            ForEach(artists) { artist in
                                Button {
                                    query = artist.name
                                    run(artist.name)
                                } label: {
                                    VStack(spacing: 8) {
                                        Artwork(url: artist.cover, corner: 0)
                                            .frame(width: 84, height: 84)
                                            .clipShape(Circle())
                                        Text(artist.name)
                                            .font(.inter(12, .semibold))
                                            .foregroundStyle(Theme.ink)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 84)
                                }
                                .buttonStyle(Pressable())
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                    .padding(.horizontal, -24)
                    .padding(.bottom, 30)
                }
                if library.searches.isEmpty && moods.isEmpty {
                    emptyHint
                        .padding(.top, 60)
                }
                BrowseGrid(sections: moods) { path.append($0) }
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .barRoom(20)
    }

    /// the artists you play most, from your play counts, each with the cover of their song you play most
    struct YourArtist: Identifiable {
        let name: String
        let cover: URL?
        var id: String { name }
    }

    @MainActor private static func yourArtists() -> [YourArtist] {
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
        return totals.sorted { $0.value.plays > $1.value.plays }.prefix(10).map { YourArtist(name: $0.key, cover: $0.value.cover) }
    }

    /// one past search as a dark pill, like Android's; the cross forgets it
    private func recentRow(_ past: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.look(UIColor(red: 0x9A / 255, green: 0x9A / 255, blue: 0xA0 / 255, alpha: 1), LightUi.muted))
            Text(past)
                .font(.inter(15, .medium))
                .tracking(-0.3)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Spacer(minLength: 8)
            Button {
                withAnimation(.easeOut(duration: 0.2)) { library.forget(search: past) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .frame(minHeight: 48)
        .glassFill(RoundedRectangle(cornerRadius: 14, style: .continuous),
                   fallback: .look(UIColor(red: 0x12 / 255, green: 0x12 / 255, blue: 0x14 / 255, alpha: 1), .white), lift: 0.03)
        .contentShape(Rectangle())
        .onTapGesture {
            query = past
            run(past)
        }
    }

    /// Mochy's search field: a plain dark pill, no icon, a touch lighter while you type
    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(fieldFocused ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.muted))
            TextField("", text: $query, prompt: Text("Search songs, artists, albums…").foregroundStyle(SettingsLook.placeholder))
                .font(.inter(15, .medium))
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
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .glassFill(Capsule(),
                   fallback: fieldFocused
                       ? .look(UIColor(red: 0x1E / 255, green: 0x1E / 255, blue: 0x21 / 255, alpha: 1), .white)
                       : .look(UIColor(red: 0x14 / 255, green: 0x14 / 255, blue: 0x16 / 255, alpha: 1), .white),
                   lift: fieldFocused ? 0.1 : 0.05)
        .overlay(Capsule().strokeBorder(Theme.gradient, lineWidth: 1.5).opacity(fieldFocused ? 0.9 : 0))
        .shadow(color: Theme.accent.opacity(fieldFocused ? 0.35 : 0), radius: 16, y: 4)
        .animation(.easeOut(duration: 0.2), value: fieldFocused)
        .contentShape(Capsule())
        .onTapGesture { fieldFocused = true }
    }

    private var emptyHint: some View {
        VStack(spacing: 10) {
            Image(systemName: "waveform.and.magnifyingglass")
                .font(.system(size: 44))
                .foregroundStyle(Theme.gradient)
            Text("Find anything on YouTube Music").font(.inter(.headline))
            Text("Tap a song and a radio of similar songs keeps playing after it.")
                .font(.inter(.subheadline))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    // searches by itself once you stop typing for a moment
    private func typed(_ text: String) {
        typingTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        mine = Self.inLibrary(trimmed)
        linkSong = nil
        guard !trimmed.isEmpty else {
            results = []
            videos = []
            videosFor = ""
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
                let words = await YouTube.shared.suggestions(trimmed)
                guard !Task.isCancelled else { return }
                suggestions = words
            }
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled else {
                suggest.cancel()
                return
            }
            await search(text)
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

    private func run(_ text: String) {
        typingTask?.cancel()
        Library.shared.remember(search: text)
        typingTask = Task { await search(text) }
    }

    private func search(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        searching = true
        problem = nil
        do {
            let found = try await YouTube.shared.searchAll(trimmed)
            // a newer search took over; it owns the spinner from here
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                results = found.songs
                finds = found.finds
                searched = text
            }
            warmUp(found.finds)
            if filter == .all || filter == .videos { loadVideos() }
        } catch {
            guard !Task.isCancelled else { return }
            // one quiet retry before telling you it failed: a dropped answer on mobile data is the usual cause
            if let again = try? await YouTube.shared.searchAll(trimmed), !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.25)) {
                    results = again.songs
                    finds = again.finds
                    searched = text
                }
                searching = false
                return
            }
            guard !Task.isCancelled else { return }
            problem = "Search didn't work: \(error.localizedDescription)"
            finds = SearchFinds()
            searched = text
        }
        searching = false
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

    /// the artist's top songs, from the Top result's play button
    private func playArtist(_ artist: ArtistRef) {
        Haptics.tap()
        Library.shared.remember(search: searched)
        Task {
            guard let page = try? await YouTube.shared.artist(artist.id), !page.topSongs.isEmpty else {
                Toaster.shared.show("Couldn't load \(artist.name)", icon: "exclamationmark.triangle")
                return
            }
            player.playAll(page.topSongs)
        }
    }

    /// loads the top artist's page while you look at the results, so tapping it opens straight away
    private func warmUp(_ finds: SearchFinds) {
        AppLog.note("search: top artist \(finds.top != nil ? "yes" : "no"), \(finds.artists.count) more artists, \(finds.albums.count) albums")
        guard let top = finds.top else { return }
        let asked = searched
        Task {
            // only once you've stopped on these results, so typing doesn't load an artist page per letter
            try? await Task.sleep(nanoseconds: 1_200_000_000)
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

/// the big Top result card: the cover blurred behind, the picture, the name and a round play button
struct TopResultCard: View {
    let url: URL?
    let title: String
    let kind: String
    let detail: String
    let round: Bool
    let open: () -> Void
    let play: () -> Void

    var body: some View {
        Button(action: open) {
            ZStack(alignment: .bottomLeading) {
                Artwork(url: url, corner: 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scaleEffect(1.6)
                    .blur(radius: 38)
                    .opacity(0.85)
                    .clipped()
                    .allowsHitTesting(false)
                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 12) {
                        Group {
                            if round {
                                Artwork(url: url, corner: 0).frame(width: 108, height: 108).clipShape(Circle())
                            } else {
                                Artwork(url: url, corner: 16).frame(width: 108, height: 108)
                            }
                        }
                        .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                        Text(title)
                            .font(.inter(26, .bold))
                            .tracking(-1)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                        HStack(spacing: 8) {
                            Text(kind)
                                .font(.inter(11, .bold))
                                .textCase(.uppercase)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.2), in: Capsule())
                            if !detail.isEmpty {
                                Text(detail).font(.inter(13, .medium)).opacity(0.85).lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Button(action: play) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 56, height: 56)
                            .background(.white, in: Circle())
                            .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
                    }
                    .buttonStyle(Pressable(scale: 0.9))
                    .accessibilityLabel("Play \(title)")
                }
                .padding(18)
            }
            .foregroundStyle(.white)
            .frame(height: 270)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.98))
    }
}


/// Re:Play's slow drifting glow behind the Search title
struct SearchAura: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle().fill(Theme.accent.opacity(0.35))
                    .frame(width: 220, height: 220)
                    .offset(x: CGFloat(cos(t / 3)) * 40 - 20, y: CGFloat(sin(t / 4)) * 20 - 40)
                Circle().fill(Color.purple.opacity(0.25))
                    .frame(width: 180, height: 180)
                    .offset(x: CGFloat(sin(t / 5)) * 60 + 140, y: CGFloat(cos(t / 3)) * 18 - 50)
            }
            .blur(radius: 60)
        }
        .frame(height: 120)
    }
}
