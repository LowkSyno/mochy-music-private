import Foundation

// TEMP: only for one round of CI screenshots of the new ID card, the claim page and Settings.
// Delete this file and every `TempShots` use right after. Real users never launch with these arguments.
enum TempShots {
    /// what the next screenshot should show instead, read once per launch
    static let mode: String? = {
        let options = UserDefaults.standard
        switch options.string(forKey: "rpTab") {
        case "search": return "claim"
        case "friends": return "card"
        case "library": return "settings"
        case "home" where options.string(forKey: "rpPlaySearch") == nil:
            let launches = options.integer(forKey: "rpTempHomeLaunches") + 1
            options.set(launches, forKey: "rpTempHomeLaunches")
            return launches >= 2 ? "settingsScrolled" : nil
        default: return nil
        }
    }()

    static var opensSettings: Bool { mode == "settings" || mode == "settingsScrolled" }
}
