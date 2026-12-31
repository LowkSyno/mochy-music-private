import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The song as the lyrics sources are asked about it
struct LyricsQuery: Sendable {
    let videoId: String
    /// the title with "(Official Video)" and the like taken off
    let title: String
    /// the lead artist
    let artist: String
    /// every artist, as the song lists them
    let fullArtist: String
    let album: String?
    /// 0 when unknown
    let seconds: Int

    var secondsText: String? { seconds > 0 ? String(seconds) : nil }
}

/// What one source found
struct FoundLyrics: Sendable {
    let source: LyricSource
    let lines: [LyricLine]
    var synced: Bool { lines.contains { $0.time != nil } }
}

/// Mochy's Lyrics Pack, brought over from the Android app's own code (the sources it used before they moved into
/// its built-in pack). Each one is free and needs no account.
enum LyricSource: String, CaseIterable, Sendable {
    case betterLyrics = "BetterLyrics"
    case unison = "Unison"
    case youLyPlus = "YouLyPlus"
    case paxsenix = "Paxsenix"
    case lrcRed = "lrc.red"
    case simpMusic = "SimpMusic"
    case lrclib = "LRCLIB"
    case deezer = "Deezer"
    case netEase = "NetEase"
    case qqMusic = "QQ Music"
    case kuGou = "KuGou"
    case youTubeMusic = "YouTube Music"

    func fetch(_ query: LyricsQuery) async -> FoundLyrics? {
        let lines: [LyricLine]?
        switch self {
        case .betterLyrics: lines = await LyricSources.betterLyrics(query)
        case .unison: lines = await LyricSources.unison(query)
        case .youLyPlus: lines = await LyricSources.youLyPlus(query)
        case .paxsenix: lines = await LyricSources.paxsenix(query)
        case .lrcRed: lines = await LyricSources.lrcRed(query)
        case .simpMusic: lines = await LyricSources.simpMusic(query)
        case .lrclib: lines = await LyricSources.lrclib(query)
        case .deezer: lines = await LyricSources.deezer(query)
        case .netEase: lines = await LyricSources.netEase(query)
        case .qqMusic: lines = await LyricSources.qqMusic(query)
        case .kuGou: lines = await LyricSources.kuGou(query)
        case .youTubeMusic: lines = await LyricSources.youTubeMusic(query)
        }
        guard let lines, LyricSources.hasWords(lines) else { return nil }
        return FoundLyrics(source: self, lines: lines)
    }
}

enum LyricSources {
    /// the order Android asks in. NetEase, QQ Music and KuGou are Chinese services, so they're only asked first-hand
    /// for a song named in Chinese characters; for any other song only when nothing else had timed lyrics
    static let main: [LyricSource] = [.betterLyrics, .unison, .youLyPlus, .paxsenix, .lrcRed, .simpMusic, .lrclib, .deezer]
    static let chinese: [LyricSource] = [.netEase, .qqMusic, .kuGou]

    /// says who's asking, so a server's owner can reach the project instead of blocking it
    static let agent = "RePlay-iOS/0.1 (built on Mochy Music; +https://github.com/realidkroo/Mochy-Music)"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.httpAdditionalHeaders = ["User-Agent": agent]
        return URLSession(configuration: config)
    }()

    // MARK: - picking

    /// The best lyrics for a song. Like Android, a result is graded rather than taken on faith: timed beats plain,
    /// and lyrics in the song's own script beat a translation; the order above only breaks ties.
    static func query(for song: Song) -> LyricsQuery {
        let artist = Lyrics.cleanArtist(song.artist)
        let album = song.album.flatMap { $0.isEmpty ? nil : $0 }
        return LyricsQuery(videoId: song.id, title: Lyrics.clean(song.title, artist: artist), artist: artist,
                           fullArtist: song.artist, album: album, seconds: song.duration)
    }

    /// every source asked at once, each one's answer kept: timed ones that fit the song first
    static func all(for song: Song) async -> [FoundLyrics] {
        let query = LyricSources.query(for: song)
        let sources = main + chinese + [.youTubeMusic]
        let found = await withTaskGroup(of: (Int, FoundLyrics?).self) { group in
            for (index, source) in sources.enumerated() {
                group.addTask { (index, await source.fetch(query)) }
            }
            var out: [(Int, FoundLyrics)] = []
            for await (index, hit) in group { if let hit { out.append((index, hit)) } }
            return out
        }
        func rank(_ item: FoundLyrics) -> Int {
            (item.synced ? 2 : 0) + (sameVersion(item, seconds: query.seconds) ? 1 : 0)
        }
        return found.sorted { a, b in rank(a.1) != rank(b.1) ? rank(a.1) > rank(b.1) : a.0 < b.0 }.map(\.1)
    }

    /// Timed lyrics that run well past the end of the song are for another version of it (an extended mix, a live
    /// take, a different song with the same name), so they'd drift out of time: like Android, they don't count as a match.
    static func sameVersion(_ found: FoundLyrics, seconds: Int) -> Bool {
        guard found.synced, seconds > 30, let last = found.lines.last(where: { $0.time != nil })?.time else { return true }
        return last <= Double(seconds) + 2
    }

    static func best(for song: Song) async -> [LyricLine] {
        let query = LyricSources.query(for: song)
        let chineseSong = letters(song.title + " " + song.artist).han > 0

        var seen: [FoundLyrics] = []
        let first = await firstGood(chineseSong ? main + chinese : main, query)
        seen += first.seen
        if let hit = first.hit { return await use(hit) }
        if !chineseSong {
            let second = await firstGood(chinese, query)
            seen += second.seen
            if let hit = second.hit { return await use(hit) }
        }
        // "밤편지 (Through the Night)" may be listed under either name
        if let name = LyricTitles.other(song.title), bare(name) != bare(query.title) {
            let again = LyricsQuery(videoId: query.videoId, title: name, artist: query.artist, fullArtist: query.fullArtist,
                                    album: query.album, seconds: query.seconds)
            let third = await firstGood(main, again)
            if let hit = third.hit { return await use(hit) }
            seen += third.seen
        }
        // nothing timed in the song's own script: timed in another one, then plain words, then another version's times
        if let timed = seen.first(where: { $0.synced && sameVersion($0, seconds: query.seconds) }) { return await use(timed) }
        if let plain = seen.first(where: { !$0.synced && fits($0.lines, title: query.title, artist: query.fullArtist) }) { return await use(plain) }
        if let timed = seen.first(where: { $0.synced }) { return await use(timed) }
        if let youTube = await LyricSource.youTubeMusic.fetch(query) { return await use(youTube) }
        if let any = seen.first { return await use(any) }
        await AppLog.note("lyrics: none found")
        return []
    }

    private static func use(_ found: FoundLyrics) async -> [LyricLine] {
        await AppLog.note("lyrics from \(found.source.rawValue)\(found.synced ? "" : " (not timed)")")
        return found.lines
    }

    /// Asks every source at once and takes the first good answer going down the list. A slow source holds up a
    /// good answer from one below it for a few seconds at most.
    static func firstGood(_ sources: [LyricSource], _ query: LyricsQuery) async -> (hit: FoundLyrics?, seen: [FoundLyrics]) {
        await withTaskGroup(of: (Int, FoundLyrics?).self) { group in
            for (index, source) in sources.enumerated() {
                group.addTask {
                    let found = await source.fetch(query)
                    return (index, found)
                }
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(3))
                return (-1, nil)
            }
            var results = [FoundLyrics?](repeating: nil, count: sources.count)
            var done = Set<Int>()
            var patient = true
            while let next = await group.next() {
                let (index, found) = next
                if index < 0 {
                    patient = false
                } else {
                    done.insert(index)
                    results[index] = found
                }
                let goodIndex = results.firstIndex { found in
                    guard let found else { return false }
                    return found.synced && fits(found.lines, title: query.title, artist: query.fullArtist)
                        && sameVersion(found, seconds: query.seconds)
                }
                if let goodIndex, let hit = results[goodIndex], !patient || (0..<goodIndex).allSatisfy({ done.contains($0) }) {
                    group.cancelAll()
                    return (hit, results.compactMap { $0 })
                }
                if done.count == sources.count { break }
            }
            group.cancelAll()
            return (nil, results.compactMap { $0 })
        }
    }

    /// Lyrics written mostly in Chinese characters with no Japanese kana, for a song that isn't named in Chinese
    /// characters, are a translation rather than the song's own words. Korean and Japanese pass.
    static func fits(_ lines: [LyricLine], title: String, artist: String) -> Bool {
        if letters(title + " " + artist).han > 0 { return true }
        let words = letters(lines.prefix(80).map(\.text).joined(separator: " "))
        let total = words.han + words.kana + words.hangul + words.other
        guard total > 0 else { return false }
        let han = Double(words.han) / Double(total)
        let kana = Double(words.kana) / Double(total)
        return !(han > 0.4 && kana < 0.05)
    }

    static func letters(_ text: String) -> (han: Int, kana: Int, hangul: Int, other: Int) {
        var han = 0, kana = 0, hangul = 0, other = 0
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            switch scalar.value {
            case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0xF900...0xFAFF: han += 1
            case 0x3040...0x30FF, 0x31F0...0x31FF: kana += 1
            case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F: hangul += 1
            default: other += 1
            }
        }
        return (han, kana, hangul, other)
    }

    /// something to sing along to, not nothing or an "instrumental" note
    static func hasWords(_ lines: [LyricLine]) -> Bool {
        let sung = lines.filter { !$0.text.isEmpty }
        return !sung.isEmpty && !sung.contains { $0.text.contains("纯音乐") }
    }

    // MARK: - the sources

    /// Apple Music's lyrics through BetterLyrics
    static func betterLyrics(_ q: LyricsQuery) async -> [LyricLine]? {
        guard let json = await getJSON("https://lyrics-api.boidu.dev/getLyrics",
                                       ["s": q.title, "a": q.artist, "d": q.secondsText, "al": q.album]),
              let ttml = json["ttml"].string else { return nil }
        return TTMLReader.lines(ttml)
    }

    /// BetterLyrics' crowd-made lyrics, found by the YouTube video first, then by name
    static func unison(_ q: LyricsQuery) async -> [LyricLine]? {
        var tries: [[String: String?]] = []
        if q.videoId.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil {
            tries.append(["v": q.videoId])
        }
        tries.append(["song": q.title, "artist": q.fullArtist, "album": q.album, "duration": q.secondsText])
        if q.artist != q.fullArtist {
            tries.append(["song": q.title, "artist": q.artist, "duration": q.secondsText])
        }
        for params in tries {
            guard let json = await getJSON("https://unison.betterlyrics.org/lyrics", params),
                  json["success"].bool == true,
                  let text = json["data"]["lyrics"].string, !text.isEmpty else { continue }
            let lines = readAny(text)
            if !lines.isEmpty { return lines }
        }
        return nil
    }

    /// YouLyPlus: both of its servers asked at once, the first answer wins
    static func youLyPlus(_ q: LyricsQuery) async -> [LyricLine]? {
        let servers = ["https://lyricsplus.prjktla.my.id", "https://lyricsplus.binimum.org"]
        return await withTaskGroup(of: [LyricLine]?.self) { group in
            for server in servers {
                group.addTask {
                    guard let json = await LyricSources.getJSON(server + "/v2/lyrics/get",
                                                               ["title": q.title, "artist": q.artist, "duration": q.secondsText, "album": q.album])
                    else { return nil }
                    return LyricSources.youLyPlusLines(json)
                }
            }
            for await lines in group {
                if let lines, !lines.isEmpty {
                    group.cancelAll()
                    return lines
                }
            }
            return nil
        }
    }

    private static func youLyPlusLines(_ json: J) -> [LyricLine]? {
        if let synced = json["syncedLyrics"].string, !synced.isEmpty {
            let lines = lrc(synced)
            if !lines.isEmpty { return lines }
        }
        var out: [LyricLine] = []
        for item in json["lyrics"].array {
            let syllables = item["syllabus"].array
            // backing vocals on a line of their own
            if !syllables.isEmpty, syllables.allSatisfy({ $0["isBackground"].bool == true }) { continue }
            var text = item["text"].string ?? ""
            if text.trimmingCharacters(in: .whitespaces).isEmpty, !syllables.isEmpty {
                let pieces = syllables.filter { $0["isBackground"].bool != true }.compactMap { $0["text"].string }
                let spaced = pieces.dropLast().contains { $0.last?.isWhitespace == true }
                text = spaced ? pieces.joined() : pieces.joined(separator: " ")
            }
            out.append(LyricLine(id: out.count, time: item["time"].double.map { $0 / 1000 }, text: collapse(text)))
        }
        if !out.isEmpty { return out }
        if let plain = json["plainLyrics"].string, !plain.isEmpty { return lrc(plain) }
        return nil
    }

    /// Apple Music's lyrics through Paxsenix
    static func paxsenix(_ q: LyricsQuery) async -> [LyricLine]? {
        let base = "https://lyrics.paxsenix.org"
        var id: String?
        for text in ["\(q.title) \(q.artist)", q.title] where id == nil {
            let results = (await getJSON(base + "/apple-music/search", ["q": text]))?.array ?? []
            let candidates = results.map { result in
                Candidate(titles: [result["trackName"].string ?? result["songName"].string ?? ""],
                          artists: [result["artistName"].string ?? ""],
                          seconds: (result["duration"].int ?? 0) / 1000,
                          ref: result["id"].string ?? result["id"].int.map(String.init) ?? "")
            }
            id = bestMatch(candidates, title: q.title, artist: q.fullArtist, seconds: q.seconds)
        }
        guard let id, !id.isEmpty, let json = await getJSON(base + "/apple-music/lyrics", ["id": id]) else { return nil }
        if let ttml = json["ttmlContent"].string, !ttml.isEmpty {
            let lines = TTMLReader.lines(ttml)
            if !lines.isEmpty { return lines }
        }
        for key in ["elrcMultiPerson", "elrc"] {
            if let text = json[key].string, !text.isEmpty {
                let lines = lrc(text)
                if !lines.isEmpty { return lines }
            }
        }
        let content = json["content"].array
        if !content.isEmpty {
            var out: [LyricLine] = []
            for item in content {
                var text = ""
                for piece in item["text"].array {
                    text += piece["text"].string ?? ""
                    // a piece that's part of a word runs straight into the next one
                    if piece["part"].bool != true { text += " " }
                }
                out.append(LyricLine(id: out.count, time: (item["timestamp"].double ?? 0) / 1000, text: collapse(text)))
            }
            let timed = out.contains { ($0.time ?? 0) > 0 }
            return timed ? out : out.map { LyricLine(id: $0.id, time: nil, text: $0.text) }
        }
        if let plain = json["plain"].string, !plain.isEmpty { return lrc(plain) }
        return nil
    }

    /// lrc.red: finds the song by name and hands back Apple-style lyrics
    static func lrcRed(_ q: LyricsQuery) async -> [LyricLine]? {
        var isrc: String?
        for text in ["\(q.title) \(q.artist)", q.title] where isrc == nil {
            let hits = (await getJSON("https://lrc.red/search.json", ["q": text]))?["hits"].array ?? []
            let candidates = hits.map { hit in
                Candidate(titles: [hit["title"].string ?? ""], artists: [hit["artist"].string ?? ""],
                          seconds: Int((hit["duration"].double ?? 0).rounded()), ref: hit["isrc"].string ?? "")
            }
            isrc = bestMatch(candidates, title: q.title, artist: q.fullArtist, seconds: q.seconds)
        }
        guard let isrc, !isrc.isEmpty,
              let code = isrc.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let data = await get("https://lrc.red/s/\(code).ttml"),
              let ttml = String(data: data, encoding: .utf8) else { return nil }
        return TTMLReader.lines(ttml)
    }

    /// SimpMusic's lyrics, looked up by the YouTube video
    static func simpMusic(_ q: LyricsQuery) async -> [LyricLine]? {
        guard let id = q.videoId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        let headers = ["Accept": "application/json", "User-Agent": "SimpMusicLyrics/1.0"]
        var json = await getJSON("https://api-lyrics.simpmusic.org/v1/\(id)", headers: headers)
        if json == nil { json = await getJSON("https://musicfy-yt-music-server.onrender.com/v1/\(id)", headers: headers) }
        guard let json, json["type"].string == "success" else { return nil }
        var tracks = json["data"].array
        if q.seconds > 0 {
            func gap(_ track: J) -> Int { abs((track["durationSeconds"].int ?? 0) - q.seconds) }
            tracks = tracks.filter { gap($0) <= 10 }.sorted { gap($0) < gap($1) }
        }
        for key in ["syncedLyrics", "richSyncLyrics", "plainLyric"] {
            for track in tracks {
                if let text = track[key].string, !text.isEmpty {
                    let lines = lrc(text)
                    if !lines.isEmpty { return lines }
                }
            }
        }
        return nil
    }

    /// LRCLIB, the free and open lyrics library
    static func lrclib(_ q: LyricsQuery) async -> [LyricLine]? {
        if let json = await getJSON("https://lrclib.net/api/get",
                                    ["track_name": q.title, "artist_name": q.artist, "duration": q.secondsText]) {
            let lines = Lyrics.parse(json)
            if !lines.isEmpty { return lines }
        }
        let results = (await getJSON("https://lrclib.net/api/search", ["q": "\(q.title) \(q.artist)"]))?.array ?? []
        let synced = results.first { ($0["syncedLyrics"].string ?? "").isEmpty == false }
        guard let best = synced ?? results.first else { return nil }
        let lines = Lyrics.parse(best)
        return lines.isEmpty ? nil : lines
    }

    /// Deezer, with an anonymous login
    static func deezer(_ q: LyricsQuery) async -> [LyricLine]? {
        let found = (await getJSON("https://api.deezer.com/search", ["q": "\(q.title) \(q.artist)", "limit": "10"]))?["data"].array ?? []
        let candidates = found.map { track in
            Candidate(titles: [track["title"].string ?? "", track["title_short"].string ?? ""],
                      artists: [track["artist"]["name"].string ?? ""],
                      seconds: track["duration"].int ?? 0, ref: track["id"].int ?? 0)
        }
        guard let id = bestMatch(candidates, title: q.title, artist: q.fullArtist, seconds: q.seconds), id > 0,
              let token = await DeezerPass.shared.current() else { return nil }
        let graph = "query { track(trackId: \"\(id)\") { lyrics { text synchronizedLines { milliseconds line } } } }"
        guard let json = await postJSON("https://pipe.deezer.com/api", body: ["query": graph],
                                        headers: ["Authorization": "Bearer \(token)"]) else {
            // most likely the pass went stale early: the next song logs in again
            await DeezerPass.shared.forget()
            return nil
        }
        let lyrics = json["data"]["track"]["lyrics"]
        let synced = lyrics["synchronizedLines"].array.compactMap { line -> LyricLine? in
            guard let ms = line["milliseconds"].double else { return nil }
            return LyricLine(id: 0, time: ms / 1000, text: collapse(line["line"].string ?? ""))
        }
        if !synced.isEmpty { return renumber(synced) }
        if let text = lyrics["text"].string, !text.isEmpty { return lrc(text) }
        return nil
    }

    /// NetEase Cloud Music, no account
    static func netEase(_ q: LyricsQuery) async -> [LyricLine]? {
        let songs = (await getJSON("https://music.163.com/api/search/get",
                                   ["s": "\(q.title) \(q.artist)", "type": "1", "limit": "10"]))?["result"]["songs"].array ?? []
        let candidates = songs.map { song in
            Candidate(titles: [song["name"].string ?? ""] + song["alias"].array.compactMap(\.string),
                      artists: song["artists"].array.compactMap { artist in artist["name"].string },
                      seconds: (song["duration"].int ?? 0) / 1000, ref: song["id"].int ?? 0)
        }
        guard let id = bestMatch(candidates, title: q.title, artist: q.fullArtist, seconds: q.seconds), id > 0,
              let json = await getJSON("https://music.163.com/api/song/lyric", ["id": String(id), "lv": "1"]),
              let text = json["lrc"]["lyric"].string else { return nil }
        let lines = withoutCredits(lrc(text))
        return hasWords(lines) ? lines : nil
    }

    /// QQ Music, no account; every call goes through one address, named by a module and a method
    static func qqMusic(_ q: LyricsQuery) async -> [LyricLine]? {
        func call(_ module: String, _ method: String, _ param: [String: Any]) async -> J? {
            let request: [String: Any] = ["module": module, "method": method, "param": param]
            return await LyricSources.postJSON("https://u.y.qq.com/cgi-bin/musicu.fcg", body: ["req": request])
        }
        let search = await call("music.search.SearchCgiService", "DoSearchForQQMusicDesktop",
                                ["query": "\(q.title) \(q.artist)", "num_per_page": 10, "page_num": 1, "search_type": 0])
        let list = search?["req"]["data"]["body"]["song"]["list"].array ?? []
        let candidates = list.map { song in
            Candidate(titles: [song["name"].string ?? ""],
                      artists: song["singer"].array.compactMap { singer in singer["name"].string },
                      seconds: song["interval"].int ?? 0,
                      ref: QQSong(id: song["id"].int ?? 0, mid: song["mid"].string ?? ""))
        }
        guard let pick = bestMatch(candidates, title: q.title, artist: q.fullArtist, seconds: q.seconds), !pick.mid.isEmpty else { return nil }
        let answer = await call("music.musichallSong.PlayLyricInfo", "GetPlayLyricInfo", ["songMID": pick.mid, "songID": pick.id])
        guard let encoded = answer?["req"]["data"]["lyric"].string,
              let data = Data(base64Encoded: encoded),
              let text = String(data: data, encoding: .utf8) else { return nil }
        let lines = withoutCredits(lrc(text))
        return hasWords(lines) ? lines : nil
    }

    private struct QQSong {
        let id: Int
        let mid: String
    }

    /// KuGou, no account
    static func kuGou(_ q: LyricsQuery) async -> [LyricLine]? {
        let title = q.title.replacingOccurrences(of: #"[(（「『<《〈＜].*?[)）」』>》〉＞]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let name = title.isEmpty ? q.title : title
        let artist = q.fullArtist.replacingOccurrences(of: ", ", with: "、").replacingOccurrences(of: " & ", with: "、")
        var params: [String: String?] = ["ver": "1", "man": "yes", "client": "pc", "keyword": "\(name) - \(artist)"]
        if q.seconds > 0 { params["duration"] = String(q.seconds * 1000) }
        guard let candidate = (await getJSON("https://lyrics.kugou.com/search", params))?["candidates"][0],
              let id = candidate["id"].string ?? candidate["id"].int.map(String.init),
              let key = candidate["accesskey"].string,
              let json = await getJSON("https://lyrics.kugou.com/download",
                                       ["fmt": "lrc", "charset": "utf8", "client": "pc", "ver": "1", "id": id, "accesskey": key]),
              let content = json["content"].string,
              let data = Data(base64Encoded: content),
              let text = String(data: data, encoding: .utf8) else { return nil }
        let lines = withoutCredits(lrc(text))
        return hasWords(lines) ? lines : nil
    }

    /// the plain lyrics on YouTube Music's own Lyrics tab, the last resort
    static func youTubeMusic(_ q: LyricsQuery) async -> [LyricLine]? {
        guard let text = await YouTube.shared.lyricsText(for: q.videoId) else { return nil }
        let lines = lrc(text)
        return lines.isEmpty ? nil : lines
    }

    // MARK: - matching a search result to the song

    struct Candidate<Ref> {
        let titles: [String]
        let artists: [String]
        let seconds: Int
        let ref: Ref
    }

    /// The result that is this song: about the same length, the same title, and the same artist when one matches.
    /// The top hit is often a cover or a live take, so search order isn't trusted.
    static func bestMatch<Ref>(_ candidates: [Candidate<Ref>], title: String, artist: String, seconds: Int) -> Ref? {
        let wantedTitle = bare(title)
        let wantedArtist = bare(artist)
        guard !wantedTitle.isEmpty else { return nil }
        var best: (ref: Ref, score: Int)?
        for candidate in candidates {
            if seconds > 0, candidate.seconds > 0, abs(candidate.seconds - seconds) > 8 { continue }
            let titleScore = (candidate.titles + candidate.titles.compactMap { LyricTitles.other($0) }).map { bare($0) }.filter { !$0.isEmpty }.map { name -> Int in
                if name == wantedTitle { return 2 }
                return name.contains(wantedTitle) || wantedTitle.contains(name) ? 1 : 0
            }.max() ?? 0
            guard titleScore > 0 else { continue }
            // every artist arrives joined into one, so any one of the result's artists counts
            let artistHit = !wantedArtist.isEmpty && candidate.artists.map { bare($0) }.contains { name in
                !name.isEmpty && (wantedArtist.contains(name) || name.contains(wantedArtist))
            }
            let score = titleScore + (artistHit ? 2 : 0)
            if score > (best?.score ?? -1) { best = (candidate.ref, score) }
        }
        return best?.ref
    }

    /// "Blinding Lights (Remastered)", "晴天（深情版）" and "Song [Live]" all come down to the bare name
    static func bare(_ text: String) -> String {
        LyricTitles.bare(text)
    }

    // MARK: - reading lyrics

    /// TTML when it looks like it, otherwise LRC or plain lines
    static func readAny(_ text: String) -> [LyricLine] {
        text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") ? TTMLReader.lines(text) : lrc(text)
    }

    /// "[01:23.45]words" lines, with any number of stamps on a line. Word stamps like "<01:23.45>", voice marks and
    /// tags like [ar:] are dropped. Text with no stamps at all comes back as plain, untimed lines.
    static func lrc(_ text: String) -> [LyricLine] {
        var timed: [(time: Double, text: String)] = []
        var plain: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            var line = Substring(raw.trimmingCharacters(in: .whitespaces))
            var times: [Double] = []
            var isTag = false
            while line.hasPrefix("["), let close = line.firstIndex(of: "]") {
                let inside = String(line[line.index(after: line.startIndex)..<close])
                guard let seconds = clock(inside) else {
                    isTag = true
                    break
                }
                times.append(seconds)
                line = line[line.index(after: close)...]
            }
            if isTag { continue }
            let words = cleanWords(String(line))
            if times.isEmpty {
                plain.append(words)
            } else {
                for time in times { timed.append((time, words)) }
            }
        }
        if !timed.isEmpty {
            return timed.sorted { $0.time < $1.time }.enumerated().map { LyricLine(id: $0.offset, time: $0.element.time, text: $0.element.text) }
        }
        // no empty lines at the very start or end
        while plain.first?.isEmpty == true { plain.removeFirst() }
        while plain.last?.isEmpty == true { plain.removeLast() }
        return plain.enumerated().map { LyricLine(id: $0.offset, time: nil, text: $0.element) }
    }

    /// "01:23.45", "1:23" or "01:23:45" (the last part hundredths) in seconds
    static func clock(_ stamp: String) -> Double? {
        let parts = stamp.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 || parts.count == 3, let minutes = Double(parts[0]), let seconds = Double(parts[1]) else { return nil }
        if parts.count == 2 { return minutes * 60 + seconds }
        guard let fraction = Double("0." + parts[2]) else { return nil }
        return minutes * 60 + seconds + fraction
    }

    private static func cleanWords(_ text: String) -> String {
        let bare = text
            .replacingOccurrences(of: #"<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\{(?:bg|agent:[^}]*)\}"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^v\d{1,2}:\s*"#, with: "", options: .regularExpression)
        return collapse(bare)
    }

    static func collapse(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    static func renumber(_ lines: [LyricLine]) -> [LyricLine] {
        lines.enumerated().map { LyricLine(id: $0.offset, time: $0.element.time, text: $0.element.text) }
    }

    /// drops the credits Chinese services put around the words ("作词 : …", "lyrics by: …"): near the top
    /// everything up to the last credit, near the end the first credit and all after it
    static func withoutCredits(_ lines: [LyricLine]) -> [LyricLine] {
        func credit(_ line: LyricLine) -> Bool {
            guard line.text.range(of: #"^[^:：]{1,24}[:：].+$"#, options: .regularExpression) != nil else { return false }
            let label = line.text.split(whereSeparator: { $0 == ":" || $0 == "：" }).first.map(String.init) ?? ""
            return label.trimmingCharacters(in: .whitespaces).split(separator: " ").count <= 4
        }
        var body = lines
        if let last = lines.prefix(15).lastIndex(where: credit) { body = Array(lines.dropFirst(last + 1)) }
        let tailStart = max(0, body.count - 6)
        if let cut = body[tailStart...].firstIndex(where: credit) { body = Array(body[..<cut]) }
        return renumber(body)
    }

    // MARK: - asking

    static func getJSON(_ link: String, _ query: [String: String?] = [:], headers: [String: String] = [:]) async -> J? {
        guard let data = await get(link, query, headers: headers) else { return nil }
        let json = J(data: data)
        return json.exists ? json : nil
    }

    static func get(_ link: String, _ query: [String: String?] = [:], headers: [String: String] = [:]) async -> Data? {
        guard var parts = URLComponents(string: link) else { return nil }
        let items = query.compactMap { key, value in value.map { URLQueryItem(name: key, value: $0) } }
        if !items.isEmpty {
            parts.queryItems = (parts.queryItems ?? []) + items
            // a "+" left as it is reads as a space on the other end
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = parts.url else { return nil }
        var request = URLRequest(url: url)
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        return await send(request)
    }

    static func postJSON(_ link: String, body: [String: Any], headers: [String: String] = [:]) async -> J? {
        guard let url = URL(string: link), let payload = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = payload
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        guard let data = await send(request) else { return nil }
        let json = J(data: data)
        return json.exists ? json : nil
    }

    private static func send(_ request: URLRequest) async -> Data? {
        guard !Task.isCancelled,
              let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

/// Deezer's anonymous pass lasts about six minutes, so it's kept and reused until shortly before then
actor DeezerPass {
    static let shared = DeezerPass()
    private var token: String?
    private var expires = Date.distantPast

    func current() async -> String? {
        if let token, Date() < expires { return token }
        guard let json = await LyricSources.getJSON("https://auth.deezer.com/login/anonymous", ["jo": "p", "rto": "c"]),
              let jwt = json["jwt"].string, !jwt.isEmpty else { return nil }
        token = jwt
        expires = (DeezerPass.expiry(of: jwt) ?? Date().addingTimeInterval(300)).addingTimeInterval(-30)
        return jwt
    }

    func forget() {
        token = nil
    }

    /// when the pass stops working, from its "exp" field
    private static func expiry(of jwt: String) -> Date? {
        let parts = jwt.split(separator: ".")
        guard parts.count > 1 else { return nil }
        var base = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base.count % 4 != 0 { base += "=" }
        guard let data = Data(base64Encoded: base), let exp = J(data: data)["exp"].double else { return nil }
        return Date(timeIntervalSince1970: exp)
    }
}

/// Reads Apple-style TTML lyrics into lines. Backing vocals, translations and romanisations are left out.
final class TTMLReader: NSObject, XMLParserDelegate {
    private var found: [(time: Double?, text: String)] = []
    private var inLine = false
    private var lineTime: Double?
    private var text = ""
    /// for each open span inside a line: whether its words are left out
    private var spans: [Bool] = []

    static func lines(_ ttml: String) -> [LyricLine] {
        guard let data = ttml.data(using: .utf8) else { return [] }
        let reader = TTMLReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        _ = parser.parse()
        let timed = reader.found.contains { $0.time != nil }
        var last = 0.0
        return reader.found.enumerated().map { index, line in
            guard timed else { return LyricLine(id: index, time: nil, text: line.text) }
            last = line.time ?? last
            return LyricLine(id: index, time: last, text: line.text)
        }
    }

    /// "1:23.456", "01:02:03.4", "83.4s" or "83400ms" in seconds
    static func seconds(_ raw: String) -> Double? {
        let value = raw.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return nil }
        if value.hasSuffix("ms") { return Double(value.dropLast(2)).map { $0 / 1000 } }
        if value.hasSuffix("s") { return Double(value.dropLast()) }
        var total = 0.0
        for part in value.split(separator: ":") {
            guard let number = Double(part) else { return nil }
            total = total * 60 + number
        }
        return total
    }

    private var skipping: Bool { spans.contains(true) }

    private func local(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = local(elementName)
        if name == "p" {
            inLine = true
            text = ""
            spans = []
            lineTime = attributeDict["begin"].flatMap { TTMLReader.seconds($0) }
        } else if inLine, name == "span" {
            let role = attributeDict.first { local($0.key) == "role" }?.value ?? ""
            spans.append(["x-bg", "x-translation", "x-roman"].contains(role))
        } else if inLine, name == "br", !skipping {
            text += " "
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inLine, !skipping { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = local(elementName)
        if name == "span", inLine, !spans.isEmpty {
            spans.removeLast()
        } else if name == "p", inLine {
            inLine = false
            let line = LyricSources.collapse(text)
            if !line.isEmpty { found.append((lineTime, line)) }
        }
    }
}
