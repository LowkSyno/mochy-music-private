import Foundation
import Observation
import MediaPlayer
import UIKit
import UserNotifications

/// Bring a playlist over from another app by pasting its link: Spotify, Apple Music, YouTube Music, YouTube or Deezer.
/// Re:Play reads the song list from the service's public page (no login, no key), finds each song on YouTube Music
/// and makes a playlist of them on this phone. Only public (or unlisted) playlists can be read this way.
enum ImportSource: String, Codable, Sendable {
    case spotify, appleMusic, youtube, deezer

    var name: String {
        switch self {
        case .spotify: return "Spotify"
        case .appleMusic: return "Apple Music"
        case .youtube: return "YouTube Music"
        case .deezer: return "Deezer"
        }
    }
}

struct ImportTrack: Sendable, Hashable, Codable {
    var title: String
    var artists: [String]
    /// seconds, 0 when the service didn't say
    var seconds: Int
    /// already a YouTube Music song (YouTube links), so there's nothing to look for
    var song: Song? = nil
}

/// what a link turned out to hold, shown before anything gets brought over
struct ImportedList: Sendable, Codable {
    var source: ImportSource
    var name: String
    var by: String?
    var cover: URL?
    var tracks: [ImportTrack]
    /// a link to one song, which just plays instead of becoming a playlist
    var single: Bool
    /// a heads-up when the service only showed part of the list
    var note: String?
    /// an album rather than a playlist, for the Library's Imported page
    var isAlbum = false
}

enum LinkImportError: LocalizedError {
    case notALink, unknownService, notYet(String), cantOpen, privateOrGone(ImportSource), empty, mix, busy

    var errorDescription: String? {
        switch self {
        case .notALink: return "That doesn't look like a playlist, album or song link."
        case .unknownService: return "That link isn't from a service we can read yet."
        case .notYet(let service): return "\(service) links can't be read on iPhone yet. Spotify, Apple Music, YouTube Music, YouTube and Deezer work."
        case .cantOpen: return "Couldn't reach it. Check your internet and try again."
        case .privateOrGone(let source):
            switch source {
            case .spotify: return "Spotify wouldn't show that one. If it's a private playlist, make it public in Spotify (••• → Make public) and try again."
            case .appleMusic: return "Apple Music wouldn't show that one. Make sure the playlist is shared publicly and try again."
            case .youtube: return "Couldn't open that YouTube playlist. Is it public or unlisted?"
            case .deezer: return "That Deezer playlist is private or doesn't exist."
            }
        case .empty: return "That playlist looks empty."
        case .mix: return "That's a YouTube mix, it changes every time. Save it as a playlist first, then paste that."
        case .busy: return "Deezer is busy right now. Try again in a moment."
        }
    }
}

enum LinkReader {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    private static let browser = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// the most songs one import brings over
    static let most = 10_000

    private static let spotifyPattern = #"(?:open\.spotify\.com/(?:intl-[a-zA-Z-]+/)?(?:embed/)?(?:user/[^/?#]+/)?|spotify:(?:user:[^:]+:)?)(playlist|album|track)[/:]([A-Za-z0-9]{22})"#
    private static let applePattern = #"(?:music|geo\.music|beta\.music|classical\.music|itunes)\.apple\.com/(?:([a-zA-Z]{2})/)?(playlist|album|song)/(?:[^/?#]+/)?(pl\.[A-Za-z0-9._-]+|\d+)"#
    private static let deezerPattern = #"deezer\.com/(?:[a-zA-Z]{2}(?:-[a-zA-Z]{2})?/)?(playlist|album|track)/(\d+)"#
    private static let shortHosts = ["spotify.link", "spotify.app.link", "spoti.fi", "apple.co", "deezer.page.link", "link.deezer.com", "dzr.page.link"]

    /// which service a pasted link is from, or nil when it's none Re:Play can read
    static func detect(_ text: String) -> ImportSource? {
        let t = text.lowercased()
        if t.contains("spotify") || t.contains("spoti.fi") { return .spotify }
        if t.contains("music.apple.com") || t.contains("itunes.apple.com") || t.contains("apple.co/") { return .appleMusic }
        if t.contains("deezer") || t.contains("dzr.page.link") { return .deezer }
        if t.contains("youtube.com") || t.contains("youtu.be") { return .youtube }
        return nil
    }

    /// services Android can read but iPhone can't yet, so the message can say which
    private static func notYet(_ text: String) -> String? {
        let t = text.lowercased()
        if t.contains("tidal.com") { return "Tidal" }
        if t.contains("soundcloud.com") { return "SoundCloud" }
        return nil
    }

    /// reads what's behind a pasted link: its name, cover and songs
    static func read(_ pasted: String) async throws -> ImportedList {
        let text = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var link = firstLink(in: text) else {
            if let other = notYet(text) { throw LinkImportError.notYet(other) }
            throw LinkImportError.notALink
        }
        if shortHosts.contains(where: { link.lowercased().contains($0) }) {
            link = await unshorten(link)
        }
        guard let source = detect(link) else {
            if let other = notYet(link) { throw LinkImportError.notYet(other) }
            throw LinkImportError.unknownService
        }
        var list: ImportedList
        switch source {
        case .spotify: list = try await spotify(link)
        case .appleMusic: list = try await appleMusic(link)
        case .youtube: list = try await youtube(link)
        case .deezer: list = try await deezer(link)
        }
        guard !list.tracks.isEmpty else { throw LinkImportError.empty }
        if list.tracks.count > most {
            list.note = "That's \(list.tracks.count) songs, so the first \(most) come over."
            list.tracks = Array(list.tracks.prefix(most))
        }
        return list
    }

    /// share sheets paste "check out this playlist! https://…", so take just the link
    private static func firstLink(in text: String) -> String? {
        if text.lowercased().hasPrefix("spotify:") {
            return text.components(separatedBy: .whitespacesAndNewlines).first
        }
        if let found = groups(#"https?://\S+"#, in: text)?.first {
            return found.trimmingCharacters(in: CharacterSet(charactersIn: ".,)\"'>]"))
        }
        // pasted without the https:// in front
        let bare = text.components(separatedBy: .whitespacesAndNewlines).first { detect($0) != nil && $0.contains(".") }
        return bare.map { "https://" + $0 }
    }

    /// short links bounce to the real page, or name it somewhere in the page they land on
    private static func unshorten(_ link: String) async -> String {
        guard let url = URL(string: link), let fetched = try? await get(url) else { return link }
        let (data, response) = fetched
        let final = response.url?.absoluteString ?? link
        for pattern in [spotifyPattern, applePattern, deezerPattern] where groups(pattern, in: final) != nil {
            return final
        }
        let page = String(data: data, encoding: .utf8) ?? ""
        if let g = groups(spotifyPattern, in: page) {
            return "https://open.spotify.com/\(g[1].lowercased())/\(g[2])"
        }
        if let g = groups(applePattern, in: page) {
            return "https://music.apple.com/\(g[1].isEmpty ? "us" : g[1].lowercased())/\(g[2].lowercased())/\(g[3])"
        }
        if let g = groups(deezerPattern, in: page) {
            return "https://www.deezer.com/\(g[1].lowercased())/\(g[2])"
        }
        return final
    }

    // MARK: - Spotify (its web API with a guest pass for the whole list, else its public embed page)

    private static func spotify(_ link: String) async throws -> ImportedList {
        guard let g = groups(spotifyPattern, in: link) else { throw LinkImportError.notALink }
        let kind = g[1].lowercased(), id = g[2]
        // the embed page only ever lists the first 100 songs, so the whole list comes from Spotify's web API with the
        // guest pass its web player uses before anyone signs in, the way Android's Spotify module does it
        // Spotify locked the old guest-pass address in 2025, so the pass now comes from a hidden copy of its web player:
        // signed in when you've linked Spotify in Settings, else the same guest pass the web player starts with
        // Spotify's own web player, the way Android reads it: the whole list, signed in or not
        if kind == "playlist", let list = await SpotifyPages.playlist(id: id) {
            return list
        }
        if let token = await SpotifyLink.shared.accessToken(),
           let list = await spotifyAPI(kind: kind, id: id, token: token), !list.tracks.isEmpty {
            return list
        }
        if let pass = await SpotifyTokenCatcher().run(cookie: nil),
           let list = await spotifyAPI(kind: kind, id: id, token: pass.token), !list.tracks.isEmpty {
            return list
        }
        if let token = await spotifyGuestPass(),
           let list = await spotifyAPI(kind: kind, id: id, token: token), !list.tracks.isEmpty {
            return list
        }
        await AppLog.note("spotify import: no pass worked, using the 100-song embed page")
        return try await spotifyEmbed(kind: kind, id: id)
    }

    private static let desktop = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/136.0.0.0 Safari/537.36"
    private static let spotifyAPIBase = "https://api.spotify.com/v1"

    /// the short-lived guest pass Spotify's web player starts with; fetched fresh each time, never stored or logged
    private static func spotifyGuestPass() async -> String? {
        guard let url = URL(string: "https://open.spotify.com/get_access_token?reason=transport&productType=web-player") else { return nil }
        var request = URLRequest(url: url)
        request.setValue(desktop, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let fetched = try? await session.data(for: request),
              (fetched.1 as? HTTPURLResponse)?.statusCode == 200,
              let token = J(data: fetched.0)["accessToken"].string, token.count >= 20 else { return nil }
        return token
    }

    private static func spotifyJSON(_ address: String, token: String) async -> (code: Int, json: J) {
        guard let url = URL(string: address) else { return (0, J(nil)) }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        // "slow down" is waited out a few times, so a long list isn't cut short by it
        for attempt in 1...4 {
            guard let fetched = try? await session.data(for: request) else { return (0, J(nil)) }
            let answer = fetched.1 as? HTTPURLResponse
            let code = answer?.statusCode ?? 0
            let told = answer?.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? pow(2, Double(attempt))
            // a long ban isn't worth sitting through
            guard code == 429 || code == 502 || code == 503, attempt < 4, told <= 20, !Task.isCancelled else {
                return (code, J(data: fetched.0))
            }
            try? await Task.sleep(for: .seconds(max(1, told)))
        }
        return (0, J(nil))
    }

    /// a playlist, album or song through Spotify's web API, 100 songs a page; nil when Spotify says no
    private static func spotifyAPI(kind: String, id: String, token: String) async -> ImportedList? {
        switch kind {
        case "playlist":
            var meta = J(nil)
            var market = "US"
            for candidate in spotifyMarkets {
                let answer = await spotifyJSON("\(spotifyAPIBase)/playlists/\(id)?market=\(candidate)&fields=name,owner(display_name,id),images", token: token)
                if answer.code == 200 {
                    meta = answer.json
                    market = candidate
                    break
                }
                if answer.code == 401 { return nil }
            }
            guard let name = meta["name"].string else { return nil }
            var tracks: [ImportTrack] = []
            var next: String? = "\(spotifyAPIBase)/playlists/\(id)/tracks?limit=100&market=\(market)"
            var triedItems = false
            var pages = 0
            var cut = false
            while let page = next, pages < 110, tracks.count < most {
                pages += 1
                let answer = await spotifyJSON(page, token: token)
                // newer playlists can live under /items instead
                if answer.code == 403 || answer.code == 404, !triedItems {
                    triedItems = true
                    next = "\(spotifyAPIBase)/playlists/\(id)/items?limit=100&market=\(market)"
                    continue
                }
                guard answer.code == 200 else {
                    cut = true
                    break
                }
                triedItems = true
                for entry in answer.json["items"].array {
                    let row = entry["track"].exists ? entry["track"] : entry["item"]
                    if let track = spotifyTrack(row) { tracks.append(track) }
                }
                next = answer.json["next"].string.flatMap { $0.hasPrefix(spotifyAPIBase) ? $0 : nil }
            }
            guard !tracks.isEmpty else { return nil }
            let owner = meta["owner"]["display_name"].string ?? meta["owner"]["id"].string
            return ImportedList(source: .spotify, name: name, by: owner, cover: largestImage(meta["images"]),
                                tracks: tracks, single: false,
                                note: cut ? "Spotify stopped answering early, so some songs may be missing. Try again in a few minutes." : nil)
        case "album":
            for market in spotifyMarkets {
                let answer = await spotifyJSON("\(spotifyAPIBase)/albums/\(id)?market=\(market)", token: token)
                if answer.code == 401 { return nil }
                guard answer.code == 200, let name = answer.json["name"].string else { continue }
                var tracks = answer.json["tracks"]["items"].array.compactMap { spotifyTrack($0) }
                var next = answer.json["tracks"]["next"].string
                var pages = 0
                while let page = next, page.hasPrefix(spotifyAPIBase), pages < 20 {
                    pages += 1
                    let more = await spotifyJSON(page, token: token)
                    guard more.code == 200 else { break }
                    tracks += more.json["items"].array.compactMap { spotifyTrack($0) }
                    next = more.json["next"].string
                }
                guard !tracks.isEmpty else { return nil }
                return ImportedList(source: .spotify, name: name, by: answer.json["artists"][0]["name"].string,
                                    cover: largestImage(answer.json["images"]), tracks: tracks, single: false, note: nil,
                                    isAlbum: true)
            }
            return nil
        case "track":
            for market in spotifyMarkets {
                let answer = await spotifyJSON("\(spotifyAPIBase)/tracks/\(id)?market=\(market)", token: token)
                if answer.code == 401 { return nil }
                guard answer.code == 200, let track = spotifyTrack(answer.json) else { continue }
                return ImportedList(source: .spotify, name: track.title, by: track.artists.first,
                                    cover: largestImage(answer.json["album"]["images"]), tracks: [track], single: true, note: nil)
            }
            return nil
        default:
            return nil
        }
    }

    /// the phone's own country first, then the big stores, so songs locked to a region still turn up
    private static var spotifyMarkets: [String] {
        var out: [String] = []
        if let region = Locale.current.region?.identifier, region.count == 2 { out.append(region.uppercased()) }
        for market in ["US", "GB", "JP"] where !out.contains(market) { out.append(market) }
        return out
    }

    private static func spotifyTrack(_ row: J) -> ImportTrack? {
        guard row["type"].string != "episode", let title = row["name"].string, !title.isEmpty else { return nil }
        return ImportTrack(title: title, artists: row["artists"].array.compactMap { $0["name"].string },
                           seconds: (row["duration_ms"].int ?? 0) / 1000)
    }

    private static func largestImage(_ images: J) -> URL? {
        let best = images.array.max(by: { ($0["width"].int ?? 0) < ($1["width"].int ?? 0) }) ?? images[0]
        return best["url"].string.flatMap { URL(string: $0) }
    }

    /// the public embed page: no pass needed, but Spotify only puts the first 100 songs on it
    private static func spotifyEmbed(kind: String, id: String) async throws -> ImportedList {
        guard let url = URL(string: "https://open.spotify.com/embed/\(kind)/\(id)") else { throw LinkImportError.notALink }
        let (data, response) = try await get(url)
        guard response.statusCode == 200, let page = String(data: data, encoding: .utf8) else {
            throw LinkImportError.privateOrGone(.spotify)
        }
        guard let blob = script(id: "__NEXT_DATA__", in: page) else {
            await AppLog.note("spotify embed page had no data block")
            throw LinkImportError.privateOrGone(.spotify)
        }
        let entity = J(data: Data(blob.utf8)).first("entity")
        guard entity.exists else { throw LinkImportError.privateOrGone(.spotify) }
        let name = entity["name"].string ?? entity["title"].string ?? "From Spotify"

        var tracks: [ImportTrack] = entity["trackList"].array.compactMap { row in
            guard let title = row["title"].string ?? row["name"].string, !title.isEmpty else { return nil }
            return ImportTrack(title: title, artists: spotifyArtists(of: row), seconds: (row["duration"].int ?? 0) / 1000)
        }
        // a single song's page has the song itself as the entity
        if tracks.isEmpty, kind == "track" {
            tracks = [ImportTrack(title: name, artists: spotifyArtists(of: entity), seconds: (entity["duration"].int ?? 0) / 1000)]
        }
        let cover = entity["coverArt"]["sources"].array
            .max { ($0["width"].int ?? 0) < ($1["width"].int ?? 0) }?["url"].string
        let by = entity["subtitle"].string?.replacingOccurrences(of: "\u{00a0}", with: " ")
        let note = kind == "playlist" && tracks.count >= 100
            ? "Spotify only shows the first 100 songs of a shared link right now, so a longer playlist comes over cut short."
            : nil
        return ImportedList(source: .spotify, name: name, by: by, cover: cover.flatMap { URL(string: $0) },
                            tracks: tracks, single: kind == "track", note: note, isAlbum: kind == "album")
    }

    /// "Artist, Other Artist" from a row's subtitle, or its artists list
    private static func spotifyArtists(of row: J) -> [String] {
        let listed = row["artists"].array.compactMap { $0["name"].string }
        if !listed.isEmpty { return listed }
        let subtitle = (row["subtitle"].string ?? "").replacingOccurrences(of: "\u{00a0}", with: " ")
        return subtitle.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    // MARK: - Apple Music (the data block in its public web page)

    private static func appleMusic(_ link: String) async throws -> ImportedList {
        guard let g = groups(applePattern, in: link) else { throw LinkImportError.notALink }
        let storefront = g[1].count == 2 ? g[1].lowercased() : nil
        var kind = g[2].lowercased(), id = g[3]
        // a song shared from an album is the album's link with ?i=SONG on the end
        if kind == "album", let song = groups(#"[?&]i=(\d+)"#, in: link)?[1] {
            kind = "song"
            id = song
        }
        // the pasted page first, then the same thing in the US and UK stores, for links from other countries
        var pages: [String] = []
        if kind == g[2].lowercased(), link.lowercased().hasPrefix("https://"), link.lowercased().contains("music.apple.com") {
            pages.append(link.components(separatedBy: "#")[0])
        }
        for front in [storefront ?? "us", "us", "gb"] {
            let page = "https://music.apple.com/\(front)/\(kind)/\(id)"
            if !pages.contains(page) { pages.append(page) }
        }
        var problem = LinkImportError.privateOrGone(.appleMusic)
        for page in pages {
            guard let url = URL(string: page) else { continue }
            do {
                let (data, response) = try await get(url)
                guard response.statusCode == 200, let html = String(data: data, encoding: .utf8) else { continue }
                if let list = appleList(html, kind: kind) { return list }
            } catch let error as LinkImportError {
                problem = error
            }
        }
        throw problem
    }

    private static func appleList(_ html: String, kind: String) -> ImportedList? {
        guard let blob = script(id: "serialized-server-data", in: html) else { return nil }
        let root = J(data: Data(blob.utf8))
        var data = root["data"][0]["data"]
        if !data.exists { data = root[0]["data"] }
        let sections = data["sections"].array
        guard !sections.isEmpty else { return nil }

        let headerKinds: Set<String> = ["containerDetailHeaderLockup", "songDetailHeaderLockup"]
        let trackKinds: Set<String> = ["trackLockup", "songLockup", "musicTrackLockup"]
        let header = sections.first { headerKinds.contains($0["itemKind"].string ?? "") }?["items"][0] ?? J(nil)
        let name = header["title"].string ?? "From Apple Music"
        let owner = header["subtitleLinks"][0]["title"].string

        var tracks: [ImportTrack] = []
        for section in sections where trackKinds.contains(section["itemKind"].string ?? "") {
            for item in section["items"].array {
                guard let title = item["title"].string, !title.isEmpty else { continue }
                var artists = item["subtitleLinks"].array.compactMap { $0["title"].string }
                if let named = item["artistName"].string, !named.isEmpty { artists = [named] }
                if artists.isEmpty, kind == "album", let owner { artists = [owner] }
                tracks.append(ImportTrack(title: title, artists: artists, seconds: (item["duration"].int ?? 0) / 1000))
            }
        }
        // a song's own page only has the song in its header
        if tracks.isEmpty, kind == "song", header["title"].string != nil {
            tracks = [ImportTrack(title: name, artists: owner.map { [$0] } ?? [], seconds: 0)]
        }
        guard !tracks.isEmpty else { return nil }

        let cover = header["artwork"]["dictionary"]["url"].string?
            .replacingOccurrences(of: "{w}", with: "600")
            .replacingOccurrences(of: "{h}", with: "600")
            .replacingOccurrences(of: "{c}", with: "bb")
            .replacingOccurrences(of: "{f}", with: "jpg")
        var note: String?
        if let total = header["trackCount"].int, total > tracks.count {
            note = "Apple Music's page only listed \(tracks.count) of its \(total) songs."
        }
        return ImportedList(source: .appleMusic, name: name, by: owner, cover: cover.flatMap { URL(string: $0) },
                            tracks: tracks, single: kind == "song", note: note, isAlbum: kind == "album")
    }

    // MARK: - YouTube and YouTube Music (already YouTube songs, nothing to look for)

    private static func youtube(_ link: String) async throws -> ImportedList {
        let browse = groups(#"music\.youtube\.com/(?:browse|playlist)/((?:VL|MPREb_)?[A-Za-z0-9_-]+)"#, in: link)?[1]
        let list = groups(#"[?&]list=([A-Za-z0-9_-]+)"#, in: link)?[1]
        let video = groups(#"(?:youtu\.be/|[?&]v=|/shorts/|/live/)([A-Za-z0-9_-]{11})"#, in: link)?[1]

        if let browse, browse.hasPrefix("MPREb_") {
            let album: AlbumPage
            do {
                album = try await YouTube.shared.albumPage(MusicList(id: browse, title: "", subtitle: "", artwork: nil))
            } catch {
                throw LinkImportError.privateOrGone(.youtube)
            }
            return ImportedList(source: .youtube, name: album.title.isEmpty ? "From YouTube Music" : album.title,
                                by: album.artists.first?.name, cover: album.cover.flatMap { URL(string: $0) },
                                tracks: album.songs.map { track($0) }, single: false, note: nil, isAlbum: true)
        }
        if let id = list ?? browse.map({ $0.hasPrefix("VL") ? String($0.dropFirst(2)) : $0 }) {
            // RDCLAK5uy_… are YouTube Music's own playlists; other RD… lists are mixes made on the fly
            if id.hasPrefix("RD"), !id.hasPrefix("RDCLAK") { throw LinkImportError.mix }
            let found: (name: String, by: String?, cover: String?, songs: [Song], more: Bool)
            do {
                found = try await YouTube.shared.publicPlaylist(id)
            } catch {
                throw LinkImportError.privateOrGone(.youtube)
            }
            guard !found.songs.isEmpty else { throw LinkImportError.privateOrGone(.youtube) }
            return ImportedList(source: .youtube, name: found.name.isEmpty ? "From YouTube" : found.name,
                                by: found.by, cover: found.cover.flatMap { URL(string: $0) },
                                tracks: found.songs.map { track($0) }, single: false,
                                note: found.more ? "YouTube only showed the first \(found.songs.count) songs of this playlist." : nil)
        }
        if let video {
            guard let song = try? await YouTube.shared.song(video) else { throw LinkImportError.privateOrGone(.youtube) }
            return ImportedList(source: .youtube, name: song.title, by: song.artist.isEmpty ? nil : song.artist,
                                cover: song.artworkLarge, tracks: [track(song)], single: true, note: nil)
        }
        throw LinkImportError.notALink
    }

    private static func track(_ song: Song) -> ImportTrack {
        ImportTrack(title: song.title, artists: song.artist.isEmpty ? [] : [song.artist], seconds: song.duration, song: song)
    }

    // MARK: - Deezer (its public API)

    private static func deezer(_ link: String) async throws -> ImportedList {
        guard let g = groups(deezerPattern, in: link) else { throw LinkImportError.notALink }
        let kind = g[1].lowercased(), id = g[2]

        if kind == "track" {
            let info = try await deezerJSON("https://api.deezer.com/track/\(id)")
            guard let title = info["title"].string, !title.isEmpty else { throw LinkImportError.privateOrGone(.deezer) }
            let artist = info["artist"]["name"].string
            return ImportedList(source: .deezer, name: title, by: artist,
                                cover: info["album"]["cover_xl"].string.flatMap { URL(string: $0) },
                                tracks: [ImportTrack(title: title, artists: artist.map { [$0] } ?? [], seconds: info["duration"].int ?? 0)],
                                single: true, note: nil)
        }

        let info = try await deezerJSON("https://api.deezer.com/\(kind)/\(id)")
        let name = info["title"].string ?? "From Deezer"
        let by = kind == "album" ? info["artist"]["name"].string : info["creator"]["name"].string
        let cover = info["picture_xl"].string ?? info["cover_xl"].string
        var tracks: [ImportTrack] = []
        var next: String? = "https://api.deezer.com/\(kind)/\(id)/tracks?limit=100"
        var pages = 0
        while let page = next, pages < 110, tracks.count < most {
            let json = try await deezerJSON(page)
            for row in json["data"].array {
                guard let title = row["title"].string, !title.isEmpty else { continue }
                let artist = row["artist"]["name"].string
                tracks.append(ImportTrack(title: title, artists: artist.map { [$0] } ?? [], seconds: row["duration"].int ?? 0))
            }
            next = json["next"].string.flatMap { $0.hasPrefix("https://api.deezer.com/") ? $0 : nil }
            pages += 1
        }
        return ImportedList(source: .deezer, name: name, by: by, cover: cover.flatMap { URL(string: $0) },
                            tracks: tracks, single: false, note: nil, isAlbum: kind == "album")
    }

    /// Deezer answers "slow down" (code 4) inside a normal reply, so that gets a few patient retries
    private static func deezerJSON(_ address: String) async throws -> J {
        guard let url = URL(string: address) else { throw LinkImportError.notALink }
        for attempt in 0..<4 {
            let (data, response) = try await get(url)
            guard response.statusCode == 200 else { throw LinkImportError.privateOrGone(.deezer) }
            let json = J(data: data)
            let problem = json["error"]
            guard problem.exists else { return json }
            if problem["code"].int == 4, attempt < 3 {
                try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 1_500_000_000)
                continue
            }
            throw LinkImportError.privateOrGone(.deezer)
        }
        throw LinkImportError.busy
    }

    // MARK: - helpers

    private static func get(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.setValue(browser, forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        let fetched: (Data, URLResponse)
        do {
            fetched = try await session.data(for: request)
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw LinkImportError.cantOpen
        }
        guard let http = fetched.1 as? HTTPURLResponse else { throw LinkImportError.cantOpen }
        return (fetched.0, http)
    }

    /// the whole match and each bracketed part ("" for a part that didn't take part), or nil for no match
    private static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }

    /// the JSON inside a page's <script id="…"> tag
    private static func script(id: String, in page: String) -> String? {
        guard let marker = page.range(of: "id=\"\(id)\""),
              let open = page.range(of: ">", range: marker.upperBound..<page.endIndex),
              let close = page.range(of: "</script>", range: open.upperBound..<page.endIndex) else { return nil }
        return String(page[open.upperBound..<close.lowerBound])
    }

    // MARK: - finding each song on YouTube Music

    /// the best YouTube Music song for one from another service, or nil when nothing is close enough
    static func match(_ track: ImportTrack, pace: ImportPace) async throws -> Song? {
        try await TrackMatch.best(for: track, pace: pace)
    }
}

/// One import from start to finish, for the sheet to show: read the link, show what's in it, then bring it over.
@MainActor
@Observable
final class PlaylistImport {
    enum Stage: Equatable {
        case idle
        case reading
        /// read, waiting for "Import N songs"
        case ready
        case matching(done: Int, of: Int)
        case finished(playlistId: String?, found: Int, of: Int)
        case failed(String)
    }

    /// one import at a time, and it goes on when its page is closed
    static let shared = PlaylistImport()
    @ObservationIgnored var pageOpen = false

    private(set) var stage: Stage = .idle
    private(set) var list: ImportedList?
    /// the songs nothing close enough was found for, to show at the end
    private(set) var missing: [ImportTrack] = []
    private var job: Task<Void, Never>?

    /// several of your account's lists coming over one after another
    struct Batch: Equatable {
        var index: Int
        var of: Int
        var name: String
        /// the ones that made it, and the names of the ones that didn't
        var made = 0
        var failed: [String] = []
    }
    private(set) var batch: Batch?

    var busy: Bool {
        switch stage {
        case .reading, .matching: return true
        default: return false
        }
    }

    func read(_ pasted: String) {
        load { try await LinkReader.read(pasted) }
    }

    /// reads a list some other way (a signed-in account's playlist), then waits for "Import N songs" like a link does
    func load(_ reader: @escaping () async throws -> ImportedList) {
        job?.cancel()
        PendingImport.clear()
        batch = nil
        list = nil
        missing = []
        stage = .reading
        ImportStayUp.shared.begin()
        job = Task { [weak self] in
            defer { if !Task.isCancelled { ImportStayUp.shared.end() } }
            do {
                let found = try await reader()
                guard let self, !Task.isCancelled else { return }
                self.list = found
                self.stage = .ready
                // counts only, never names or links
                AppLog.note("link import: read \(found.tracks.count) songs from \(found.source.rawValue)")
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.stage = .failed(error.localizedDescription)
            }
        }
    }

    func bringOver() {
        guard let list, stage == .ready else { return }
        job?.cancel()
        missing = []
        if !list.single, !carryingOn { PendingImport(list: list).save() }
        ImportStayUp.shared.begin()
        job = Task { [weak self] in
            // a newer import may have started since this one was stopped
            defer { if !Task.isCancelled { ImportStayUp.shared.end() } }
            guard let self else { return }
            let songs: [Song?]
            var playlistId: String?
            do {
                if list.single {
                    songs = try await self.findAll(list.tracks)
                } else {
                    (songs, playlistId) = try await self.fill(from: list)
                }
            } catch {
                // only being stopped ends a search early
                return
            }
            guard !Task.isCancelled else { return }
            PendingImport.clear()
            let found = songs.compactMap { $0 }
            self.missing = zip(list.tracks, songs).filter { $0.1 == nil }.map { $0.0 }
            if list.single {
                // a single song just plays
                if let song = found.first { Player.shared.play(song) }
                self.stage = .finished(playlistId: nil, found: found.isEmpty ? 0 : 1, of: 1)
                return
            }
            self.stage = .finished(playlistId: playlistId, found: found.count, of: list.tracks.count)
            self.tellOutside("Import finished", detail: "\(found.count) of \(list.tracks.count) songs in \(list.name)")
            AppLog.note("link import: \(found.count) of \(list.tracks.count) found")
        }
    }

    /// brings several lists over in one go, each becoming its own playlist; one that can't be read doesn't stop the rest
    func bringOver(all lists: [AccountList], from: AccountSource) {
        guard !busy, !lists.isEmpty else { return }
        // the ones still to come, kept in case iOS closes the app
        var waiting = PendingImport.running ?? PendingImport()
        waiting.lists = lists
        waiting.from = from
        waiting.save()
        let kept = waiting
        job?.cancel()
        list = nil
        missing = []
        batch = Batch(index: 0, of: lists.count, name: lists[0].name)
        stage = .reading
        ImportStayUp.shared.begin()
        job = Task { [weak self] in
            defer { if !Task.isCancelled { ImportStayUp.shared.end() } }
            var found = 0, total = 0
            var waiting = kept
            for (index, one) in lists.enumerated() {
                guard let self, !Task.isCancelled else { return }
                self.batch?.index = index
                self.batch?.name = one.name
                self.list = nil
                self.stage = .reading
                waiting.lists = Array(lists[index...])
                waiting.save()
                guard let read = await Self.patiently({ try await from.read(one) }) else {
                    if Task.isCancelled { return }
                    self.batch?.failed.append(one.name)
                    continue
                }
                if Task.isCancelled { return }
                self.list = read
                let songs: [Song?]
                let playlistId: String?
                do {
                    (songs, playlistId) = try await self.fill(from: read)
                } catch {
                    return
                }
                if Task.isCancelled { return }
                let matched = songs.compactMap { $0 }
                self.missing += zip(read.tracks, songs).filter { $0.1 == nil }.map { $0.0 }
                found += matched.count
                total += read.tracks.count
                if playlistId == nil {
                    self.batch?.failed.append(one.name)
                } else {
                    self.batch?.made += 1
                }
            }
            guard let self, !Task.isCancelled else { return }
            PendingImport.clear()
            self.list = nil
            self.stage = .finished(playlistId: nil, found: found, of: total)
            self.tellOutside("Import finished", detail: "\(self.batch?.made ?? 0) of \(lists.count) playlists came over")
            AppLog.note("import: \(self.batch?.made ?? 0) of \(lists.count) lists, \(found) of \(total) songs")
        }
    }

    /// true while an import from before is being started again
    @ObservationIgnored private var carryingOn = false

    /// One of several lists: a service that's slow or a moment without internet doesn't cost the whole playlist, so it's
    /// asked again a few times. nil when it really can't be read
    private static func patiently(_ read: () async throws -> ImportedList) async -> ImportedList? {
        for wait in [0, 5, 20, 60] {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            while NetworkNow.offline, !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
            if Task.isCancelled { return nil }
            do {
                return try await read()
            } catch LinkImportError.privateOrGone, LinkImportError.empty, AccountImportError.denied {
                return nil
            } catch {
                AppLog.note("import: a list didn't open, trying again")
            }
        }
        return nil
    }

    /// The app opened, or came back: an import iOS closed halfway goes on by itself.
    func carryOn() {
        guard !busy, !pageOpen else { return }
        switch stage {
        case .idle, .failed: break
        default: return
        }
        guard let saved = PendingImport.next() else { return }
        if let from = saved.from, !saved.lists.isEmpty {
            PendingImport.running = saved
            bringOver(all: saved.lists, from: from)
            PendingImport.running = nil
        } else if let list = saved.list {
            self.list = list
            stage = .ready
            carryingOn = true
            bringOver()
            carryingOn = false
        } else {
            PendingImport.clear()
            return
        }
        Toaster.shared.show("Your import carries on", detail: "It picks up where it was", icon: "square.and.arrow.down")
        AppLog.note("import: carried on, try \(saved.tries)")
    }

    /// stops whatever is running; stopping the search goes back to the read playlist
    func cancel() {
        let wasMatching: Bool
        if case .matching = stage { wasMatching = true } else { wasMatching = false }
        job?.cancel()
        job = nil
        PendingImport.clear()
        ImportStayUp.shared.end()
        ImportRest.shared.clear()
        if wasMatching, list != nil, batch == nil {
            stage = .ready
        } else {
            reset()
        }
    }

    func reset() {
        job?.cancel()
        job = nil
        PendingImport.clear()
        ImportStayUp.shared.end()
        ImportRest.shared.clear()
        batch = nil
        list = nil
        missing = []
        stage = .idle
    }

    /// The playlist shows up after its first few songs and fills as more are found, in the list's order, so there's
    /// something to listen to while the rest comes. One that was stopped halfway carries on in the same playlist.
    private func fill(from list: ImportedList) async throws -> (songs: [Song?], playlistId: String?) {
        // the last track tells two lists with the same name apart; the first ones change with every new like
        let key = [list.source.rawValue, list.name, list.tracks.last?.title ?? "", list.tracks.last?.artists.first ?? ""].joined(separator: "|")
        var halfway = UserDefaults.standard.dictionary(forKey: Self.halfwayKey) as? [String: String] ?? [:]
        var playlistId = halfway[key].flatMap { Library.shared.playlist($0)?.id }
        func bringIn(_ songs: [Song]) {
            guard !songs.isEmpty else { return }
            if let id = playlistId {
                // thrown away while it was filling: they don't want it, so the import stops too
                guard Library.shared.playlist(id) != nil else { return reset() }
                Library.shared.fillImport(id, with: songs)
                return
            }
            let made = Library.shared.createPlaylist(list.name, with: songs)
            // remembered for the Library's Imported page
            Library.shared.markImported(made.id, from: list.source, album: list.isAlbum)
            playlistId = made.id
            halfway[key] = made.id
            UserDefaults.standard.set(halfway, forKey: Self.halfwayKey)
        }
        let songs = try await findAll(list.tracks, onNext: bringIn)
        try Task.checkCancellation()
        Library.shared.importFilled()
        halfway[key] = nil
        UserDefaults.standard.set(halfway, forKey: Self.halfwayKey)
        return (songs, playlistId)
    }

    private static let halfwayKey = "rp.import.halfway"

    /// a word at the top of the app when the import page is closed, and a notification when the app is (if those are allowed)
    private func tellOutside(_ title: String, detail: String) {
        if !pageOpen { Toaster.shared.show(title, detail: detail, icon: "square.and.arrow.down") }
        guard UIApplication.shared.applicationState == .background else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = detail
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "import", content: content, trigger: nil))
    }

    /// as many at a time as ImportPace allows. `onNext` gets the songs found so far in the list's order, a few at a time
    private func findAll(_ tracks: [ImportTrack], onNext: (([Song]) -> Void)? = nil) async throws -> [Song?] {
        let pace = ImportPace()
        ImportRest.shared.clear()
        defer { if !Task.isCancelled { ImportRest.shared.clear() } }
        var further = false
        var results = [Song?](repeating: nil, count: tracks.count)
        var done = 0
        var came = [Bool](repeating: false, count: tracks.count)
        var handed = 0
        stage = .matching(done: 0, of: tracks.count)
        try await withThrowingTaskGroup(of: (Int, Song?).self) { group in
            var next = 0
            while next < min(ImportPace.mostAtOnce, tracks.count) {
                let index = next, track = tracks[index]
                group.addTask { (index, try await LinkReader.match(track, pace: pace)) }
                next += 1
            }
            for try await (index, song) in group {
                try Task.checkCancellation()
                results[index] = song
                came[index] = true
                done += 1
                ImportStayUp.shared.moved()
                // new songs this time, not only the ones from before
                if !further, await pace.worked >= 20 {
                    further = true
                    PendingImport.gotFurther()
                }
                if let onNext {
                    // everything before the first one still being looked for
                    var ready = handed
                    while ready < tracks.count, came[ready] { ready += 1 }
                    if ready - handed >= (handed == 0 ? 10 : 25) || ready == tracks.count {
                        onNext(results[handed..<ready].compactMap { $0 })
                        handed = ready
                        try Task.checkCancellation()
                    }
                }
                stage = .matching(done: done, of: tracks.count)
                if next < tracks.count {
                    let more = next, track = tracks[more]
                    group.addTask { (more, try await LinkReader.match(track, pace: pace)) }
                    next += 1
                }
            }
        }
        return results
    }
}

// MARK: - from a signed-in account (Select provider)

/// One list in a signed-in account: its liked songs or one of its playlists.
struct AccountList: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let detail: String
    let cover: URL?
    var liked = false
}

enum AccountImportError: LocalizedError {
    case signedOut(String), denied, nothing, noAppleLibrary, slow(String)
    var errorDescription: String? {
        switch self {
        case .signedOut(let service): return "\(service) signed you out. Sign in again from Select provider."
        case .denied: return "Re:Play isn't allowed to see your Apple Music library. Turn it on in Settings → Apps → Re:Play → Media & Apple Music."
        case .nothing: return "Couldn't read that one. Try again in a moment."
        case .noAppleLibrary: return "Apple Music wouldn't open your library. It needs a running subscription with Sync Library switched on."
        case .slow(let service): return "\(service) isn't answering right now. Try again in a few minutes."
        }
    }
}

extension LinkReader {
    // MARK: Spotify (the signed-in pass from Settings → Integrations)

    static func spotifyLists() async throws -> [AccountList] {
        guard await SpotifyLink.shared.signedIn else { throw AccountImportError.signedOut("Spotify") }
        // your library through Spotify's own web player; its public API stopped listing it
        if let shelf = await SpotifyPages.library() {
            return [AccountList(id: "liked", name: "Liked Songs", detail: shelf.liked.map { "\($0) songs" } ?? "Your likes", cover: nil, liked: true)]
                + shelf.lists.map { list in
                    let detail = [list.count.map { "\($0) songs" }, list.owner].compactMap { $0 }.joined(separator: " · ")
                    return AccountList(id: list.id, name: list.name, detail: detail, cover: list.cover.flatMap(URL.init(string:)))
                }
        }
        guard let token = await SpotifyLink.shared.accessToken() else { throw AccountImportError.signedOut("Spotify") }
        let liked = await spotifyJSON("\(spotifyAPIBase)/me/tracks?limit=1", token: token)
        if liked.code == 401 { throw AccountImportError.signedOut("Spotify") }
        var lists = [AccountList(id: "liked", name: "Liked Songs",
                                 detail: liked.json["total"].int.map { "\($0) songs" } ?? "Your likes",
                                 cover: nil, liked: true)]
        var next: String? = "\(spotifyAPIBase)/me/playlists?limit=50"
        var pages = 0
        while let page = next, pages < 6 {
            pages += 1
            let answer = await spotifyJSON(page, token: token)
            guard answer.code == 200 else { break }
            for row in answer.json["items"].array {
                guard let id = row["id"].string, let name = row["name"].string else { continue }
                let count = row["tracks"]["total"].int ?? row["items"]["total"].int
                let owner = row["owner"]["display_name"].string
                let detail = [count.map { "\($0) songs" }, owner].compactMap { $0 }.joined(separator: " · ")
                lists.append(AccountList(id: id, name: name, detail: detail, cover: largestImage(row["images"])))
            }
            next = answer.json["next"].string.flatMap { $0.hasPrefix(spotifyAPIBase) ? $0 : nil }
        }
        return lists
    }

    static func spotifyRead(_ list: AccountList) async throws -> ImportedList {
        if list.liked {
            if let read = await SpotifyPages.liked() { return read }
        } else if var read = await SpotifyPages.playlist(id: list.id) {
            // the list already has its proper name and cover
            read.name = list.name
            read.cover = read.cover ?? list.cover
            return read
        }
        guard let token = await SpotifyLink.shared.accessToken() else { throw AccountImportError.signedOut("Spotify") }
        guard list.liked else {
            guard let read = await spotifyAPI(kind: "playlist", id: list.id, token: token) else {
                throw LinkImportError.privateOrGone(.spotify)
            }
            return read
        }
        var tracks: [ImportTrack] = []
        var next: String? = "\(spotifyAPIBase)/me/tracks?limit=50"
        var pages = 0
        while let page = next, pages < 210, tracks.count < most {
            pages += 1
            let answer = await spotifyJSON(page, token: token)
            if answer.code == 401 { throw AccountImportError.signedOut("Spotify") }
            guard answer.code == 200 else { break }
            tracks += answer.json["items"].array.compactMap { spotifyTrack($0["track"]) }
            next = answer.json["next"].string.flatMap { $0.hasPrefix(spotifyAPIBase) ? $0 : nil }
        }
        guard !tracks.isEmpty else { throw LinkImportError.empty }
        return ImportedList(source: .spotify, name: "Liked Songs", by: nil, cover: nil, tracks: tracks, single: false,
                            note: tracks.count >= most ? "Brought over your newest \(most) liked songs." : nil)
    }

    // MARK: YouTube Music (signed in from Settings → Integrations)

    static func youTubeLists() async throws -> [AccountList] {
        let found: [MusicList]
        do {
            found = try await YouTube.shared.libraryPlaylists()
        } catch {
            throw AccountImportError.signedOut("YouTube Music")
        }
        return found.map { list in
            AccountList(id: list.id, name: list.title, detail: list.subtitle, cover: list.artworkURL, liked: list.id == "VLLM")
        }
    }

    static func youTubeRead(_ list: AccountList) async throws -> ImportedList {
        let found: (name: String, by: String?, cover: String?, songs: [Song], more: Bool)
        do {
            found = try await YouTube.shared.publicPlaylist(list.id, signed: true)
        } catch {
            throw AccountImportError.nothing
        }
        guard !found.songs.isEmpty else { throw LinkImportError.empty }
        return ImportedList(source: .youtube, name: found.name.isEmpty ? list.name : found.name, by: found.by,
                            cover: found.cover.flatMap { URL(string: $0) } ?? list.cover,
                            tracks: found.songs.map { track($0) }, single: false,
                            note: found.more ? "YouTube only showed the first \(found.songs.count) songs of this playlist." : nil)
    }

    // MARK: Apple Music (signed in on Apple's own page)

    @MainActor
    static func appleAccountLists() async throws -> [AccountList] {
        let found = try await appleRows("/v1/me/library/playlists?limit=100", most: 2000).rows
        var favorites: [AccountList] = []
        var lists: [AccountList] = []
        for row in found {
            guard let id = row["id"].string else { continue }
            let about = row["attributes"]
            let name = about["name"].string ?? "Playlist"
            let favorite = about["isFavoriteSongs"].bool == true || name == "Favorite Songs" || name == "Favourite Songs"
            let list = AccountList(id: id, name: name, detail: favorite ? "Your favorites" : "Playlist",
                                   cover: appleCover(about["artwork"]["url"].string), liked: favorite)
            if favorite { favorites.append(list) } else { lists.append(list) }
        }
        let library = AccountList(id: "library-songs", name: "Your whole library", detail: "Every song you added", cover: nil, liked: true)
        return favorites + [library] + lists
    }

    @MainActor
    static func appleAccountRead(_ list: AccountList) async throws -> ImportedList {
        ImportReading.shared.clear()
        defer { ImportReading.shared.clear() }
        let id = list.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: ".-_"))) ?? list.id
        let path = list.id == "library-songs" ? "/v1/me/library/songs?limit=100" : "/v1/me/library/playlists/\(id)/tracks?limit=100"
        let found = try await appleRows(path, most: most)
        let tracks = found.rows.compactMap { row -> ImportTrack? in
            let about = row["attributes"]
            guard let title = about["name"].string, !title.isEmpty else { return nil }
            return ImportTrack(title: title, artists: about["artistName"].string.map { [$0] } ?? [],
                               seconds: (about["durationInMillis"].int ?? 0) / 1000)
        }
        guard !tracks.isEmpty else { throw LinkImportError.empty }
        var note: String?
        if found.cut {
            note = "Apple Music stopped answering early, so some songs may be missing. Try again in a few minutes."
        } else if found.rows.count >= most {
            note = "Brought over the first \(most) songs."
        }
        return ImportedList(source: .appleMusic, name: list.name, by: nil, cover: list.cover, tracks: tracks, single: false, note: note)
    }

    @MainActor
    private static func appleRows(_ path: String, most: Int) async throws -> (rows: [J], cut: Bool) {
        do {
            return try await AppleMusicLink.shared.rows(path, most: most) { ImportReading.shared.show($0, of: $1) }
        } catch let problem as AppleMusicLink.Problem {
            switch problem {
            case .signedOut: throw AccountImportError.signedOut("Apple Music")
            case .noLibrary: throw AccountImportError.noAppleLibrary
            case .busy: throw AccountImportError.slow("Apple Music")
            case .offline: throw LinkImportError.cantOpen
            }
        }
    }

    private static func appleCover(_ template: String?) -> URL? {
        guard let template else { return nil }
        return URL(string: template.replacingOccurrences(of: "{w}", with: "600").replacingOccurrences(of: "{h}", with: "600")
            .replacingOccurrences(of: "{c}", with: "bb").replacingOccurrences(of: "{f}", with: "jpg"))
    }

    // MARK: Apple Music (the library on this iPhone)

    @MainActor
    static func appleLists() async throws -> [AccountList] {
        let status = await withCheckedContinuation { (done: CheckedContinuation<MPMediaLibraryAuthorizationStatus, Never>) in
            MPMediaLibrary.requestAuthorization { done.resume(returning: $0) }
        }
        guard status == .authorized else { throw AccountImportError.denied }
        var lists: [AccountList] = []
        let songs = MPMediaQuery.songs().items?.count ?? 0
        if songs > 0 {
            lists.append(AccountList(id: "library", name: "Your whole library", detail: "\(songs) songs", cover: nil, liked: true))
        }
        for case let playlist as MPMediaPlaylist in MPMediaQuery.playlists().collections ?? [] {
            let name = playlist.name ?? "Playlist"
            guard playlist.count > 0 else { continue }
            lists.append(AccountList(id: String(playlist.persistentID), name: name, detail: "\(playlist.count) songs", cover: nil))
        }
        // Favorite Songs first after the library, it's the closest thing to likes
        if let favorite = lists.firstIndex(where: { $0.name == "Favorite Songs" || $0.name == "Favourite Songs" }) {
            let moved = lists.remove(at: favorite)
            lists.insert(moved, at: min(1, lists.count))
        }
        return lists
    }

    @MainActor
    static func appleRead(_ list: AccountList) throws -> ImportedList {
        let items: [MPMediaItem]
        if list.id == "library" {
            items = MPMediaQuery.songs().items ?? []
        } else {
            let query = MPMediaQuery.playlists()
            query.addFilterPredicate(MPMediaPropertyPredicate(value: NSNumber(value: UInt64(list.id) ?? 0),
                                                              forProperty: MPMediaPlaylistPropertyPersistentID))
            items = query.collections?.first?.items ?? []
        }
        let tracks = items.prefix(most).compactMap { item -> ImportTrack? in
            guard let title = item.title, !title.isEmpty else { return nil }
            return ImportTrack(title: title, artists: item.artist.map { [$0] } ?? [], seconds: Int(item.playbackDuration))
        }
        guard !tracks.isEmpty else { throw LinkImportError.empty }
        return ImportedList(source: .appleMusic, name: list.name, by: nil, cover: nil, tracks: Array(tracks), single: false,
                            note: items.count > most ? "Brought over the first \(most) songs." : nil)
    }
}
