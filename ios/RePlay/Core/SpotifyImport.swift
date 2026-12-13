import Foundation
import Observation

/// Bring a Spotify playlist or album over: paste its link, Re:Play reads the song list from Spotify's public embed
/// page (no Spotify login or key needed), finds each song on YouTube Music and makes a playlist of them on this phone.
/// Only public playlists can be read this way; Liked Songs and private playlists can't.
enum SpotifyLink: Equatable {
    case playlist(String)
    case album(String)
    case track(String)

    var kind: String {
        switch self {
        case .playlist: return "playlist"
        case .album: return "album"
        case .track: return "track"
        }
    }

    var id: String {
        switch self {
        case .playlist(let id), .album(let id), .track(let id): return id
        }
    }

    /// open.spotify.com/(intl-xx/)playlist/ID?si=…, spotify:album:ID and the like; nil for anything else
    static func parse(_ text: String) -> SpotifyLink? {
        let pattern = #"(playlist|album|track)[/:]([A-Za-z0-9]{22})"#
        guard text.lowercased().contains("spotify"),
              let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let kindRange = Range(match.range(at: 1), in: text),
              let idRange = Range(match.range(at: 2), in: text) else { return nil }
        let id = String(text[idRange])
        switch text[kindRange] {
        case "playlist": return .playlist(id)
        case "album": return .album(id)
        default: return .track(id)
        }
    }

    /// spotify.link and spoti.fi short links, which point at an open.spotify.com page
    static func isShortLink(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("spotify.link/") || lower.contains("spoti.fi/")
    }
}

struct SpotifyTrack: Sendable, Hashable {
    var title: String
    var artists: [String]
    /// seconds, 0 when Spotify didn't say
    var seconds: Int
}

enum SpotifyImportError: LocalizedError {
    case notALink, cantOpen, privateOrGone, empty

    var errorDescription: String? {
        switch self {
        case .notALink: return "That doesn't look like a Spotify playlist, album or song link."
        case .cantOpen: return "Couldn't reach Spotify. Check your internet and try again."
        case .privateOrGone: return "Spotify wouldn't show that one. If it's a private playlist, make it public in Spotify (••• → Make public) and try again."
        case .empty: return "That playlist looks empty."
        }
    }
}

enum Spotify {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    private static let browser = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// turns whatever was pasted into a link Re:Play can read, following a short link if it is one
    static func resolve(_ pasted: String) async throws -> SpotifyLink {
        let text = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        if let link = SpotifyLink.parse(text) { return link }
        guard SpotifyLink.isShortLink(text), let start = text.range(of: "http"),
              let url = URL(string: String(text[start.lowerBound...]).components(separatedBy: .whitespaces)[0]) else {
            throw SpotifyImportError.notALink
        }
        var request = URLRequest(url: url)
        request.setValue(browser, forHTTPHeaderField: "User-Agent")
        guard let fetched = try? await session.data(for: request) else { throw SpotifyImportError.cantOpen }
        let (data, response) = fetched
        // the short link either redirects straight to the page or names it somewhere in the page it lands on
        if let final = response.url?.absoluteString, let link = SpotifyLink.parse(final) { return link }
        if let page = String(data: data, encoding: .utf8), let link = SpotifyLink.parse(page) { return link }
        throw SpotifyImportError.notALink
    }

    /// the name and songs of a playlist, album or song, read from Spotify's embed page
    static func read(_ link: SpotifyLink) async throws -> (name: String, tracks: [SpotifyTrack]) {
        guard let url = URL(string: "https://open.spotify.com/embed/\(link.kind)/\(link.id)") else { throw SpotifyImportError.notALink }
        var request = URLRequest(url: url)
        request.setValue(browser, forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        guard let fetched = try? await session.data(for: request) else { throw SpotifyImportError.cantOpen }
        let (data, response) = fetched
        guard (response as? HTTPURLResponse)?.statusCode == 200, let page = String(data: data, encoding: .utf8) else {
            throw SpotifyImportError.privateOrGone
        }
        guard let blob = nextData(in: page) else {
            await AppLog.note("spotify embed page had no data block")
            throw SpotifyImportError.privateOrGone
        }
        let entity = J(data: Data(blob.utf8)).first("entity")
        guard entity.exists else { throw SpotifyImportError.privateOrGone }
        let name = entity["name"].string ?? entity["title"].string ?? "From Spotify"

        var tracks: [SpotifyTrack] = entity["trackList"].array.compactMap { row in
            guard let title = row["title"].string ?? row["name"].string, !title.isEmpty else { return nil }
            return SpotifyTrack(title: title, artists: artists(of: row), seconds: (row["duration"].int ?? 0) / 1000)
        }
        // a single song's page has the song itself as the entity
        if tracks.isEmpty, case .track = link {
            tracks = [SpotifyTrack(title: name, artists: artists(of: entity), seconds: (entity["duration"].int ?? 0) / 1000)]
        }
        guard !tracks.isEmpty else { throw SpotifyImportError.empty }
        return (name, tracks)
    }

    /// "Artist, Other Artist" from a row's subtitle, or its artists list
    private static func artists(of row: J) -> [String] {
        let listed = row["artists"].array.compactMap { $0["name"].string }
        if !listed.isEmpty { return listed }
        let subtitle = (row["subtitle"].string ?? "").replacingOccurrences(of: "\u{00a0}", with: " ")
        return subtitle.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// the JSON in the page's __NEXT_DATA__ script
    private static func nextData(in page: String) -> String? {
        guard let marker = page.range(of: "id=\"__NEXT_DATA__\""),
              let open = page.range(of: ">", range: marker.upperBound..<page.endIndex),
              let close = page.range(of: "</script>", range: open.upperBound..<page.endIndex) else { return nil }
        return String(page[open.upperBound..<close.lowerBound])
    }

    // MARK: - finding each song on YouTube Music

    /// the best YouTube Music song for a Spotify one, or nil when nothing is close enough
    static func match(_ track: SpotifyTrack) async -> Song? {
        let main = track.artists.first ?? ""
        let query = "\(cleaned(track.title)) \(main)".trimmingCharacters(in: .whitespaces)
        guard let found = try? await YouTube.shared.search(query), !found.isEmpty else { return nil }
        let scored = found.prefix(8).map { ($0, score($0, against: track)) }
        guard let best = scored.max(by: { $0.1 < $1.1 }), best.1 >= 3 else { return nil }
        return best.0
    }

    private static func score(_ song: Song, against track: SpotifyTrack) -> Int {
        let a = normalized(cleaned(song.title)), b = normalized(cleaned(track.title))
        var points = 0
        if a == b {
            points += 3
        } else if a.contains(b) || b.contains(a) {
            points += 2
        } else {
            let mine = Set(a.split(separator: " ")), theirs = Set(b.split(separator: " "))
            let shared = mine.intersection(theirs).count
            if !theirs.isEmpty, Double(shared) / Double(theirs.count) >= 0.6 { points += 1 } else { return 0 }
        }
        let artist = normalized(song.artist)
        if track.artists.contains(where: { let name = normalized($0); return !name.isEmpty && (artist.contains(name) || name.contains(artist)) }) {
            points += 2
        }
        if track.seconds > 0, song.duration > 0 {
            let gap = abs(track.seconds - song.duration)
            if gap <= 3 { points += 2 } else if gap <= 10 { points += 1 } else if gap > 30 { points -= 2 }
        }
        return points
    }

    /// drops the bits that differ between the two catalogues: "(feat. …)", "- Remastered 2011", "[Live]"
    private static func cleaned(_ title: String) -> String {
        var out = title
        for pattern in [#"\s*[\(\[][^\)\]]*[\)\]]"#, #"\s+-\s+.*$"#] {
            out = out.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return out.isEmpty ? title : out
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "&", with: " and ")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

/// One import from start to finish, for the sheet to show.
@MainActor
@Observable
final class SpotifyImport {
    enum Stage: Equatable {
        case idle
        case reading
        case matching(done: Int, of: Int)
        case finished(playlistId: String?, found: Int, of: Int)
        case failed(String)
    }

    private(set) var stage: Stage = .idle
    private(set) var name = ""
    /// the songs nothing close enough was found for, to show at the end
    private(set) var missing: [SpotifyTrack] = []
    private var job: Task<Void, Never>?

    var busy: Bool {
        switch stage {
        case .reading, .matching: return true
        default: return false
        }
    }

    func start(_ pasted: String) {
        job?.cancel()
        missing = []
        stage = .reading
        job = Task { [weak self] in
            do {
                let link = try await Spotify.resolve(pasted)
                let list = try await Spotify.read(link)
                guard let self, !Task.isCancelled else { return }
                self.name = list.name
                let songs = await self.findAll(list.tracks)
                guard !Task.isCancelled else { return }
                let found = songs.compactMap { $0 }
                self.missing = zip(list.tracks, songs).filter { $0.1 == nil }.map { $0.0 }
                if case .track = link, let song = found.first {
                    // a single song just plays
                    Player.shared.play(song)
                    self.stage = .finished(playlistId: nil, found: 1, of: 1)
                    return
                }
                var playlistId: String?
                if !found.isEmpty {
                    playlistId = Library.shared.createPlaylist(list.name, with: found).id
                }
                self.stage = .finished(playlistId: playlistId, found: found.count, of: list.tracks.count)
                // counts only, never names or links
                AppLog.note("spotify import: \(found.count) of \(list.tracks.count) found")
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.stage = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        job?.cancel()
        job = nil
        stage = .idle
    }

    /// four at a time, keeping Spotify's order
    private func findAll(_ tracks: [SpotifyTrack]) async -> [Song?] {
        var results = [Song?](repeating: nil, count: tracks.count)
        var done = 0
        stage = .matching(done: 0, of: tracks.count)
        await withTaskGroup(of: (Int, Song?).self) { group in
            var next = 0
            while next < min(4, tracks.count) {
                let index = next, track = tracks[index]
                group.addTask { (index, await Spotify.match(track)) }
                next += 1
            }
            for await (index, song) in group {
                if Task.isCancelled { group.cancelAll(); break }
                results[index] = song
                done += 1
                stage = .matching(done: done, of: tracks.count)
                if next < tracks.count {
                    let more = next, track = tracks[more]
                    group.addTask { (more, await Spotify.match(track)) }
                    next += 1
                }
            }
        }
        return results
    }
}
