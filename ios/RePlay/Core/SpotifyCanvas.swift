import Foundation

/// Spotify Canvas, the short looping video behind a song in Spotify, for when Apple Music has no moving cover. Only with a
/// Spotify sign-in (see SpotifyLink). It finds the song on Spotify, strictly (same title, same artist, within a few seconds
/// of the same length), then asks Spotify's canvas service for that song's loop, the way Mochy's Canvas pack does on
/// Android.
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
            guard let name = row["name"].string, CanvasSources.sameSong(name, wanted: song.title) else { continue }
            let artists = row["artists"].array.compactMap { $0["name"].string }
            guard artists.contains(where: { CanvasSources.sameArtist($0, wanted: song.artist) }) else { continue }
            guard let id = row["id"].string, !id.isEmpty else { continue }
            if let length = row["duration_ms"].double, length > 0, song.duration > 0,
               abs(length / 1000 - Double(song.duration)) > 4 {
                otherLength = otherLength ?? id
                continue
            }
            return .found(id)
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
                let name = row["name"].string ?? ""
                let artists = row["artists"].array.compactMap { $0["name"].string }
                let fits = artists.contains { CanvasSources.sameArtist($0, wanted: ask.artist) }
                    && CanvasSources.sameSong(name, wanted: ask.title)
                guard ask.typed != nil || fits, let id = row["id"].string, !id.isEmpty else { continue }
                asked += 1
                switch await canvas(id: id, token: token) {
                case .found(let url):
                    let picture = row["album"]["images"][0]["url"].string.flatMap { URL(string: $0) }
                    let option = CanvasOption(source: .spotify, url: url, still: picture, title: name)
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

    private func search(_ words: String, token: String) async -> (Int, [J]) {
        guard var parts = URLComponents(string: "https://api.spotify.com/v1/search") else { return (0, []) }
        parts.queryItems = [
            URLQueryItem(name: "q", value: words),
            URLQueryItem(name: "type", value: "track"),
            URLQueryItem(name: "limit", value: "10"),
        ]
        // a "+" left as it is reads as a space on the other end
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = parts.url else { return (0, []) }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (code, data) = await Self.send(request)
        guard code == 200, let data else { return (code == 200 ? 0 : code, []) }
        return (200, J(data: data)["tracks"]["items"].array)
    }

    // MARK: - the canvas itself

    private func canvas(id: String, token: String) async -> Outcome {
        guard let url = URL(string: "https://spclient.wg.spotify.com/canvaz-cache/v0/canvases") else { return .failed }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-protobuf", forHTTPHeaderField: "Content-Type")
        request.setValue("application/protobuf", forHTTPHeaderField: "Accept")
        request.setValue("WebPlayer", forHTTPHeaderField: "App-Platform")
        request.httpBody = CanvazProto.canvasRequest(uri: "spotify:track:\(id)")
        let (code, data) = await Self.send(request)
        guard code == 200, let data else { return Self.outcome(code) }
        return CanvazProto.canvasLink(in: data).map { .found($0) } ?? .nothing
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
