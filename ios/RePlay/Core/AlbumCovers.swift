import Foundation

/// Mochy's Cover & Artist Art pack, brought over from the Android app's own code (SongVersions and CoverSources):
/// a song that plays from its music video only has a video still for a cover, so its real album cover is looked up
/// on Apple Music (at 1200px) and then Deezer, matched on its title and artist. Both are open, no key.
actor AlbumCovers {
    static let shared = AlbumCovers()

    private static let savedKey = "rp.albumCovers"
    /// song id → cover link, kept between launches so a song finds its cover at once next time
    private var saved: [String: String]
    /// songs nobody had a cover for, asked again next launch
    private var missed: Set<String> = []
    private var working: [String: Task<String?, Never>] = [:]

    init() {
        saved = UserDefaults.standard.dictionary(forKey: AlbumCovers.savedKey) as? [String: String] ?? [:]
    }

    /// a cover that's only a YouTube video still (or no cover at all)
    static func needsOne(_ song: Song) -> Bool {
        guard let artwork = song.artwork, !artwork.isEmpty else { return true }
        return artwork.contains("ytimg.com")
    }

    /// a cover found before, straight from the phone with no waiting
    static func known(_ songId: String) -> String? {
        (UserDefaults.standard.dictionary(forKey: savedKey) as? [String: String])?[songId]
    }

    func cover(for song: Song) async -> String? {
        if let hit = saved[song.id] { return hit }
        if missed.contains(song.id) { return nil }
        if let running = working[song.id] { return await running.value }
        let title = song.title, artist = song.artist
        let job = Task.detached { await AlbumCovers.find(title: title, artist: artist) }
        working[song.id] = job
        let found = await job.value
        working[song.id] = nil
        if let found {
            saved[song.id] = found
            // a few hundred is plenty; past that the oldest-looking half goes
            if saved.count > 800 {
                for key in Array(saved.keys.prefix(400)) { saved[key] = nil }
            }
            UserDefaults.standard.set(saved, forKey: AlbumCovers.savedKey)
        } else {
            missed.insert(song.id)
        }
        await AppLog.note("album cover: \(found == nil ? "none found" : "found")")
        return found
    }

    // MARK: - finding one

    private static func find(title rawTitle: String, artist rawArtist: String) async -> String? {
        let artist = leadArtist(Lyrics.cleanArtist(rawArtist.replacingOccurrences(of: " - Topic", with: "")))
        let title = cleanTitle(withoutArtist(rawTitle, artist))
        guard title.count >= 2, artist.count >= 2 else { return nil }
        if let apple = await appleMusic(title: title, artist: artist) { return apple }
        return await deezer(title: title, artist: artist)
    }

    /// the phone's own store first, since a local release often only lives there, then the US one
    private static func appleMusic(title: String, artist: String) async -> String? {
        let home = Locale.current.region?.identifier.lowercased() ?? "us"
        for country in home == "us" ? ["us"] : [home, "us"] {
            let answer = await LyricSources.getJSON("https://itunes.apple.com/search",
                                                    ["term": "\(title) \(artist)", "media": "music", "entity": "song",
                                                     "limit": "15", "country": country])
            let tracks = answer?["results"].array ?? []
            let picks = tracks.map { (track: $0, name: $0["trackName"].string ?? "", by: $0["artistName"].string ?? "",
                                      album: $0["collectionName"].string ?? "") }
            let best = choose(picks.map { ($0.name, $0.by, $0.album) }, title: title, artist: artist)
            // Apple keeps the 100px picture in the link and serves any size asked for
            if let best, let small = picks[best].track["artworkUrl100"].string, !small.isEmpty {
                return small.replacingOccurrences(of: "100x100bb", with: "1200x1200bb")
            }
        }
        return nil
    }

    /// the field search is tighter; a plain one catches titles the fields miss
    private static func deezer(title: String, artist: String) async -> String? {
        for query in ["artist:\"\(artist)\" track:\"\(title)\"", "\(title) \(artist)"] {
            let answer = await LyricSources.getJSON("https://api.deezer.com/search", ["q": query, "limit": "15"])
            let tracks = answer?["data"].array ?? []
            let picks = tracks.map { ($0["title"].string ?? "", $0["artist"]["name"].string ?? "", $0["album"]["title"].string ?? "") }
            if let best = choose(picks, title: title, artist: artist),
               let cover = tracks[best]["album"]["cover_xl"].string, !cover.isEmpty {
                return cover
            }
        }
        return nil
    }

    /// the first result with the same title and artist; a live, remix or karaoke take only when the song is one too
    /// each result is (title, artist, album)
    private static func choose(_ results: [(String, String, String)], title: String, artist: String) -> Int? {
        let wantsOtherTake = otherTake(title)
        let wantedTitle = words(title), wantedArtist = words(leadArtist(artist))
        var fallback: Int?
        for (index, result) in results.enumerated() {
            let theirs = words(cleanTitle(result.0))
            guard sameTitle(theirs, wantedTitle), sameArtist(words(result.1), wantedArtist) else { continue }
            if wantsOtherTake || !otherTake("\(result.0) \(result.2)") { return index }
            if fallback == nil { fallback = index }
        }
        return wantsOtherTake ? fallback : nil
    }

    private static func sameTitle(_ a: String, _ b: String) -> Bool {
        guard !a.isEmpty, !b.isEmpty else { return false }
        return a == b || (a.count >= 4 && b.count >= 4 && (a.contains(b) || b.contains(a)))
    }

    private static func sameArtist(_ a: String, _ b: String) -> Bool {
        !a.isEmpty && !b.isEmpty && (a.contains(b) || b.contains(a))
    }

    /// words that mean a different recording of the song
    private static func otherTake(_ text: String) -> Bool {
        text.range(of: #"(?i)\b(live|acoustic|karaoke|instrumental|cover|remix|sped ?up|slowed|reverb|nightcore|piano|demo|8d)\b"#,
                   options: .regularExpression) != nil
    }

    /// "Song (Official Video) [4K]", "Song - Lyrics" → "Song"; "(feat. …)" goes too
    private static func cleanTitle(_ raw: String) -> String {
        let takes = "(?:official\\s*)?(?:music\\s*)?(?:video|mv|lyrics?|audio|visualizer|live|remaster(?:ed)?|version|edit|mix|remix)"
        var text = raw
        for pattern in ["\\s*\\[[^\\]]*\\]",
                        "(?i)\\s*\\((?:feat\\.?|ft\\.?|featuring|with)\\b[^)]*\\)",
                        "(?i)\\s*\\(\(takes)[^)]*\\)",
                        "(?i)\\s*-\\s*\(takes)\\b.*$"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return text.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "-")))
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    /// "Artist - Song" is how most video titles read
    private static func withoutArtist(_ title: String, _ artist: String) -> String {
        guard !artist.isEmpty else { return title }
        let pattern = "(?i)^\\s*" + NSRegularExpression.escapedPattern(for: artist) + "\\s*[-–—|:]\\s*"
        let trimmed = title.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        return trimmed.isEmpty ? title : trimmed
    }

    /// "A, B & C feat. D" → "A"
    private static func leadArtist(_ raw: String) -> String {
        let pattern = "(?i)(\\s*,\\s*|\\s*&\\s*|\\s+×\\s+|\\s+x\\s+|\\bfeat\\.?|\\bft\\.?|\\bfeaturing\\b|\\bwith\\b)"
        let first = raw.range(of: pattern, options: .regularExpression).map { String(raw[..<$0.lowerBound]) } ?? raw
        return first.trimmingCharacters(in: .whitespaces)
    }

    private static func words(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }
}
