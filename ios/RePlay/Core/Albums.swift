import Foundation
import Observation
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

/// How an album's title is dressed up: the normal title, a different font, or a picture.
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

    var mode: Mode = .normal
    var font: TitleFont = .display
    /// the picked picture's file name in the app's own folder
    var imageFile: String?
    /// 1 is the normal size
    var size: Double = 1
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

    private struct Stored: Codable {
        var looks: [String: AlbumLook] = [:]
        var stars: [String: Int] = [:]
        var saved: [String: String] = [:]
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
        }
    }

    func look(_ albumId: String) -> AlbumLook { looks[albumId] ?? AlbumLook() }

    /// nil puts the title back to normal and deletes its picture
    func setLook(_ look: AlbumLook?, for albumId: String) {
        let old = looks[albumId]
        if let look, look != AlbumLook() { looks[albumId] = look } else { looks[albumId] = nil }
        if let file = old?.imageFile, file != look?.imageFile {
            try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(file))
        }
        save()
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
        let stored = Stored(looks: looks, stars: stars, saved: saved)
        guard let data = try? JSONEncoder().encode(stored) else { return }
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }
}
