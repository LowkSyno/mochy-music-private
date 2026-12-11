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

/// Synced lyrics from LRCLIB, a free and open lyrics library.
actor Lyrics {
    static let shared = Lyrics()

    private var cache: [String: [LyricLine]] = [:]
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.httpAdditionalHeaders = ["User-Agent": "RePlay-iOS/0.1 (a Mochy Music fork)"]
        session = URLSession(configuration: config)
    }

    func lines(for song: Song) async -> [LyricLine] {
        if let hit = cache[song.id] { return hit }
        let artist = Lyrics.cleanArtist(song.artist)
        let title = Lyrics.clean(song.title, artist: artist)
        var found: [LyricLine] = []

        var exact = URLComponents(string: "https://lrclib.net/api/get")
        exact?.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
        ] + (song.duration > 0 ? [URLQueryItem(name: "duration", value: String(song.duration))] : [])
        if let url = exact?.url, let json = await fetch(url) {
            found = Lyrics.parse(json)
        }
        if found.isEmpty {
            var search = URLComponents(string: "https://lrclib.net/api/search")
            search?.queryItems = [URLQueryItem(name: "q", value: "\(title) \(artist)")]
            if let url = search?.url, let json = await fetch(url) {
                let results = json.array
                let synced = results.first { ($0["syncedLyrics"].string ?? "").isEmpty == false }
                if let best = synced ?? results.first { found = Lyrics.parse(best) }
            }
        }
        cache[song.id] = found
        return found
    }

    private func fetch(_ url: URL) async -> J? {
        guard let result = try? await session.data(from: url),
              (result.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return J(data: result.0)
    }

    static func parse(_ json: J) -> [LyricLine] {
        if let synced = json["syncedLyrics"].string, !synced.isEmpty {
            var lines: [LyricLine] = []
            for raw in synced.components(separatedBy: "\n") {
                // "[01:23.45] words"
                guard raw.hasPrefix("["), let close = raw.firstIndex(of: "]") else { continue }
                let stamp = raw[raw.index(after: raw.startIndex)..<close]
                let parts = stamp.split(separator: ":")
                guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1]) else { continue }
                let text = raw[raw.index(after: close)...].trimmingCharacters(in: .whitespaces)
                lines.append(LyricLine(id: lines.count, time: minutes * 60 + seconds, text: text))
            }
            if !lines.isEmpty { return lines }
        }
        if let plain = json["plainLyrics"].string, !plain.isEmpty {
            return plain.components(separatedBy: "\n").enumerated().map { LyricLine(id: $0.offset, time: nil, text: $0.element) }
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
