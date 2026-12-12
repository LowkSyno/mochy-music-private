import SwiftUI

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
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if library.searches.isEmpty {
                        if moods.isEmpty { emptyHint }
                    } else {
                        Section {
                            ForEach(Array(library.searches.prefix(6)), id: \.self) { past in
                                Button {
                                    query = past
                                    run(past)
                                } label: {
                                    Label(past, systemImage: "clock.arrow.circlepath")
                                        .foregroundStyle(.white)
                                }
                                .swipeActions {
                                    Button(role: .destructive) { library.forget(search: past) } label: {
                                        Label("Remove", systemImage: "trash")
                                    }
                                }
                            }
                        } header: {
                            Text("Recent searches")
                        }
                        .listRowBackground(Color.clear)
                    }
                    BrowseGrid(sections: moods) { path.append($0) }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 18, leading: 24, bottom: 14, trailing: 24))
                } else {
                    if !suggestions.isEmpty && searched != query {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                query = suggestion
                                run(suggestion)
                            } label: {
                                Label(suggestion, systemImage: "magnifyingglass").foregroundStyle(.white)
                            }
                            .listRowBackground(Color.clear)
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
                    if !results.isEmpty && (finds.top != nil || !finds.albums.isEmpty) {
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
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .contentMargins(.bottom, 20, for: .scrollContent)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Search")
            .onChange(of: query) { _, text in typed(text) }
            .musicDestinations()
            .navigationDestination(for: BrowseTarget.self) { BrowseShelvesView(target: $0) }
            .task {
                if query.isEmpty, let preset = UserDefaults.standard.string(forKey: "rpSearch") {
                    query = preset
                }
                await loadBrowse()
            }
        }
    }

    /// Mochy's search field: a plain dark pill, no icon, a touch lighter while you type
    private var searchField: some View {
        HStack(spacing: 10) {
            TextField("", text: $query, prompt: Text("Search songs, artists, albums…").foregroundStyle(Color(red: 0x77 / 255, green: 0x77 / 255, blue: 0x7D / 255)))
                .font(.inter(15, .medium))
                .tracking(-0.3)
                .foregroundStyle(.white)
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
        .background(
            Capsule().fill(fieldFocused
                           ? Color(red: 0x1E / 255, green: 0x1E / 255, blue: 0x21 / 255)
                           : Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x16 / 255))
        )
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
                    Text(top.name).font(.inter(.title3, .bold)).foregroundStyle(.white).lineLimit(1)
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
