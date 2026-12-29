// How Spotify's web player asks for a song and its canvas, and how its answers read; nothing here touches the network.
// Ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord
import Foundation

enum SpotifyCanvasQuery {
    static let address = "https://api-partner.spotify.com/pathfinder/v2/query"
    static let searchAddress = "https://api-partner.spotify.com/pathfinder/v1/query"
    static let canvas = "canvas"
    static let search = "searchTracks"

    /// the questions' ids in early 2026; the ones the player uses today are read from its own scripts
    static let knownIds = [
        canvas: "575138ab27cd5c1b3e54da54d0a7cc8d85485402de26340c2145f0f6bb5e7a9f",
        search: "bc1ca2fcd0ba1013a0fc88e6cc4f190af501851e3dafd3e1ef85840297694428",
    ]

    enum Answer: Equatable {
        case found(URL)
        /// the song has none, or one that isn't a plain video
        case empty
        /// the question itself didn't work
        case failed
    }

    /// a song as either of Spotify's searches describes it
    struct Track {
        let id: String
        let name: String
        let artists: [String]
        /// 0 when it doesn't say
        let seconds: Double
        let picture: URL?
    }

    static func canvasVariables(_ track: String) -> [String: Any] { ["trackUri": "spotify:track:\(track)"] }

    static func searchVariables(_ words: String) -> [String: Any] {
        ["searchTerm": words, "offset": 0, "limit": 10, "numberOfTopResults": 5,
         "includeAudiobooks": false, "includePreReleases": false, "includeAuthors": false]
    }

    static func extensions(_ id: String) -> [String: Any] { ["persistedQuery": ["version": 1, "sha256Hash": id] as [String: Any]] }

    static func body(_ name: String, id: String, _ variables: [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: ["operationName": name, "variables": variables, "extensions": extensions(id)])
    }

    static func text(_ object: [String: Any]) -> String? {
        (try? JSONSerialization.data(withJSONObject: object)).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func idIsOld(_ data: Data) -> Bool {
        String(decoding: data, as: UTF8.self).range(of: "PersistedQueryNotFound", options: .caseInsensitive) != nil
    }

    static func canvasIn(_ data: Data) -> Answer {
        let json = J(data: data)["data"]
        guard json.exists else { return .failed }
        guard let link = json["trackUnion"]["canvas"]["url"].string, let url = URL(string: link),
              url.scheme == "https", url.pathExtension.lowercased() == "mp4" else { return .empty }
        return .found(url)
    }

    static func tracksIn(_ data: Data) -> [Track]? {
        let list = J(data: data)["data"]["searchV2"]["tracksV2"]
        guard list.exists else { return nil }
        return list["items"].array.compactMap { row in
            let track = row["item"]["data"]
            guard let id = track["id"].string ?? track["uri"].string?.components(separatedBy: ":").last, !id.isEmpty,
                  let name = track["name"].string else { return nil }
            let pictures = track["albumOfTrack"]["coverArt"]["sources"].array
            return Track(id: id, name: name,
                         artists: track["artists"]["items"].array.compactMap { $0["profile"]["name"].string },
                         seconds: (track["duration"]["totalMilliseconds"].double ?? 0) / 1000,
                         picture: pictures.first?["url"].string.flatMap { URL(string: $0) })
        }
    }

    /// the same out of Spotify's public search
    static func publicTracksIn(_ data: Data) -> [Track] {
        J(data: data)["tracks"]["items"].array.compactMap { row in
            guard let id = row["id"].string, !id.isEmpty, let name = row["name"].string else { return nil }
            return Track(id: id, name: name, artists: row["artists"].array.compactMap { $0["name"].string },
                         seconds: (row["duration_ms"].double ?? 0) / 1000,
                         picture: row["album"]["images"][0]["url"].string.flatMap { URL(string: $0) })
        }
    }

    // MARK: - the ids in use today

    static func scriptsIn(_ page: String) -> [String] {
        var seen = Set<String>()
        return groups(#"(https://open(?:-exp)?\.spotifycdn\.com/cdn/build/(?:web-player|mobile-web-player)/[A-Za-z0-9._~-]+\.js)"#, in: page)
            .compactMap(\.first).filter { seen.insert($0).inserted }
    }

    static func idsIn(_ script: String) -> [String: String] {
        var out: [String: String] = [:]
        for pair in groups(#"["'](\w+)["']\s*,\s*["']query["']\s*,\s*["']([0-9a-f]{64})["']"#, in: script)
        where pair.count == 2 && (pair[0] == canvas || pair[0] == search) {
            out[pair[0]] = pair[1]
        }
        return out
    }

    private static func groups(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
        }
    }
}
