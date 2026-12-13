import Foundation

/// What's known about a song; whatever nobody said stays nil or empty
struct SongFacts: Sendable {
    /// the song's story
    var about: String?
    /// where the story came from: "Genius" or "Wikipedia"
    var aboutSource: String?
    /// "2014-03-17", "2014-03" or "2014"
    var released: String?
    var album: String?
    var genres: [String] = []
    var writers: [String] = []
    var producers: [String] = []
    var label: String?
    var geniusLink: URL?
    var wikipediaLink: URL?

    var isEmpty: Bool {
        about == nil && released == nil && genres.isEmpty && writers.isEmpty && producers.isEmpty && label == nil
    }
}

/// Mochy's Song & Album Info pack, brought over from the Android app's own code: the song's story and credits from
/// Genius (its website's own open answers, no key), and its facts and article from Wikidata and Wikipedia.
actor SongInfo {
    static let shared = SongInfo()

    /// only real answers are kept; a failed try is asked again next time
    private var known: [String: SongFacts] = [:]

    func facts(for song: Song) async -> SongFacts? {
        if let hit = known[song.id] { return hit }
        let artist = Lyrics.cleanArtist(song.artist)
        let title = Lyrics.clean(song.title, artist: artist)
        async let fromGenius = SongInfo.genius(title: title, artist: artist)
        async let fromWiki = SongInfo.wikipedia(title: title, artist: artist)
        let genius = await fromGenius
        let wiki = await fromWiki

        var facts = SongFacts()
        if let about = genius?.about {
            facts.about = about
            facts.aboutSource = "Genius"
        } else if let about = wiki?.about {
            facts.about = about
            facts.aboutSource = "Wikipedia"
        }
        facts.released = genius?.released ?? wiki?.released
        facts.album = genius?.album ?? song.album.flatMap { $0.isEmpty ? nil : $0 }
        facts.genres = SongInfo.firstFilled(genius?.genres, wiki?.genres)
        facts.writers = SongInfo.firstFilled(genius?.writers, wiki?.writers)
        facts.producers = SongInfo.firstFilled(genius?.producers, wiki?.producers)
        facts.label = wiki?.label
        facts.geniusLink = genius?.geniusLink
        facts.wikipediaLink = wiki?.wikipediaLink
        await AppLog.note("song info: genius \(genius == nil ? "no" : "yes"), wikipedia \(wiki == nil ? "no" : "yes")")
        guard !facts.isEmpty else { return nil }
        known[song.id] = facts
        if known.count > 200 { known.removeAll() }
        return facts
    }

    private static func firstFilled(_ a: [String]?, _ b: [String]?) -> [String] {
        if let a, !a.isEmpty { return a }
        return b ?? []
    }

    // MARK: - Genius

    private static func genius(title: String, artist: String) async -> SongFacts? {
        let headers = ["Accept": "application/json"]
        guard let search = await LyricSources.getJSON("https://genius.com/api/search/multi",
                                                      ["per_page": "5", "q": "\(artist) \(title)"], headers: headers) else { return nil }
        let hits = search["response"]["sections"].array
            .filter { $0["type"].string == "song" }
            .flatMap { $0["hits"].array }
            .map { $0["result"] }
        // a title match (80 or 40) and the artist (40): anything under 60 is another song
        let scored = hits.map { ($0, geniusScore($0, title: title, artist: artist)) }.filter { $0.1 >= 60 }
        guard let best = scored.max(by: { $0.1 < $1.1 })?.0, let id = best["id"].int,
              let answer = await LyricSources.getJSON("https://genius.com/api/songs/\(id)", ["text_format": "plain"], headers: headers)
        else { return nil }
        let song = answer["response"]["song"]
        guard song.exists else { return nil }
        var facts = SongFacts()
        if let about = song["description"]["plain"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !about.isEmpty, about != "?" {
            facts.about = about
        }
        facts.released = song["release_date"].string
        facts.album = song["album"]["name"].string
        facts.writers = song["writer_artists"].array.compactMap { $0["name"].string }
        facts.producers = song["producer_artists"].array.compactMap { $0["name"].string }
        // the tags Genius marks primary are genres; the rest are places and languages
        facts.genres = song["tags"].array.filter { $0["primary"].bool == true }.compactMap { $0["name"].string }
        facts.geniusLink = song["url"].string.flatMap { URL(string: $0) }
        return facts
    }

    /// titles come as "フィナーレ。(finale.)": either half may be the one the player knows
    private static func geniusScore(_ result: J, title: String, artist: String) -> Int {
        let artistName = result["primary_artist"]["name"].string ?? ""
        // Genius files translations under its own "Genius English Translations" and friends
        if artistName.hasPrefix("Genius ") { return 0 }
        let wanted = words(title)
        guard !wanted.isEmpty else { return 0 }
        let shown = result["title"].string ?? ""
        var names = [shown]
        if let open = shown.firstIndex(of: "(") {
            names.append(String(shown[..<open]))
            if let close = shown.lastIndex(of: ")"), close > open {
                names.append(String(shown[shown.index(after: open)..<close]))
            }
        }
        let normal = names.map { words($0) }.filter { !$0.isEmpty }
        var score = 0
        if normal.contains(wanted) {
            score = 80
        } else if normal.contains(where: { $0.contains(wanted) || wanted.contains($0) }) {
            score = 40
        }
        let wantedArtist = words(artist)
        let lead = artistName.split(separator: "(").first.map(String.init) ?? ""
        let artists = [artistName, lead, result["artist_names"].string ?? ""].map { words($0) }
        if !wantedArtist.isEmpty, artists.contains(where: { !$0.isEmpty && ($0 == wantedArtist || $0.contains(wantedArtist)) }) {
            score += 40
        }
        return score
    }

    // MARK: - Wikidata and Wikipedia

    private static let wikidata = "https://www.wikidata.org/w/api.php"

    private static func wikipedia(title: String, artist: String) async -> SongFacts? {
        let wantedArtist = words(artist)
        guard !wantedArtist.isEmpty else { return nil }
        let languages = languages(for: title)

        // an item whose description names the artist ("2014 single by Sia"), a song or single before anything else
        var id: String?
        for language in languages where id == nil {
            let found = (await LyricSources.getJSON(wikidata, ["action": "wbsearchentities", "type": "item", "limit": "10",
                                                               "format": "json", "language": language, "uselang": language,
                                                               "search": title]))?["search"].array ?? []
            let byArtist = found.filter { (" " + words($0["description"].string ?? "") + " ").contains(" \(wantedArtist) ") }
            let songLike = byArtist.first { item in
                let about = (item["description"].string ?? "").lowercased()
                return about.contains("song") || about.contains("single")
            }
            id = (songLike ?? byArtist.first { !($0["description"].string ?? "").lowercased().contains("album") })?["id"].string
        }
        guard let id,
              let entities = await LyricSources.getJSON(wikidata, ["action": "wbgetentities", "ids": id,
                                                                     "props": "claims|sitelinks", "format": "json"]) else { return nil }
        let entity = entities["entities"][id]
        guard entity.exists else { return nil }
        let claims = entity["claims"]
        func ids(_ property: String) -> [String] {
            claims[property].array.compactMap { $0["mainsnak"]["datavalue"]["value"]["id"].string }
        }
        let genreIds = ids("P136")
        let writerIds = unique(ids("P86") + ids("P676"))
        let producerIds = ids("P162")
        let labelIds = ids("P264")
        let names = await labels(unique(genreIds + writerIds + producerIds + labelIds), languages: languages)

        var facts = SongFacts()
        facts.genres = genreIds.compactMap { names[$0] }
        facts.writers = writerIds.compactMap { names[$0] }
        facts.producers = producerIds.compactMap { names[$0] }
        facts.label = labelIds.lazy.compactMap { names[$0] }.first
        // "+2014-03-17T00:00:00Z" to the day, the month or only the year, as precisely as Wikidata knows it
        let date = claims["P577"][0]["mainsnak"]["datavalue"]["value"]
        if var time = date["time"].string {
            if time.hasPrefix("+") { time.removeFirst() }
            let precision = date["precision"].int ?? 9
            facts.released = String(time.prefix(precision >= 11 ? 10 : precision == 10 ? 7 : 4))
        }
        for language in languages {
            guard let article = entity["sitelinks"]["\(language)wiki"]["title"].string else { continue }
            let path = article.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
            facts.wikipediaLink = URL(string: "https://\(language).wikipedia.org/wiki/\(path)")
            let answer = await LyricSources.getJSON("https://\(language).wikipedia.org/w/api.php",
                                                    ["action": "query", "prop": "extracts", "exintro": "1", "explaintext": "1",
                                                     "redirects": "1", "format": "json", "titles": article])
            let pages = answer?["query"]["pages"]
            for key in pages?.keys ?? [] {
                if let text = pages?[key]["extract"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                    facts.about = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
                    break
                }
            }
            break
        }
        return facts.isEmpty ? nil : facts
    }

    /// the phone's language, English, then Japanese, Korean or Chinese when the title is written in one
    private static func languages(for title: String) -> [String] {
        var list = [Locale.current.language.languageCode?.identifier ?? "en", "en"]
        let scalars = title.unicodeScalars
        if scalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) {
            list.append("ja")
        } else if scalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) {
            list.append("ko")
        } else if scalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) {
            list.append("zh")
        }
        return unique(list.map { $0.lowercased() })
    }

    /// Wikidata ids → their names in the first language that has one
    private static func labels(_ ids: [String], languages: [String]) async -> [String: String] {
        guard !ids.isEmpty,
              let answer = await LyricSources.getJSON(wikidata, ["action": "wbgetentities", "props": "labels", "format": "json",
                                                                  "languages": languages.joined(separator: "|"),
                                                                  "ids": ids.prefix(50).joined(separator: "|")]) else { return [:] }
        var names: [String: String] = [:]
        for id in ids {
            for language in languages {
                if let value = answer["entities"][id]["labels"][language]["value"].string {
                    names[id] = value
                    break
                }
            }
        }
        return names
    }

    private static func unique(_ list: [String]) -> [String] {
        var seen = Set<String>()
        return list.filter { seen.insert($0).inserted }
    }

    private static func words(_ text: String) -> String {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }
}
