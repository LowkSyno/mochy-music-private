import Foundation

/// A mood or genre tile ("Chill", "Workout", "Hip-hop") from YouTube Music's Moods & genres page.
struct MoodTile: Hashable, Identifiable {
    var title: String
    var browseId: String
    var params: String?
    /// YouTube's colour for the tile, as 0xAARRGGBB
    var color: UInt32

    var id: String { browseId + (params ?? "") }
}

struct ArtistShelf: Identifiable {
    var title: String
    var artists: [ArtistRef]
    var id: String { title }
}

/// everything behind a Browse tile
struct BrowseResult {
    var shelves: [Shelf] = []
    var artists: [ArtistShelf] = []
    var isEmpty: Bool { shelves.isEmpty && artists.isEmpty }
}

struct MoodSection: Identifiable {
    var title: String
    var tiles: [MoodTile]
    var id: String { title }
}

/// Where a Browse tile leads.
enum BrowseTarget: Hashable {
    case charts, newReleases
    case mood(MoodTile)

    var title: String {
        switch self {
        case .charts: return "Charts"
        case .newReleases: return "New releases"
        case .mood(let tile): return tile.title
        }
    }

    var browseId: String {
        switch self {
        case .charts: return "FEmusic_charts"
        case .newReleases: return "FEmusic_new_releases"
        case .mood(let tile): return tile.browseId
        }
    }

    var params: String? {
        if case .mood(let tile) = self { return tile.params }
        return nil
    }
}

/// Reads YouTube Music's Explore pages: the moods & genres tiles and the shelves behind them.
enum ExploreParse {
    static func sections(_ json: J) -> [MoodSection] {
        var out: [MoodSection] = []
        var seen = Set<String>()
        func add(_ title: String, _ items: [J]) {
            let tiles = items.compactMap { tile($0["musicNavigationButtonRenderer"]) }
            guard !tiles.isEmpty, seen.insert(title).inserted else { return }
            out.append(MoodSection(title: title.isEmpty ? "More" : title, tiles: tiles))
        }
        for grid in json.findAll("gridRenderer") {
            add(grid["header"]["gridHeaderRenderer"]["title"].runsText, grid["items"].array)
        }
        for carousel in json.findAll("musicCarouselShelfRenderer") {
            add(carousel["header"]["musicCarouselShelfBasicHeaderRenderer"]["title"].runsText, carousel["contents"].array)
        }
        return out
    }

    private static func tile(_ button: J) -> MoodTile? {
        let title = button["buttonText"].runsText
        let browse = button["clickCommand"]["browseEndpoint"]
        guard !title.isEmpty, let id = browse["browseId"].string else { return nil }
        let raw = button["solid"]["leftStripeColor"].double ?? 0
        let color = raw > 0 && raw <= Double(UInt32.max) ? UInt32(raw) : 0xFF6B4A8B
        return MoodTile(title: title, browseId: id, params: browse["params"].string, color: color)
    }

    /// rows of artists, like the charts' "Top artists"
    static func artistShelves(_ json: J) -> [ArtistShelf] {
        var out: [ArtistShelf] = []
        var titles = Set<String>()
        func add(_ title: String, _ items: [J]) {
            var seen = Set<String>()
            let artists = items.compactMap { item -> ArtistRef? in
                let row = item["musicResponsiveListItemRenderer"].exists ? item["musicResponsiveListItemRenderer"] : item["musicTwoRowItemRenderer"]
                let browse = row["navigationEndpoint"]["browseEndpoint"]
                guard let id = browse["browseId"].string, ArtistParse.pageType(browse) == ArtistParse.artistPage,
                      seen.insert(id).inserted else { return nil }
                let name: String
                let subtitle: String?
                if row["flexColumns"].exists {
                    let columns = row["flexColumns"].array.map { $0["musicResponsiveListItemFlexColumnRenderer"]["text"] }
                    name = columns.first?.runsText ?? ""
                    subtitle = columns.count > 1 ? ArtistParse.subtitle(columns[1].runs, dropping: ["Artist"]) : nil
                } else {
                    name = row["title"].runsText
                    subtitle = ArtistParse.subtitle(row["subtitle"].runs, dropping: ["Artist"])
                }
                guard !name.isEmpty else { return nil }
                return ArtistRef(id: id, name: name, subtitle: subtitle,
                                 thumbnail: ArtistParse.largest(row["thumbnail"]) ?? ArtistParse.largest(row["thumbnailRenderer"]))
            }
            guard artists.count >= 3, titles.insert(title).inserted else { return }
            out.append(ArtistShelf(title: title.isEmpty ? "Artists" : title, artists: artists))
        }
        for carousel in json.findAll("musicCarouselShelfRenderer") {
            add(carousel["header"]["musicCarouselShelfBasicHeaderRenderer"]["title"].runsText, carousel["contents"].array)
        }
        for list in json.findAll("musicShelfRenderer") {
            add(list["title"].runsText, list["contents"].array)
        }
        return out
    }

    /// carousels (the home page's kind), grids of albums or playlists, and plain song lists, in one list of shelves
    static func shelves(_ json: J) -> [Shelf] {
        var out = YouTube.shelves(in: json)
        var titles = Set(out.map(\.title))
        for grid in json.findAll("gridRenderer") {
            let items = grid["items"].array.compactMap { item -> ShelfItem? in
                item["musicTwoRowItemRenderer"].exists ? YouTube.twoRow(item["musicTwoRowItemRenderer"]) : nil
            }
            let title = grid["header"]["gridHeaderRenderer"]["title"].runsText
            // an untitled grid is the page's own buttons, not music
            guard !title.isEmpty, !items.isEmpty, titles.insert(title).inserted else { continue }
            out.append(Shelf(title: title, items: items))
        }
        for list in json.findAll("musicShelfRenderer") {
            let songs = YouTube.unique(list["contents"].array.compactMap { YouTube.listSong($0["musicResponsiveListItemRenderer"]) })
            var title = list["title"].runsText
            if title.isEmpty { title = "Songs" }
            guard !songs.isEmpty, titles.insert(title).inserted else { continue }
            out.append(Shelf(title: title, items: songs.map { .song($0) }))
        }
        return out
    }
}
