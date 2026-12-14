import SwiftUI
import UIKit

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
    @FocusState private var fieldFocused: Bool

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                // Mochy's top: the big title, then a round search field
                MochyPageHeader(title: "Search")
                    .padding(.horizontal, 24)
                searchField
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, 8)
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    browsePage
                } else {
                    List {
                            if !suggestions.isEmpty && searched != query {
                                ForEach(suggestions, id: \.self) { suggestion in
                                    Button {
                                        query = suggestion
                                        run(suggestion)
                                    } label: {
                                        Label(suggestion, systemImage: "magnifyingglass").foregroundStyle(Theme.ink)
                                    }
                                    .listRowBackground(Color.clear)
                                }
                            }
                            if !mine.isEmpty {
                                Text("In your library")
                                    .font(.inter(.title3, .bold))
                                    .padding(.top, 6)
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                ForEach(mine) { song in
                                    SongRow(song: song) {
                                        Library.shared.remember(search: query)
                                        player.play(song, in: mine)
                                    }
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                                }
                            }
                            if searching && results.isEmpty {
                                HStack { Spacer(); ProgressView(); Spacer() }
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                            }
                            if let problem {
                                Text(problem).foregroundStyle(Theme.muted)
                                    .listRowBackground(Color.clear)
                            }
                            if let top = finds.top {
                                topArtist(top)
                            }
                            if !finds.artists.isEmpty {
                                artistsRow
                            }
                            if !finds.albums.isEmpty {
                                albumsRow
                            }
                            if !results.isEmpty && (finds.top != nil || !finds.albums.isEmpty || !mine.isEmpty) {
                                Text("Songs")
                                    .font(.inter(.title3, .bold))
                                    .padding(.top, 6)
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            }
                            ForEach(results) { song in
                                SongRow(song: song) {
                                    Library.shared.remember(search: searched)
                                    player.play(song)
                                }
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                            }
                            if !searching && results.isEmpty && problem == nil && searched == query && !searched.isEmpty {
                                Text("Nothing found for \"\(searched)\" 🥀")
                                    .foregroundStyle(Theme.muted)
                                    .listRowBackground(Color.clear)
                                // the typed words YouTube would have finished it with, as a "did you mean"
                                ForEach(suggestions.filter { $0.lowercased() != searched.lowercased() }.prefix(3), id: \.self) { suggestion in
                                    Button {
                                        query = suggestion
                                        run(suggestion)
                                    } label: {
                                        Label("Try \"\(suggestion)\"", systemImage: "arrow.turn.down.right").foregroundStyle(Theme.ink)
                                    }
                                    .listRowBackground(Color.clear)
                                }
                            }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    .barRoom(20)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            // drawn light while the app is (Settings -> Customisation); what it opens stays dark
            .lightPage()
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Search")
            .onChange(of: query) { _, text in typed(text) }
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

    /// nothing typed yet: your last searches, then Charts and every mood as Mochy tiles
    private var browsePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !library.searches.isEmpty {
                    SearchSectionTitle(title: "Recent searches")
                    VStack(spacing: 8) {
                        ForEach(Array(library.searches.prefix(6)), id: \.self) { past in
                            recentRow(past)
                        }
                    }
                    .padding(.bottom, 30)
                } else if moods.isEmpty {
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
        .animation(.easeOut(duration: 0.2), value: fieldFocused)
        .contentShape(Capsule())
        .onTapGesture { fieldFocused = true }
    }

    private func topArtist(_ top: ArtistRef) -> some View {
        Button {
            Library.shared.remember(search: searched)
            path.append(top)
        } label: {
            HStack(spacing: 14) {
                Artwork(url: top.artworkURL, corner: 0)
                    .frame(width: 76, height: 76)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(top.name).font(.inter(.title3, .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                    Text((["Artist"] + [top.subtitle].compactMap { $0 }).joined(separator: " • "))
                        .font(.inter(.subheadline))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.inter(.footnote, .bold)).foregroundStyle(Theme.muted)
            }
            .padding(12)
            .card(20)
        }
        .buttonStyle(Pressable(scale: 0.98))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }

    private var artistsRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Artists").font(.inter(.title3, .bold)).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(finds.artists) { artist in
                        Button { path.append(artist) } label: {
                            ArtistBubble(artist: artist, size: 96)
                        }
                        .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets())
    }

    private var albumsRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Albums").font(.inter(.title3, .bold)).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(finds.albums) { album in
                        Button { path.append(album) } label: {
                            ListCard(list: album)
                        }
                        .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets())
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
        guard !trimmed.isEmpty else {
            results = []
            finds = SearchFinds()
            suggestions = []
            problem = nil
            searched = ""
            return
        }
        typingTask = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            let words = await YouTube.shared.suggestions(trimmed)
            guard !Task.isCancelled else { return }
            suggestions = words
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            await search(text)
        }
    }

    /// Up to 4 kept songs (liked, playlists, downloads, recently played) where every typed word
    /// shows up in the title or artist, ignoring case and accents ("beyonce" finds "Beyoncé").
    /// Titles that start with what you typed come first.
    @MainActor private static func inLibrary(_ text: String) -> [Song] {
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
            if starts.count >= 4 { break }
        }
        return Array((starts + rest).prefix(4))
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
            guard !Task.isCancelled else { return }
            results = found.songs
            finds = found.finds
            searched = text
            warmUp(found.finds)
        } catch {
            guard !Task.isCancelled else { return }
            problem = "Search didn't work: \(error.localizedDescription)"
            finds = SearchFinds()
            searched = text
        }
        searching = false
    }

    /// loads the top artist's page while you look at the results, so tapping it opens straight away
    private func warmUp(_ finds: SearchFinds) {
        AppLog.note("search: top artist \(finds.top != nil ? "yes" : "no"), \(finds.artists.count) more artists, \(finds.albums.count) albums")
        guard let top = finds.top else { return }
        Task {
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
