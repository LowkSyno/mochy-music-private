// Re:Play profile showcase (Act 3) on iPhone: favorites, a profile song, badges, a title and a name style.
// The same "showcase" json the Android app writes, so both phones read each other's.
// Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
import SwiftUI

struct ShowcaseSong: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var artist: String = ""
    var art: String?

    init(id: String, title: String, artist: String, art: String?) {
        self.id = id
        self.title = title
        self.artist = artist
        self.art = art
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        artist = try c.decodeIfPresent(String.self, forKey: .artist) ?? ""
        art = try c.decodeIfPresent(String.self, forKey: .art)
    }

    init(_ song: Song) {
        self.init(id: song.id, title: String(song.title.prefix(100)), artist: String(song.artist.prefix(80)),
                  art: song.artworkSmall.map { String($0.absoluteString.prefix(300)) })
    }

    var song: Song { Song(id: id, title: title, artist: artist, artwork: art) }
    var artURL: URL? { art.flatMap(URL.init(string:)) }
}

struct Showcase: Codable, Hashable {
    static let maxFavorites = 10

    var favorites: [ShowcaseSong] = []
    var anthem: ShowcaseSong?
    var anthemStart: Int = 30
    var anthemLength: Int = 15
    var nameStyle: String?
    var badges: [String] = []
    /// the first one is the title shown under your name
    var pinned: [String] = []
    var bio: String?
    /// the profile banner, see BannerWire; filled in when it's sent, never in the editor
    var banner: String?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        favorites = (try? c.decodeIfPresent([ShowcaseSong].self, forKey: .favorites)) ?? []
        anthem = try? c.decodeIfPresent(ShowcaseSong.self, forKey: .anthem)
        anthemStart = (try? c.decodeIfPresent(Int.self, forKey: .anthemStart)) ?? 30
        anthemLength = (try? c.decodeIfPresent(Int.self, forKey: .anthemLength)) ?? 15
        nameStyle = try? c.decodeIfPresent(String.self, forKey: .nameStyle)
        badges = (try? c.decodeIfPresent([String].self, forKey: .badges)) ?? []
        pinned = (try? c.decodeIfPresent([String].self, forKey: .pinned)) ?? []
        bio = try? c.decodeIfPresent(String.self, forKey: .bio)
        banner = BannerWire.clean(try? c.decodeIfPresent(String.self, forKey: .banner))
    }

    /// kept small and sane before it leaves the phone, the same limits Android uses
    var cleaned: Showcase {
        var s = self
        s.favorites = Array(favorites.prefix(Showcase.maxFavorites))
        s.anthemStart = min(max(anthemStart, 0), 600)
        s.anthemLength = min(max(anthemLength, 5), 30)
        s.nameStyle = nameStyle.map { String($0.prefix(20)) }
        var seen = Set<String>()
        s.badges = badges.filter { Achievements.byId($0) != nil && seen.insert($0).inserted }
        s.pinned = Array(pinned.prefix(3))
        let trimmed = bio?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        s.bio = trimmed.isEmpty ? nil : String(trimmed.prefix(120))
        s.banner = BannerWire.clean(banner)
        return s
    }

    var style: NameStyle { NameStyle.of(nameStyle) }
    var title: Achievement? { pinned.first.flatMap(Achievements.byId) }
}

/// your own showcase, kept on this iPhone and sent to friends a moment after it changes
@MainActor
enum ShowcaseStore {
    static let key = "rp.showcase"
    static let sentKey = "rp.showcaseSent"
    /// the banner friends can open right now, as they're told about it; empty after you took yours off
    static let bannerSentKey = "rp.bannerSent"
    /// in a fixed order, so the same showcase is never sent twice
    private static let encoder: JSONEncoder = {
        let made = JSONEncoder()
        made.outputFormatting = .sortedKeys
        return made
    }()

    static func load() -> Showcase {
        guard let text = UserDefaults.standard.string(forKey: key), let data = text.data(using: .utf8),
              let s = try? JSONDecoder().decode(Showcase.self, from: data) else { return Showcase() }
        return s
    }

    static func save(_ showcase: Showcase) {
        guard let data = try? JSONEncoder().encode(showcase.cleaned), let text = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(text, forKey: key)
        Social.shared.showcaseChanged()
    }

    static func wire() -> String? {
        let banner = UserDefaults.standard.string(forKey: bannerSentKey)
        guard UserDefaults.standard.string(forKey: key) != nil || banner != nil else { return nil }
        var mine = load()
        mine.banner = banner
        guard let data = try? encoder.encode(mine.cleaned) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - achievements, the same ids, goals and tiers as Android

enum Tier: Int, Hashable {
    case bronze, silver, gold, holo

    var colors: [Color] {
        switch self {
        case .bronze: return [Color(hexString: "F3B27A"), Color(hexString: "B8682F"), Color(hexString: "6E3A15")]
        case .silver: return [Color(hexString: "F4F7FB"), Color(hexString: "AEB7C4"), Color(hexString: "5E6775")]
        case .gold: return [Color(hexString: "FFF0A8"), Color(hexString: "F0B429"), Color(hexString: "8C5A00")]
        case .holo: return [Color(hexString: "FF8BD8"), Color(hexString: "8BE8FF"), Color(hexString: "B79BFF")]
        }
    }

    var label: String {
        switch self {
        case .bronze: return "Bronze"
        case .silver: return "Silver"
        case .gold: return "Gold"
        case .holo: return "Holo"
        }
    }
}

struct ProfileStats: Hashable {
    var minutes = 0
    var songs = 0
    var artists = 0
    var liked = 0
    var friends = 0
    var owner = false
    var curated = false

    /// your numbers, from this iPhone's history
    @MainActor static func current(curated: Bool) -> ProfileStats {
        let library = Library.shared
        let plays = Array(library.plays.values)
        var artists = Set<String>()
        for stat in plays {
            for name in stat.song.artist.split(separator: ",") {
                let key = name.trimmingCharacters(in: .whitespaces).lowercased()
                if !key.isEmpty { artists.insert(key) }
            }
        }
        return ProfileStats(minutes: library.totalMinutes, songs: plays.count, artists: artists.count,
                            liked: library.liked.count, friends: Social.shared.friends.count,
                            owner: Social.shared.me?.isOwner ?? false, curated: curated)
    }
}

struct Achievement: Identifiable, Hashable {
    let id: String
    let title: String
    let how: String
    let icon: String
    let tier: Tier
    let goal: Int
    let value: KeyPath<ProfileStats, Int>

    func earned(_ s: ProfileStats) -> Bool { s[keyPath: value] >= goal }
    func progress(_ s: ProfileStats) -> Double { min(Double(s[keyPath: value]) / Double(goal), 1) }
}

extension ProfileStats {
    var curatedValue: Int { curated ? 1 : 0 }
    var ownerValue: Int { owner ? 1 : 0 }
}

enum Achievements {
    static let all: [Achievement] = [
        Achievement(id: "first_hour", title: "Warming Up", how: "Listen for 1 hour", icon: "timer", tier: .bronze, goal: 60, value: \.minutes),
        Achievement(id: "day_one", title: "Full Day", how: "Listen for 24 hours", icon: "clock.fill", tier: .silver, goal: 1_440, value: \.minutes),
        Achievement(id: "marathon", title: "Marathon", how: "Listen for 100 hours", icon: "figure.run", tier: .gold, goal: 6_000, value: \.minutes),
        Achievement(id: "explorer", title: "Explorer", how: "Play 100 different songs", icon: "globe", tier: .bronze, goal: 100, value: \.songs),
        Achievement(id: "crate_digger", title: "Crate Digger", how: "Play 500 different songs", icon: "square.stack.fill", tier: .silver, goal: 500, value: \.songs),
        Achievement(id: "encyclopedia", title: "Encyclopedia", how: "Play 1,500 different songs", icon: "music.note", tier: .gold, goal: 1_500, value: \.songs),
        Achievement(id: "fan_club", title: "Fan Club", how: "Play 25 different artists", icon: "person.fill", tier: .bronze, goal: 25, value: \.artists),
        Achievement(id: "tour_bus", title: "Tour Bus", how: "Play 100 different artists", icon: "music.mic", tier: .silver, goal: 100, value: \.artists),
        Achievement(id: "heart_eyes", title: "Heart Eyes", how: "Like 25 songs", icon: "heart.fill", tier: .bronze, goal: 25, value: \.liked),
        Achievement(id: "collector", title: "Collector", how: "Like 200 songs", icon: "suit.heart.fill", tier: .gold, goal: 200, value: \.liked),
        Achievement(id: "squad", title: "Plus One", how: "Add a friend", icon: "person.2.fill", tier: .bronze, goal: 1, value: \.friends),
        Achievement(id: "crew", title: "The Crew", how: "Have 5 friends", icon: "person.3.fill", tier: .silver, goal: 5, value: \.friends),
        Achievement(id: "curator", title: "Curator", how: "Pick 5 favorites and a profile song", icon: "star.fill", tier: .silver, goal: 1, value: \.curatedValue),
        Achievement(id: "founder", title: "Founder", how: "Made Re:Play", icon: "crown.fill", tier: .holo, goal: 1, value: \.ownerValue),
    ]

    static func byId(_ id: String) -> Achievement? { all.first { $0.id == id } }
    /// the owner of Re:Play has every one; only the server hands that badge out
    static func earned(_ s: ProfileStats) -> [String] { all.filter { s.owner || $0.earned(s) }.map(\.id) }
}

// MARK: - animated name colors, each unlocked by an achievement

enum NameStyle: String, CaseIterable, Identifiable {
    case CLASSIC, SUNSET, OCEAN, NEON, AURORA, FIRE, RAINBOW, HOLO, ROYAL

    var id: String { rawValue }

    var label: String { String(rawValue.prefix(1)) + rawValue.dropFirst().lowercased() }

    var unlock: String? {
        switch self {
        case .CLASSIC: return nil
        case .SUNSET: return "first_hour"
        case .OCEAN: return "heart_eyes"
        case .NEON: return "explorer"
        case .AURORA: return "day_one"
        case .FIRE: return "crate_digger"
        case .RAINBOW: return "marathon"
        case .HOLO: return "collector"
        case .ROYAL: return "founder"
        }
    }

    var colors: [Color] {
        switch self {
        case .CLASSIC: return [.white, Color(hexString: "D9D9E8")]
        case .SUNSET: return ["FF7A59", "FFC371", "FF5F8F"].map { Color(hexString: $0) }
        case .OCEAN: return ["3AA8FF", "7CF5E1", "3557FF"].map { Color(hexString: $0) }
        case .NEON: return ["39FF88", "00E1FF", "B4FF39"].map { Color(hexString: $0) }
        case .AURORA: return ["6EF3C4", "8A7CFF", "48C6FF", "E38CFF"].map { Color(hexString: $0) }
        case .FIRE: return ["FFE259", "FF7B00", "FF2E2E"].map { Color(hexString: $0) }
        case .RAINBOW: return ["FF5E5E", "FFC15E", "6BFF7B", "5EC8FF", "B35EFF"].map { Color(hexString: $0) }
        case .HOLO: return Tier.holo.colors + [.white]
        case .ROYAL: return ["FFF0A8", "F0B429", "FFFFFF", "C98A00"].map { Color(hexString: $0) }
        }
    }

    /// seconds for one sweep; 0 stands still
    var speed: Double {
        switch self {
        case .CLASSIC: return 0
        case .SUNSET: return 4
        case .OCEAN: return 4.5
        case .NEON: return 2.6
        case .AURORA: return 5
        case .FIRE: return 1.8
        case .RAINBOW: return 3
        case .HOLO: return 2.2
        case .ROYAL: return 2.4
        }
    }

    func unlocked(_ earned: [String]) -> Bool { unlock.map { earned.contains($0) } ?? true }

    static func of(_ name: String?) -> NameStyle { name.flatMap(NameStyle.init(rawValue:)) ?? .CLASSIC }
}
