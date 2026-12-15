import SwiftUI

/// Per-song lyrics fixes, like Android: how far to move the lyrics when they run early or late, and a version number
/// that changes when you pick other lyrics so the open lyrics reload.
@MainActor @Observable
final class LyricsPrefs {
    static let shared = LyricsPrefs()
    private static let offsetKey = "rp.lyricsOffset"

    private(set) var offsets: [String: Double]
    private(set) var version = 0

    private init() {
        offsets = UserDefaults.standard.dictionary(forKey: Self.offsetKey) as? [String: Double] ?? [:]
    }

    /// seconds added to the song's position before finding the line: more shows lines sooner
    func offset(_ id: String) -> Double { offsets[id] ?? 0 }

    func nudge(_ id: String, by seconds: Double) {
        let value = ((offset(id) + seconds) * 10).rounded() / 10
        offsets[id] = abs(value) < 0.05 ? nil : max(-10, min(10, value))
        UserDefaults.standard.set(offsets, forKey: Self.offsetKey)
    }

    func reset(_ id: String) {
        offsets[id] = nil
        UserDefaults.standard.set(offsets, forKey: Self.offsetKey)
    }

    func picked() { version += 1 }
}

/// Player menu → Wrong lyrics?: every lyrics source's answer for the song, timed ones first, with a peek at the words.
/// The one you tap is used for this song from now on.
struct LyricsPickerSheet: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @State private var found: [FoundLyrics] = []
    @State private var loading = true

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    VStack(spacing: 12) {
                        ProgressView().tint(.white)
                        Text("Asking every lyrics source…").font(.inter(14)).foregroundStyle(Theme.muted)
                    }
                } else if found.isEmpty {
                    Text("No source has lyrics for this one 🥀").font(.inter(15)).foregroundStyle(Theme.muted)
                } else {
                    List(found, id: \.source) { item in
                        Button { pick(item) } label: { row(item) }
                            .listRowBackground(Color.white.opacity(0.05))
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.night.ignoresSafeArea())
            .navigationTitle("Pick lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .task {
            found = await Lyrics.shared.candidates(for: song)
            loading = false
        }
    }

    private func row(_ item: FoundLyrics) -> some View {
        let preview = item.lines.map(\.text).filter { !$0.isEmpty }.prefix(3).joined(separator: "\n")
        let current = Lyrics.picked(for: song.id) == item.source.rawValue
        let fitsLength = LyricSources.sameVersion(item, seconds: song.duration)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(item.source.rawValue).font(.inter(15, .semibold)).foregroundStyle(.white)
                Text(item.synced ? "Timed" : "Not timed")
                    .font(.inter(11, .medium))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.3)))
                if !fitsLength {
                    Text("Other version?").font(.inter(11, .medium)).foregroundStyle(.orange)
                }
                Spacer()
                if current { Image(systemName: "checkmark").foregroundStyle(.white) }
            }
            Text(preview)
                .font(.inter(13))
                .foregroundStyle(Color.white.opacity(0.6))
                .lineLimit(3)
        }
        .padding(.vertical, 4)
    }

    private func pick(_ item: FoundLyrics) {
        Task {
            await Lyrics.shared.choose(item, for: song)
            LyricsPrefs.shared.picked()
            Toaster.shared.show("Using lyrics from \(item.source.rawValue)", icon: "checkmark.circle.fill")
            dismiss()
        }
    }
}
