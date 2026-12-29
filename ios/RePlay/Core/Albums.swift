import Foundation
import Observation
import SwiftUI
import UIKit

/// Everything on an album's page, read from YouTube Music's own album page.
struct AlbumPage {
    var id: String
    var title: String
    /// "Album", "Single", "EP"
    var kind: String?
    var year: String?
    /// the album's artists, with their YouTube Music channel ids when YouTube gives them
    var artists: [ArtistRef]
    var about: String?
    var cover: String?
    var explicit: Bool
    var songs: [Song]
    /// "14 songs • 52 minutes", for when the songs don't carry their lengths
    var lengthLine: String?
    /// everyone who sings on it, most songs first
    var featured: [ArtistRef]
    var otherVersions: [MusicList]
    var releasesForYou: [MusicList]

    var coverURL: URL? { Song.sized(cover, 1200) }
    var mainArtist: ArtistRef? { artists.first }
    var seconds: Int { songs.reduce(0) { $0 + $1.duration } }
}

/// Reads an album page (browse id MPREb_…) the way the Android app does.
enum AlbumParse {
    private static let kinds: Set<String> = ["Album", "Single", "EP", "Playlist", "Audiobook"]

    static func page(id: String, _ json: J, fallback list: MusicList) -> AlbumPage {
        var header = json.first("musicResponsiveHeaderRenderer")
        if !header.exists { header = json.first("musicDetailHeaderRenderer") }

        var title = header["title"].runsText.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { title = list.title }

        // "Album • 2016"
        let pieces = header["subtitle"].runsText
            .components(separatedBy: "•")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let kind = pieces.first { kinds.contains($0) }
        let year = pieces.first { $0.count == 4 && Int($0) != nil }
            ?? list.subtitle.components(separatedBy: "•").map { $0.trimmingCharacters(in: .whitespaces) }
                .first { $0.count == 4 && Int($0) != nil }

        // the artist line under the title, every name that links to an artist
        var artists: [ArtistRef] = []
        var artistRuns = header["straplineTextOne"].runs
        if artistRuns.isEmpty { artistRuns = header["subtitle"].runs }
        for run in artistRuns {
            let browse = run["navigationEndpoint"]["browseEndpoint"]
            let name = (run["text"].string ?? "").trimmingCharacters(in: .whitespaces)
            guard let channel = browse["browseId"].string, !name.isEmpty,
                  ArtistParse.pageType(browse) == ArtistParse.artistPage || channel.hasPrefix("UC") else { continue }
            if !artists.contains(where: { $0.id == channel }) {
                artists.append(ArtistRef(id: channel, name: name, subtitle: nil, thumbnail: nil))
            }
        }
        if artists.isEmpty {
            let line = header["straplineTextOne"].runsText.trimmingCharacters(in: .whitespaces)
            let fromCard = list.subtitle.components(separatedBy: "•").map { $0.trimmingCharacters(in: .whitespaces) }
                .first { !$0.isEmpty && !kinds.contains($0) && Int($0) == nil }
            if let name = line.isEmpty ? fromCard : line {
                artists = [ArtistRef(id: "", name: name, subtitle: nil, thumbnail: nil)]
            }
        }
        if !artists.isEmpty, let avatar = ArtistParse.largest(header["straplineThumbnail"]) {
            artists[0].thumbnail = avatar
        }

        var about = header["description"]["musicDescriptionShelfRenderer"]["description"].runsText
        if about.isEmpty { about = header["description"].runsText }
        about = about.trimmingCharacters(in: .whitespacesAndNewlines)

        let cover = ArtistParse.largest(header["thumbnail"]) ?? list.artwork
        let explicit = header.findAll("iconType").contains { $0.string == "MUSIC_EXPLICIT_BADGE" }
        let lengthLine = header["secondSubtitle"].runsText

        // the songs; album rows leave out the cover and often the artist, so those come from the album
        let byline = artists.map(\.name).joined(separator: ", ")
        var songs: [Song] = []
        var counts: [String: (name: String, count: Int, order: Int)] = [:]
        var seen = Set<String>()
        for row in json.findAll("musicResponsiveListItemRenderer") {
            guard var song = YouTube.listSong(row), seen.insert(song.id).inserted else { continue }
            if song.artist.isEmpty { song.artist = byline }
            if song.artwork == nil { song.artwork = cover }
            if song.album == nil { song.album = title }
            songs.append(song)

            // who sings on this song: the album's artists when the row names nobody
            let columns = row["flexColumns"].array.map { $0["musicResponsiveListItemFlexColumnRenderer"]["text"] }
            var singers: [(String, String)] = []
            for column in columns.dropFirst() {
                for run in column.runs {
                    let browse = run["navigationEndpoint"]["browseEndpoint"]
                    guard let channel = browse["browseId"].string, ArtistParse.pageType(browse) == ArtistParse.artistPage,
                          let name = run["text"].string, !name.isEmpty else { continue }
                    singers.append((channel, name))
                }
            }
            if singers.isEmpty { singers = artists.filter { !$0.id.isEmpty }.map { ($0.id, $0.name) } }
            for (channel, name) in singers {
                let kept = counts[channel]
                counts[channel] = (kept?.name ?? name, (kept?.count ?? 0) + 1, kept?.order ?? counts.count)
            }
        }
        let featured = counts
            .sorted { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.value.order < $1.value.order }
            .prefix(10)
            .map { entry in
                ArtistRef(id: entry.key, name: entry.value.name, subtitle: nil,
                          thumbnail: artists.first { $0.id == entry.key }?.thumbnail)
            }

        // "Other versions" and "Releases for you", the cards under the songs
        var otherVersions: [MusicList] = []
        var releasesForYou: [MusicList] = []
        for shelf in YouTube.shelves(in: json) {
            let lists = shelf.items.compactMap { item -> MusicList? in
                if case .list(let list) = item, list.id != id { return list }
                return nil
            }
            guard !lists.isEmpty else { continue }
            if shelf.title.lowercased().contains("version") {
                if otherVersions.isEmpty { otherVersions = lists }
            } else if releasesForYou.isEmpty {
                releasesForYou = lists
            }
        }

        return AlbumPage(id: id, title: title, kind: kind, year: year, artists: artists,
                         about: about.isEmpty ? nil : about, cover: cover, explicit: explicit,
                         songs: songs, lengthLine: lengthLine.isEmpty ? nil : lengthLine, featured: featured,
                         otherVersions: otherVersions, releasesForYou: releasesForYou)
    }

    /// "More by …": every album and single on the artist's page except this one, newest first
    static func moreBy(_ artist: ArtistPage, except albumId: String) -> [MusicList] {
        var seen = Set<String>([albumId])
        var lists: [(list: MusicList, year: Int)] = []
        for shelf in artist.shelves {
            for item in shelf.items {
                guard case .list(let list) = item, list.id.hasPrefix("MPRE"), seen.insert(list.id).inserted else { continue }
                let year = list.subtitle.components(separatedBy: "•")
                    .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                    .first { $0 > 1900 && $0 < 2200 } ?? 0
                lists.append((list, year))
            }
        }
        return lists.enumerated()
            .sorted { $0.element.year != $1.element.year ? $0.element.year > $1.element.year : $0.offset < $1.offset }
            .prefix(16)
            .map { $0.element.list }
    }
}

// MARK: - the page's extras, kept on this phone only

/// How an album's page is dressed up, like Android's AlbumLook: the title (normal, a font, or a picture), and from
/// the ReEditor its artwork, colours, fonts and effects. Every field past the first four came with Act 2, so it's read
/// with a default when missing: looks saved before keep working.
struct AlbumLook: Codable, Equatable {
    enum Mode: String, Codable, CaseIterable { case normal, font, image }
    enum TitleFont: String, Codable, CaseIterable, Identifiable {
        case display, heavy, serif, mono, script
        var id: String { rawValue }
        var label: String {
            switch self {
            case .display: "Display"
            case .heavy: "Heavy"
            case .serif: "Serif"
            case .mono: "Mono"
            case .script: "Script"
            }
        }
    }
    /// how a logo melts into the page: as it is, its black see-through, or its white see-through
    enum LogoBlend: String, Codable, CaseIterable {
        case none, noBlack, noWhite
        var label: String {
            switch self {
            case .none: "Off"
            case .noBlack: "No black"
            case .noWhite: "No white"
            }
        }
    }

    var mode: Mode = .normal
    var font: TitleFont = .display
    /// the picked picture's file name in the app's own folder
    var imageFile: String?
    /// 1 is the normal size
    var size: Double = 1

    // ---- the ReEditor ----
    /// a ReFonts key (a built-in or one added from Files) for the title; nil uses `font`
    var titleFontKey: String?
    /// the logo is a moving GIF
    var logoMoving = false
    var logoBlend: LogoBlend = .none
    /// the page's own artwork, in place of the album's cover
    var artFile: String?
    var artMoving = false
    /// the album's moving cover, when it has one and no artwork of your own is set
    var motion = true
    /// how far the artwork melts into the page: 0 a short fade at the bottom, 1 a long soft one
    var blend: Double = 0.5
    /// colours as 0xAARRGGBB, nil following the artwork: the title, the smaller text, the buttons, the lyrics, the page
    var primary: UInt32?
    var secondary: UInt32?
    var tertiary: UInt32?
    var lyrics: UInt32?
    var background: UInt32?
    /// ReFonts keys for the rest of the page's text and for the lyrics of its songs; nil keeps the app's
    var bodyFont: String?
    var lyricsFont: String?
    // effects on the artwork
    var vignette: Double = 0
    var grain: Double = 0
    var tint: UInt32?
    var tintAmount: Double = 0.5
    /// a slow zoom and pan over the artwork
    var drift = false
    /// the artwork stays put behind the whole page, the songs scrolling over it
    var fullPage = false
    /// the artwork crops to fill its space; off, the whole picture shows on a soft blurred copy of itself
    var artFill = false

    // ---- ReEditor part 2 ----
    /// a cut-in strip: the logo cropped to a thin band, straight or slanted, like a game's cut-in
    enum LogoFrame: String, Codable, CaseIterable {
        case none, strip, slant
        var label: String {
            switch self {
            case .none: "Off"
            case .strip: "Strip"
            case .slant: "Slant"
            }
        }
    }
    /// a YouTube clip as the logo (its video id), looping from logoTrimStart to logoTrimEnd
    var logoVideo: String?
    var logoTrimStart: Double = 0
    var logoTrimEnd: Double?
    /// how long the logo clip runs in seconds, for the trim handles; 0 when unknown
    var logoLength: Double = 0
    /// a YouTube clip as the artwork (a visualizer or a music video), or a song's moving cover loop
    var artVideo: String?
    var artLoop: Song?
    var logoFrame: LogoFrame = .none
    /// the strip's thickness (0.25 to 1 of the logo's height), how far it's zoomed in, and which part shows (-1 to 1)
    var frameThickness: Double = 0.5
    var frameZoom: Double = 1.4
    var frameX: Double = 0
    var frameY: Double = 0

    // ---- ReEditor 2.0 (iPhone) ----
    /// how the title's letters are filled
    enum TitleFill: String, Codable, CaseIterable {
        case plain, gradient, outline, shine
        var label: String {
            switch self {
            case .plain: "Plain"
            case .gradient: "Fade"
            case .outline: "Outline"
            case .shine: "Shine"
            }
        }
    }
    enum Side: String, Codable, CaseIterable { case left, middle, right }
    /// what falls or floats over the artwork
    enum Air: String, Codable, CaseIterable {
        case none, snow, rain, embers, stars, dust, bubbles, petals
        var label: String {
            switch self {
            case .none: "Off"
            case .snow: "Snow"
            case .rain: "Rain"
            case .embers: "Embers"
            case .stars: "Stars"
            case .dust: "Dust"
            case .bubbles: "Bubbles"
            case .petals: "Petals"
            }
        }
        var icon: String {
            switch self {
            case .none: "circle.slash"
            case .snow: "snowflake"
            case .rain: "cloud.rain.fill"
            case .embers: "flame.fill"
            case .stars: "sparkles"
            case .dust: "aqi.medium"
            case .bubbles: "bubbles.and.sparkles.fill"
            case .petals: "leaf.fill"
            }
        }
    }
    enum ButtonShape: String, Codable, CaseIterable {
        case pill, soft, square
        var corner: CGFloat {
            switch self {
            case .pill: 17
            case .soft: 10
            case .square: 3
            }
        }
        var label: String {
            switch self {
            case .pill: "Round"
            case .soft: "Soft"
            case .square: "Sharp"
            }
        }
    }
    enum ButtonFill: String, Codable, CaseIterable {
        case solid, glass, line
        var label: String {
            switch self {
            case .solid: "Solid"
            case .glass: "Glass"
            case .line: "Outline"
            }
        }
    }
    enum RowStyle: String, Codable, CaseIterable {
        case covers, numbers, words, cards
        var label: String {
            switch self {
            case .covers: "Covers"
            case .numbers: "Numbers"
            case .words: "Words"
            case .cards: "Cards"
            }
        }
    }

    /// where the artwork sits: zoomed in, and moved by a part of its frame (-0.5 to 0.5)
    var artZoom: Double = 1
    var artX: Double = 0
    var artY: Double = 0
    // the artwork's light and colour, all 0 when untouched (-1 to 1; blur 0 to 1)
    var light: Double = 0
    var contrast: Double = 0
    var saturation: Double = 0
    var warmth: Double = 0
    var blur: Double = 0
    /// two colours in place of the artwork's own: one for the dark parts, one for the bright ones
    var duoDark: UInt32?
    var duoLight: UInt32?
    var air: Air = .none
    var airAmount: Double = 0.5
    /// the page fades into this further down, and `aura` lets slow light in the page's colours move behind the songs
    var background2: UInt32?
    var aura = false
    var titleFill: TitleFill = .plain
    /// the second colour of a faded title
    var titleColor2: UInt32?
    var titleSide: Side = .left
    var titleCaps = false
    var titleSpacing: Double = 0
    var titleGlow: Double = 0
    var titleTilt: Double = 0
    var buttonShape: ButtonShape = .pill
    var buttonFill: ButtonFill = .solid
    var rowStyle: RowStyle = .covers
    var hideStars = false
    var hideChips = false
    var stickers: [ReSticker] = []

    // ---- ReEditor 3.0 ----
    /// the artwork cut to a shape, standing on a soft copy of itself, and how big the shape is (0.5 to 1.4)
    var artShape: ArtShape = .full
    var artSize: Double = 1
    var artFlip = false
    /// the title moved off its usual place, by parts of the artwork's width and height
    var titleX: Double = 0
    var titleY: Double = 0
    /// how the title comes in when the page opens
    var titleMove: TitleMove = .off
    /// what was drawn on the artwork
    var drawing: [ReStroke] = []
    /// one of the page's songs, played when the page opens; over other music only when `themeOverMusic` says so
    var themeSong: Song?
    var themeOverMusic = false

    enum ArtShape: String, Codable, CaseIterable {
        case full, card, square, circle, arch, wide, heart
        var label: String { self == .full ? "Full" : rawValue.capitalized }
        var icon: String {
            switch self {
            case .full: "arrow.up.left.and.arrow.down.right"
            case .card: "app"
            case .square: "square"
            case .circle: "circle"
            case .arch: "door.left.hand.closed"
            case .wide: "rectangle"
            case .heart: "heart"
            }
        }
        /// its sides next to a plain square's
        var across: Double {
            switch self {
            case .circle: 1.06
            case .arch: 0.86
            case .wide: 1.38
            case .heart: 1.16
            default: 1
            }
        }
        var high: Double {
            switch self {
            case .circle: 1.06
            case .arch: 1.14
            case .wide: 0.84
            case .heart: 1.08
            default: 1
            }
        }
    }

    enum TitleMove: String, Codable, CaseIterable {
        case off, rise, focus, zoom, reveal
        var label: String { rawValue.capitalized }
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AlbumLook()
        mode = try c.decodeIfPresent(Mode.self, forKey: .mode) ?? d.mode
        font = try c.decodeIfPresent(TitleFont.self, forKey: .font) ?? d.font
        imageFile = try c.decodeIfPresent(String.self, forKey: .imageFile)
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? d.size
        titleFontKey = try c.decodeIfPresent(String.self, forKey: .titleFontKey)
        logoMoving = try c.decodeIfPresent(Bool.self, forKey: .logoMoving) ?? d.logoMoving
        logoBlend = (try? c.decodeIfPresent(LogoBlend.self, forKey: .logoBlend)) ?? d.logoBlend
        artFile = try c.decodeIfPresent(String.self, forKey: .artFile)
        artMoving = try c.decodeIfPresent(Bool.self, forKey: .artMoving) ?? d.artMoving
        motion = try c.decodeIfPresent(Bool.self, forKey: .motion) ?? d.motion
        blend = try c.decodeIfPresent(Double.self, forKey: .blend) ?? d.blend
        primary = try c.decodeIfPresent(UInt32.self, forKey: .primary)
        secondary = try c.decodeIfPresent(UInt32.self, forKey: .secondary)
        tertiary = try c.decodeIfPresent(UInt32.self, forKey: .tertiary)
        lyrics = try c.decodeIfPresent(UInt32.self, forKey: .lyrics)
        background = try c.decodeIfPresent(UInt32.self, forKey: .background)
        bodyFont = try c.decodeIfPresent(String.self, forKey: .bodyFont)
        lyricsFont = try c.decodeIfPresent(String.self, forKey: .lyricsFont)
        vignette = try c.decodeIfPresent(Double.self, forKey: .vignette) ?? d.vignette
        grain = try c.decodeIfPresent(Double.self, forKey: .grain) ?? d.grain
        tint = try c.decodeIfPresent(UInt32.self, forKey: .tint)
        tintAmount = try c.decodeIfPresent(Double.self, forKey: .tintAmount) ?? d.tintAmount
        drift = try c.decodeIfPresent(Bool.self, forKey: .drift) ?? d.drift
        fullPage = try c.decodeIfPresent(Bool.self, forKey: .fullPage) ?? d.fullPage
        artFill = try c.decodeIfPresent(Bool.self, forKey: .artFill) ?? d.artFill
        logoVideo = try c.decodeIfPresent(String.self, forKey: .logoVideo)
        logoTrimStart = try c.decodeIfPresent(Double.self, forKey: .logoTrimStart) ?? d.logoTrimStart
        logoTrimEnd = try c.decodeIfPresent(Double.self, forKey: .logoTrimEnd)
        logoLength = try c.decodeIfPresent(Double.self, forKey: .logoLength) ?? d.logoLength
        artVideo = try c.decodeIfPresent(String.self, forKey: .artVideo)
        artLoop = try? c.decodeIfPresent(Song.self, forKey: .artLoop)
        logoFrame = (try? c.decodeIfPresent(LogoFrame.self, forKey: .logoFrame)) ?? d.logoFrame
        frameThickness = try c.decodeIfPresent(Double.self, forKey: .frameThickness) ?? d.frameThickness
        frameZoom = try c.decodeIfPresent(Double.self, forKey: .frameZoom) ?? d.frameZoom
        frameX = try c.decodeIfPresent(Double.self, forKey: .frameX) ?? d.frameX
        frameY = try c.decodeIfPresent(Double.self, forKey: .frameY) ?? d.frameY

        func read<T: Decodable>(_ key: CodingKeys, _ usual: T) -> T {
            guard let found = try? c.decodeIfPresent(T.self, forKey: key) else { return usual }
            return found
        }
        artZoom = read(.artZoom, d.artZoom)
        artX = read(.artX, d.artX)
        artY = read(.artY, d.artY)
        light = read(.light, d.light)
        contrast = read(.contrast, d.contrast)
        saturation = read(.saturation, d.saturation)
        warmth = read(.warmth, d.warmth)
        blur = read(.blur, d.blur)
        duoDark = try? c.decodeIfPresent(UInt32.self, forKey: .duoDark)
        duoLight = try? c.decodeIfPresent(UInt32.self, forKey: .duoLight)
        air = read(.air, d.air)
        airAmount = read(.airAmount, d.airAmount)
        background2 = try? c.decodeIfPresent(UInt32.self, forKey: .background2)
        aura = read(.aura, d.aura)
        titleFill = read(.titleFill, d.titleFill)
        titleColor2 = try? c.decodeIfPresent(UInt32.self, forKey: .titleColor2)
        titleSide = read(.titleSide, d.titleSide)
        titleCaps = read(.titleCaps, d.titleCaps)
        titleSpacing = read(.titleSpacing, d.titleSpacing)
        titleGlow = read(.titleGlow, d.titleGlow)
        titleTilt = read(.titleTilt, d.titleTilt)
        buttonShape = read(.buttonShape, d.buttonShape)
        buttonFill = read(.buttonFill, d.buttonFill)
        rowStyle = read(.rowStyle, d.rowStyle)
        hideStars = read(.hideStars, d.hideStars)
        hideChips = read(.hideChips, d.hideChips)
        stickers = read(.stickers, d.stickers)
        artShape = read(.artShape, d.artShape)
        artSize = read(.artSize, d.artSize)
        artFlip = read(.artFlip, d.artFlip)
        titleX = read(.titleX, d.titleX)
        titleY = read(.titleY, d.titleY)
        titleMove = read(.titleMove, d.titleMove)
        drawing = read(.drawing, d.drawing)
        themeSong = try? c.decodeIfPresent(Song.self, forKey: .themeSong)
        themeOverMusic = read(.themeOverMusic, d.themeOverMusic)
    }

    /// any effect on the artwork at all
    var hasEffects: Bool { vignette > 0 || grain > 0 || tint != nil || drift }
    /// artwork of your own in place of the album's cover: a picture or GIF, a YouTube clip, or a song's loop
    var hasOwnArt: Bool { artFile != nil || artVideo != nil || artLoop != nil }
    /// a logo to show: a picture, a GIF or a YouTube clip
    var hasLogo: Bool { imageFile != nil || logoVideo != nil }
    /// the artwork's light or colours were changed
    var isGraded: Bool {
        light != 0 || contrast != 0 || saturation != 0 || warmth != 0 || blur > 0 || (duoDark != nil && duoLight != nil)
    }
    /// something other than one flat colour behind the songs, so the artwork has to melt into it see-through
    var livePage: Bool { background2 != nil || aura }

    /// this page dressed in another look's colours, fonts and effects, keeping its own logo, artwork and stickers
    func dressed(in c: AlbumLook) -> AlbumLook {
        var n = c
        n.imageFile = imageFile
        n.logoMoving = logoMoving
        n.logoBlend = logoBlend
        n.logoVideo = logoVideo
        n.logoTrimStart = logoTrimStart
        n.logoTrimEnd = logoTrimEnd
        n.logoLength = logoLength
        n.logoFrame = logoFrame
        n.frameThickness = frameThickness
        n.frameZoom = frameZoom
        n.frameX = frameX
        n.frameY = frameY
        n.artFile = artFile
        n.artMoving = artMoving
        n.artVideo = artVideo
        n.artLoop = artLoop
        n.motion = motion
        n.artZoom = artZoom
        n.artX = artX
        n.artY = artY
        n.stickers = stickers
        n.artFlip = artFlip
        n.drawing = drawing
        n.themeSong = themeSong
        n.themeOverMusic = themeOverMusic
        if mode == .image {
            n.mode = .image
            n.font = font
            n.titleFontKey = titleFontKey
            n.size = size
        } else if c.mode == .image {
            n.mode = .normal
            n.size = 1
        }
        return n
    }
}

/// something stuck on the artwork: words, a symbol, or a picture. Where it sits is a part of the artwork's width and
/// height, so it's in the same place on every iPhone.
struct ReSticker: Codable, Equatable, Identifiable {
    enum Kind: String, Codable { case words, symbol, picture }
    var id = UUID().uuidString
    var kind: Kind
    /// the words, the symbol's name, or the picture's file name
    var value: String
    var font: String?
    var color: UInt32 = 0xFFFF_FFFF
    var x: Double = 0.5
    var y: Double = 0.4
    var scale: Double = 1
    var angle: Double = 0
    var glow = false
    /// how it moves by itself; nil is still (and what stickers from before this have)
    var move: Move?

    enum Move: String, Codable, CaseIterable {
        case still, float, pulse, spin, wiggle
        var label: String { rawValue.capitalized }
    }
}

/// one line drawn on the artwork. `points` go x, y, x, y..., as parts of the artwork's width and height, so it sits in
/// the same place on every iPhone; `size` is its width in points. The same shape as Android's.
struct ReStroke: Codable, Equatable {
    enum Brush: String, Codable, CaseIterable {
        case pen = "PEN", marker = "MARKER", neon = "NEON", spray = "SPRAY"
        var label: String { rawValue.capitalized }
        var icon: String {
            switch self {
            case .pen: "pencil.tip"
            case .marker: "highlighter"
            case .neon: "lightbulb.max.fill"
            case .spray: "aqi.medium"
            }
        }
    }
    var points: [Double]
    var color: UInt32 = 0xFFFF_FFFF
    var size: Double = 6
    var brush: Brush = .pen

    /// enough for a real drawing, and light enough to draw
    static let most = 160
    static let mostPoints = 700

    /// the line nearest a spot, for the rubber: it takes whole lines. `tall` is the artwork's height next to its width.
    static func nearest(_ lines: [ReStroke], x: Double, y: Double, tall: Double = 1.3) -> Int? {
        var best: Int?
        var least = 0.045
        for (i, line) in lines.enumerated() {
            for k in 0..<(line.points.count / 2) {
                let dx = line.points[k * 2] - x, dy = (line.points[k * 2 + 1] - y) * tall
                let d = (dx * dx + dy * dy).squareRoot()
                if d <= least {
                    least = d
                    best = i
                }
            }
        }
        return best
    }
}

/// what a page can be, and the key its look is kept under
enum RePageKind: String, Codable, CaseIterable {
    case album, artist, playlist
    var label: String { rawValue.capitalized }
    var many: String { label + "s" }
    /// albums keep the plain id they always had
    func key(_ id: String) -> String { self == .album ? id : "\(rawValue):\(id)" }
}

/// what a dressed-up page is called, and where it opens
struct RePageInfo: Codable, Equatable, Identifiable {
    var key: String
    var pageId: String
    var kind: RePageKind
    var title: String
    var by = ""
    var cover: String?
    var at = Date()
    var id: String { key }
}

extension Color {
    /// a colour stored as 0xAARRGGBB, like Android keeps them
    init(argb: UInt32) {
        self.init(.sRGB,
                  red: Double((argb >> 16) & 0xFF) / 255,
                  green: Double((argb >> 8) & 0xFF) / 255,
                  blue: Double(argb & 0xFF) / 255,
                  opacity: Double((argb >> 24) & 0xFF) / 255)
    }

    /// this colour as 0xAARRGGBB
    var argb: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        return byte(a) << 24 | byte(r) << 16 | byte(g) << 8 | byte(b)
    }
}

/// Album looks and song stars, each in a small file of its own (never the library), like the Android app.
@MainActor
@Observable
final class AlbumExtras {
    static let shared = AlbumExtras()

    private(set) var looks: [String: AlbumLook] = [:]
    /// 1 to 5 stars per song id
    private(set) var stars: [String: Int] = [:]
    /// albums saved as a playlist from their page: album id → playlist id
    private(set) var saved: [String: String] = [:]
    /// the songs of dressed-up albums: song id → album id, so their lyrics take the album's font and colour
    private(set) var songAlbums: [String: String] = [:]
    /// what every dressed-up page is called and where it opens, for My pages
    private(set) var pages: [String: RePageInfo] = [:]

    private struct Stored: Codable {
        var looks: [String: AlbumLook] = [:]
        var stars: [String: Int] = [:]
        var saved: [String: String] = [:]
        var songAlbums: [String: String]? = nil
        var pages: [String: RePageInfo]? = nil
    }

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("AlbumExtras", isDirectory: true)
    }
    private static var file: URL { folder.appendingPathComponent("album_extras.json") }

    private init() {
        if let data = try? Data(contentsOf: Self.file), let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            looks = stored.looks
            stars = stored.stars
            saved = stored.saved
            songAlbums = stored.songAlbums ?? [:]
            pages = stored.pages ?? [:]
        }
    }

    /// the look of the album a song belongs to, when that album was dressed up
    func look(forSong songId: String) -> AlbumLook? {
        songAlbums[songId].flatMap { looks[$0] }
    }

    /// remembers which songs are on a dressed-up album (called when its page loads or its look changes)
    func remember(songs: [Song], of albumId: String) {
        guard looks[albumId] != nil else { return }
        var changed = false
        for song in songs where songAlbums[song.id] != albumId {
            songAlbums[song.id] = albumId
            changed = true
        }
        if changed { save() }
    }

    func look(_ albumId: String) -> AlbumLook { looks[albumId] ?? AlbumLook() }

    /// remembers what a page is called once it has a look, and forgets it when the look is gone
    func keep(_ info: RePageInfo) {
        pages[info.key] = looks[info.key] == nil ? nil : info
        save()
    }

    /// takes a page's look off, with its pictures
    func undress(_ key: String) {
        setLook(nil, for: key, sweep: false)
        pages[key] = nil
        sweepMedia(for: key)
        save()
    }

    /// every dressed-up page, the newest first. Pages from before My pages have no name kept, so a song of theirs in the
    /// library lends one.
    func dressedPages() -> [RePageInfo] {
        looks.keys.map { key in
            if let known = pages[key] { return known }
            let song = LibraryContent.songs.first { songAlbums[$0.id] == key }
            return RePageInfo(key: key, pageId: key, kind: .album, title: song?.album ?? "Album", by: song?.artist ?? "",
                              cover: song?.artworkLarge?.absoluteString, at: .distantPast)
        }
        .sorted { $0.at == $1.at ? $0.key < $1.key : $0.at > $1.at }
    }

    /// nil puts the title back to normal and deletes its picture
    /// `sweep` off keeps replaced pictures on disk, so the ReEditor's undo can bring them back; it cleans up with
    /// sweepMedia when it closes
    func setLook(_ look: AlbumLook?, for albumId: String, sweep: Bool = true) {
        let old = looks[albumId]
        if let look, look != AlbumLook() { looks[albumId] = look } else { looks[albumId] = nil }
        guard sweep else {
            save()
            return
        }
        if let file = old?.imageFile, file != look?.imageFile {
            try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(file))
        }
        if let file = old?.artFile, file != look?.artFile, file != look?.imageFile {
            try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(file))
        }
        save()
    }

    /// deletes this album's kept pictures that no look uses any more (left behind by the ReEditor's undo history)
    func sweepMedia(for albumId: String) {
        let safe = albumId.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        var used = Set<String>()
        for look in looks.values {
            if let file = look.imageFile { used.insert(file) }
            if let file = look.artFile { used.insert(file) }
            for sticker in look.stickers where sticker.kind == .picture { used.insert(sticker.value) }
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path)) ?? []
        for name in names where name.hasPrefix(safe + "_") && !used.contains(name)
            && (name.hasSuffix(".png") || name.hasSuffix(".gif")) {
            try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(name))
            media[name] = nil
            pictures[name] = nil
        }
    }

    /// keeps a picked picture, shrunk to at most 1200 wide, and gives back its file name
    func keepPicture(_ data: Data, for albumId: String) -> String? {
        guard let image = UIImage(data: data) else { return nil }
        let width = min(image.size.width, 1200)
        let height = image.size.height * width / max(image.size.width, 1)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let shrunk = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        guard let png = shrunk.pngData() else { return nil }
        let safe = albumId.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        // a new name each time, so an old copy is never shown from a cache
        let name = "\(safe)_\(Int(Date().timeIntervalSince1970 * 1000)).png"
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try png.write(to: Self.folder.appendingPathComponent(name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    /// keeps a picked logo or artwork: a GIF as it is (so it keeps moving), anything else as a shrunk still.
    /// Gives back its file name and whether it moves; nil when it couldn't be read or is too big
    func keepMedia(_ data: Data, for albumId: String, tag: String) -> (file: String, moving: Bool)? {
        if ProfileMedia.moves(data) {
            guard data.count <= 20 * 1024 * 1024 else { return nil }
            let safe = albumId.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
            let name = "\(safe)_\(tag)_\(Int(Date().timeIntervalSince1970 * 1000)).gif"
            do {
                try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                try data.write(to: Self.folder.appendingPathComponent(name), options: .atomic)
                return (name, true)
            } catch {
                return nil
            }
        }
        return keepPicture(data, for: albumId).map { ($0, false) }
    }

    /// a kept file's bytes, for a moving one
    func mediaData(_ name: String?) -> Data? {
        guard let name else { return nil }
        if let kept = media[name] { return kept }
        let data = try? Data(contentsOf: Self.folder.appendingPathComponent(name))
        if let data { media[name] = data }
        return data
    }

    @ObservationIgnored private var media: [String: Data] = [:]
    @ObservationIgnored private var pictures: [String: UIImage] = [:]

    func picture(_ name: String?) -> UIImage? {
        guard let name else { return nil }
        if let kept = pictures[name] { return kept }
        let image = UIImage(contentsOfFile: Self.folder.appendingPathComponent(name).path)
        if let image { pictures[name] = image }
        return image
    }

    /// 0 clears the song's stars
    func rate(_ songId: String, _ value: Int) {
        stars[songId] = value <= 0 ? nil : min(value, 5)
        save()
    }

    func savedPlaylist(for albumId: String) -> String? {
        guard let id = saved[albumId], Library.shared.playlist(id) != nil else { return nil }
        return id
    }

    /// saves the album as a playlist, or takes that playlist away again
    func toggleSaved(_ page: AlbumPage) {
        if let id = savedPlaylist(for: page.id) {
            Library.shared.deletePlaylist(id)
            saved[page.id] = nil
        } else {
            saved[page.id] = Library.shared.createPlaylist(page.title, with: page.songs).id
        }
        save()
    }

    private func save() {
        let stored = Stored(looks: looks, stars: stars, saved: saved, songAlbums: songAlbums, pages: pages)
        guard let data = try? JSONEncoder().encode(stored) else { return }
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }
}
