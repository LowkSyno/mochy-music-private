import Foundation

// One Discord status worked out from the song and the person's settings; nothing here touches the network. The Discord page
// draws its preview from the same object, so what you see there is what your friends see. Android's PresenceActivity,
// PresenceText and LiveLyrics, from Mochy Music by realidkroo.

/// a song as the status needs it
struct DiscordTrack: Equatable, Sendable {
    var id: String
    var title: String
    var artist: String
    var album: String?
    var quality: String?
    var artwork: String?
    /// only YouTube songs have a page to open
    var onYouTube: Bool
    var seconds: Double
    var position: Double
    var speed: Double = 1
    var playing: Bool
    /// lines with a time, for the live lyrics
    var lines: [Line] = []

    struct Line: Equatable, Sendable {
        let time: Double
        let text: String
    }

    var progress: Double { seconds > 0 ? min(max(position / seconds, 0), 1) : 0 }

    /// the line sung `ahead` seconds from now, nil before the first one and in a gap
    func lyric(ahead: Double) -> String? {
        let at = position + ahead * speed
        guard let line = lines.last(where: { $0.time <= at }) else { return nil }
        let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// seconds until the next line, or `most` when none comes sooner
    func nextLyric(ahead: Double, most: Double) -> Double {
        let at = position + ahead * speed
        guard let next = lines.first(where: { $0.time > at }) else { return most }
        return min(max((next.time - at) / max(speed, 0.1), 0.05), most)
    }
}

/// where the line being sung goes on the status
enum DiscordLyricsSpot: String, Codable, CaseIterable, Sendable {
    case off
    /// a line of its own under the artist
    case ownLine
    /// the artist's line, which Discord then also shows beside your name in member and friend lists
    case underName
}

enum DiscordKind: String, Codable, CaseIterable, Sendable {
    case listening, playing

    var number: Int { self == .listening ? 2 : 0 }
    var label: String { self == .listening ? "Listening" : "Playing" }
}

enum DiscordPictureChoice: String, Codable, CaseIterable, Sendable {
    /// the song's canvas, looping
    case canvas
    case artwork
    case spinning
    case custom
    case logo

    var label: String {
        switch self {
        case .canvas: return "Moving cover"
        case .artwork: return "Cover"
        case .spinning: return "Turning record"
        case .custom: return "Your own picture"
        case .logo: return "Mochy logo"
        }
    }
}

enum DiscordBadge: String, Codable, CaseIterable, Sendable {
    case status, logo, off

    var label: String {
        switch self {
        case .status: return "Play and pause"
        case .logo: return "Mochy logo"
        case .off: return "Nothing"
        }
    }
}

/// where a button on the status takes whoever presses it
enum DiscordTarget: String, Codable, CaseIterable, Sendable {
    case youtubeMusic, spotify, appleMusic, tidal, mochy

    var label: String {
        switch self {
        case .youtubeMusic: return "YouTube Music"
        case .spotify: return "Spotify"
        case .appleMusic: return "Apple Music"
        case .tidal: return "Tidal"
        case .mochy: return "Mochy on GitHub"
        }
    }

    func link(for track: DiscordTrack) -> String {
        var plain = CharacterSet.alphanumerics
        plain.insert(charactersIn: "-_.~")
        let words = "\(track.title) \(track.artist)".trimmingCharacters(in: .whitespaces)
            .addingPercentEncoding(withAllowedCharacters: plain) ?? ""
        switch self {
        case .youtubeMusic:
            return track.onYouTube ? "https://music.youtube.com/watch?v=\(track.id)" : "https://music.youtube.com/search?q=\(words)"
        case .spotify: return "https://open.spotify.com/search/\(words)"
        case .appleMusic: return "https://music.apple.com/search?term=\(words)"
        case .tidal: return "https://listen.tidal.com/search?q=\(words)"
        case .mochy: return "https://github.com/realidkroo/Mochy-Music"
        }
    }
}

struct DiscordButton: Codable, Equatable, Sendable {
    var text: String
    var target: DiscordTarget
}

/// everything set on the Discord page; an empty line is left off the status
struct DiscordSettings: Codable, Equatable, Sendable {
    var enabled = true
    var kind = DiscordKind.listening
    var name = "{app}"
    var details = "{name}"
    var state = "{artist}"
    var largeText = ""
    var smallText = "{quality}"
    var picture = DiscordPictureChoice.artwork
    var badge = DiscordBadge.status
    var button1 = DiscordButton(text: "See on YouTube Music", target: .youtubeMusic)
    var button2 = DiscordButton(text: "Open Mochy", target: .mochy)
    var lyrics = DiscordLyricsSpot.off
    /// off the profile the moment the music pauses, instead of staying up for a while
    var clearOnPause = false
    /// seconds between looks at the song
    var refresh = 3.0

    var usesLyrics: Bool {
        lyrics != .off || [name, details, state, largeText, smallText, button1.text, button2.text].contains { $0.contains(DiscordText.lyric) }
    }

    init() {}

    /// the lines and buttons of `other`, the rest stays as it is
    mutating func takeWords(from other: DiscordSettings) {
        name = other.name
        details = other.details
        state = other.state
        largeText = other.largeText
        smallText = other.smallText
        button1 = other.button1
        button2 = other.button2
    }

    /// a setting that came with a later version keeps its default instead of losing all the others
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ into: inout T) {
            if let value = try? box.decode(T.self, forKey: key) { into = value }
        }
        read(.enabled, &enabled)
        read(.kind, &kind)
        read(.name, &name)
        // the old default put the artists in the title; anything typed by hand stays
        if name == "{artist} on {app}" { name = "{app}" }
        read(.details, &details)
        read(.state, &state)
        read(.largeText, &largeText)
        read(.smallText, &smallText)
        read(.picture, &picture)
        read(.badge, &badge)
        read(.button1, &button1)
        read(.button2, &button2)
        read(.lyrics, &lyrics)
        read(.clearOnPause, &clearOnPause)
        read(.refresh, &refresh)
        refresh = min(max(refresh, 1), 10)
    }
}

/// the words that can go in any line, and Discord's length rules
enum DiscordText {
    static let app = "Re:Play"
    static let lyric = "{lyric}"
    /// between lines, in a long instrumental part, or for a song without timed lyrics
    static let noLyric = "♪"

    struct Placeholder {
        let word: String
        let means: String
    }

    static let placeholders = [
        Placeholder(word: "{name}", means: "Song name"), Placeholder(word: "{artist}", means: "Artist name"),
        Placeholder(word: "{album}", means: "Album"), Placeholder(word: "{app}", means: app),
        Placeholder(word: "{quality}", means: "Format and bitrate"), Placeholder(word: lyric, means: "The line being sung"),
    ]

    static func fill(_ template: String, _ track: DiscordTrack, ahead: Double = 0) -> String {
        // the lyric goes in last, so words that happen to contain "{name}" aren't filled in again
        let words = ["{name}": track.title, "{artist}": track.artist, "{album}": track.album ?? "", "{app}": app,
                     "{quality}": track.quality ?? "", lyric: track.lyric(ahead: ahead) ?? noLyric]
        var out = "", rest = Substring(template)
        while let open = rest.firstIndex(of: "{") {
            out += rest[..<open]
            rest = rest[open...]
            if let close = rest.firstIndex(of: "}"), let word = words[String(rest[...close])] {
                out += word
                rest = rest[rest.index(after: close)...]
            } else {
                out.append("{")
                rest = rest.dropFirst()
            }
        }
        return out + rest
    }

    /// a filled-in line as Discord takes it: nil when nothing's left, padded when it's one letter (Discord turns those
    /// down), and cut at its limit, which counts the way UTF-16 does
    static func line(_ template: String, _ track: DiscordTrack, most: Int = 128, ahead: Double = 0) -> String? {
        let text = fill(template, track, ahead: ahead).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if text.isEmpty { return nil }
        if text.utf16.count == 1 { return text + "\u{2800}" }
        guard text.utf16.count > most else { return text }
        var cut = text
        while cut.utf16.count > most - 1 { cut.removeLast() }
        return cut.trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// a status picture before Discord has it: what to show, not yet where it lives
enum DiscordPicture: Equatable, Sendable {
    case web(String)
    /// the play or pause badge, its ring so many twentieths round
    case status(step: Int, playing: Bool)
    case logo
    /// made on the phone and handed to Discord; the still cover stands in until it's there
    case canvas(song: String, still: String?)
    case spinning(song: String, still: String?)
    case custom
    /// a cover that only lives on this phone
    case local(song: String)

    private static let base = "https://raw.githubusercontent.com/realidkroo/Mochy-Music/main/assets/discord/v1"
    static let logoLink = "\(base)/mochy.png"

    /// a web cover and the smaller one to use when it isn't there: YouTube only has the big size for some videos
    static func covers(_ link: String) -> [String] {
        guard link.contains("ytimg.com"), link.contains("maxresdefault") else { return [link] }
        return [link, link.replacingOccurrences(of: "maxresdefault", with: "hqdefault")]
    }

    static func badgeLink(step: Int, playing: Bool) -> String {
        "\(base)/status_\(playing ? "playing" : "paused")_\(step < 10 ? "0" : "")\(step).png"
    }
}

struct DiscordActivity: Equatable, Sendable {
    struct Link: Equatable, Sendable {
        let label: String
        let url: String
    }

    var kind: DiscordKind
    var name: String
    var details: String?
    var detailsLink: String?
    var state: String?
    var large: DiscordPicture
    var largeText: String?
    var small: DiscordPicture?
    var smallText: String?
    /// milliseconds since 1970
    var start: Int?
    var end: Int?
    var buttons: [Link]
    /// beside your name in member and friend lists: the state line instead of the activity's name
    var stateBesideName = false

    /// a status takes a moment to reach other people, so each lyric leaves a little early (a guess, not measured)
    static let lead = 0.4

    /// Whether sending this instead of the other would change anything people can see. The times drift a little with every
    /// look at the player, so only a jump (skipping ahead) counts.
    func looksLike(_ other: DiscordActivity?) -> Bool {
        guard var there = other else { return false }
        func near(_ a: Int?, _ b: Int?) -> Bool {
            if let a, let b { return abs(a - b) < 2500 }
            return a == nil && b == nil
        }
        guard near(start, there.start), near(end, there.end) else { return false }
        there.start = start
        there.end = end
        return self == there
    }

    static func build(_ track: DiscordTrack, _ settings: DiscordSettings, now: Date) -> DiscordActivity {
        func text(_ template: String, _ most: Int = 128) -> String? { DiscordText.line(template, track, most: most, ahead: lead) }
        // a song without timed lyrics keeps its usual lines
        let spot = track.lines.isEmpty ? .off : settings.lyrics
        let sung = spot == .off ? nil : text(DiscordText.lyric)
        let state = text(settings.state), large = text(settings.largeText)
        let times = times(track, settings.kind, now: now)
        return DiscordActivity(
            kind: settings.kind,
            // the name is the one line Discord insists on
            name: text(settings.name) ?? DiscordText.app,
            details: text(settings.details),
            detailsLink: track.onYouTube ? DiscordTarget.youtubeMusic.link(for: track) : nil,
            state: spot == .underName ? sung : state,
            large: picture(settings.picture, track),
            largeText: spot == .off ? large : spot == .ownLine ? sung : large ?? state,
            small: badge(settings.badge, track),
            smallText: text(settings.smallText),
            start: times?.start, end: times?.end,
            buttons: [settings.button1, settings.button2].compactMap { button in
                text(button.text, 32).map { Link(label: $0, url: button.target.link(for: track)) }
            },
            stateBesideName: spot == .underName)
    }

    /// Listening gets a bar from start to end and playing counts up like a game. A paused song gets neither, or Discord
    /// would carry on moving the bar.
    private static func times(_ track: DiscordTrack, _ kind: DiscordKind, now: Date) -> (start: Int, end: Int?)? {
        guard track.playing, track.seconds > 0 else { return nil }
        let speed = max(track.speed, 0.1)
        let start = Int((now.timeIntervalSince1970 - track.position / speed) * 1000)
        return (start, kind == .listening ? start + Int(track.seconds / speed * 1000) : nil)
    }

    private static func picture(_ choice: DiscordPictureChoice, _ track: DiscordTrack) -> DiscordPicture {
        let web = track.artwork.flatMap { $0.hasPrefix("https://") ? $0 : nil }
        switch choice {
        case .canvas: return .canvas(song: track.id, still: web)
        case .spinning: return .spinning(song: track.id, still: web)
        case .artwork: return web.map { .web($0) } ?? .local(song: track.id)
        case .custom: return .custom
        case .logo: return .logo
        }
    }

    private static func badge(_ choice: DiscordBadge, _ track: DiscordTrack) -> DiscordPicture? {
        switch choice {
        case .status: return .status(step: min(max(Int((track.progress * 20).rounded()), 0), 20), playing: track.playing)
        case .logo: return .logo
        case .off: return nil
        }
    }

    /// as Discord's gateway takes it, with the pictures already handed to Discord
    func json(app: String, large: String?, small: String?) -> [String: Any] {
        var out: [String: Any] = ["name": name, "type": kind.number, "application_id": app]
        if let details { out["details"] = details }
        if let detailsLink { out["details_url"] = detailsLink }
        if let state { out["state"] = state }
        if stateBesideName, state != nil { out["status_display_type"] = 1 }
        if let start {
            var times: [String: Any] = ["start": start]
            if let end { times["end"] = end }
            out["timestamps"] = times
        }
        // Discord only shows the small picture next to a big one
        if let large {
            var assets: [String: Any] = ["large_image": large]
            if let largeText { assets["large_text"] = largeText }
            if let small {
                assets["small_image"] = small
                if let smallText { assets["small_text"] = smallText }
            }
            out["assets"] = assets
        }
        if !buttons.isEmpty {
            out["buttons"] = buttons.map(\.label)
            out["metadata"] = ["button_urls": buttons.map(\.url)]
        }
        return out
    }
}

/// When a status may go out: Discord takes five in twenty seconds and closes the connection past that. Quick lyrics go at
/// once while there's room and get spread out as it runs low, instead of five in a row and then a long freeze.
struct DiscordPace {
    private(set) var sent: [Date] = []
    private static let gaps: [Double] = [0, 1, 2, 4, 6]

    mutating func sentOne(_ now: Date) { sent.append(now) }

    /// seconds to wait before the next one
    mutating func wait(refresh: Double, lyrics: Bool, now: Date) -> Double {
        let last = sent.last
        sent.removeAll { now.timeIntervalSince($0) > 20 }
        let gap = lyrics ? Self.gaps[min(sent.count, Self.gaps.count - 1)] : refresh
        let turn = last.map { gap - now.timeIntervalSince($0) } ?? 0
        let burst = sent.count >= 5 ? 20 - now.timeIntervalSince(sent[0]) : 0
        return max(turn, burst, 0)
    }

    /// a line with less left than this would be old by the time anyone reads it: hold on for the next one
    static func hold(untilNext seconds: Double) -> Double { seconds > 0 && seconds < 0.7 ? seconds : 0 }
}

enum DiscordAnswers {
    /// an uploaded picture's name for the status, and when Discord lets it go (hidden in its link, in hex)
    static func attachment(_ data: Data, moving: Bool) -> (asset: String, until: Date)? {
        let json = J(data: data)["attachment"]
        guard let link = json["proxy_url"].string ?? json["url"].string, let parts = URLComponents(string: link),
              parts.scheme == "https", parts.path.count > 1 else { return nil }
        let ends = parts.queryItems?.first { $0.name == "ex" }?.value.flatMap { UInt64($0, radix: 16) }.map { Double($0) }
        // an hour to spare, so a status never points at a picture that just went away
        let until = (ends.map { Date(timeIntervalSince1970: $0) } ?? Date().addingTimeInterval(6 * 3600)).addingTimeInterval(-3600)
        var query = parts.percentEncodedQuery ?? ""
        while query.hasSuffix("&") { query.removeLast() }
        if moving { query += query.isEmpty ? "animated=true" : "&animated=true" }
        return ("mp:" + parts.percentEncodedPath.dropFirst() + (query.isEmpty ? "" : "?" + query), until)
    }

    /// Discord's names for web pictures, in the order they were asked; nil for one it wouldn't take
    static func registered(_ data: Data, count: Int) -> [String?]? {
        let json = J(data: data)
        guard json.raw is [Any] else { return nil }
        return (0..<count).map { json[$0]["external_asset_path"].string.map { "mp:" + $0 } }
    }
}
