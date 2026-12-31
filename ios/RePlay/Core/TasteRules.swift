import Foundation

// The rules behind what comes next: which kinds of music go together, and which songs surely belong after the ones you
// started. Nothing in here asks anybody or remembers anything. (Android: playback/queues/TasteRules.kt)

enum TasteRules {
    enum Family: String {
        case faith, kids, classical, spoken, wellness
        case caribbean, hipHop, rnb, african, latin, electronic, pop, rock, country, jazz, indian, asian

        /// worlds of their own: never mixed into something else, only played after their own kind
        var apart: Bool {
            switch self {
            case .faith, .kids, .classical, .spoken, .wellness: return true
            default: return false
            }
        }

        /// the ones people play side by side
        var near: Set<Family> {
            switch self {
            case .caribbean: return [.hipHop, .african, .rnb, .latin]
            case .hipHop: return [.rnb, .caribbean, .african, .pop, .electronic]
            case .rnb: return [.hipHop, .pop, .african, .caribbean, .jazz]
            case .african: return [.caribbean, .hipHop, .rnb, .electronic]
            case .latin: return [.pop, .caribbean, .hipHop]
            case .electronic: return [.pop, .hipHop, .african]
            case .pop: return [.rnb, .hipHop, .electronic, .rock, .latin, .asian]
            case .rock: return [.pop, .country]
            case .country: return [.rock, .pop]
            case .jazz: return [.rnb]
            case .indian, .asian: return [.pop, .hipHop]
            default: return []
            }
        }
    }

    /// the words Apple's genre names carry; read from the top, so "Christian Rap" is faith before it's rap
    private static let words: [(Family, [String])] = [
        (.faith, ["christian", "gospel", "devotional", "worship", "religious"]),
        (.kids, ["children", "kids", "lullab"]),
        (.spoken, ["spoken", "comedy", "audiobook", "podcast"]),
        (.wellness, ["fitness", "new age", "meditation", "healing", "karaoke"]),
        (.caribbean, ["reggae", "dancehall", "soca", "calypso", "caribbean", "ska", "dub"]),
        (.latin, ["latin", "reggaeton", "salsa", "bachata", "urbano", "brazil", "sertanejo", "mpb", "samba", "cumbia"]),
        (.asian, ["k-pop", "j-pop", "anime", "mandopop", "cantopop", "c-pop"]),
        (.indian, ["bollywood", "indian", "hindi", "punjabi", "tamil", "telugu", "chutney"]),
        (.african, ["afro", "african", "amapiano"]),
        (.hipHop, ["hip-hop", "hip hop", "rap"]),
        (.rnb, ["r&b", "soul", "funk"]),
        (.electronic, ["electronic", "dance", "house", "techno", "trance", "dubstep"]),
        (.classical, ["classical", "opera", "chamber", "choral"]),
        (.jazz, ["jazz", "blues"]),
        (.country, ["country", "folk", "americana", "singer/songwriter"]),
        (.rock, ["rock", "metal", "punk", "alternative", "indie", "grunge"]),
        (.pop, ["pop"]),
    ]

    static func family(genre: String?) -> Family? {
        guard let genre = genre?.lowercased(), !genre.isEmpty else { return nil }
        // these two hold another family's word inside them
        if genre.contains("reggaeton") { return .latin }
        if genre.contains("dubstep") { return .electronic }
        return words.first { entry in entry.1.contains { genre.contains($0) } }?.0
    }

    /// what the names alone give away, for songs whose artist nobody has filed under anything
    static func marked(title: String, artist: String, album: String?) -> Family? {
        let by = " " + (artist + " " + (album ?? "")).lowercased() + " "
        let name = " " + title.lowercased() + " "
        for word in ["gospel", "worship", "ministries", "tabernacle", "church choir", "hymns", "praise team"] where by.contains(word) { return .faith }
        for word in ["worship", "hymn", "gospel mix", "gospel medley", "praise medley"] where name.contains(word) { return .faith }
        for word in ["nursery rhymes", "kids songs", "cocomelon"] where by.contains(word) || name.contains(word) { return .kids }
        return nil
    }

    /// `other` has no business after something from `start`
    static func clash(_ start: Family?, _ other: Family?) -> Bool {
        guard let other else { return false }
        if other.apart { return start != other }
        return start?.apart == true
    }

    /// a little up for the same kind of music, down for something far off
    static func pull(_ start: Family?, _ other: Family?) -> Double {
        guard let start, let other else { return 0 }
        if start == other { return 0.8 }
        return start.near.contains(other) ? 0.2 : -1.2
    }

    // MARK: - is it the right song to come next

    /// how sure we are that a song belongs, best first
    enum Fit { case right, unsure, off }

    /// `known` is whether anything speaks for it: its artist is close to the first ones, or more than one station has it
    static func fit(_ started: Set<Family>, _ other: Family?, known: Bool) -> Fit {
        if let other, !started.isEmpty {
            if started.contains(where: { $0 == other || $0.near.contains(other) }) { return .right }
            return known ? .unsure : .off
        }
        return known || other != nil ? .right : .unsure
    }

    /// The songs that surely belong; the doubtful ones only come in while there are fewer than `enough`, and music from
    /// somewhere else altogether is only better than silence
    static func pick<T>(_ songs: [T], enough: Int, fit: (T) -> Fit) -> [T] {
        let sorted = songs.map { ($0, fit($0)) }
        var list = sorted.filter { $0.1 == .right }.map { $0.0 }
        if list.count < enough { list += sorted.filter { $0.1 == .unsure }.map { $0.0 }.prefix(enough - list.count) }
        return list.isEmpty ? Array(sorted.filter { $0.1 == .off }.map { $0.0 }.prefix(5)) : list
    }

    /// the ones that surely fit first, everything else in the order it came
    static func sureFirst<T>(_ songs: [T], sure: (T) -> Bool) -> [T] {
        let sorted = songs.map { ($0, sure($0)) }
        return sorted.filter { $0.1 }.map { $0.0 } + sorted.filter { !$0.1 }.map { $0.0 }
    }

    /// one name for every upload of a song, so its video or its album version isn't lined up as something new
    static func songKey(title: String, artist: String) -> String {
        var name = title.lowercased().replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]"#, with: " ", options: .regularExpression)
        for cut in [" feat.", " ft."] {
            if let spot = name.range(of: cut) { name = String(name[..<spot.lowerBound]) }
        }
        name = name.filter { $0.isLetter || $0.isNumber }
        if name.isEmpty { name = title.lowercased().trimmingCharacters(in: .whitespaces) }
        var by = AutoplayPicks.names(artist).first ?? ""
        for end in [" - topic", "vevo"] where by.hasSuffix(end) { by = String(by.dropLast(end.count)) }
        return name + "|" + by.filter { $0.isLetter || $0.isNumber }
    }

    /// a sped up, karaoke or hour long copy nobody asked for; fine when the first songs are the same kind of thing
    static func oddCopy(_ title: String, after started: [String]) -> Bool {
        let odd = #"\b(?:karaoke|sped ?up|slowed|nightcore|8d audio|type beat|reaction|tutorial|1 hour|10 hours|instrumental)\b"#
        guard let hit = title.range(of: odd, options: [.regularExpression, .caseInsensitive]) else { return false }
        let word = String(title[hit])
        return !started.contains { $0.range(of: word, options: .caseInsensitive) != nil }
    }
}
