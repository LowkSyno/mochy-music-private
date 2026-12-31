import Foundation

/// Which artist belongs on top of a search. YouTube puts every artist it finds related in the answer, and its first one
/// isn't always the one that was typed, so the name decides: the exact one first, then one that starts with what was
/// typed, then one that's a typo away. When none fits, no artist goes on top and the song leads.
/// Until you press Search the words may be half finished ("prince s"), so an artist has to earn it: the whole name, and
/// songs of theirs in the results.
enum SearchRank {
    /// a name down to its bare letters: "The Weeknd" and "weeknd", "Beyoncé" and "beyonce", "Tyler, The Creator"
    static func bare(_ name: String) -> String {
        var text = name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: "$", with: "s")
        text = String(text.map { $0.isLetter || $0.isNumber ? $0 : " " })
        var words = text.split(separator: " ").map(String.init)
        if words.count > 1, words[0] == "the" { words.removeFirst() }
        let joined = words.joined()
        // a name that's only signs ("+/-") stays as it is
        return joined.isEmpty ? name.lowercased().trimmingCharacters(in: .whitespaces) : joined
    }

    /// the artist whose name is what was typed, nil when none of them is. The list's order breaks a tie.
    static func match(_ typed: String, in artists: [ArtistRef]) -> ArtistRef? {
        let asked = bare(typed)
        guard asked.count >= 2 else { return artists.first { bare($0.name) == asked } }
        let names = artists.map { bare($0.name) }
        if let at = names.firstIndex(of: asked) { return artists[at] }
        // still typing: "kendri" is on its way to Kendrick Lamar
        if asked.count >= 3, let at = names.firstIndex(where: { $0.hasPrefix(asked) }) { return artists[at] }
        // a typo: one letter off for short names, two for long ones
        let most = asked.count >= 9 ? 2 : asked.count >= 5 ? 1 : 0
        guard most > 0 else { return nil }
        for allowed in 1...most {
            if let at = names.firstIndex(where: { apart($0, asked, most: allowed) <= allowed }) { return artists[at] }
        }
        return nil
    }

    /// The top of a finished search. `card` is the artist on YouTube's own big card, `cardSong` that card's title when it's
    /// a song or album instead, `corrected` what YouTube searched for in place of what was typed, `songs` the songs it found.
    /// `sure`: you pressed Search or picked it from a list, so the words are finished.
    static func top(typed: String, corrected: String?, card: ArtistRef?, cardSong: String?, artists: [ArtistRef], songs: [Song],
                    sure: Bool) -> ArtistRef? {
        func backed(_ artist: ArtistRef) -> Bool { !self.songs(by: artist, in: Array(songs.prefix(6)), most: 1).isEmpty }
        // YouTube's own first pick, or somebody whose songs came up: not a stranger with a name that happens to fit
        let all = [card].compactMap { $0 } + artists.filter(backed)
        if !sure, unfinished(typed) { return nil }
        for words in [typed, corrected].compactMap({ $0 }) {
            // a song of the same name that YouTube puts first is the one people mean ("Hello")
            if let cardSong, bare(cardSong) == bare(words) { return nil }
            guard let found = match(words, in: all) else { continue }
            let half = bare(found.name).hasPrefix(bare(words)) && bare(found.name) != bare(words) && !startsWithWords(found.name, words)
            if sure || !half { return found }
        }
        // YouTube is sure of it, by another name perhaps ("king of pop")
        guard sure, let card, backed(card) else { return nil }
        return card
    }

    /// a last word of one letter is most likely the start of a longer one: "prince s", "taylor s"
    static func unfinished(_ typed: String) -> Bool {
        let words = typed.split(whereSeparator: \.isWhitespace)
        return words.count > 1 && words.last?.count == 1
    }

    /// "kendrick" is the whole first word of Kendrick Lamar, "kend" isn't
    private static func startsWithWords(_ name: String, _ typed: String) -> Bool {
        func words(_ text: String) -> [String] { text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { bare(String($0)) } }
        let asked = words(typed)
        return !asked.isEmpty && words(name).starts(with: asked)
    }

    /// a finished search's songs that are really by this artist, best first
    static func songs(by artist: ArtistRef, in songs: [Song], most: Int) -> [Song] {
        let name = bare(artist.name)
        return Array(songs.filter { song in
            bare(song.artist) == name || bare(ArtistParse.leadArtist(song.artist)) == name
        }.prefix(most))
    }

    /// how many letters apart two names are, swapped neighbours counting once; stops caring past `most`
    static func apart(_ one: String, _ two: String, most: Int) -> Int {
        let a = Array(one), b = Array(two)
        guard abs(a.count - b.count) <= most else { return most + 1 }
        guard !a.isEmpty, !b.isEmpty else { return max(a.count, b.count) }
        var before = [Int](), last = Array(0...b.count)
        for i in 1...a.count {
            var row = [i] + [Int](repeating: 0, count: b.count)
            for j in 1...b.count {
                row[j] = min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { row[j] = min(row[j], before[j - 2] + 1) }
            }
            if (row.min() ?? 0) > most { return most + 1 }
            before = last
            last = row
        }
        return last[b.count]
    }

    // MARK: the songs

    /// The songs with what was typed in their name or their artist's first, the closest on top; the rest follow in YouTube's
    /// order. When no song has all the words (a line of its lyrics was typed), YouTube's own order stands.
    /// `known`: bare names of artists you already play, `sure`: the words are finished. From Android's SearchRanking.
    static func order(_ songs: [Song], typed: String, known: Set<String> = [], sure: Bool = true) -> [Song] {
        let asked = words(typed)
        guard !asked.isEmpty, songs.count > 1 else { return songs }
        // only an artist's name typed: their songs before somebody else's song that's called the same
        let name = bare(typed)
        func theirs(_ song: Song) -> Bool { bare(ArtistParse.leadArtist(song.artist)) == name || bare(song.artist) == name }
        let artistTyped = songs.filter(theirs).count >= 3
        var whole = false
        let scored = songs.enumerated().map { at, song -> (at: Int, song: Song, score: Int) in
            let match = score(song, asked, typed: typed, sure: sure)
            if match.whole { whole = true }
            var points = match.points
            if points > 0, known.contains(bare(ArtistParse.leadArtist(song.artist))) { points += 30 }
            if artistTyped, theirs(song) { points += 100 }
            if isAI(song.title + " " + song.artist + " " + (song.album ?? "")), !isAI(typed) { points -= 200 }
            return (at, song, points)
        }
        guard whole || artistTyped else { return songs }
        return scored.sorted { $0.score != $1.score ? $0.score > $1.score : $0.at < $1.at }.map(\.song)
    }

    /// how well a song's name and credits cover the typed words, and whether they cover all of them
    private static func score(_ song: Song, _ asked: [String], typed: String, sure: Bool) -> (points: Int, whole: Bool) {
        let title = words(song.title), credits = words(song.artist)
        let named = Set(title + credits)
        // "skimask" still finds "Ski Mask", and one wrong letter in a longer word still counts
        let glued = title.joined() + " " + credits.joined()
        let found = asked.enumerated().filter { at, word in
            if named.contains(word) || (word.count >= 4 && glued.contains(word)) { return true }
            if !sure, at == asked.count - 1, word.count >= 2, named.contains(where: { $0.hasPrefix(word) }) { return true }
            return word.count >= 5 && named.contains { $0.count >= 5 && apart(word, $0, most: 1) <= 1 }
        }.count
        guard found > 0 else { return (0, false) }
        let whole = found == asked.count
        var points = found * 100 / asked.count
        if whole {
            // "(feat. Someone)" isn't part of the name anybody types
            let short = song.title.replacingOccurrences(of: #"(?i)[(\[]\s*(?:feat|ft|featuring|with)\b[^)\]]*[)\]]"#, with: "", options: .regularExpression)
            let plain = words(short).isEmpty ? title : words(short)
            let both = plain.allSatisfy(asked.contains) && asked.contains { !plain.contains($0) }
                && asked.allSatisfy { plain.contains($0) || credits.contains($0) }
            points += both ? 105 : title == asked || plain == asked ? 100 : 40
        }
        if SongTakes.isOther(song.title, typed: typed) || SongTakes.isOther(song.album ?? "", typed: typed) { points -= 45 }
        return (max(points, 1), whole)
    }

    /// lowercase words without accents
    private static func words(_ text: String) -> [String] {
        var plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        // the way people type them: "im yours", "asap rocky", "pink", "simon garfunkel"
        for (sign, letter) in [("['’‘`´]", ""), (#"(?<=\p{L})\$|\$(?=\p{L})"#, "s"), (#"(?<=\p{L})!(?=\p{L})"#, "i"), ("&", " and ")] {
            plain = plain.replacingOccurrences(of: sign, with: letter, options: .regularExpression)
        }
        let all = plain.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let short = all.filter { $0 != "and" }
        return short.isEmpty ? all : short
    }

    /// Songs that say themselves they're AI made. "Suno" alone is a common Hindi word in real titles, so it only counts
    /// next to "AI", a version number, brackets or a hashtag.
    static func isAI(_ text: String) -> Bool { text.range(of: aiWords, options: .regularExpression) != nil }

    private static let aiWords = #"(?i)\b(ai[\s-]*(covers?|generated|made|music|songs?|remix|version|voice|vocals?|singer|sung)|a\.i\.\s*(covers?|generated|music|songs?)|suno\s*(ai|v\d+)|udio|riffusion|mubert|(made|created|generated|produced|composed|sung)\s*(with|by|using|in)\s*(ai|suno|udio))\b"#
        + #"|[(\[【]\s*(ai|suno|udio)\s*[)\]】]|#(ai|aimusic|aisongs?|aicovers?|aigenerated|suno|sunoai|udio)\b"#
}
