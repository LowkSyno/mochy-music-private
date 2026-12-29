import Foundation

/// A link to an artist's page; id is YouTube Music's channel id for them (UC…)
struct ArtistRef: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    /// "34M monthly audience", "12M subscribers"…
    var subtitle: String?
    var thumbnail: String?

    var artworkURL: URL? { Song.sized(thumbnail, 400) }
}

/// Everything on an artist's page.
struct ArtistPage {
    var artist: ArtistRef
    /// the wide photo at the top
    var banner: String?
    var about: String?
    var topSongs: [Song]
    /// "See all" under the top songs: a playlist of every song
    var allSongs: MusicList?
    /// albums, singles, videos, featured on, playlists
    var shelves: [Shelf]
    var similar: [ArtistRef]
    /// YouTube Music's own radio and shuffle for the artist
    var radioId: String?
    var shuffleId: String?
    /// "40.5M subscribers" and "251M monthly audience", each when YouTube shows it
    var subscribers: String? = nil
    var monthly: String? = nil

    var bannerURL: URL? { banner.flatMap(URL.init(string:)) ?? artist.artworkURL }
}

/// What a search finds besides songs.
struct SearchFinds {
    var top: ArtistRef?
    var artists: [ArtistRef] = []
    var albums: [MusicList] = []
    var playlists: [MusicList] = []
    /// the big card's title, when YouTube put a song or album on it
    var cardSong: String?
    /// what YouTube searched for in place of what was typed ("Showing results for …")
    var corrected: String?
    /// what it thinks was meant, though it searched for what was typed ("Did you mean …")
    var meant: String?
}

/// Reads YouTube Music's artist pages and the artist and album rows in search.
enum ArtistParse {
    static let artistPage = "MUSIC_PAGE_TYPE_ARTIST"

    static func pageType(_ browse: J) -> String {
        browse["browseEndpointContextSupportedConfigs"]["browseEndpointContextMusicConfig"]["pageType"].string ?? ""
    }

    static func largest(_ node: J) -> String? {
        node.first("thumbnails").array.last?["url"].string
    }

    /// "Artist • 34M monthly audience" → "34M monthly audience"
    static func subtitle(_ runs: [J], dropping kinds: Set<String>) -> String? {
        let pieces = runs.compactMap { $0["text"].string }.joined()
            .components(separatedBy: " • ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !kinds.contains($0) }
        return pieces.isEmpty ? nil : pieces.joined(separator: " • ")
    }

    static func finds(in json: J) -> SearchFinds {
        var finds = SearchFinds()
        var seenArtists = Set<String>(), seenAlbums = Set<String>()

        // the big "top result" card
        let card = json.first("musicCardShelfRenderer")
        if card.exists {
            let titleRun = card["title"].runs.first ?? J(nil)
            let browse = titleRun["navigationEndpoint"]["browseEndpoint"]
            if let id = browse["browseId"].string, pageType(browse) == artistPage {
                let name = card["title"].runsText
                finds.top = ArtistRef(id: id, name: name, subtitle: subtitle(card["subtitle"].runs, dropping: ["Artist"]),
                                      thumbnail: largest(card["thumbnail"]))
                seenArtists.insert(id)
            } else {
                finds.cardSong = card["title"].runsText
            }
        }
        // YouTube fixed the spelling, or offers to
        let fixed = json.first("showingResultsForRenderer")
        finds.corrected = [fixed["correctedQuery"].runsText].first { !$0.isEmpty }
        finds.meant = [json.first("didYouMeanRenderer")["correctedQuery"].runsText].first { !$0.isEmpty }

        for row in json.findAll("musicResponsiveListItemRenderer") {
            let browse = row["navigationEndpoint"]["browseEndpoint"]
            guard let id = browse["browseId"].string else { continue }
            let columns = row["flexColumns"].array.map { $0["musicResponsiveListItemFlexColumnRenderer"]["text"] }
            guard let title = columns.first?.runsText, !title.isEmpty else { continue }
            let second = columns.count > 1 ? columns[1].runs : []
            switch pageType(browse) {
            case artistPage:
                guard seenArtists.insert(id).inserted else { continue }
                finds.artists.append(ArtistRef(id: id, name: title, subtitle: subtitle(second, dropping: ["Artist"]),
                                               thumbnail: largest(row["thumbnail"])))
            case "MUSIC_PAGE_TYPE_ALBUM":
                guard seenAlbums.insert(id).inserted else { continue }
                finds.albums.append(MusicList(id: id, title: title, subtitle: subtitle(second, dropping: ["Album"]) ?? "",
                                              artwork: largest(row["thumbnail"])))
            case "MUSIC_PAGE_TYPE_PLAYLIST":
                guard seenAlbums.insert(id).inserted else { continue }
                finds.playlists.append(MusicList(id: id, title: title, subtitle: subtitle(second, dropping: ["Playlist"]) ?? "",
                                                 artwork: largest(row["thumbnail"])))
            default:
                continue
            }
        }
        if let top = finds.top {
            finds.artists.removeAll { $0.id == top.id }
        }
        return finds
    }

    /// the same finds with the artist that was really typed on top, or none (SearchRank)
    static func ranked(_ found: SearchFinds, typed: String, songs: [Song], sure: Bool) -> SearchFinds {
        var finds = found
        let all = [found.top].compactMap { $0 } + found.artists
        finds.top = SearchRank.top(typed: typed, corrected: found.corrected, card: found.top, cardSong: found.cardSong, artists: found.artists,
                                   songs: songs, sure: sure)
        finds.artists = all.filter { $0.id != finds.top?.id }
        return finds
    }

    static func page(id: String, _ json: J) -> ArtistPage? {
        var header = json["header"].first("musicImmersiveHeaderRenderer")
        if !header.exists { header = json["header"].first("musicVisualHeaderRenderer") }
        if !header.exists { header = json.first("musicImmersiveHeaderRenderer") }
        let name = header["title"].runsText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }

        let banner = largest(header["thumbnail"]) ?? largest(header["foregroundThumbnail"])
        let monthly = header["monthlyListenerCount"].runsText
        let subscribers = header.first("subscriberCountText").runsText
        var audience = monthly
        if audience.isEmpty, !subscribers.isEmpty { audience = "\(subscribers) subscribers" }
        let about = header["description"].runsText
        let artist = ArtistRef(id: id, name: name, subtitle: audience.isEmpty ? nil : audience, thumbnail: banner)

        // the top songs list, and its "See all"
        var topSongs: [Song] = []
        var allSongs: MusicList?
        if let shelf = json.findAll("musicShelfRenderer").first(where: { !$0["contents"].array.isEmpty }) {
            topSongs = YouTube.unique(shelf["contents"].array.compactMap { YouTube.listSong($0["musicResponsiveListItemRenderer"]) })
                .map { song in
                    var s = song
                    if s.artist.isEmpty { s.artist = name }
                    return s
                }
            let more = shelf["bottomEndpoint"]["browseEndpoint"]["browseId"].string
                ?? shelf["title"].runs.first?["navigationEndpoint"]["browseEndpoint"]["browseId"].string
            if let more {
                allSongs = MusicList(id: more, title: "\(name): all songs", subtitle: name, artwork: banner)
            }
        }

        // albums, singles, videos, playlists (the cards the home page knows), and similar artists
        let shelves = YouTube.shelves(in: json).filter { !$0.title.lowercased().contains("about") }
        var similar: [ArtistRef] = []
        var seen = Set<String>([id])
        for carousel in json.findAll("musicCarouselShelfRenderer") {
            for item in carousel["contents"].array {
                let card = item["musicTwoRowItemRenderer"]
                let browse = card["navigationEndpoint"]["browseEndpoint"]
                guard let other = browse["browseId"].string, pageType(browse) == artistPage, seen.insert(other).inserted else { continue }
                let title = card["title"].runsText
                guard !title.isEmpty else { continue }
                similar.append(ArtistRef(id: other, name: title, subtitle: subtitle(card["subtitle"].runs, dropping: []),
                                         thumbnail: largest(card["thumbnailRenderer"])))
            }
        }

        // the radio's playlist id starts with RDEM and the shuffle's with RDAO, wherever the header keeps its buttons
        let headerIds = header.findAll("playlistId").compactMap(\.string)
        let pageIds = json.findAll("playlistId").compactMap(\.string)
        let radio = headerIds.first { $0.hasPrefix("RDEM") } ?? pageIds.first { $0.hasPrefix("RDEM") }
        let shuffle = headerIds.first { $0.hasPrefix("RDAO") } ?? pageIds.first { $0.hasPrefix("RDAO") }

        return ArtistPage(artist: artist, banner: banner, about: about.isEmpty ? nil : about,
                          topSongs: topSongs, allSongs: allSongs, shelves: shelves, similar: similar,
                          radioId: radio, shuffleId: shuffle,
                          subscribers: subscribers.isEmpty ? nil : subscribers, monthly: monthly.isEmpty ? nil : monthly)
    }

    /// "Metro Boomin, The Weeknd & 21 Savage" → "Metro Boomin"
    static func leadArtist(_ artist: String) -> String {
        var name = artist
        for separator in [", ", " & ", " feat. ", " ft. ", " x ", " X ", " and "] {
            if let range = name.range(of: separator) { name = String(name[..<range.lowerBound]) }
        }
        return name.trimmingCharacters(in: .whitespaces)
    }
}
