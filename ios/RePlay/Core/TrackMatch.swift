import Foundation

/// Finds the YouTube Music song for a track from another service. A port of Android Mochy's TrackMatcher: every
/// result is scored on title, artist and length; a second search tries the title as it was written; music videos
/// come last; and a remix, live or sped-up take the track didn't ask for counts against a result.
enum TrackMatch {
    /// how sure a song, a video, or the last-chance pick has to be
    private static let songAccept = 0.62
    private static let videoAccept = 0.7
    private static let fallbackAccept = 0.5
    private static let minTitle = 0.45
    /// within this many seconds of the track's length counts as the same recording
    private static let closeSeconds = 3.0
    private static let versionPenalty = 0.3

    private static let versionWords = [
        "remix", "live", "instrumental", "inst", "acoustic", "karaoke", "cover", "sped up", "slowed",
        "nightcore", "reverb", "8d", "stage", "dance practice", "practice", "performance", "fancam",
        "concert", "rehearsal", "reaction", "1 hour", "hour", "loop", "extended",
        "japanese", "korean", "english", "chinese",
    ]

    static func best(for track: ImportTrack, pace: ImportPace) async throws -> Song? {
        if let song = track.song { return song }
        if let known = await ImportFound.shared.song(for: track) { return known }
        let song = try await look(for: track, pace: pace)
        if let song { await ImportFound.shared.add(song, for: track) }
        return song
    }

    private static func look(for track: ImportTrack, pace: ImportPace) async throws -> Song? {
        let query = searchQuery(track)

        let songs = try await search(query, in: .songs, pace: pace).map { ($0, score(track, $0)) }
        if let hit = pick(track, songs, accept: songAccept) { return hit }

        // one search over everything covers both what the song search missed (asked with the title exactly as written when
        // that's different) and songs that are only on YouTube as uploads or videos
        let everything = try await search(fallbackQuery(track, primary: query) ?? query, in: .everything, pace: pace)
            .map { ($0, score(track, $0)) }
        let others = everything.filter { $0.0.album?.isEmpty == false }
        let videos = everything.filter { $0.0.album?.isEmpty != false }
        if let hit = pick(track, others, accept: songAccept) { return hit }
        if let hit = pick(track, videos, accept: videoAccept) { return hit }

        // it hardly showed any videos, so they get a search of their own
        if videos.count < 3 {
            let more = try await search(query, in: .videos, pace: pace).map { ($0, score(track, $0)) }
            if let hit = pick(track, more, accept: videoAccept) { return hit }
        }
        return pick(track, songs + others, accept: fallbackAccept)
    }

    /// the best result good enough, looking first at ones within a few seconds of the track's length, since live,
    /// sped-up or extended takes run a different length
    private static func pick(_ track: ImportTrack, _ scored: [(Song, Double)], accept: Double) -> Song? {
        if track.seconds > 0 {
            let close = scored.filter { $0.0.duration > 0 && abs(Double($0.0.duration - track.seconds)) <= closeSeconds }
            if let best = close.max(by: { $0.1 < $1.1 }), best.1 >= accept { return best.0 }
        }
        if let best = scored.max(by: { $0.1 < $1.1 }), best.1 >= accept { return best.0 }
        return nil
    }

    private static func searchQuery(_ track: ImportTrack) -> String {
        let artist = track.artists.flatMap { splitArtists($0) }.first ?? ""
        return "\(cleanTitle(track.title)) \(artist)".trimmingCharacters(in: .whitespaces)
    }

    private static func fallbackQuery(_ track: ImportTrack, primary: String) -> String? {
        let artist = track.artists.flatMap { splitArtists($0) }.first ?? ""
        let raw = "\(track.title) \(artist)".trimmingCharacters(in: .whitespaces)
        guard !raw.isEmpty, raw.lowercased() != primary.lowercased() else { return nil }
        return raw
    }

    /// one search at the import's pace: when YouTube turns everything away it waits and asks again, for as long as it takes,
    /// so a song is only "not found" after YouTube really answered
    private static func search(_ query: String, in place: YouTube.SearchPlace, pace: ImportPace) async throws -> [Song] {
        var tries = 0
        // YouTube answered something else fine, so if this fails again it's these words and not YouTube
        var others = false
        while true {
            let way = try await pace.turn()
            do {
                let found = try await YouTube.shared.search(query, in: place, by: way)
                await pace.done()
                await pace.succeeded(by: way)
                return Array(found.prefix(10))
            } catch {
                await pace.done()
                try Task.checkCancellation()
                if others, !(error is URLError) { return [] }
                others = false
                tries += 1
                if tries % 4 == 0, try await answers(pace) {
                    others = true
                    continue
                }
                await pace.failed(by: way, why: reason(error))
                try await Task.sleep(for: .milliseconds(600 * min(tries, 5)))
            }
        }
    }

    /// whether YouTube answers a song it surely knows
    private static func answers(_ pace: ImportPace) async throws -> Bool {
        let way = try await pace.turn()
        let songs = try? await YouTube.shared.search("Thriller Michael Jackson", in: .songs, by: way)
        await pace.done()
        try Task.checkCancellation()
        guard let songs, !songs.isEmpty else { return false }
        await pace.succeeded(by: way)
        return true
    }

    /// for the log: the number only, never what was searched
    private static func reason(_ error: Error) -> String {
        if case YouTubeError.http(let code) = error { return "YouTube said \(code)" }
        if let error = error as? URLError { return "no answer (\(error.code.rawValue))" }
        return "no answer"
    }

    // MARK: - scoring

    static func score(_ track: ImportTrack, _ candidate: Song) -> Double {
        let targetTitle = normalizeTitle(track.title)
        let candidateTitle = normalizeTitle(candidate.title)
        var titleScore = similarity(targetTitle, candidateTitle)

        let targetArtists = track.artists.flatMap { splitArtists($0) }.map { normalize($0) }.filter { !$0.isEmpty }
        let candidateArtists = splitArtists(candidate.artist).map { normalize($0) }.filter { !$0.isEmpty }
        var artistScore = 0.5
        if !targetArtists.isEmpty {
            artistScore = targetArtists.map { target in
                candidateArtists.map { similarity(target, $0) }.max() ?? 0
            }.max() ?? 0
        }

        // videos are often called "Artist - Title (Official Video)"
        if artistScore < 0.6, targetArtists.contains(where: { candidateTitle.contains($0) }) {
            artistScore = 0.8
            let stripped = targetArtists.reduce(candidateTitle) { $0.replacingOccurrences(of: $1, with: " ") }
            titleScore = max(titleScore, similarity(targetTitle, normalize(stripped)))
        }

        let lengthScore = durationScore(track.seconds, candidate.duration)

        // a remix, live or stage take the track didn't ask for is a different song: whole words on the raw titles
        let rawTarget = " \(normalize(track.title)) "
        let rawCandidate = " \(normalize(candidate.title)) "
        let differing = versionWords.filter { rawCandidate.contains(" \($0) ") != rawTarget.contains(" \($0) ") }.count
        let penalty = Double(differing) * versionPenalty

        if titleScore < minTitle { return 0 }
        // someone else's song with the same name doesn't pass on title and length alone
        let mismatch = !targetArtists.isEmpty && !candidateArtists.isEmpty && artistScore < 0.2 ? 0.45 : 0
        // a song on an album is the album version; an upload often isn't
        let albumLift = candidate.album?.isEmpty == false ? 0.05 : 0
        return titleScore * 0.5 + artistScore * 0.25 + lengthScore * 0.25 + albumLift - penalty - mismatch
    }

    private static func durationScore(_ source: Int, _ candidate: Int) -> Double {
        guard source > 0, candidate > 0 else { return 0.5 }
        let gap = abs(Double(source - candidate))
        if gap <= closeSeconds { return 1 }
        if gap <= 8 { return 0.6 }
        if gap <= 20 { return 0.1 }
        if gap <= 60 { return -0.3 }
        return -1
    }

    // MARK: - text

    /// "Song (feat. X) - Remastered 2011" → "Song", keeping brackets that are part of the name
    static func cleanTitle(_ title: String) -> String {
        var out = title
        let noise = #"[(\[][^)\]]*\b(feat|ft|with|remaster|remastered|version|edit|mono|stereo|deluxe|explicit|clean|bonus|from|official|audio|video|lyrics?|visuali[sz]er|hd|hq|4k)\b[^)\]]*[)\]]"#
        let dashSuffix = #"\s[-–—]\s.*(remaster|version|edit|mono|stereo|mix\b|from |live at|bonus).*$"#
        let featTail = #"\s(feat\.?|ft\.?|featuring)\s.*$"#
        out = out.replacingOccurrences(of: noise, with: " ", options: [.regularExpression, .caseInsensitive])
        out = out.replacingOccurrences(of: dashSuffix, with: "", options: [.regularExpression, .caseInsensitive])
        out = out.replacingOccurrences(of: featTail, with: "", options: [.regularExpression, .caseInsensitive])
        out = out.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return out.isEmpty ? title : out
    }

    static func normalizeTitle(_ title: String) -> String { normalize(cleanTitle(title)) }

    /// lower case, no accents, words split on anything that isn't a letter or number
    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// "A, B & C feat. D" → [A, B, C, D]
    static func splitArtists(_ artist: String) -> [String] {
        let joints = #"\s*(,|&|;|/|\sx\s|\sand\s|\sfeat\.?\s|\sft\.?\s|\sfeaturing\s|\swith\s)\s*"#
        let marked = artist.replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: joints, with: "\u{1F}", options: [.regularExpression, .caseInsensitive])
        return marked.components(separatedBy: "\u{1F}").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// the best of word overlap and letter-by-letter closeness, so both reordered words ("Sawano Hiroyuki" and
    /// "Hiroyuki Sawano") and squashed spacing ("YouSeeBIGGIRL" and "You See Big Girl") score fairly
    static func similarity(_ a: String, _ b: String) -> Double {
        if a.isEmpty || b.isEmpty { return 0 }
        if a == b { return 1 }
        let wordsA = Set(a.split(separator: " ")), wordsB = Set(b.split(separator: " "))
        let shared = wordsA.intersection(wordsB).count
        let jaccard = Double(shared) / Double(wordsA.count + wordsB.count - shared)
        let compactA = a.replacingOccurrences(of: " ", with: "")
        let compactB = b.replacingOccurrences(of: " ", with: "")
        let longest = max(compactA.count, compactB.count)
        let edit = longest == 0 ? 0 : 1 - Double(levenshtein(compactA, compactB)) / Double(longest)
        // one title holding the other ("song" and "song pt. 1") is close but not the same
        let holds = compactA.count >= 3 && compactB.count >= 3 && (compactA.contains(compactB) || compactB.contains(compactA))
        return max(jaccard, edit, holds ? 0.8 : 0)
    }

    private static func levenshtein(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.count > 200 || y.count > 200 { return abs(x.count - y.count) }
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var previous = Array(0...y.count)
        var current = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            current[0] = i
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                current[j] = min(current[j - 1] + 1, previous[j] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[y.count]
    }
}
