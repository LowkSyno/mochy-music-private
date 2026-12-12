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

    /// carousels (the home page's kind), grids of albums or playlists, and plain song lists, in one list of shelves
    static func shelves(_ json: J) -> [Shelf] {
        var out = YouTube.shelves(in: json)
        var titles = Set(out.map(\.title))
        for grid in json.findAll("gridRenderer") {
            let items = grid["items"].array.compactMap { item -> ShelfItem? in
                item["musicTwoRowItemRenderer"].exists ? YouTube.twoRow(item["musicTwoRowItemRenderer"]) : nil
            }
            var title = grid["header"]["gridHeaderRenderer"]["title"].runsText
            if title.isEmpty { title = "More" }
            guard !items.isEmpty, titles.insert(title).inserted else { continue }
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
