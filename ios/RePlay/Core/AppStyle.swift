import Foundation
import Observation

/// Re:Play or Simple, picked for each part of the app on its own. Re:Play is the look with big cards, moving colours and
/// glass; Simple is plain, flat and quick to read. Nothing kept means Re:Play everywhere, as it has always been.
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
            case .pages: return "Albums"
            case .effects: return "Fewer effects"
            }
        }

        var note: String {
            switch self {
            case .home: return "Small tiles and plain rows, no big cards"
            case .player: return "Square cover on one colour, all the buttons in view"
            case .bars: return "Tabs with names along the bottom that never fold away"
            case .search: return "Your past searches and flat tiles"
            case .library: return "Playlists, albums and artists in one list"
            case .pages: return "A square cover on top instead of one that fills the page"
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
/// What the build's screenshots show, never on a phone. They're always the same seven pages; with this on, the Library
/// one is taken in the Simple look, and the Friends and Search ones make way for the two halves of the welcome screen.
enum ShotPlan {
    static let on = false

    enum Welcome { case style, playlists }

    private static var tab: String? { on ? UserDefaults.standard.string(forKey: "rpTab") : nil }

    static var simple: Bool { tab == "library" }

    static var welcome: Welcome? { tab == "friends" ? .style : tab == "search" ? .playlists : nil }
}
#endif
