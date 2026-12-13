import SwiftUI

/// "Download" / "Cancel download" / "Remove download" in a song's ••• menu.
struct DownloadMenuItem: View {
    let song: Song

    private var downloads: Downloads { Downloads.shared }

    var body: some View {
        if downloads.isSaved(song.id) {
            Button(role: .destructive) { downloads.remove(song) } label: {
                Label("Remove download", systemImage: "trash")
            }
        } else {
            switch downloads.status[song.id] {
            case .waiting?, .saving?:
                Button { downloads.cancel(song) } label: {
                    Label("Cancel download", systemImage: "xmark.circle")
                }
            default:
                Button { downloads.download([song]) } label: {
                    Label("Download", systemImage: "arrow.down.circle")
                }
            }
        }
    }
}

/// "Download all" for a whole list.
struct DownloadAllButton: View {
    let songs: [Song]
    var title = "Download all"

    var body: some View {
        Button { Downloads.shared.download(songs) } label: {
            Label(title, systemImage: "arrow.down.circle")
        }
    }
}

/// The little mark next to a song's artist: saved, or how far along it is.
struct DownloadBadge: View {
    let id: String

    private var downloads: Downloads { Downloads.shared }

    var body: some View {
        if downloads.isSaved(id) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.inter(.caption))
                .foregroundStyle(Theme.accent)
        } else {
            switch downloads.status[id] {
            case .saving(let done)?:
                ProgressRing(done: done)
            case .waiting?:
                Image(systemName: "arrow.down.circle.dotted")
                    .font(.inter(.caption))
                    .foregroundStyle(Theme.muted)
            case .failed?:
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.inter(.caption))
                    .foregroundStyle(.orange)
            case nil:
                EmptyView()
            }
        }
    }
}

private struct ProgressRing: View {
    let done: Double

    var body: some View {
        ZStack {
            Circle().stroke(Theme.muted.opacity(0.35), lineWidth: 2)
            Circle()
                .trim(from: 0, to: max(done, 0.03))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 11, height: 11)
        .animation(.easeOut(duration: 0.25), value: done)
    }
}

/// Library → Downloads: everything that plays with no internet, plus what's still saving.
struct DownloadsView: View {
    @State private var confirmRemoveAll = false

    private var downloads: Downloads { Downloads.shared }
    private var player: Player { Player.shared }

    var body: some View {
        List {
            header
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            if !downloads.queue.isEmpty {
                Section {
                    ForEach(downloads.queue) { song in
                        savingRow(song)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 12))
                            .swipeActions {
                                Button(role: .destructive) { downloads.cancel(song) } label: {
                                    Label("Cancel", systemImage: "xmark")
                                }
                            }
                    }
                } header: {
                    HStack {
                        Text("Saving \(downloads.queue.count)")
                        Spacer()
                        if hasFailed {
                            Button("Try again") { downloads.retryFailed() }
                                .font(.inter(.subheadline, .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }
            }

            if !downloads.songs.isEmpty {
                Section {
                    ForEach(downloads.songs) { song in
                        SongRow(song: song) { player.play(song, in: downloads.songs) }
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                            .swipeActions {
                                Button(role: .destructive) { downloads.remove(song) } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    Text("On this iPhone")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Downloads")
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !downloads.songs.isEmpty {
                    Menu {
                        DownloadAllButton(songs: Library.shared.liked, title: "Download all liked songs")
                        Button(role: .destructive) { confirmRemoveAll = true } label: {
                            Label("Remove all downloads", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .confirmationDialog("Remove all downloads?", isPresented: $confirmRemoveAll, titleVisibility: .visible) {
            Button("Remove \(downloads.songs.count) songs", role: .destructive) { downloads.removeAll() }
        } message: {
            Text("Frees \(downloads.sizeText). The songs stay in your likes and playlists, they just need internet again.")
        }
    }

    private var hasFailed: Bool {
        downloads.queue.contains { if case .failed? = downloads.status[$0.id] { return true } else { return false } }
    }

    @ViewBuilder private var header: some View {
        if downloads.songs.isEmpty && downloads.queue.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "arrow.down.circle")
                    .font(.inter(44, .light))
                    .foregroundStyle(Theme.gradient)
                Text("Nothing downloaded yet")
                    .font(.inter(.headline))
                Text("Tap ••• on any song and pick Download, or download a whole playlist from its ••• menu. Downloaded songs play on planes, in the subway and without data.")
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                if !Library.shared.liked.isEmpty {
                    Button { downloads.download(Library.shared.liked) } label: {
                        Pill(title: "Download liked songs", icon: "heart.fill")
                    }
                    .buttonStyle(Pressable())
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(downloads.songs.count)")
                        .font(.inter(40, .heavy))
                        .foregroundStyle(Theme.gradient)
                    Text(downloads.songs.count == 1 ? "song · \(downloads.sizeText)" : "songs · \(downloads.sizeText)")
                        .font(.inter(.headline))
                        .foregroundStyle(Theme.muted)
                }
                if !downloads.songs.isEmpty {
                    HStack(spacing: 12) {
                        Button { player.playAll(downloads.songs) } label: {
                            Pill(title: "Play", icon: "play.fill", iconColor: .black, filled: true)
                        }
                        Button { player.playAll(downloads.songs, shuffle: true) } label: {
                            Pill(title: "Shuffle", icon: "shuffle")
                        }
                        Spacer()
                    }
                    .buttonStyle(Pressable())
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func savingRow(_ song: Song) -> some View {
        HStack(spacing: 12) {
            Artwork(url: song.artworkSmall, corner: 8)
                .frame(width: 50, height: 50)
                .opacity(0.7)
            VStack(alignment: .leading, spacing: 6) {
                Text(song.title)
                    .font(.inter(.body, .medium))
                    .lineLimit(1)
                switch downloads.status[song.id] {
                case .saving(let done)?:
                    ProgressView(value: done)
                        .tint(Theme.accent)
                case .failed(let why)?:
                    Text(why)
                        .font(.inter(.caption))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                default:
                    Text("Waiting")
                        .font(.inter(.caption))
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 4)
        }
    }
}
