import SwiftUI
import UniformTypeIdentifiers

/// Library → My files: music files from the Files app, played at their own quality (FLAC and ALAC stay lossless)
struct MyFilesView: View {
    @State private var picking = false

    private var files: MyFiles { MyFiles.shared }
    private var player: Player { Player.shared }

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 12) {
                Text("Bring in songs you own from the Files app: FLAC, ALAC, WAV, MP3 or AAC. They're copied to this iPhone and play at their full quality, so lossless files really are lossless.")
                    .font(.inter(14, .medium))
                    .foregroundStyle(Theme.muted)
                Button {
                    picking = true
                } label: {
                    Label(files.importing ? "Adding…" : "Add files", systemImage: "plus")
                        .font(.inter(15, .semibold))
                        .padding(.horizontal, 18)
                        .frame(height: 40)
                        .background(Capsule().fill(Theme.ink.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .disabled(files.importing)
            }
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            ForEach(files.songs) { song in
                HStack(spacing: 8) {
                    SongRow(song: song, swipe: false) { player.play(song, in: files.songs) }
                    if let format = files.format(of: song.id) {
                        Text(format)
                            .font(.inter(10, .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 12))
                .swipeActions {
                    Button(role: .destructive) { files.remove(song) } label: {
                        Label("Remove", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .barRoom(20)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("My files")
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task { await files.bringIn(urls) }
        }
    }
}
