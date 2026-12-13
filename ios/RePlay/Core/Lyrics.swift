import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct LyricLine: Identifiable, Hashable {
    let id: Int
    /// seconds into the song; nil for lyrics without timing
    let time: Double?
    let text: String
}

/// Lyrics for a song, from the Lyrics Pack brought over from Mochy's Android app (see LyricSources): up to a dozen
/// free sources, graded so timed lyrics in the song's own words win.
actor Lyrics {
    static let shared = Lyrics()

    private var cache: [String: [LyricLine]] = [:]
    /// the player, the Live Activity and a lyrics card can all ask for the same song at once: one search serves them
    private var working: [String: Task<[LyricLine], Never>] = [:]

    func lines(for song: Song) async -> [LyricLine] {
        if let hit = cache[song.id] { return hit }
        if let task = working[song.id] { return await task.value }
        let task = Task.detached(priority: .userInitiated) { await LyricSources.best(for: song) }
        working[song.id] = task
        let found = await task.value
        working[song.id] = nil
        // nothing found stays unsaved, so a song tried offline gets another go later
        if !found.isEmpty { cache[song.id] = found }
        return found
    }

    /// an LRCLIB answer: its timed lyrics, else its plain ones
    static func parse(_ json: J) -> [LyricLine] {
        if let synced = json["syncedLyrics"].string, !synced.isEmpty {
            let lines = LyricSources.lrc(synced)
            if lines.contains(where: { $0.time != nil }) { return lines }
        }
        if let plain = json["plainLyrics"].string, !plain.isEmpty {
            return LyricSources.lrc(plain).map { LyricLine(id: $0.id, time: nil, text: $0.text) }
        }
        return []
    }

    /// "Song (Official Video) [4K]" → "Song"
    static func clean(_ title: String, artist: String = "") -> String {
        var text = title
        for pattern in ["\\([^)]*\\)", "\\[[^\\]]*\\]", "(?i)\\b(ft|feat)\\.? .*$", "(?i)official (music )?video", "(?i)\\blyrics?\\b"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        // "Artist - Song" uploads: keep the song part
        if let dash = text.range(of: " - "), !artist.isEmpty,
           text[..<dash.lowerBound].lowercased().contains(artist.lowercased()) {
            text = String(text[dash.upperBound...])
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? title : trimmed
    }

    static func cleanArtist(_ artist: String) -> String {
        var text = artist.replacingOccurrences(of: "(?i)vevo$|\\s*-\\s*topic$|\\(official\\)", with: "", options: .regularExpression)
        if let amp = text.range(of: " & ") { text = String(text[..<amp.lowerBound]) }
        if let comma = text.range(of: ", ") { text = String(text[..<comma.lowerBound]) }
        return text.trimmingCharacters(in: .whitespaces)
    }
}
