import SwiftUI
import UniformTypeIdentifiers

/// Library → My files: music files from the Files app, played at their own quality (FLAC and ALAC stay lossless)
struct MyFilesView: View {
    @State private var picking = false
    @State private var wholeFolder = false
    @State private var checking: Song?
    @AppStorage(MyFiles.ownFirstKey) private var ownFirst = true

    private var files: MyFiles { MyFiles.shared }
    private var player: Player { Player.shared }

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 12) {
                Text("Bring in songs you own from the Files app: FLAC, ALAC, WAV, MP3 or AAC. They're copied to this iPhone and play at their full quality, so lossless files really are lossless. When a song you play anywhere in Re:Play is in here too, your file plays instead of the stream.")
                    .font(.inter(14, .medium))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 10) {
                    add(files.importing ? "Adding…" : "Add files", icon: "plus", folder: false)
                    add("Add a folder", icon: "folder.badge.plus", folder: true)
                }
                Toggle("Play my own files first", isOn: $ownFirst)
                    .font(.inter(15, .medium))
                    .foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            ForEach(files.songs) { song in
                HStack(spacing: 8) {
                    SongRow(song: song, swipe: false) { player.play(song, in: files.songs) }
                    if let format = files.format(of: song.id) {
                        let words = Text(format).font(.inter(10, .medium)).foregroundStyle(Theme.muted).lineLimit(1).fixedSize()
                        if format.contains("Lossless") {
                            Button { checking = song } label: {
                                HStack(spacing: 4) {
                                    words
                                    Image(systemName: "info.circle").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                                }
                                .frame(height: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityHint("Checks if it's truly lossless")
                        } else {
                            words
                        }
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
        .sheet(item: $checking) { FileCheckSheet(song: $0) }
        .fileImporter(isPresented: $picking, allowedContentTypes: wholeFolder ? [.folder] : [.audio],
                      allowsMultipleSelection: !wholeFolder) { result in
            guard case .success(let urls) = result, let first = urls.first else { return }
            Task { if first.hasDirectoryPath { await files.bringIn(folder: first) } else { await files.bringIn(urls) } }
        }
    }

    private func add(_ title: String, icon: String, folder: Bool) -> some View {
        Button {
            wholeFolder = folder
            picking = true
        } label: {
            Label(title, systemImage: icon)
                .font(.inter(15, .semibold))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(Capsule().fill(Theme.ink.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .disabled(files.importing)
    }
}
