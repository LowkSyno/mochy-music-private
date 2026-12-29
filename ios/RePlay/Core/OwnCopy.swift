import Foundation

/// Finds the file you own of a song that would otherwise be streamed, so your lossless copy plays instead. Strict on
/// purpose: the same title, the same lead artist, the same take and the same length, or it's left alone.
enum OwnCopy {
    static func match(_ song: Song, in files: [Song]) -> Song? {
        guard song.duration > 0 else { return nil }
        let title = plain(song.title), artist = lead(song.artist)
        guard !title.isEmpty, !artist.isEmpty else { return nil }
        return files.filter { file in
            file.duration > 0 && abs(file.duration - song.duration) <= 3 && plain(file.title) == title && lead(file.artist) == artist
                && takes(file.title) == takes(song.title)
        }.min { abs($0.duration - song.duration) < abs($1.duration - song.duration) }
    }

    /// worth playing over the stream: a lossless file, or a compressed one at a high bitrate
    static func better(_ format: String?) -> Bool {
        guard let format else { return false }
        if format.contains("Lossless") { return true }
        guard let last = format.split(separator: " ").last, last.hasSuffix("k"), let kbps = Int(last.dropLast()) else { return false }
        return kbps >= 256
    }

    private static func lead(_ artist: String) -> String {
        SearchRank.bare(ArtistParse.leadArtist(artist.replacingOccurrences(of: " - Topic", with: "").replacingOccurrences(of: "; ", with: ", ")))
    }

    /// the name without "(feat. …)", "[Official Audio]" and "- 2011 Remaster"
    private static func plain(_ title: String) -> String {
        let cut = title.replacingOccurrences(of: #"\s*[(\[].*?[)\]]|\s+-\s+.*$|\s+(?:feat\.?|ft\.?)\s.*$"#, with: "",
                                             options: [.regularExpression, .caseInsensitive])
        return SearchRank.bare(cut.isEmpty ? title : cut)
    }

    /// which take it is: a live, remixed, clean or remastered one isn't the same recording
    private static func takes(_ title: String) -> Set<String> {
        let low = title.lowercased()
        let words = ["live", "acoustic", "remix", "mix", "edit", "instrumental", "karaoke", "cover", "sped up", "slowed", "nightcore", "demo",
                     "extended", "version", "clean", "remaster"]
        return Set(words.filter { word in
            low.range(of: #"[(\[\-–].*\b"# + word, options: .regularExpression) != nil
        })
    }
}
