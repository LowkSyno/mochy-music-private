import Foundation

/// More moving covers, from Mochy's Animated Canvas pack on Android, for when Apple Music has none: the album's
/// moving cover through artwork.boidu.dev, then the song's Spotify Canvas (only when you signed in to Spotify in
/// Settings), then Tidal's video cover through the Monochrome servers. Matching is strict on purpose: no moving cover is
/// fine, another song's is a bug.
actor CanvasSources {
    static let shared = CanvasSources()

    /// song id → what was found, nil for nothing, so a song isn't looked up twice
    private var known: [String: URL?] = [:]

    private static let monochrome = [
        "https://eu-central.monochrome.tf/",
        "https://us-west.monochrome.tf/",
        "https://arran.monochrome.tf/",
        "https://api.monochrome.tf/",
    ]

    /// after signing in or out of Spotify, songs are looked up again
    func forget() {
        known.removeAll()
    }

    func find(for song: Song) async -> URL? {
        if let hit = known[song.id] { return hit }
        let album = song.album.flatMap { $0.isEmpty ? nil : $0 }
        var found: URL?
        // in the order picked in Settings → Canvas, skipping the ones switched off
        for source in CanvasOrder.enabled {
            switch source {
            case .apple:
                if let album { found = await Self.boidu(album: album, artist: song.artist) }
            case .tidal:
                found = await Self.tidal(title: song.title, artist: song.artist, album: album, seconds: song.duration)
            case .spotify:
                if await SpotifyLink.shared.canvasReady { found = await SpotifyCanvas.shared.find(for: song) }
            }
            if found != nil { break }
        }
        known[song.id] = found
        if known.count > 400 { known.removeAll() }
        await AppLog.note(found == nil ? "canvas: none" : "canvas: found one")
        return found
    }

    /// an album's moving cover by name, for the album page when Apple Music's own lookup finds none
    static func albumLoop(album: String, artist: String) async -> URL? {
        await boidu(album: album, artist: artist)
    }

    /// an album's moving cover, by album and artist
    private static func boidu(album: String, artist: String) async -> URL? {
        guard let json = await LyricSources.getJSON("https://artwork.boidu.dev/", ["s": album, "a": artist]),
              let link = json["videoUrl"].string, !link.isEmpty,
              let url = URL(string: link), url.scheme == "https" else { return nil }
        return url
    }

    /// Tidal's video cover for the song's album, through the first Monochrome server that answers
    private static func tidal(title: String, artist: String, album: String?, seconds: Int) async -> URL? {
        let query = album.map { "\(artist) - \(title) - \($0)" } ?? "\(artist) - \(title)"
        for base in monochrome {
            guard let json = await LyricSources.getJSON(base + "search/", ["s": query]) else { continue }
            let tracks = json.first("tracks")
            let items = tracks["items"].exists ? tracks["items"].array : json.first("items").array
            for track in items {
                // the song itself only: a loose match once showed another song's canvas by the same artist
                guard let name = track["title"].string, sameSong(name, wanted: title) else { continue }
                let artists = track["artists"].array.compactMap { $0["name"].string }
                guard artists.contains(where: { sameArtist($0, wanted: artist) }) else { continue }
                if let length = track["duration"].double, length > 0, seconds > 0, abs(length - Double(seconds)) > 4 { continue }
                if let cover = track["album"]["videoCover"].string, let url = videoURL(cover) { return url }
            }
            // that server answered; the others would say the same
            return nil
        }
        return nil
    }

    /// "a-b-c-d-e" → Tidal's square mp4 of that video cover
    private static func videoURL(_ id: String) -> URL? {
        let parts = id.split(separator: "-")
        guard parts.count == 5 else { return nil }
        return URL(string: "https://resources.tidal.com/videos/\(parts.joined(separator: "/"))/1280x1280.mp4")
    }

    // MARK: - matching

    private static let otherTake = #"(?i)\b(live|remix|instrumental|acoustic|karaoke|sped up|slowed|nightcore|8d|demo|inst)\b"#

    /// the same title once extras like (feat. X), (2011 Remaster) or "- Radio Edit" are off, and not a live, remix or
    /// other take the wanted title doesn't name
    static func sameSong(_ candidate: String, wanted: String) -> Bool {
        let key = titleKey(candidate)
        guard !key.isEmpty, key == titleKey(wanted) else { return false }
        let candidateTake = candidate.range(of: otherTake, options: .regularExpression) != nil
        let wantedTake = wanted.range(of: otherTake, options: .regularExpression) != nil
        return !candidateTake || wantedTake
    }

    static func sameArtist(_ candidate: String, wanted: String) -> Bool {
        let a = fold(candidate), b = fold(wanted)
        return !a.isEmpty && !b.isEmpty && (a.contains(b) || b.contains(a))
    }

    private static func titleKey(_ title: String) -> String {
        fold(title
            .replacingOccurrences(of: #"\s*[(\[][^)\]]*[)\]]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+[-–—]\s+.*$"#, with: "", options: .regularExpression))
    }

    private static func fold(_ text: String) -> String {
        text.lowercased()
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }
}

/// a place moving covers come from, in Settings → Canvas
enum CanvasSource: String, CaseIterable, Identifiable {
    case apple, tidal, spotify

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apple: "Apple Music"
        case .tidal: "Tidal"
        case .spotify: "Spotify"
        }
    }

    /// the logo in the app's pictures
    var logo: String {
        switch self {
        case .apple: "providerAppleMusic"
        case .tidal: "providerTidal"
        case .spotify: "providerSpotify"
        }
    }
}

/// which canvas sources are asked, and in what order; the first one with a loop wins, like Android's Canvas sheet
enum CanvasOrder {
    static let orderKey = "rp.canvasOrder"
    static let offKey = "rp.canvasOff"

    /// every source in the picked order (Android's default: Apple Music, Tidal, Spotify)
    static var order: [CanvasSource] {
        let saved = (UserDefaults.standard.string(forKey: orderKey) ?? "")
            .split(separator: ",")
            .compactMap { CanvasSource(rawValue: String($0)) }
        var list: [CanvasSource] = []
        for source in saved where !list.contains(source) { list.append(source) }
        for source in CanvasSource.allCases where !list.contains(source) { list.append(source) }
        return list
    }

    static var off: Set<CanvasSource> {
        Set((UserDefaults.standard.string(forKey: offKey) ?? "").split(separator: ",").compactMap { CanvasSource(rawValue: String($0)) })
    }

    /// the ones switched on, in order
    static var enabled: [CanvasSource] {
        let skipped = off
        return order.filter { !skipped.contains($0) }
    }

    static func isOn(_ source: CanvasSource) -> Bool { !off.contains(source) }

    static func save(order: [CanvasSource], off: Set<CanvasSource>) {
        UserDefaults.standard.set(order.map(\.rawValue).joined(separator: ","), forKey: orderKey)
        UserDefaults.standard.set(CanvasSource.allCases.filter { off.contains($0) }.map(\.rawValue).joined(separator: ","), forKey: offKey)
    }
}
