import SwiftUI

struct SearchView: View {
    @State private var query = ""
    @State private var results: [Song] = []
    @State private var suggestions: [String] = []
    @State private var searching = false
    @State private var problem: String?
    @State private var searched = ""
    @State private var typingTask: Task<Void, Never>?

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if library.searches.isEmpty {
                        emptyHint
                    } else {
                        Section {
                            ForEach(library.searches, id: \.self) { past in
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
            .contentMargins(.bottom, 90, for: .scrollContent)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Search")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Songs, artists, vibes")
            .onSubmit(of: .search) { run(query) }
            .onChange(of: query) { _, text in typed(text) }
            .task {
                if query.isEmpty, let preset = UserDefaults.standard.string(forKey: "rpSearch") {
                    query = preset
                }
            }
        }
    }

    private var emptyHint: some View {
        VStack(spacing: 10) {
            Image(systemName: "waveform.and.magnifyingglass")
                .font(.system(size: 44))
                .foregroundStyle(Theme.gradient)
            Text("Find anything on YouTube Music").font(.headline)
            Text("Tap a song and a radio of similar songs keeps playing after it.")
                .font(.subheadline)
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
            let found = try await YouTube.shared.search(trimmed)
            guard !Task.isCancelled else { return }
            results = found
            searched = text
        } catch {
            guard !Task.isCancelled else { return }
            problem = "Search didn't work: \(error.localizedDescription)"
            searched = text
        }
        searching = false
    }
}
