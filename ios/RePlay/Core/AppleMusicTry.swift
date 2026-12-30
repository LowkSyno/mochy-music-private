import Foundation
import MediaPlayer
import StoreKit

/// One tap to find out if this iPhone lets Re:Play play songs from Apple Music with your own subscription. Apple says
/// nothing about it for apps installed outside the App Store, so the only way to know is to play one. It goes through
/// Apple's own player: no key, no developer account, and Re:Play never sees the music itself.
@MainActor @Observable
final class AppleMusicTry {
    static let shared = AppleMusicTry()

    private(set) var running = false
    private(set) var worked = false
    /// how it went, in words for the listener
    private(set) var answer: String?

    @ObservationIgnored private var problem: String?

    private init() {}

    func run() async {
        guard !running else { return }
        running = true
        worked = false
        answer = nil
        let said = await attempt()
        answer = said
        running = false
        AppLog.note("apple music test: \(said)")
    }

    private func attempt() async -> String {
        guard await MPMediaLibrary.requestAuthorization() == .authorized else {
            return "Re:Play isn't allowed to use Apple Music. Turn it on in iOS Settings → Apps → Re:Play, then try again."
        }
        let cloud = SKCloudServiceController()
        var able = "couldn't be checked"
        if let can = try? await cloud.requestCapabilities() { able = can.contains(.musicCatalogPlayback) ? "found" : "not found" }
        let country = ((try? await cloud.requestStorefrontCountryCode()) ?? Locale.current.region?.identifier ?? "us").lowercased()
        let found = await LyricSources.getJSON("https://itunes.apple.com/search",
                                               ["term": "Blinding Lights The Weeknd", "media": "music", "entity": "song",
                                                "limit": "1", "country": country])
        guard let track = found?["results"][0]["trackId"].int else { return "Couldn't reach Apple's store. Check your internet and try again." }

        Player.shared.pause()
        let apple = MPMusicPlayerController.applicationMusicPlayer
        apple.setQueue(with: [String(track)])
        problem = nil
        // not waited for: without a subscription it may never answer
        apple.prepareToPlay { error in
            let said = error.map { "\(($0 as NSError).domain) \(($0 as NSError).code)" }
            Task { @MainActor in AppleMusicTry.shared.problem = said }
        }
        apple.play()
        // some seconds of it really playing count, a player that only says it is doesn't
        for _ in 0..<24 where problem == nil {
            try? await Task.sleep(for: .milliseconds(500))
            let at = apple.currentPlaybackTime
            if at.isFinite, at > 3 {
                worked = true
                break
            }
        }
        apple.stop()
        if worked { return "It works! Apple Music played on this iPhone. Subscription: \(able). Send this to whoever makes Re:Play." }
        return "It didn't play. Subscription: \(able). Apple said: \(problem ?? "nothing, it just stayed silent")."
    }
}
