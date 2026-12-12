import SwiftUI

/// Library → Podcasts: search shows, what you're in the middle of, new episodes and the shows you follow.
struct PodcastsView: View {
    @State private var query = ""
    @State private var results: [PodcastShow] = []
    @State private var searching = false
    @State private var problem: String?

    private var podcasts: Podcasts { Podcasts.shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    searchResults
                } else {
                    if !podcasts.continueListening.isEmpty {
                        continueRow
                    }
                    if !podcasts.newEpisodes.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(title: "New episodes", subtitle: "From the shows you follow")
                            ForEach(podcasts.newEpisodes.prefix(8)) { episode in
                                EpisodeRow(episode: episode, showsShow: true) {
                                    podcasts.play(episode, in: podcasts.newEpisodes)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    following
                }
            }
            .padding(.vertical, 12)
        }
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Podcasts")
        .searchable(text: $query, prompt: "Search podcasts")
        .onSubmit(of: .search) { Task { await search() } }
        .task(id: query) {
            // searches by itself a moment after you stop typing
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            await search()
        }
        .task { await podcasts.refreshFollows() }
        .refreshable { await podcasts.refreshFollows(force: true) }
        .navigationDestination(for: PodcastShow.self) { show in
            PodcastShowView(show: show)
        }
    }

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 10) {
            if searching && results.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
            } else if let problem, results.isEmpty {
                Text(problem).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(.top, 30)
            }
            ForEach(results) { show in
                NavigationLink(value: show) {
                    ShowRow(show: show)
                }
                .buttonStyle(Pressable(scale: 0.98))
            }
        }
        .padding(.horizontal, 20)
    }

    private var continueRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Continue listening").padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(podcasts.continueListening.prefix(10), id: \.episode.id) { entry in
                        ContinueCard(entry: entry)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    @ViewBuilder private var following: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Following", subtitle: podcasts.follows.isEmpty ? nil : "\(podcasts.follows.count) shows")
            if podcasts.follows.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "mic.fill").font(.system(size: 36)).foregroundStyle(Theme.gradient)
                    Text("Find a show").font(.inter(.headline))
                    Text("Search above, open a show and tap Follow. New episodes land here, and every episode remembers where you stopped.")
                        .font(.inter(.subheadline))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(22)
                .card()
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 16) {
                    ForEach(podcasts.follows) { show in
                        NavigationLink(value: show) {
                            VStack(alignment: .leading, spacing: 6) {
                                Artwork(url: show.artworkURL, corner: 16)
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(alignment: .topTrailing) {
                                        if (podcasts.latest[show.id] ?? []).contains(where: { podcasts.isNew($0) && podcasts.progress[$0.id] == nil }) {
                                            Text("NEW")
                                                .font(.inter(.caption2, .heavy))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 4)
                                                .background(Theme.accent, in: Capsule())
                                                .foregroundStyle(.black)
                                                .padding(8)
                                        }
                                    }
                                Text(show.title).font(.inter(.subheadline, .semibold)).foregroundStyle(.white).lineLimit(1)
                                if let author = show.author {
                                    Text(author).font(.inter(.caption)).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                            }
                        }
                        .buttonStyle(Pressable(scale: 0.96))
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            results = []
            return
        }
        searching = true
        problem = nil
        defer { searching = false }
        do {
            let found = try await YouTube.shared.podcastSearch(text)
            // you kept typing: a newer search will fill this in
            guard text == query.trimmingCharacters(in: .whitespaces) else { return }
            results = found
            if found.isEmpty { problem = "No shows found for \(text)" }
        } catch {
            problem = error.localizedDescription
        }
    }
}

private struct ShowRow: View {
    let show: PodcastShow

    var body: some View {
        HStack(spacing: 12) {
            Artwork(url: show.artworkURL, corner: 12)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(show.title).font(.inter(.body, .semibold)).foregroundStyle(.white).lineLimit(2)
                if let author = show.author {
                    Text(author).font(.inter(.subheadline)).foregroundStyle(Theme.muted).lineLimit(1)
                }
            }
            Spacer()
            if Podcasts.shared.isFollowing(show.id) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
            }
            Image(systemName: "chevron.right").font(.inter(.footnote, .bold)).foregroundStyle(Theme.muted)
        }
        .padding(10)
        .card(18)
    }
}

/// Home: the episodes you're in the middle of, so they're one tap away
struct PodcastHomeShelf: View {
    private var podcasts: Podcasts { Podcasts.shared }

    var body: some View {
        let entries = Array(podcasts.continueListening.prefix(10))
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(title: "Pick up your podcasts")
                    NavigationLink {
                        PodcastsView()
                    } label: {
                        Text("All").font(.inter(.subheadline, .semibold)).foregroundStyle(Theme.accent)
                    }
                }
                .padding(.horizontal, 20)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(entries, id: \.episode.id) { entry in
                            ContinueCard(entry: entry)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }
}

/// an episode you're in the middle of: tap to pick up where you stopped
private struct ContinueCard: View {
    let entry: Podcasts.Progress

    var body: some View {
        Button { Podcasts.shared.play(entry.episode) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Artwork(url: entry.episode.song.artworkLarge, corner: 14)
                    .frame(width: 150, height: 150)
                    .overlay(alignment: .bottomLeading) {
                        Image(systemName: "play.fill")
                            .font(.inter(.caption, .bold))
                            .foregroundStyle(.black)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.white))
                            .padding(8)
                    }
                ProgressView(value: entry.fraction)
                    .tint(Theme.accent)
                    .frame(width: 150)
                Text(entry.episode.title).font(.inter(.subheadline, .semibold)).foregroundStyle(.white).lineLimit(2)
                    .frame(width: 150, alignment: .leading)
                Text("\(EpisodeRow.minutes(entry.left)) left · \(entry.episode.showTitle)")
                    .font(.inter(.caption))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .frame(width: 150, alignment: .leading)
            }
        }
        .buttonStyle(Pressable(scale: 0.96))
    }
}

/// one episode: date, length or time left, how far you got, and a ••• menu
struct EpisodeRow: View {
    let episode: PodcastEpisode
    var showsShow = false
    let onTap: () -> Void

    private var podcasts: Podcasts { Podcasts.shared }
    private var player: Player { Player.shared }
    private var saved: Podcasts.Progress? { podcasts.progress[episode.id] }
    private var isCurrent: Bool { player.current?.id == episode.id }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Artwork(url: episode.song.artworkSmall, corner: 10)
                .frame(width: 56, height: 56)
                .overlay {
                    if isCurrent {
                        ZStack {
                            Color.black.opacity(0.45)
                            EqualizerBars(color: .white, animating: player.isPlaying)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if podcasts.isNew(episode) && saved == nil {
                        Text("NEW").font(.inter(.caption2, .heavy)).foregroundStyle(Theme.accent)
                    }
                    Text(meta).font(.inter(.caption)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Text(episode.title)
                    .font(.inter(.body, .semibold))
                    .foregroundStyle(isCurrent ? Theme.accent : (saved?.played == true ? Theme.muted : .white))
                    .lineLimit(2)
                if let about = episode.description, !showsShow {
                    Text(about).font(.inter(.caption)).foregroundStyle(Theme.muted).lineLimit(2)
                }
                if let saved, !saved.played, saved.position > 30 {
                    ProgressView(value: saved.fraction).tint(Theme.accent).padding(.top, 2)
                }
            }
            Spacer(minLength: 4)
            Menu {
                EpisodeMenuItems(episode: episode)
            } label: {
                Image(systemName: saved?.played == true ? "checkmark.circle.fill" : "ellipsis")
                    .font(.inter(.body, .semibold))
                    .foregroundStyle(saved?.played == true ? Theme.accent : Theme.muted)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .contextMenu { EpisodeMenuItems(episode: episode) }
    }

    private var meta: String {
        var parts: [String] = []
        if showsShow { parts.append(episode.showTitle) }
        if let date = episode.date { parts.append(date) }
        if let saved, !saved.played, saved.position > 30 {
            parts.append("\(Self.minutes(saved.left)) left")
        } else if let seconds = episode.duration, seconds > 0 {
            parts.append(Self.minutes(Double(seconds)))
        }
        return parts.joined(separator: " · ")
    }

    static func minutes(_ seconds: Double) -> String {
        let total = Int(seconds / 60)
        if total >= 60 { return "\(total / 60) hr \(total % 60) min" }
        return "\(max(total, 1)) min"
    }
}

struct EpisodeMenuItems: View {
    let episode: PodcastEpisode

    private var podcasts: Podcasts { Podcasts.shared }

    var body: some View {
        let played = podcasts.progress[episode.id]?.played == true
        Button { podcasts.setPlayed(episode, !played) } label: {
            Label(played ? "Mark as not played" : "Mark as played", systemImage: played ? "arrow.uturn.backward.circle" : "checkmark.circle")
        }
        Button {
            podcasts.remember([episode])
            Player.shared.playNext(episode.song)
        } label: {
            Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
        Button {
            podcasts.remember([episode])
            Player.shared.addToQueue(episode.song)
        } label: {
            Label("Add to queue", systemImage: "text.append")
        }
        DownloadMenuItem(song: episode.song)
        if let url = episode.song.shareURL {
            ShareLink(item: url, message: Text("\(episode.title) · \(episode.showTitle)")) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }
}

/// A show: its cover, what it's about, Follow, and every episode (more load as you scroll).
struct PodcastShowView: View {
    let show: PodcastShow
    @State private var page: PodcastShowPage?
    @State private var episodes: [PodcastEpisode] = []
    @State private var next: String?
    @State private var loadingMore = false
    @State private var problem: String?
    @State private var aboutOpen = false

    private var podcasts: Podcasts { Podcasts.shared }
    private var current: PodcastShow { page?.show ?? show }

    var body: some View {
        List {
            header
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            if page == nil && problem == nil {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if let problem {
                Text(problem).foregroundStyle(Theme.muted).listRowBackground(Color.clear)
            }
            ForEach(episodes) { episode in
                EpisodeRow(episode: episode) { podcasts.play(episode, in: episodes) }
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(Color.white.opacity(0.06))
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                    .onAppear {
                        if episode.id == episodes.last?.id { Task { await loadMore() } }
                    }
            }
            if loadingMore {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var header: some View {
        VStack(spacing: 14) {
            Artwork(url: current.artworkURL, corner: 22)
                .frame(width: 200, height: 200)
                .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
            VStack(spacing: 4) {
                Text(current.title).font(.inter(.title2, .bold)).multilineTextAlignment(.center)
                if let author = current.author {
                    Text(author).font(.inter(.subheadline)).foregroundStyle(Theme.muted)
                }
            }
            HStack(spacing: 10) {
                Button {
                    podcasts.toggleFollow(current, latest: episodes)
                } label: {
                    if podcasts.isFollowing(current.id) {
                        Pill(title: "Following", icon: "checkmark")
                    } else {
                        Pill(title: "Follow", icon: "plus", iconColor: .black, filled: true)
                    }
                }
                if let first = episodes.first {
                    Button { podcasts.play(first, in: episodes) } label: {
                        Pill(title: "Latest", icon: "play.fill")
                    }
                }
            }
            .buttonStyle(Pressable())
            if let about = page?.description {
                Text(about)
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(aboutOpen ? nil : 3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onTapGesture { withAnimation { aboutOpen.toggle() } }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }

    private func load() async {
        guard page == nil else { return }
        do {
            let fresh = try await YouTube.shared.podcastShow(show.id)
            page = fresh
            episodes = fresh.episodes
            next = fresh.continuation
            podcasts.remember(fresh.episodes)
        } catch {
            problem = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard let token = next, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        guard let more = try? await YouTube.shared.podcastEpisodes(after: token, show: current) else { return }
        let known = Set(episodes.map(\.id))
        let fresh = more.episodes.filter { !known.contains($0.id) }
        episodes.append(contentsOf: fresh)
        podcasts.remember(fresh)
        next = fresh.isEmpty ? nil : more.next
    }
}
