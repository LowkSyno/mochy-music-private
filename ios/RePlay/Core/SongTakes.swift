import Foundation

/// Live takes, covers, sped up and slowed copies: a search puts the song itself over them, unless that's what was typed.
enum SongTakes {
    private static let words = #"live|acoustic|karaoke|instrumental|cover|remix|sped ?up|slowed|nightcore|piano version|demo|8d(?: audio)?|tribute|hardtekk|hardstyle|phonk|bootleg|mashup|bass ?boosted"#
    /// the words have to stand apart from the song's own name: "Live Forever" isn't a live take
    private static let mark = #"[(\[\-–|].*\b(?:"# + words + #")\b|\b(?:sped ?up|nightcore|karaoke|8d audio)\b|\b(?:"# + words + #") (?:version|by)\b"#

    static func isOther(_ title: String, typed: String) -> Bool {
        let low = title.lowercased()
        guard low.range(of: mark, options: .regularExpression) != nil else { return false }
        let asked = typed.lowercased().replacingOccurrences(of: " ", with: "")
        var from = low.startIndex
        while let hit = low.range(of: #"\b(?:"# + words + #")\b"#, options: .regularExpression, range: from..<low.endIndex) {
            if asked.contains(low[hit].replacingOccurrences(of: " ", with: "")) { return false }
            from = hit.upperBound
        }
        return true
    }

    /// Everything stays in YouTube's order, except that another take waits until the song it's a take of has had its turn.
    /// One whose original isn't in the results stays where it is.
    static func originalsFirst(_ songs: [Song], typed: String) -> [Song] {
        let others = songs.map { isOther($0.title, typed: typed) }
        guard others.contains(true) else { return songs }
        func name(_ song: Song) -> String {
            let plain = song.title.lowercased().replacingOccurrences(of: #"\s*[(\[|–].*|\s+-\s+.*"#, with: "", options: .regularExpression)
            return plain.filter { $0.isLetter || $0.isNumber }
        }
        // where each song's original comes in the list
        var original: [String: Int] = [:]
        for (at, song) in songs.enumerated() where !others[at] {
            if original[name(song)] == nil { original[name(song)] = at }
        }
        var out: [Song] = [], waiting: [Int: [Song]] = [:]
        for (at, song) in songs.enumerated() {
            if others[at], let first = original[name(song)], first > at {
                waiting[first, default: []].append(song)
                continue
            }
            out.append(song)
            out += waiting.removeValue(forKey: at) ?? []
        }
        return out
    }
}
