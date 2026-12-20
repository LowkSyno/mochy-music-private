import SwiftUI

/// "Wrong video?": pick the video that plays with a song yourself, like the Select video sheet on Android. Search
/// YouTube for any video, let Re:Play find one again, or have no video at all. The pick stays with that song.
struct VideoPickerSheet: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @State private var query: String
    @State private var results: [Song] = []
    @State private var searching = false
    @State private var failed = false
    @State private var searchTask: Task<Void, Never>?
    /// the video Re:Play found on its own, so its row can say so
    @State private var autoFound: String?
    @FocusState private var typing: Bool

    private var mode: VideoMode { VideoMode.shared }
    private var choice: VideoMode.Choice { mode.choice(for: song.id) }

    init(song: Song) {
        self.song = song
        _query = State(initialValue: "\(song.title) \(ArtistParse.leadArtist(song.artist)) official video")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("\(song.title) · \(song.artist)")
                        .font(.inter(13, .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    searchField
                    VStack(spacing: 8) {
                        optionRow("Let Re:Play find it", detail: "The music video it picks on its own",
                                  icon: "sparkles", picked: choice == .auto) { pick(.auto) }
                        optionRow("No video", detail: "Just the cover for this song",
                                  icon: "video.slash", picked: choice == .noVideo) { pick(.noVideo) }
                    }
                    Text("Videos")
                        .font(.inter(13, .bold))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 6)
                    resultsList
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Select video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.inter(15, .semibold))
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Theme.background)
        .foregroundStyle(.white)
        .onAppear {
            if choice == .auto { autoFound = mode.videoId(for: song.id) }
        }
        .task { await search() }
        .onDisappear { searchTask?.cancel() }
    }

    // MARK: - parts

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.muted)
            TextField("Search YouTube videos", text: $query)
                .font(.inter(15, .medium))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($typing)
                .onSubmit { runSearch() }
            if !query.isEmpty {
                Button {
                    query = ""
                    typing = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
    }

    private func optionRow(_ title: String, detail: String, icon: String, picked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.surfaceStrong))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.inter(15, .semibold))
                    Text(detail)
                        .font(.inter(12, .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                if picked {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(picked ? Theme.surfaceStrong : Theme.surface))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    @ViewBuilder private var resultsList: some View {
        if searching && results.isEmpty {
            HStack {
                Spacer()
                ProgressView().tint(.white)
                Spacer()
            }
            .padding(.vertical, 30)
        } else if failed && results.isEmpty {
            note("Couldn't search right now. Try again in a bit.")
        } else if results.isEmpty {
            note("No videos found. Try other words.")
        } else {
            LazyVStack(spacing: 8) {
                ForEach(results) { video in
                    videoRow(video)
                }
            }
        }
    }

    private func videoRow(_ video: Song) -> some View {
        let picked = choice == .video(video.id)
        let rePlays = choice == .auto && autoFound == video.id
        return Button { pick(.video(video.id)) } label: {
            HStack(spacing: 12) {
                Artwork(url: URL(string: "https://i.ytimg.com/vi/\(video.id)/mqdefault.jpg"), corner: 10)
                    .frame(width: 128, height: 72)
                    .overlay(alignment: .bottomTrailing) {
                        if video.duration > 0 {
                            Text(Song.clock(Double(video.duration)))
                                .font(.inter(11, .bold))
                                .monospacedDigit()
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.black.opacity(0.75)))
                                .padding(5)
                        }
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Text(video.title)
                        .font(.inter(14, .semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(video.artist)
                        .font(.inter(12, .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    if rePlays {
                        Text("Re:Play's pick")
                            .font(.inter(11, .bold))
                            .foregroundStyle(Theme.label)
                    }
                }
                Spacer(minLength: 0)
                if picked {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(picked ? Theme.surfaceStrong : Theme.surface))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.inter(13, .medium))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
    }

    // MARK: - doing things

    private func pick(_ choice: VideoMode.Choice) {
        Haptics.tap()
        mode.choose(choice, for: song)
        dismiss()
    }

    private func runSearch() {
        searchTask?.cancel()
        searchTask = Task { await search() }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searching = true
        failed = false
        do {
            let found = try await YouTube.shared.searchVideos(text)
            guard !Task.isCancelled else { return }
            // the best fits for this song first, so the right video is at the top instead of somewhere down the list
            let scored = found.enumerated().map { ($0.element, YouTube.videoScore($0.element, for: song), $0.offset) }
            results = scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }.map(\.0)
        } catch {
            guard !Task.isCancelled else { return }
            failed = true
            results = []
        }
        searching = false
    }
}
