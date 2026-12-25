import Foundation
import UIKit

/// Apple Music's own art for an artist: the name logo it puts on artist pages (the "wordmark"),
/// a still banner, and the short moving banner. Same source as the Android app.
struct AppleArtistArt: Sendable {
    /// the trimmed logos Apple has (plain first, then in colour), each with how wide it is for its height;
    /// the page shows the first one that's really cut out, never one on a solid box
    var logos: [Logo] = []
    /// a still frame or wide banner, shown before (or instead of) the moving one
    var still: URL?
    /// the moving banner, a short silent loop (HLS)
    var motion: URL?

    var isEmpty: Bool { logos.isEmpty && still == nil && motion == nil }

    struct Logo: Sendable {
        var url: URL
        var aspect: Double
    }
}

/// Asks Apple Music's web catalog the way music.apple.com itself does. There's no key in the app:
/// the web player's public token is read off Apple's own page when it's needed, and kept until it
/// runs out. If anything fails the artist page simply keeps the plain name and photo.
actor AppleMusicArt {
    static let shared = AppleMusicArt()

    private static let web = "https://music.apple.com"
    private static let api = "https://amp-api.music.apple.com/v1/catalog/"
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    private static let tokenKey = "rp.appleWebToken"

    private let session: URLSession
    private var token: (value: String, expires: Date)?
    /// by artist name, so going back and forth costs nothing; nil means Apple has nothing for them
    private var found: [String: AppleArtistArt?] = [:]
    /// moving album covers, by album and artist; nil means Apple has none for that album
    private var motions: [String: CoverMotion?] = [:]
    /// albums Apple had no moving cover for, and when: asked again after ten minutes, new releases get theirs later
    private var motionMisses: [String: Date] = [:]
    /// Apple Music's notes on albums, by album and artist; nil means Apple has none
    private var notes: [String: String?] = [:]
    private var tokenTask: Task<String?, Never>?

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        session = URLSession(configuration: config)
    }

    /// the art for an artist, only when Apple's artist has exactly this name
    func art(for name: String) async -> AppleArtistArt? {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        if let kept = found[key] { return kept }
        guard let token = await currentToken() else {
            await note("no token")
            return nil
        }
        do {
            let art = try await lookUp(name, token: token)
            found[key] = .some(art)
            return art
        } catch AppleArtError.expired {
            // the saved token stopped working: forget it so the next page fetches a fresh one
            self.token = nil
            UserDefaults.standard.removeObject(forKey: Self.tokenKey)
            await note("token turned away")
            return nil
        } catch AppleArtError.http(let code) {
            await note("catalog answered \(code)")
            return nil
        } catch {
            await note("catalog failed (\((error as? URLError)?.code.rawValue ?? -1))")
            return nil
        }
    }

    /// what happened, for the bug report log: steps and counts only, never a name or the token
    private func note(_ text: String) async {
        await AppLog.note("Apple art: \(text)")
    }

    private enum AppleArtError: Error { case expired, http(Int) }

    // MARK: - the catalog

    private var storefront: String {
        let code = (Locale.current.region?.identifier ?? "us").lowercased()
        return code.count == 2 ? code : "us"
    }

    private func lookUp(_ name: String, token: String) async throws -> AppleArtistArt? {
        var front = storefront
        var term = URLComponents(string: Self.api + front + "/search")
        term?.queryItems = [.init(name: "types", value: "artists"), .init(name: "limit", value: "5"), .init(name: "term", value: name)]
        var search: J
        do {
            search = try await get(term?.url, token: token)
        } catch AppleArtError.http(let code) where code == 400 || code == 404 {
            // a country Apple Music isn't in: ask the US catalog instead
            front = "us"
            term = URLComponents(string: Self.api + front + "/search")
            term?.queryItems = [.init(name: "types", value: "artists"), .init(name: "limit", value: "5"), .init(name: "term", value: name)]
            search = try await get(term?.url, token: token)
        }

        // only an exact name match counts, so nobody gets someone else's logo
        let wanted = Self.plain(name)
        let artists = search["results"]["artists"]["data"].array
        guard let match = artists.first(where: {
            Self.plain($0["attributes"]["name"].string ?? "") == wanted
        }), let id = match["id"].string else {
            await note("no exact match among \(artists.count) artists")
            return nil
        }

        var page = URLComponents(string: Self.api + front + "/artists/" + id)
        page?.queryItems = [.init(name: "extend", value: "editorialVideo,editorialArtwork,artistBio"), .init(name: "platform", value: "web")]
        let answer = try await get(page?.url, token: token)
        let artist = answer["data"][0]["attributes"]

        var art = AppleArtistArt()
        let artwork = artist["editorialArtwork"]
        for key in ["musicContentLogoTrimmed", "musicContentColorLogoTrimmed"] {
            let logo = artwork[key]
            guard let template = logo["url"].string,
                  let w = logo["width"].double, let h = logo["height"].double, w > 0, h > 0 else { continue }
            let aspect = w / h
            if let url = Self.sized(template, width: 900, height: Int((900 / aspect).rounded()), format: "png") {
                art.logos.append(.init(url: url, aspect: aspect))
            }
        }

        let video = artist["editorialVideo"]
        // square first: the phone's banner is about as tall as it is wide
        for key in ["motionArtistSquare1x1", "motionSquareVideo1x1", "motionArtistFullscreen16x9", "motionArtistWide16x9"] {
            let clip = video[key]
            guard let link = clip["video"].string, let url = URL(string: link) else { continue }
            art.motion = url
            let frame = clip["previewFrame"]
            if let template = frame["url"].string {
                art.still = Self.sized(template, width: 1200, height: 1200, format: "jpg")
            }
            break
        }
        if art.still == nil, let template = artwork["bannerUber"]["url"].string {
            art.still = Self.sized(template, width: 2400, height: 600, format: "jpg")
        }
        await note("logos \(art.logos.count), still \(art.still != nil ? "yes" : "no"), motion \(art.motion != nil ? "yes" : "no")")
        return art
    }

    private func get(_ url: URL?, token: String) async throws -> J {
        guard let url else { throw AppleArtError.http(0) }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.web, forHTTPHeaderField: "Origin")
        request.setValue(Self.web + "/", forHTTPHeaderField: "Referer")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw AppleArtError.expired }
        guard code == 200 else { throw AppleArtError.http(code) }
        return J(data: data)
    }

    /// Apple's picture links carry {w}, {h}, {c} and {f} to fill in
    private static func sized(_ template: String, width: Int, height: Int, format: String) -> URL? {
        URL(string: template
            .replacingOccurrences(of: "{w}", with: "\(width)")
            .replacingOccurrences(of: "{h}", with: "\(height)")
            .replacingOccurrences(of: "{c}", with: "")
            .replacingOccurrences(of: "{f}", with: format))
    }

    /// "Beyoncé" and "beyonce" are the same name
    private static func plain(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - the web player's public token

    /// the web player's public pass, for the Apple Music sign-in; `fresh` drops the saved one first
    func webPass(fresh: Bool = false) async -> String? {
        if fresh {
            token = nil
            UserDefaults.standard.removeObject(forKey: Self.tokenKey)
        }
        return await currentToken()
    }

    private func currentToken() async -> String? {
        if let token, token.expires > Date().addingTimeInterval(600) { return token.value }
        if let saved = UserDefaults.standard.string(forKey: Self.tokenKey),
           let expires = Self.expiry(of: saved), expires > Date().addingTimeInterval(600) {
            token = (saved, expires)
            return saved
        }
        // one fetch at a time, however many artist pages ask at once
        if let tokenTask { return await tokenTask.value }
        let task = Task { await self.fetchToken() }
        tokenTask = task
        let value = await task.value
        tokenTask = nil
        return value
    }

    private func fetchToken() async -> String? {
        guard let home = URL(string: Self.web + "/us/browse") else { return nil }
        var request = URLRequest(url: home)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let started = Date()
        guard let (data, response) = try? await session.data(for: request),
              let html = String(data: data, encoding: .utf8) else {
            await note("web page didn't load")
            return nil
        }

        // the page's script bundles; the token sits in one of them
        let scripts = Self.matches(#"/assets/index(?:-legacy)?[~-][a-zA-Z0-9_-]+\.js"#, in: html)
        await note("web page \((response as? HTTPURLResponse)?.statusCode ?? 0), \(data.count / 1024) KB, \(scripts.count) scripts")
        var seen = Set<String>()
        for path in scripts where seen.insert(path).inserted {
            guard let url = URL(string: Self.web + path) else { continue }
            var scriptRequest = URLRequest(url: url)
            scriptRequest.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            guard let (body, _) = try? await session.data(for: scriptRequest),
                  let script = String(data: body, encoding: .utf8) else {
                await note("a script didn't load")
                continue
            }
            let candidates = Self.matches(#"eyJ[a-zA-Z0-9_-]+\.eyJ[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+"#, in: script)
            await note("script \(body.count / 1024) KB, \(candidates.count) tokens, \(Int(Date().timeIntervalSince(started) * 1000)) ms")
            let fresh = candidates.compactMap { jwt -> (String, Date, Bool)? in
                guard let expires = Self.expiry(of: jwt), expires > Date() else { return nil }
                return (jwt, expires, Self.payload(of: jwt)?.contains("AMPWebPlay") == true)
            }
            if let best = fresh.first(where: { $0.2 }) ?? fresh.first {
                token = (best.0, best.1)
                UserDefaults.standard.set(best.0, forKey: Self.tokenKey)
                return best.0
            }
        }
        return nil
    }

    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    /// the middle part of a token, as text
    private static func payload(of jwt: String) -> String? {
        let parts = jwt.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var base = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base.count % 4 != 0 { base += "=" }
        guard let data = Data(base64Encoded: base) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func expiry(of jwt: String) -> Date? {
        guard let text = payload(of: jwt), let seconds = J(data: Data(text.utf8))["exp"].double else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
}

/// Apple Music's moving cover for an album (its "motion art"): a short silent loop, square and tall (3:4).
struct CoverMotion: Sendable, Equatable {
    var square: URL?
    var tall: URL?
    /// a still of the loop, shown until the video starts
    var preview: URL?
    /// a still of the tall loop, when there is one
    var tallPreview: URL? = nil
}

extension AppleMusicArt {
    /// the moving cover of the album a song is on, when Apple has one. The album has to match by name
    /// and artist (or Apple's copy of the song has to), so nobody gets another record's cover.
    func motion(title: String, album: String?, artist: String) async -> CoverMotion? {
        let lead = Self.leadArtist(artist)
        let key = Self.plain((album.map { "album:" + $0 } ?? "song:" + title) + "|" + lead)
        if let kept = motions[key] { return kept }
        if let missed = motionMisses[key], Date().timeIntervalSince(missed) < 600 { return nil }
        guard let token = await currentToken() else { return nil }
        do {
            let found = try await lookUpMotion(title: title, album: album, artist: lead, token: token)
            if found == nil { motionMisses[key] = Date() } else { motions[key] = .some(found) }
            return found
        } catch AppleArtError.expired {
            self.token = nil
            UserDefaults.standard.removeObject(forKey: Self.tokenKey)
            await note("token turned away")
            return nil
        } catch {
            // not remembered: the next song from this album tries again
            await note("moving cover lookup failed")
            return nil
        }
    }

    private func lookUpMotion(title: String, album: String?, artist: String, token: String) async throws -> CoverMotion? {
        let wantedArtist = Self.plain(artist)
        func sameArtist(_ name: String?) -> Bool {
            let theirs = Self.plain(name ?? "")
            return !theirs.isEmpty && (theirs == wantedArtist || theirs.contains(wantedArtist))
        }
        var front = storefront
        var albumId: String?
        if let album, !album.isEmpty {
            let (answer, used) = try await search(types: "albums", term: "\(album) \(artist)", front: front, token: token)
            front = used
            albumId = answer["results"]["albums"]["data"].array.first { item in
                Self.sameTitle(item["attributes"]["name"].string, album) && sameArtist(item["attributes"]["artistName"].string)
            }?["id"].string
        }
        if albumId == nil {
            // no album name, or no album by that name: find Apple's copy of the song and take its album
            let (answer, used) = try await search(types: "songs", term: "\(title) \(artist)", front: front, token: token)
            front = used
            let song = answer["results"]["songs"]["data"].array.first { item in
                Self.sameTitle(item["attributes"]["name"].string, title) && sameArtist(item["attributes"]["artistName"].string)
            }
            // a song's link is .../album/<name>/<album id>?i=<song id>
            if let link = song?["attributes"]["url"].string, let path = URLComponents(string: link)?.path {
                albumId = path.split(separator: "/").last.map(String.init)
            }
        }
        guard let albumId, !albumId.isEmpty else {
            await note("moving cover: no matching album")
            return nil
        }
        var page = URLComponents(string: Self.api + front + "/albums/" + albumId)
        page?.queryItems = [.init(name: "extend", value: "editorialVideo"), .init(name: "platform", value: "web")]
        let answer = try await get(page?.url, token: token)
        let video = answer["data"][0]["attributes"]["editorialVideo"]
        func clip(_ keys: [String]) -> (url: URL, frame: String?)? {
            for key in keys {
                if let link = video[key]["video"].string, let url = URL(string: link) {
                    return (url, video[key]["previewFrame"]["url"].string)
                }
            }
            return nil
        }
        let square = clip(["motionDetailSquare", "motionSquareVideo1x1"])
        let tall = clip(["motionDetailTall", "motionTallVideo3x4"])
        await note("moving cover: square \(square != nil ? "yes" : "no"), tall \(tall != nil ? "yes" : "no")")
        guard square != nil || tall != nil else { return nil }
        var preview: URL?
        if let frame = square?.frame { preview = Self.sized(frame, width: 1200, height: 1200, format: "jpg") }
        else if let frame = tall?.frame { preview = Self.sized(frame, width: 900, height: 1200, format: "jpg") }
        let tallPreview = tall?.frame.flatMap { Self.sized($0, width: 900, height: 1200, format: "jpg") }
        return CoverMotion(square: square?.url, tall: tall?.url, preview: preview, tallPreview: tallPreview)
    }

    func forgetMisses() { motionMisses.removeAll() }

    /// every moving cover Apple has that could fit, for the finder: the song is often on a single, an album and a deluxe
    /// one, and only one of those may move. The artist's own moving banner comes last. nil when Apple didn't answer
    func loops(_ ask: CanvasAsk) async -> [CanvasOption]? {
        for _ in 0..<2 {
            guard !Task.isCancelled, let token = await currentToken() else { return nil }
            do {
                var found = try await lookUpLoops(ask, token: token)
                if ask.typed == nil, let banner = await art(for: Self.leadArtist(ask.artist)), let motion = banner.motion {
                    found.append(CanvasOption(source: .apple, url: motion, still: banner.still, title: "Artist video"))
                }
                return found
            } catch AppleArtError.expired {
                self.token = nil
                UserDefaults.standard.removeObject(forKey: Self.tokenKey)
            } catch {
                await note("finder: lookup failed")
            }
        }
        return nil
    }

    private func lookUpLoops(_ ask: CanvasAsk, token: String) async throws -> [CanvasOption] {
        let lead = Self.leadArtist(ask.artist)
        let wanted = Self.plain(lead)
        func fits(_ item: J) -> Bool {
            let theirs = Self.plain(item["attributes"]["artistName"].string ?? "")
            return ask.typed != nil || (!theirs.isEmpty && (theirs.contains(wanted) || wanted.contains(theirs)))
        }
        var ids: [String] = []
        let (songs, front) = try await search(types: "songs", term: ask.words, front: storefront, token: token)
        for item in songs["results"]["songs"]["data"].array where fits(item) {
            guard ask.typed != nil || Self.sameTitle(item["attributes"]["name"].string, ask.title),
                  let link = item["attributes"]["url"].string, let path = URLComponents(string: link)?.path,
                  let id = path.split(separator: "/").last.map(String.init) else { continue }
            if !ids.contains(id) { ids.append(id) }
        }
        let term = ask.typed ?? "\(ask.album ?? ask.title) \(lead)"
        let (albums, _) = try await search(types: "albums", term: term, front: front, token: token)
        for item in albums["results"]["albums"]["data"].array where fits(item) {
            if let id = item["id"].string, !ids.contains(id) { ids.append(id) }
        }
        guard !ids.isEmpty else { return [] }
        var page = URLComponents(string: Self.api + front + "/albums")
        page?.queryItems = [.init(name: "ids", value: ids.prefix(16).joined(separator: ",")),
                            .init(name: "extend", value: "editorialVideo"), .init(name: "platform", value: "web")]
        let answer = try await get(page?.url, token: token)
        var found: [CanvasOption] = []
        for album in answer["data"].array {
            let video = album["attributes"]["editorialVideo"]
            // tall first: it's the one made for the Lock Screen
            for key in ["motionDetailTall", "motionTallVideo3x4", "motionDetailSquare", "motionSquareVideo1x1"] {
                guard let link = video[key]["video"].string, let url = URL(string: link) else { continue }
                let tall = key.lowercased().contains("tall")
                let still = video[key]["previewFrame"]["url"].string
                    .flatMap { Self.sized($0, width: tall ? 600 : 800, height: 800, format: "jpg") }
                found.append(CanvasOption(source: .apple, url: url, still: still, title: album["attributes"]["name"].string ?? ""))
                break
            }
        }
        return found
    }

    /// a catalog search, asking the US catalog when this country has no Apple Music
    private func search(types: String, term: String, front: String, token: String) async throws -> (J, String) {
        func link(_ front: String) -> URL? {
            var parts = URLComponents(string: Self.api + front + "/search")
            parts?.queryItems = [.init(name: "types", value: types), .init(name: "limit", value: "10"), .init(name: "term", value: term)]
            return parts?.url
        }
        do {
            return (try await get(link(front), token: token), front)
        } catch AppleArtError.http(let code) where (code == 400 || code == 404) && front != "us" {
            return (try await get(link("us"), token: token), "us")
        }
    }

    /// "The Weeknd & Daft Punk" and "The Weeknd, Daft Punk" are The Weeknd's
    private static func leadArtist(_ artist: String) -> String {
        var lead = artist
        for separator in [", ", " & ", " x ", " X ", " feat. ", " ft. ", " featuring "] {
            if let range = lead.range(of: separator) { lead = String(lead[..<range.lowerBound]) }
        }
        return lead.trimmingCharacters(in: .whitespaces)
    }

    /// the same name, also when one side adds "(Deluxe)", "- Single" or "(feat. …)"
    private static func sameTitle(_ theirs: String?, _ ours: String) -> Bool {
        guard let theirs else { return false }
        if plain(theirs) == plain(ours) { return true }
        let a = trimmed(theirs), b = trimmed(ours)
        return !a.isEmpty && a == b
    }

    private static func trimmed(_ name: String) -> String {
        var text = name
        for pattern in [#"\s*[\(\[][^\)\]]*[\)\]]"#, #"\s+-\s+(Single|EP)$"#] {
            text = text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return plain(text)
    }
}

extension AppleMusicArt {
    /// Apple Music's editors' notes on an album as plain text, from Mochy's Song & Album Info pack: only when Apple's
    /// album has the same name and artist
    func albumNotes(album: String, artist: String) async -> String? {
        let lead = Self.leadArtist(artist)
        let key = Self.plain(album + "|" + lead)
        if let kept = notes[key] { return kept }
        guard let token = await currentToken() else { return nil }
        let wantedArtist = Self.plain(lead)
        func sameArtist(_ name: String?) -> Bool {
            let theirs = Self.plain(name ?? "")
            return !theirs.isEmpty && (theirs == wantedArtist || theirs.contains(wantedArtist))
        }
        func link(_ front: String) -> URL? {
            var parts = URLComponents(string: Self.api + front + "/search")
            parts?.queryItems = [.init(name: "types", value: "albums"), .init(name: "limit", value: "5"),
                                 .init(name: "term", value: "\(album) \(lead)"), .init(name: "extend", value: "editorialNotes")]
            return parts?.url
        }
        do {
            var answer: J
            do {
                answer = try await get(link(storefront), token: token)
            } catch AppleArtError.http(let code) where (code == 400 || code == 404) && storefront != "us" {
                answer = try await get(link("us"), token: token)
            }
            let match = answer["results"]["albums"]["data"].array.first { item in
                Self.sameTitle(item["attributes"]["name"].string, album) && sameArtist(item["attributes"]["artistName"].string)
            }
            let editorial = match?["attributes"]["editorialNotes"]
            let raw = editorial?["standard"].string ?? editorial?["short"].string ?? ""
            let text = raw
                .replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&quot;", with: "\"")
                .replacingOccurrences(of: "&#39;", with: "'")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let found: String? = text.isEmpty ? nil : text
            notes[key] = .some(found)
            return found
        } catch AppleArtError.expired {
            self.token = nil
            UserDefaults.standard.removeObject(forKey: Self.tokenKey)
            return nil
        } catch {
            return nil
        }
    }
}
