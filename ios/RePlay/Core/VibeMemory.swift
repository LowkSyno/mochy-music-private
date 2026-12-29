import Foundation

/// What was heard, skipped and turned away while this list plays, so autoplay doesn't bring any of it straight back.
/// Another list is another mood: skips are forgotten then, what you heard still counts by the clock.
/// (Android: playback/queues/VibeMemory.kt)
@MainActor
final class VibeMemory {
    static let shared = VibeMemory()
    static let heardFor: TimeInterval = 6 * 3600

    private var heard: [String: Date] = [:]
    private var skippedSongs = Set<String>()
    private var skippedArtists: [String: Int] = [:]
    private var rejectedArtists = Set<String>()
    private var rejectedFamilies = Set<TasteRules.Family>()

    /// `song` stopped after `seconds`; an early exit counts against its artist until another list starts
    func left(_ song: Song, after seconds: Double, now: Date = Date()) {
        // it never really played, like a song that failed to load
        guard seconds >= 0.3 else { return }
        let key = TasteRules.songKey(title: song.title, artist: song.artist)
        heard[key] = now
        if heard.count > 300 { heard = heard.filter { now.timeIntervalSince($0.value) < Self.heardFor } }
        let length = Double(song.duration)
        if length > 0 && length < 40 || seconds >= 30 || length > 0 && seconds >= length / 2 { return }
        skippedSongs.insert(key)
        let artist = Self.lead(song)
        if !artist.isEmpty { skippedArtists[artist, default: 0] += 1 }
    }

    /// "Not this vibe": its artist and, when it's not what was started, its whole kind of music stay out of this list
    func reject(_ song: Song, family: TasteRules.Family?, started: Set<TasteRules.Family>) {
        skippedSongs.insert(TasteRules.songKey(title: song.title, artist: song.artist))
        let artist = Self.lead(song)
        if !artist.isEmpty { rejectedArtists.insert(artist) }
        if let family, !started.contains(family) { rejectedFamilies.insert(family) }
    }

    func newList() {
        skippedSongs = []
        skippedArtists = [:]
        rejectedArtists = []
        rejectedFamilies = []
    }

    func turnedAway(key: String, artist: String, family: TasteRules.Family?) -> Bool {
        skippedSongs.contains(key) || rejectedArtists.contains(artist) || (family.map { rejectedFamilies.contains($0) } ?? false)
    }

    func skips(of artist: String) -> Int { skippedArtists[artist] ?? 0 }

    /// everything heard in the last hours, from before the app was last closed too
    func heardLately(now: Date = Date()) -> Set<String> {
        var keys = Set(heard.filter { now.timeIntervalSince($0.value) < Self.heardFor }.keys)
        for stat in Library.shared.plays.values where now.timeIntervalSince(stat.last) < Self.heardFor {
            keys.insert(TasteRules.songKey(title: stat.song.title, artist: stat.song.artist))
        }
        return keys
    }

    private static func lead(_ song: Song) -> String { AutoplayPicks.names(song.artist).first ?? "" }
}
