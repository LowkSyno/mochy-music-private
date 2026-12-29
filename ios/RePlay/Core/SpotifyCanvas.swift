import Foundation

/// Spotify Canvas, the short looping video behind a song in Spotify, for when Apple Music has no moving cover. Only with a
/// Spotify sign-in (see SpotifyLink). It finds the song on Spotify, strictly (same title, same artist, within a few seconds
/// of the same length), then asks the way Spotify's own web player does, and the older canvas service after that.
/// The web player's way is ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord
actor SpotifyCanvas {
    static let shared = SpotifyCanvas()

    /// no cookies and nothing saved to disk: the sign-in cookie never goes out from here, only the short-lived pass
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }()

    /// song id → its loop, or nil when Spotify has none, so a song isn't looked up twice (a nil counts for ten minutes)
    private var known: [String: (url: URL?, at: Date)] = [:]
    /// Spotify asked us to slow down: no lookups until then
    private var quietUntil = Date.distantPast
    /// what the web player calls its questions right now; Spotify renames them when it rebuilds the player
    private var ids = SpotifyCanvasQuery.knownIds
    private var idsReadAt = Date.distantPast

    func forget() {
        known.removeAll()
    }

    func find(for song: Song) async -> URL? {
        if let hit = known[song.id], hit.url != nil || Date().timeIntervalSince(hit.at) < 600 { return hit.url }
        guard Date() >= quietUntil, !song.title.isEmpty, !song.artist.isEmpty else { return nil }
        for attempt in 0..<2 {
            guard let token = await SpotifyLink.shared.accessToken() else { return nil }
            switch await lookup(song, token: token) {
            case .found(let url):
                remember(url, for: song)
                await AppLog.note("spotify canvas: found one")
                return url
            case .nothing:
                remember(nil, for: song)
                return nil
            case .expired where attempt == 0:
                await SpotifyLink.shared.dropToken()
            case .expired, .failed:
                return nil
            case .slowDown:
                quietUntil = Date().addingTimeInterval(10 * 60)
                await AppLog.note("spotify canvas: rate limited")
                return nil
            }
        }
        return nil
    }

    private func remember(_ url: URL?, for song: Song) {
        if known.count > 400 { known.removeAll() }
        known[song.id] = (url, Date())
    }

    private enum Outcome {
        case found(URL)
        case nothing
        case expired
        case slowDown
        case failed
    }

    private func lookup(_ song: Song, token: String) async -> Outcome {
        let track = await trackId(for: song, token: token)
        switch track {
        case .found(let id): return await canvas(id: id, token: token)
        case .missing: return .nothing
        case .status(let code): return Self.outcome(code)
        }
    }

    private enum Track {
        case found(String)
        case missing
        case status(Int)
    }

    private static func outcome(_ code: Int) -> Outcome {
        switch code {
        case 401: return .expired
        case 429: return .slowDown
        default: return .failed
        }
    }

    // MARK: - finding the song on Spotify

    private func trackId(for song: Song, token: String) async -> Track {
        let (code, rows) = await search("\(CanvasAsk.clean(song.title)) \(song.artist)", token: token)
        guard code == 200 else { return .status(code) }
        // the same song at another length: a music video runs longer than the album version Spotify has
        var otherLength: String?
        for row in rows {
            guard CanvasSources.sameSong(row.name, wanted: song.title),
                  row.artists.contains(where: { CanvasSources.sameArtist($0, wanted: song.artist) }) else { continue }
            if row.seconds > 0, song.duration > 0, abs(row.seconds - Double(song.duration)) > 4 {
                otherLength = otherLength ?? row.id
                continue
            }
            return .found(row.id)
        }
        return otherLength.map { .found($0) } ?? .missing
    }

    /// every canvas Spotify has for songs that could fit, for the finder; nil when it didn't answer
    func loops(_ ask: CanvasAsk) async -> [CanvasOption]? {
        for attempt in 0..<2 {
            guard Date() >= quietUntil, let token = await SpotifyLink.shared.accessToken() else { return nil }
            let (code, rows) = await search(ask.words, token: token)
            if code == 401, attempt == 0 {
                await SpotifyLink.shared.dropToken()
                continue
            }
            if code == 429 { quietUntil = Date().addingTimeInterval(10 * 60) }
            guard code == 200 else { return nil }
            var found: [CanvasOption] = []
            var asked = 0
            var refused = false
            for row in rows where asked < 6 {
                guard !Task.isCancelled else { return nil }
                let fits = row.artists.contains { CanvasSources.sameArtist($0, wanted: ask.artist) }
                    && CanvasSources.sameSong(row.name, wanted: ask.title)
                guard ask.typed != nil || fits else { continue }
                asked += 1
                switch await canvas(id: row.id, token: token) {
                case .found(let url):
                    let option = CanvasOption(source: .spotify, url: url, still: row.picture, title: row.name)
                    if !found.contains(where: { $0.url == url }) { found.append(option) }
                case .slowDown:
                    quietUntil = Date().addingTimeInterval(10 * 60)
                    return found.isEmpty ? nil : found
                case .expired, .failed:
                    refused = true
                case .nothing:
                    break
                }
            }
            return found.isEmpty && refused ? nil : found
        }
        return nil
    }

    /// the player's own search, then the public one: either turns this kind of sign-in away now and then
    private func search(_ words: String, token: String) async -> (Int, [SpotifyCanvasQuery.Track]) {
        let own = await ask(SpotifyCanvasQuery.search) { id in
            guard var parts = URLComponents(string: SpotifyCanvasQuery.searchAddress),
                  let variables = SpotifyCanvasQuery.text(SpotifyCanvasQuery.searchVariables(words)),
                  let extensions = SpotifyCanvasQuery.text(SpotifyCanvasQuery.extensions(id)) else { return nil }
            parts.queryItems = [
                URLQueryItem(name: "operationName", value: SpotifyCanvasQuery.search),
                URLQueryItem(name: "variables", value: variables),
                URLQueryItem(name: "extensions", value: extensions),
            ]
            return Self.request(Self.plusSafe(parts), token: token)
        }
        if own.code == 200, let tracks = own.data.flatMap(SpotifyCanvasQuery.tracksIn), !tracks.isEmpty { return (200, tracks) }
        guard var parts = URLComponents(string: "https://api.spotify.com/v1/search") else { return (0, []) }
        parts.queryItems = [
            URLQueryItem(name: "q", value: words),
            URLQueryItem(name: "type", value: "track"),
            URLQueryItem(name: "limit", value: "10"),
        ]
        guard let request = Self.request(Self.plusSafe(parts), token: token) else { return (0, []) }
        let (code, data) = await Self.send(request)
        if code == 200, let data { return (200, SpotifyCanvasQuery.publicTracksIn(data)) }
        // the player's own search did answer, and it simply doesn't have the song
        if own.code == 200, own.data.flatMap(SpotifyCanvasQuery.tracksIn) != nil, code != 401 { return (200, []) }
        return (code == 200 ? 0 : code, [])
    }

    /// a "+" left as it is reads as a space on the other end
    private static func plusSafe(_ parts: URLComponents) -> URL? {
        var safe = parts
        safe.percentEncodedQuery = safe.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return safe.url
    }

    /// what the web player sends along with every question
    private static func request(_ url: URL?, token: String) -> URLRequest? {
        guard let url else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("WebPlayer", forHTTPHeaderField: "App-Platform")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        return request
    }

    // MARK: - the canvas itself

    private func canvas(id: String, token: String) async -> Outcome {
        let own = await ask(SpotifyCanvasQuery.canvas) { question in
            guard var request = Self.request(URL(string: SpotifyCanvasQuery.address), token: token) else { return nil }
            request.httpMethod = "POST"
            request.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = SpotifyCanvasQuery.body(SpotifyCanvasQuery.canvas, id: question, SpotifyCanvasQuery.canvasVariables(id))
            return request
        }
        let answer = own.code == 200 ? own.data.map(SpotifyCanvasQuery.canvasIn) ?? .failed : .failed
        if case .found(let url) = answer { return .found(url) }
        let old = await oldCanvas(id: id, token: token)
        // the player said there's none; the old service being down doesn't change that
        if answer == .empty, case .failed = old { return .nothing }
        return old
    }

    /// the older way, still answering for some songs
    private func oldCanvas(id: String, token: String) async -> Outcome {
        guard var request = Self.request(URL(string: "https://spclient.wg.spotify.com/canvaz-cache/v0/canvases"), token: token) else {
            return .failed
        }
        request.httpMethod = "POST"
        request.setValue("application/x-protobuf", forHTTPHeaderField: "Content-Type")
        request.setValue("application/protobuf", forHTTPHeaderField: "Accept")
        request.httpBody = CanvazProto.canvasRequest(uri: "spotify:track:\(id)")
        let (code, data) = await Self.send(request)
        guard code == 200, let data else { return Self.outcome(code) }
        return CanvazProto.canvasLink(in: data).map { .found($0) } ?? .nothing
    }

    // MARK: - the questions' ids

    /// asks one of the web player's questions; when Spotify doesn't know its id anymore, the new one is looked up and
    /// it's asked once more
    private func ask(_ name: String, _ make: (String) -> URLRequest?) async -> (code: Int, data: Data?) {
        guard let known = ids[name], let request = make(known) else { return (0, nil) }
        let (code, data) = await Self.send(request)
        let renamed = [400, 404, 412, 422].contains(code) || (code == 200 && data.map(SpotifyCanvasQuery.idIsOld) == true)
        guard renamed else { return (code, data) }
        await readIds()
        guard let now = ids[name], now != known, let again = make(now) else { return (code == 200 ? 0 : code, nil) }
        let (second, answer) = await Self.send(again)
        return (second, answer)
    }

    private func readIds() async {
        guard Date().timeIntervalSince(idsReadAt) > 1800, let page = URL(string: "https://open.spotify.com/") else { return }
        idsReadAt = Date()
        func text(_ url: URL) async -> String {
            var request = URLRequest(url: url)
            request.setValue(SpotifyWeb.userAgent, forHTTPHeaderField: "User-Agent")
            let (code, data) = await Self.send(request)
            return code == 200 ? String(decoding: data ?? Data(), as: UTF8.self) : ""
        }
        for script in SpotifyCanvasQuery.scriptsIn(await text(page)).prefix(8) {
            guard let url = URL(string: script) else { continue }
            for (name, id) in SpotifyCanvasQuery.idsIn(await text(url)) { ids[name] = id }
        }
        await AppLog.note("spotify canvas: asked the web player for today's ids")
    }

    private static func send(_ request: URLRequest) async -> (Int, Data?) {
        guard !Task.isCancelled, let (data, response) = try? await session.data(for: request) else { return (0, nil) }
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }
}

/// Just enough protobuf (the format Spotify's canvas service speaks) to ask for one song's canvas and read the answer.
enum CanvazProto {
    struct Field {
        let number: Int
        /// set for whole numbers
        let value: UInt64?
        /// set for text and nested messages
        let bytes: Data?
    }

    /// EntityCanvazRequest { entities (1) { entity_uri (1) } }
    static func canvasRequest(uri: String) -> Data {
        message(1, message(1, Data(uri.utf8)))
    }

    /// EntityCanvazResponse { canvases (1) { url (2), ... } }: the first loop that is a video
    static func canvasLink(in data: Data) -> URL? {
        for canvas in fields(data) where canvas.number == 1 {
            guard let inner = canvas.bytes else { continue }
            for field in fields(inner) where field.number == 2 {
                guard let bytes = field.bytes, let link = String(data: bytes, encoding: .utf8),
                      let url = URL(string: link), url.scheme == "https",
                      url.pathExtension.lowercased() == "mp4" else { continue }
                return url
            }
        }
        return nil
    }

    static func message(_ number: Int, _ bytes: Data) -> Data {
        var out = varint(UInt64(number << 3 | 2))
        out.append(varint(UInt64(bytes.count)))
        out.append(bytes)
        return out
    }

    static func varint(_ number: UInt64) -> Data {
        var left = number
        var out = Data()
        repeat {
            var byte = UInt8(left & 0x7F)
            left >>= 7
            if left != 0 { byte |= 0x80 }
            out.append(byte)
        } while left != 0
        return out
    }

    /// the top-level fields of one message; stops quietly at anything broken
    static func fields(_ data: Data) -> [Field] {
        let bytes = [UInt8](data)
        var index = 0
        var out: [Field] = []
        while index < bytes.count {
            guard let key = readVarint(bytes, &index) else { break }
            let number = Int(key >> 3)
            switch key & 7 {
            case 0:
                guard let value = readVarint(bytes, &index) else { return out }
                out.append(Field(number: number, value: value, bytes: nil))
            case 1:
                index += 8
                guard index <= bytes.count else { return out }
            case 2:
                guard let length = readVarint(bytes, &index), length <= UInt64(bytes.count - index) else { return out }
                let end = index + Int(length)
                out.append(Field(number: number, value: nil, bytes: Data(bytes[index..<end])))
                index = end
            case 5:
                index += 4
                guard index <= bytes.count else { return out }
            default:
                return out
            }
        }
        return out
    }

    private static func readVarint(_ bytes: [UInt8], _ index: inout Int) -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count, shift < 64 {
            let byte = bytes[index]
            index += 1
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
        return nil
    }
}
