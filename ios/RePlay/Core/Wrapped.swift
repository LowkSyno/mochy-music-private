import Foundation

/// One month of listening for Re:Wrapped, kept on this phone only: how long you listened, how often each song got a
/// real listen, and at which hours.
struct MonthLog: Codable, Equatable {
    var seconds: Double = 0
    /// song id → real listens this month
    var counts: [String: Int] = [:]
    /// the songs themselves, for their names and covers
    var songs: [String: Song] = [:]
    /// real listens by hour of the day, 0 to 23
    var hours: [Int] = Array(repeating: 0, count: 24)

    static func key(for date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", parts.year ?? 2026, parts.month ?? 1)
    }

    mutating func played(_ song: Song, at date: Date) {
        counts[song.id, default: 0] += 1
        songs[song.id] = song
        let hour = Calendar.current.component(.hour, from: date)
        if hours.count != 24 { hours = Array(repeating: 0, count: 24) }
        if (0..<24).contains(hour) { hours[hour] += 1 }
        // a month keeps its 300 most played songs, so the file stays small
        if counts.count > 300 {
            for (id, _) in counts.sorted(by: { $0.value < $1.value }).prefix(counts.count - 300) {
                counts[id] = nil
                songs[id] = nil
            }
        }
    }
}

/// what a Re:Wrapped story shows, worked out from a month (or all your listening)
struct WrappedSummary {
    struct Ranked: Identifiable {
        let song: Song
        let plays: Int
        var id: String { song.id }
    }

    struct Artist: Identifiable {
        let name: String
        let plays: Int
        let cover: URL?
        var id: String { name }
    }

    enum Personality: String {
        case nightOwl, earlyBird, explorer, onRepeat, allRounder

        var title: String {
            switch self {
            case .nightOwl: "The Night Owl"
            case .earlyBird: "The Early Bird"
            case .explorer: "The Explorer"
            case .onRepeat: "On Repeat"
            case .allRounder: "The All-Rounder"
            }
        }

        var line: String {
            switch self {
            case .nightOwl: "Your best listening happens after dark. The city sleeps, you don't."
            case .earlyBird: "Music before the world wakes up. Main character mornings."
            case .explorer: "Always on to the next sound. Your queue is never the same twice."
            case .onRepeat: "When you love a song, you really love it. No skips, just replays."
            case .allRounder: "A bit of everything, any time of day. Balanced king behaviour."
            }
        }

        var icon: String {
            switch self {
            case .nightOwl: "moon.stars.fill"
            case .earlyBird: "sunrise.fill"
            case .explorer: "safari.fill"
            case .onRepeat: "repeat.circle.fill"
            case .allRounder: "circle.hexagongrid.fill"
            }
        }
    }

    let title: String
    let minutes: Int
    let totalPlays: Int
    let uniqueSongs: Int
    let topSongs: [Ranked]
    let topArtists: [Artist]
    let personality: Personality
    /// the hour you listened most, nil when the hours weren't kept (All time)
    let peakHour: Int?
    /// listens by hour of the day (a month only; all time doesn't keep them)
    let hours: [Int]?

    var isEmpty: Bool { totalPlays == 0 }

    init(title: String, seconds: Double, counts: [String: Int], songs: [String: Song], hours: [Int]?) {
        self.title = title
        minutes = Int(seconds / 60)
        totalPlays = counts.values.reduce(0, +)
        uniqueSongs = counts.count
        topSongs = counts.sorted { $0.value > $1.value }
            .compactMap { id, plays in songs[id].map { Ranked(song: $0, plays: plays) } }
            .prefix(5).map { $0 }
        var byArtist: [String: (plays: Int, cover: URL?, best: Int)] = [:]
        for (id, plays) in counts {
            guard let song = songs[id] else { continue }
            let name = song.artist.components(separatedBy: CharacterSet(charactersIn: ",&")).first?
                .trimmingCharacters(in: .whitespaces) ?? song.artist
            guard !name.isEmpty else { continue }
            var entry = byArtist[name] ?? (plays: 0, cover: nil, best: 0)
            entry.plays += plays
            if plays > entry.best {
                entry.best = plays
                entry.cover = song.artworkLarge
            }
            byArtist[name] = entry
        }
        topArtists = byArtist.sorted { $0.value.plays > $1.value.plays }
            .prefix(5).map { Artist(name: $0.key, plays: $0.value.plays, cover: $0.value.cover) }

        var peak: Int?
        var personality = Personality.allRounder
        let total = Double(max(totalPlays, 1))
        if let hours, hours.count == 24, hours.reduce(0, +) > 0 {
            peak = hours.indices.max { hours[$0] < hours[$1] }
            let night = Double([22, 23, 0, 1, 2, 3, 4].map { hours[$0] }.reduce(0, +))
            let morning = Double((5...9).map { hours[$0] }.reduce(0, +))
            if night / total > 0.35 { personality = .nightOwl } else if morning / total > 0.35 { personality = .earlyBird }
        }
        if personality == .allRounder, totalPlays >= 10 {
            let topShare = Double(topSongs.first?.plays ?? 0) / total
            let variety = Double(uniqueSongs) / total
            if topShare > 0.2 { personality = .onRepeat } else if variety > 0.7 { personality = .explorer }
        }
        self.personality = personality
        peakHour = peak
        self.hours = (hours?.count == 24 && (hours?.reduce(0, +) ?? 0) > 0) ? hours : nil
    }

    /// a month from the log
    static func month(_ key: String, _ log: MonthLog) -> WrappedSummary {
        WrappedSummary(title: monthName(key), seconds: log.seconds, counts: log.counts, songs: log.songs, hours: log.hours)
    }

    /// everything the app has counted, from before the months were kept too
    @MainActor static func allTime() -> WrappedSummary {
        let library = Library.shared
        let counts = library.plays.mapValues(\.count)
        let songs = library.plays.mapValues(\.song)
        let seconds = library.months.values.map(\.seconds).reduce(0, +) + 0
        // the hours from every month kept, added up
        var allHours = Array(repeating: 0, count: 24)
        for log in library.months.values where log.hours.count == 24 {
            for h in 0..<24 { allHours[h] += log.hours[h] }
        }
        return WrappedSummary(title: "All time", seconds: max(seconds, library.listening.values.reduce(0, +)),
                              counts: counts, songs: songs, hours: allHours)
    }

    static func monthName(_ key: String) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: 1)) else { return key }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: date)
    }

    static func hourText(_ hour: Int) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h a"
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return formatter.string(from: date)
    }
}
