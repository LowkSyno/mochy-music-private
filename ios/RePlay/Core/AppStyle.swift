import Foundation
import Observation

/// Re:Play or Simple, picked for each part of the app on its own. Re:Play is the look with big cards, moving colours and
/// glass; Simple is calm, tidy and quick to read. Nothing kept means Re:Play everywhere, as it has always been.
@MainActor
@Observable
final class AppStyle {
    static let shared = AppStyle()

    enum Area: String, CaseIterable, Identifiable {
        case home, player, bars, search, library, pages, effects

        var id: String { rawValue }

        var title: String {
            switch self {
            case .home: return "Home"
            case .player: return "Player"
            case .bars: return "Tabs and mini player"
            case .search: return "Search"
            case .library: return "Library"
            case .pages: return "Albums and playlists"
            case .effects: return "Fewer effects"
            }
        }

        var note: String {
            switch self {
            case .home: return "Small tiles, picture cards and plain rows"
            case .player: return "The cover on one colour, all the buttons in view"
            case .bars: return "Home, Library and Search in a small glass bar. Friends is behind your picture"
            case .search: return "Bright two-tone tiles, a few of each kind"
            case .library: return "Playlists, albums and artists in one list"
            case .pages: return "A tall cover with plain rows under it"
            case .effects: return "Turns on Smooth mode and turns the ambient light off"
            }
        }

        var icon: String {
            switch self {
            case .home: return "house"
            case .player: return "play.square"
            case .bars: return "dock.rectangle"
            case .search: return "magnifyingglass"
            case .library: return "books.vertical"
            case .pages: return "square.stack"
            case .effects: return "tortoise"
            }
        }
    }

    private static let key = "rp.simple.areas"
    /// whether Smooth mode was already on before Simple turned it on, so going back leaves it how you had it
    private static let smoothBeforeKey = "rp.simple.smoothBefore"

    private(set) var areas: Set<Area>

    private init() {
        #if DEBUG && targetEnvironment(simulator)
        if ShotPlan.simple {
            areas = Set(Area.allCases)
            return
        } else if ShotPlan.on {
            areas = []
            return
        }
        #endif
        let saved = UserDefaults.standard.string(forKey: Self.key) ?? ""
        areas = Set(saved.split(separator: ",").compactMap { Area(rawValue: String($0)) })
    }

    func isSimple(_ area: Area) -> Bool { areas.contains(area) }

    /// true when all of it is Simple, false when all of it is Re:Play, nil for some of each
    var whole: Bool? {
        if areas.isEmpty { return false }
        return areas.count == Area.allCases.count ? true : nil
    }

    func set(_ area: Area, simple: Bool) {
        guard simple != areas.contains(area) else { return }
        if simple { areas.insert(area) } else { areas.remove(area) }
        UserDefaults.standard.set(areas.map(\.rawValue).sorted().joined(separator: ","), forKey: Self.key)
        if area == .bars { BarShrink.shared.grow() }
        if area == .effects { smooth(simple) }
    }

    func setAll(simple: Bool) {
        for area in Area.allCases { set(area, simple: simple) }
    }

    private func smooth(_ on: Bool) {
        let options = UserDefaults.standard
        if on {
            options.set(SmoothMode.on, forKey: Self.smoothBeforeKey)
            options.set(true, forKey: SmoothMode.key)
        } else if !options.bool(forKey: Self.smoothBeforeKey) {
            options.set(false, forKey: SmoothMode.key)
        }
    }
}

/// Whether this phone still has to be asked which look it wants, and offered its playlists from another app. Only a new
/// install is asked: anybody who already has something saved here goes straight in.
enum FirstOpen {
    private static let key = "rp.firstOpen"

    /// Called before anything else in the app runs, because the app saves things of its own once it's going. What it
    /// decides is kept, so closing the app halfway through asks again next time.
    static func check() {
        let options = UserDefaults.standard
        guard options.string(forKey: key) == nil else { return }
        let saved = options.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let library = folder.appendingPathComponent("library.json").path
        let used = saved.keys.contains { $0.hasPrefix("rp.") } || FileManager.default.fileExists(atPath: library)
        options.set(used ? "done" : "ask", forKey: key)
    }

    static var asks: Bool {
        #if DEBUG && targetEnvironment(simulator)
        return ShotPlan.welcome != nil
        #else
        return UserDefaults.standard.string(forKey: key) == "ask"
        #endif
    }

    static func finished() { UserDefaults.standard.set("done", forKey: key) }
}

#if DEBUG && targetEnvironment(simulator)
/// What the build's screenshots show, never on a phone. They're always the same seven pages; with this on, they're all
/// taken in the Simple look, the Library in light, and the Friends one makes way for an open playlist.
enum ShotPlan {
    static let on = false

    /// Melt with a song on, the players side by side, Melt's lyrics, and with made-up friends: a profile, the Friends
    /// tab and Settings
    static let players = true

    private static var asked: String? { players ? UserDefaults.standard.string(forKey: "rpTab") : nil }

    /// which player this picture is of, when it's of one
    static var look: PlayerLook? {
        guard players else { return nil }
        if ["search", "library"].contains(asked ?? "") || UserDefaults.standard.bool(forKey: "rpLyrics") { return .melt }
        return nil
    }

    static var switching: Bool { false }
    static var meltCard: Bool { asked == "library" }
    static var savesCover: Bool { false }
    static var demoFriends: Bool { players }

    enum Page { case editor, playlist }
    /// what lies over Home: the ReEditor the first time the app opens, a dressed-up playlist the second time
    static let page: Page? = {
        guard asked == "home", UserDefaults.standard.string(forKey: "rpPlaySearch") == nil else { return nil }
        let seen = UserDefaults.standard.bool(forKey: "rp.shot.profile")
        UserDefaults.standard.set(true, forKey: "rp.shot.profile")
        return seen ? .playlist : .editor
    }()

    @MainActor static func openPlayer() {
        guard players, look != nil, UserDefaults.standard.string(forKey: "rpPlaySearch") == nil else { return }
        Task {
            let songs = (try? await YouTube.shared.search("blinding lights")) ?? []
            guard let first = songs.first else { return }
            Player.shared.play(first, in: songs)
            Player.shared.showFullPlayer = true
        }
    }

    enum Welcome { case style, playlists }

    private static var tab: String? { on ? UserDefaults.standard.string(forKey: "rpTab") : nil }

    static var simple: Bool { on }

    static var welcome: Welcome? { nil }

    /// a few songs, so Home and the Library have something to show
    @MainActor static func fill() {
        guard on else { return }
        // the Library in light, to check it too
        AppLook.shared.set(tab == "library" ? .light : .dark)
        guard Library.shared.playlists.isEmpty else { return }
        Task {
            let songs = (try? await YouTube.shared.search("the weeknd")) ?? []
            let more = (try? await YouTube.shared.search("raye")) ?? []
            guard songs.count > 6 else { return }
            Library.shared.createPlaylist("Late night drives", with: Array(songs.prefix(6)))
            Library.shared.createPlaylist("Gym", with: more)
            for song in songs.prefix(5) { Library.shared.toggleLike(song) }
            if Player.shared.current == nil, tab != "home" || UserDefaults.standard.string(forKey: "rpPlaySearch") == nil {
                Player.shared.play(songs[1], in: songs)
            }
        }
    }
}
#endif
