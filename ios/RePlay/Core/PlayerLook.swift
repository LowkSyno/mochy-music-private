import Foundation
import Observation

/// Which player you see: Re:Play's big one, Melt, or the Simple one. Hold the cover in any of them to switch.
enum PlayerLook: String, CaseIterable, Identifiable {
    case replay, melt, simple

    var id: String { rawValue }

    var title: String {
        switch self {
        case .replay: return "Re:Play"
        case .melt: return "Melt"
        case .simple: return "Simple"
        }
    }

    var note: String {
        switch self {
        case .replay: return "Lyric and queue cards at the bottom"
        case .melt: return "The cover melts into its own colours"
        case .simple: return "A square cover on one plain colour"
        }
    }
}

@MainActor
@Observable
final class PlayerLooks {
    static let shared = PlayerLooks()
    private static let key = "rp.playerLook"
    private static let toldKey = "rp.playerLook.told"

    /// Re:Play or Melt; Simple is kept with the rest of the Simple look, so App style and this always agree
    private var full: PlayerLook

    private init() {
        full = PlayerLook(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .replay
    }

    var now: PlayerLook {
        #if DEBUG && targetEnvironment(simulator)
        if let look = ShotPlan.look { return look }
        #endif
        return AppStyle.shared.isSimple(.player) ? .simple : full
    }

    func pick(_ look: PlayerLook) {
        AppStyle.shared.set(.player, simple: look == .simple)
        guard look != .simple else { return }
        full = look
        UserDefaults.standard.set(look.rawValue, forKey: Self.key)
    }

    /// true the first time only: nobody finds a hold by themselves
    func shouldTell() -> Bool {
        guard !UserDefaults.standard.bool(forKey: Self.toldKey) else { return false }
        UserDefaults.standard.set(true, forKey: Self.toldKey)
        return true
    }
}

/// The parts of Melt you can turn off from its menu.
enum MeltPrefs {
    static let lyricKey = "rp.melt.lyric"
    static let volumeKey = "rp.melt.volume"
    static let friendsKey = "rp.melt.friends"
    /// the buttons slide away over a canvas that fills the page
    static let restKey = "rp.melt.rest"
}
