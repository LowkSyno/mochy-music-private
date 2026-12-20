// Shared by the app and its widget extension: what the lock screen's live lyrics card shows.
import ActivityKit
import Foundation
import SwiftUI

struct NowPlayingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var artist: String
        /// the lyric being sung now; empty when the song has no synced lyrics
        var line: String
        /// the one after it, shown faded
        var nextLine: String
        var isPlaying: Bool
        /// when the song would have started if it had played straight through; drives the moving progress bar
        var startedAt: Date
        /// seconds in when paused
        var position: Double
        var duration: Double
        /// colours from the cover, "#RRGGBB": the card's top, its bottom, and a bright one for icons
        var tint: String
        var tintDeep: String
        var glow: String
        /// a tiny JPEG of the cover (the whole update has to stay under 4 KB)
        var art: Data?
        /// Live Activities 3.0: the song after this one, "Title · Artist"
        var nextUp: String? = nil
        /// whether the song is in your likes, for the heart on the card
        var liked: Bool? = nil
    }

    var app = "Re:Play"
}

extension Color {
    /// "#RRGGBB" to a colour; anything else gives Re:Play's dark plum
    init(hexString: String) {
        var text = hexString.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else {
            self = Color(red: 0.2, green: 0.13, blue: 0.24)
            return
        }
        self = Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
