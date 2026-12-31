import Foundation

/// One song. `id` is the YouTube video id, the same id the Android app puts in your friends status,
/// so "play along" works across iPhone and Android.
struct Song: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var artist: String
    var album: String? = nil
    var artwork: String? = nil
    /// seconds, 0 when unknown
    var duration: Int = 0

    /// a sharper cover than the tiny one YouTube lists
    var artworkLarge: URL? {
        Song.sized(artwork, 720) ?? (MyFiles.isFile(id) ? nil : URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg"))
    }

    /// the sharpest covers to try for the lock screen, best first: a big square cover, or a video still to crop square
    var artworkCandidates: [URL] {
        var out: [URL] = []
        if let raw = artwork, ["googleusercontent.com", "ggpht.com", "mzstatic.com", "dzcdn.net"].contains(where: { raw.contains($0) }) {
            if let huge = Song.sized(raw, 1500) { out.append(huge) }
        }
        out.append(contentsOf: ["maxresdefault", "sddefault", "hqdefault"].compactMap { URL(string: "https://i.ytimg.com/vi/\(id)/\($0).jpg") })
        if let large = artworkLarge, !out.contains(large) { out.append(large) }
        return out
    }

    var artworkSmall: URL? {
        Song.sized(artwork, 226) ?? (MyFiles.isFile(id) ? nil : URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg"))
    }

    /// the video's own still, for a cover that's gone
    var artworkSpare: URL? { MyFiles.isFile(id) ? nil : URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg") }

    var durationText: String { duration > 0 ? Song.clock(Double(duration)) : "" }

    var shareURL: URL? { URL(string: "https://music.youtube.com/watch?v=\(id)") }

    static func sized(_ raw: String?, _ px: Int) -> URL? {
        guard var s = raw, !s.isEmpty else { return nil }
        if s.hasPrefix("//") { s = "https:" + s }
        // googleusercontent covers carry their size at the end ("=w60-h60-l90-rj")
        if s.contains("googleusercontent.com") || s.contains("ggpht.com") {
            if let eq = s.lastIndex(of: "=") {
                s = String(s[..<eq]) + "=w\(px)-h\(px)-l90-rj"
            }
        }
        // Apple Music covers ("…/1200x1200bb.jpg") come in any size asked for
        if s.contains("mzstatic.com") {
            s = s.replacingOccurrences(of: #"/\d+x\d+bb\."#, with: "/\(px)x\(px)bb.", options: .regularExpression)
        }
        // Deezer's ("…/1000x1000-000000-80-0-0.jpg") in a few set sizes
        if s.contains("dzcdn.net") {
            let side = px <= 250 ? 250 : px <= 500 ? 500 : 1000
            s = s.replacingOccurrences(of: #"/\d+x\d+-"#, with: "/\(side)x\(side)-", options: .regularExpression)
        }
        return URL(string: s)
    }

    /// Which size of a cover fills a square this many pixels wide: a few set sizes, so the same cover isn't fetched in ten
    static func coverStep(_ px: Double) -> Int {
        px <= 240 ? 226 : px <= 600 ? 544 : px <= 960 ? 900 : 1400
    }

    /// the links to try for a cover shown at this size, the sharpest first and the one that was given last
    static func covers(for url: URL, step: Int) -> [URL] {
        let raw = url.absoluteString
        if raw.contains("i.ytimg.com/vi/") {
            // a video's still: the big one is there for most videos, and has no black bars
            let big = raw.replacingOccurrences(of: #"/[a-z0-9]*default\.jpg.*$"#, with: "/maxresdefault.jpg", options: .regularExpression)
            guard step > 226, big != raw, let sharp = URL(string: big) else { return [url] }
            return [sharp, url]
        }
        guard ["googleusercontent.com", "ggpht.com", "mzstatic.com", "dzcdn.net"].contains(where: { raw.contains($0) }),
              let sharp = sized(raw, step), sharp != url else { return [url] }
        return [sharp, url]
    }

    static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// "3:41" or "1:02:03" to seconds
    static func seconds(_ text: String) -> Int? {
        let parts = text.split(separator: ":").map { Int($0) }
        guard parts.count >= 2, parts.count <= 3, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }
}

/// A playlist you made on this phone.
struct Playlist: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var songs: [Song] = []
    var created: Date = Date()
    var updated: Date = Date()
    /// the service it was imported from (an ImportSource), for the Library's Imported page; nil if you made it here
    var importedFrom: String? = nil
    /// imported from an album link rather than a playlist
    var importedAlbum: Bool? = nil

    /// the first few covers, for the mosaic
    var covers: [URL] { Array(songs.prefix(4).compactMap(\.artworkSmall)) }
    var seconds: Int { songs.reduce(0) { $0 + $1.duration } }

    var detail: String {
        let count = songs.count == 1 ? "1 song" : "\(songs.count) songs"
        let minutes = seconds / 60
        guard minutes > 0 else { return count }
        return minutes >= 60 ? "\(count) • \(minutes / 60) hr \(minutes % 60) min" : "\(count) • \(minutes) min"
    }
}

/// An album or playlist card on the home page; opening it lists its songs.
struct MusicList: Hashable, Identifiable {
    var id: String          // browse id
    var title: String
    var subtitle: String
    var artwork: String?
    var artworkURL: URL? { Song.sized(artwork, 400) }
}

enum ShelfItem: Hashable, Identifiable {
    case song(Song)
    case list(MusicList)

    var id: String {
        switch self {
        case .song(let s): return "s:" + s.id
        case .list(let c): return "c:" + c.id
        }
    }
}

struct Shelf: Hashable, Identifiable {
    var id: String { title }
    var title: String
    var items: [ShelfItem]

    var songs: [Song] {
        items.compactMap { if case .song(let s) = $0 { return s } else { return nil } }
    }
}

/// A playable link for one song.
struct Stream: Sendable {
    var url: URL
    var userAgent: String
    var client: String
    var isHLS = false
    /// how long the audio really is in seconds, by YouTube's own count; the phone's guess from the file can run long
    var length: Double? = nil
    /// what the player's badge says about the sound: "AAC 129k", "AAC", "FLAC Lossless", …
    var quality: String? = nil
    /// asked for through the proxy (Proxy → Only for blocked songs), so the sound has to come through it too
    var proxied = false
    /// the upload really playing, when the song's own one is refused (StandIns)
    var standIn: String? = nil
    /// it was only just found, so the player says so once
    var newStandIn = false
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

/// How much a song gets played: all time, and "heat", which halves every week so it shows what's on repeat now.
struct PlayStat: Codable, Hashable {
    var song: Song
    var count: Int
    var heat: Double
    var first: Date
    var last: Date

    func heat(at now: Date) -> Double {
        let weeks = max(now.timeIntervalSince(last), 0) / (7 * 86_400)
        return heat * pow(0.5, weeks)
    }
}
