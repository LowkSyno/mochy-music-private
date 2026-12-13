import SwiftUI

/// Paste a Spotify link, watch the songs get found, end up with a playlist. Opened from Library → Playlists and from
/// Settings → Integrations.
struct SpotifyImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var job = SpotifyImport()
    @State private var showMissing = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("open.spotify.com/playlist/…", text: $link, axis: .vertical)
                        .lineLimit(1...3)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .disabled(job.busy)
                    PasteButton(payloadType: String.self) { pasted in
                        if let first = pasted.first { link = first }
                    }
                    .disabled(job.busy)
                } header: {
                    Text("Spotify link")
                } footer: {
                    Text("A public playlist or album, or a single song. In Spotify: ••• → Share → Copy link. Re:Play finds every song on YouTube Music and makes it a playlist here, nothing to log in to.")
                }

                Section {
                    progress
                }

                if !job.missing.isEmpty {
                    Section {
                        DisclosureGroup("Not found (\(job.missing.count))", isExpanded: $showMissing) {
                            ForEach(Array(job.missing.enumerated()), id: \.offset) { _, track in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title).foregroundStyle(.white)
                                    Text(track.artists.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.muted)
                                }
                            }
                        }
                    } footer: {
                        Text("Search for these yourself and add them from any ••• menu.")
                    }
                }

                Section {
                    Text("Liked Songs can't be read by link, Spotify keeps them private. Copy them into a playlist first (Liked Songs → select all → Add to playlist), make it public, and paste that.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("From Spotify")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isDone ? "Done" : "Cancel") {
                        if job.busy { job.cancel() }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if job.busy {
                        ProgressView()
                    } else if !isDone {
                        Button("Bring it over") { job.start(link) }
                            .disabled(link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(job.busy)
    }

    private var isDone: Bool {
        if case .finished = job.stage { return true }
        return false
    }

    @ViewBuilder private var progress: some View {
        switch job.stage {
        case .idle:
            Label("Paste a link, then tap Bring it over", systemImage: "link")
                .foregroundStyle(Theme.muted)
        case .reading:
            Label("Reading it from Spotify…", systemImage: "arrow.down.circle")
                .foregroundStyle(.white)
        case .matching(let done, let total):
            VStack(alignment: .leading, spacing: 8) {
                Text(job.name.isEmpty ? "Finding songs" : "Finding \"\(job.name)\"")
                    .foregroundStyle(.white)
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .tint(.white)
                Text("\(done) of \(total)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
        case .finished(let playlistId, let found, let total):
            VStack(alignment: .leading, spacing: 10) {
                if playlistId == nil, found == 1, total == 1 {
                    Label("Playing it now", systemImage: "play.circle.fill").foregroundStyle(.white)
                } else if let playlistId {
                    Label("Made \"\(job.name)\": \(found) of \(total) songs", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.white)
                    Button {
                        if let playlist = Library.shared.playlist(playlistId) {
                            Player.shared.playAll(playlist.songs)
                        }
                        dismiss()
                    } label: {
                        Pill(title: "Play it", icon: "play.fill", iconColor: .black, filled: true)
                    }
                    .buttonStyle(Pressable())
                    Text("It's in Library → Playlists.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                } else {
                    Label("None of the songs turned up on YouTube Music", systemImage: "xmark.circle")
                        .foregroundStyle(.white)
                }
            }
        case .failed(let why):
            Label(why, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.white)
        }
    }
}
