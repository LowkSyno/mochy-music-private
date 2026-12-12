import Foundation
import Observation

/// a podcast show; id is YouTube Music's page id for it (MPSPP… or MPSPO…)
struct PodcastShow: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var author: String?
    var thumbnail: String?

    var artworkURL: URL? { Song.sized(thumbnail, 544) ?? thumbnail.flatMap(URL.init(string:)) }
}

struct PodcastEpisode: Codable, Hashable, Identifiable {
    /// the YouTube video id, which is what plays
    var id: String
    var title: String
    var thumbnail: String?
    var description: String?
    /// as YouTube words it, "1d ago" or "Nov 3, 2025"
    var date: String?
    /// seconds, nil when unknown
    var duration: Int?
    var showId: String
    var showTitle: String

    /// the episode as something the player can play: the show stands where the artist would
    var song: Song { Song(id: id, title: title, artist: showTitle, artwork: thumbnail, duration: duration ?? 0) }
}

struct PodcastShowPage {
    var show: PodcastShow
    var description: String?
    var episodes: [PodcastEpisode]
    var continuation: String?
}

/// Reads YouTube Music's podcast pages, the same way the Android app does.
enum PodcastParse {
    static func shows(in json: J) -> [PodcastShow] {
        var seen = Set<String>()
        return json.findAll("musicResponsiveListItemRenderer").compactMap { row -> PodcastShow? in
            guard let id = row["navigationEndpoint"]["browseEndpoint"]["browseId"].string, id.hasPrefix("MPSP") else { return nil }
            let columns = row["flexColumns"].array.map { $0["musicResponsiveListItemFlexColumnRenderer"]["text"] }
            guard let title = columns.first?.runsText, !title.isEmpty else { return nil }
            let author = columns.count > 1 ? self.author(columns[1]) : nil
            return PodcastShow(id: id, title: title, author: author, thumbnail: largest(row["thumbnail"]))
        }
        .filter { seen.insert($0.id).inserted }
    }

    static func showPage(id: String, _ json: J) -> PodcastShowPage? {
        let header = json.first("musicResponsiveHeaderRenderer")
        let title = header["title"].runsText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let strapline = header["straplineTextOne"].runsText
        let show = PodcastShow(id: id, title: title, author: strapline.isEmpty ? nil : strapline, thumbnail: largest(header["thumbnail"]))
        let about = header["description"].first("musicDescriptionShelfRenderer")["description"].runsText
        return PodcastShowPage(show: show, description: about.isEmpty ? nil : about,
                               episodes: episodes(in: json, show: show), continuation: continuation(in: json))
    }

    static func episodes(in json: J, show: PodcastShow) -> [PodcastEpisode] {
        var seen = Set<String>()
        return json.findAll("musicMultiRowListItemRenderer").compactMap { row -> PodcastEpisode? in
            guard let id = row["onTap"]["watchEndpoint"]["videoId"].string ?? row.first("watchEndpoint")["videoId"].string else { return nil }
            let title = row["title"].runsText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            let about = row["description"].runsText
            let progress = row["playbackProgress"]["musicPlaybackProgressRenderer"]
            return PodcastEpisode(
                id: id,
                title: title,
                thumbnail: largest(row["thumbnail"]),
                description: about.isEmpty ? nil : about,
                date: date(row["subtitle"]),
                duration: seconds(progress["durationText"].runsText),
                showId: show.id,
                showTitle: show.title
            )
        }
        .filter { seen.insert($0.id).inserted }
    }

    static func continuation(in json: J) -> String? {
        json.findAll("nextContinuationData").lazy.compactMap { $0["continuation"].string }.first
    }

    /// "35 min", "1 hr 5 min", "58 sec", "1:02:03" into seconds
    static func seconds(_ raw: String?) -> Int? {
        let text = (raw ?? "").replacingOccurrences(of: "•", with: " ").trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return nil }
        if text.range(of: "^\\d+(:\\d{1,2}){1,2}$", options: .regularExpression) != nil {
            return text.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
        }
        guard let regex = try? NSRegularExpression(pattern: "(\\d+)\\s*(hr|hour|h\\b|min|m\\b|sec|s\\b)") else { return nil }
        var total = 0, found = false
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let numberRange = Range(match.range(at: 1), in: text), let unitRange = Range(match.range(at: 2), in: text),
                  let n = Int(text[numberRange]) else { continue }
            found = true
            let unit = text[unitRange]
            total += unit.hasPrefix("h") ? n * 3600 : unit.hasPrefix("m") ? n * 60 : n
        }
        return found ? total : nil
    }

    /// roughly how many days ago YouTube says an episode came out: "1d ago", "3 weeks ago", "Nov 3, 2025"
    static func ageDays(_ date: String?, today: Date = Date()) -> Int? {
        let text = (date ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("today") || text.contains("just now") { return 0 }
        if text.hasPrefix("yesterday") { return 1 }
        if text.contains("ago"),
           let regex = try? NSRegularExpression(pattern: "(\\d+)\\s*(minute|min|m|hour|hr|h|day|d|week|wk|w|month|mo|year|yr|y)s?\\b"),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let nRange = Range(match.range(at: 1), in: text), let uRange = Range(match.range(at: 2), in: text),
           let n = Int(text[nRange]) {
            let unit = String(text[uRange])
            if unit.hasPrefix("mi") || unit == "m" || unit.hasPrefix("h") { return 0 }
            if unit.hasPrefix("d") { return n }
            if unit.hasPrefix("w") { return n * 7 }
            if unit.hasPrefix("mo") { return n * 30 }
            if unit.hasPrefix("y") { return n * 365 }
        }
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let month = months.firstIndex(where: { text.contains($0) }) else { return nil }
        let numbers = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        let calendar = Calendar.current
        let year = numbers.first { $0 > 1900 } ?? calendar.component(.year, from: today)
        let day = numbers.first { (1...31).contains($0) } ?? 1
        guard let at = calendar.date(from: DateComponents(year: year, month: month + 1, day: day)) else { return nil }
        return max(calendar.dateComponents([.day], from: at, to: today).day ?? 0, 0)
    }

    // "94K views • 1d ago": the last piece that isn't a view count
    private static func date(_ subtitle: J) -> String? {
        subtitle.runs.compactMap { $0["text"].string?.trimmingCharacters(in: .whitespaces) }
            .filter { !["•", "·", ""].contains($0) && !$0.localizedCaseInsensitiveContains("view") }
            .last
    }

    private static func author(_ column: J) -> String? {
        column.runsText.components(separatedBy: CharacterSet(charactersIn: "•·"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !["podcast", "episode"].contains($0.lowercased()) }
    }

    private static func largest(_ thumbnail: J) -> String? {
        thumbnail.findAll("thumbnails").lazy.compactMap { $0.array.last?["url"].string }.first
    }
}

/// Your podcasts: shows you follow, where you stopped in each episode, what you finished, and the speed.
@MainActor
@Observable
final class Podcasts {
    static let shared = Podcasts()

    struct Progress: Codable, Hashable {
        var episode: PodcastEpisode
        var position: Double
        var duration: Double
        var played: Bool
        var updated: Date

        var fraction: Double { duration > 0 ? min(max(position / duration, 0), 1) : 0 }
        var left: Double { max(duration - position, 0) }
    }

    private(set) var follows: [PodcastShow] = []
    private(set) var progress: [String: Progress] = [:]
    /// newest episodes of the shows you follow, by show id, from the last check
    private(set) var latest: [String: [PodcastEpisode]] = [:]
    private(set) var speed: Double = 1

    @ObservationIgnored private var known: [String: PodcastEpisode] = [:]
    @ObservationIgnored private var lastRefresh = Date.distantPast

    private struct Stored: Codable {
        var follows: [PodcastShow] = []
        var progress: [String: Progress] = [:]
        var latest: [String: [PodcastEpisode]] = [:]
        var speed: Double = 1

        init(follows: [PodcastShow], progress: [String: Progress], latest: [String: [PodcastEpisode]], speed: Double) {
            self.follows = follows
            self.progress = progress
            self.latest = latest
            self.speed = speed
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            follows = (try? c.decodeIfPresent([PodcastShow].self, forKey: .follows)) ?? []
            progress = (try? c.decodeIfPresent([String: Progress].self, forKey: .progress)) ?? [:]
            latest = (try? c.decodeIfPresent([String: [PodcastEpisode]].self, forKey: .latest)) ?? [:]
            speed = (try? c.decodeIfPresent(Double.self, forKey: .speed)) ?? 1
        }
    }

    private static var fileURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("podcasts.json")
    }

    private init() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return }
        follows = stored.follows
        progress = stored.progress
        latest = stored.latest
        speed = stored.speed
        for p in progress.values { known[p.episode.id] = p.episode }
        for list in latest.values { for e in list { known[e.id] = e } }
    }

    // MARK: - asking

    func isEpisode(_ id: String?) -> Bool { id.map { known[$0] != nil } ?? false }
    func episode(_ id: String) -> PodcastEpisode? { known[id] }
    func isFollowing(_ id: String) -> Bool { follows.contains { $0.id == id } }

    /// episodes you started and didn't finish, the latest first
    var continueListening: [Progress] {
        progress.values.filter { !$0.played && $0.position > 30 && $0.left > 60 }
            .sorted { $0.updated > $1.updated }
    }

    /// the newest episode or two of each show you follow, newest first
    var newEpisodes: [PodcastEpisode] {
        follows.flatMap { show in (latest[show.id] ?? []).prefix(2) }
            .filter { progress[$0.id]?.played != true }
            .sorted { (PodcastParse.ageDays($0.date) ?? 999) < (PodcastParse.ageDays($1.date) ?? 999) }
    }

    func isNew(_ episode: PodcastEpisode) -> Bool { (PodcastParse.ageDays(episode.date) ?? 99) <= 7 }

    // MARK: - doing

    /// keeps a show's episodes known, so the player treats them as podcasts
    func remember(_ episodes: [PodcastEpisode]) {
        for e in episodes { known[e.id] = e }
    }

    func toggleFollow(_ show: PodcastShow, latest newest: [PodcastEpisode] = []) {
        if let i = follows.firstIndex(where: { $0.id == show.id }) {
            follows.remove(at: i)
            latest[show.id] = nil
            Toaster.shared.show("Unfollowed", detail: show.title, icon: "minus.circle")
        } else {
            follows.insert(show, at: 0)
            if !newest.isEmpty { latest[show.id] = Array(newest.prefix(5)) }
            // so new episodes can tell you they're out
            BackgroundRefresh.askForAlerts()
            Haptics.success()
            Toaster.shared.show("Following", detail: show.title, icon: "checkmark.circle.fill")
        }
        save()
    }

    /// plays an episode from where you stopped (or the start), with the rest of the list after it
    func play(_ episode: PodcastEpisode, in list: [PodcastEpisode] = []) {
        remember([episode] + list)
        let queue = list.isEmpty ? [episode] : list
        let start = progress[episode.id].flatMap { $0.played || $0.left < 30 ? nil : $0.position }
        Player.shared.playEpisodes(queue.map(\.song), from: episode.id, at: start)
    }

    func savePosition(_ id: String, position: Double, duration: Double) {
        guard let episode = known[id], duration > 0 else { return }
        var entry = progress[id] ?? Progress(episode: episode, position: 0, duration: duration, played: false, updated: Date())
        entry.position = position
        entry.duration = duration
        entry.updated = Date()
        // the last minute or the credits: counts as finished
        if duration - position < 45 { entry.played = true }
        progress[id] = entry
        trim()
        save()
    }

    func setPlayed(_ episode: PodcastEpisode, _ played: Bool) {
        remember([episode])
        var entry = progress[episode.id] ?? Progress(episode: episode, position: 0, duration: Double(episode.duration ?? 0), played: false, updated: Date())
        entry.played = played
        if !played { entry.position = 0 }
        entry.updated = Date()
        progress[episode.id] = entry
        save()
    }

    /// 1× → 1.25× → 1.5× → 2× → 0.8× → 1×
    func nextSpeed() {
        let steps = [1.0, 1.25, 1.5, 2.0, 0.8]
        let i = steps.firstIndex { abs($0 - speed) < 0.01 } ?? 0
        speed = steps[(i + 1) % steps.count]
        Player.shared.speedChanged()
        Haptics.tap()
        save()
    }

    /// checks the shows you follow for new episodes, at most every 3 hours unless forced
    func refreshFollows(force: Bool = false) async {
        guard !follows.isEmpty, force || Date().timeIntervalSince(lastRefresh) > 3 * 3600 else { return }
        lastRefresh = Date()
        for show in follows {
            guard let page = try? await YouTube.shared.podcastShow(show.id) else { continue }
            latest[show.id] = Array(page.episodes.prefix(5))
            remember(page.episodes)
        }
        save()
    }

    /// checks the shows you follow (for the background refresh): the episodes that weren't there last time
    func checkForNewEpisodes() async -> [PodcastEpisode] {
        guard !follows.isEmpty else { return [] }
        let checked = Set(latest.filter { !$0.value.isEmpty }.keys)
        let before = Set(latest.values.flatMap { $0 }.map(\.id))
        await refreshFollows(force: true)
        return follows.filter { checked.contains($0.id) }
            .flatMap { latest[$0.id] ?? [] }
            .filter { !before.contains($0.id) && progress[$0.id] == nil && (PodcastParse.ageDays($0.date) ?? 99) <= 2 }
    }

    private func trim() {
        guard progress.count > 400 else { return }
        for old in progress.values.sorted(by: { $0.updated < $1.updated }).prefix(progress.count - 400) {
            progress[old.episode.id] = nil
        }
    }

    private func save() {
        let stored = Stored(follows: follows, progress: progress, latest: latest, speed: speed)
        if let data = try? JSONEncoder().encode(stored) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }
}
