import SwiftUI
import UniformTypeIdentifiers

/// Act 2, like Android: hold a song, drag it onto the Library tab in the bar, and it's saved to your library
/// (your Liked songs, which is what the library is built from on iPhone). The song rides along as JSON, so only
/// songs dragged inside Re:Play land; anything else dropped there is ignored.
extension Song: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}

enum DragToLibrary {
    /// saves the dropped songs that aren't in Liked songs yet, and says how many it saved
    @MainActor static func save(_ songs: [Song]) -> Bool {
        let library = Library.shared
        var seen = Set<String>()
        let fresh = songs.filter { seen.insert($0.id).inserted && !library.isLiked($0) }
        guard !songs.isEmpty else { return false }
        guard !fresh.isEmpty else {
            Toaster.shared.show("Already in your library", detail: songs.count == 1 ? songs[0].title : nil, icon: "checkmark.circle.fill")
            return true
        }
        // toggleLike shows its own toast for one song; for several, one toast says it all
        for song in fresh.reversed() { library.toggleLike(song) }
        if fresh.count > 1 {
            Toaster.shared.show("Saved \(fresh.count) songs to your library", icon: "heart.fill")
        }
        return true
    }
}

/// what you see under your finger while carrying a song
struct SongDragPreview: View {
    let song: Song

    var body: some View {
        HStack(spacing: 10) {
            Artwork(url: song.artworkSmall, corner: 8)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).font(.inter(14, .bold)).lineLimit(1)
                Text("Drop on Library to save").font(.inter(11, .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(8)
        .padding(.trailing, 8)
        .frame(maxWidth: 260, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0.12)))
    }
}
