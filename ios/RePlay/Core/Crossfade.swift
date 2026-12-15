import AVFoundation
import Foundation

/// Crossfade: the last seconds of a song fade out while the next one fades in over them. The song ending keeps playing
/// on a second, out-of-sight player from the spot the fade starts, so the main player can already load the next song
/// the normal way (covers, lock screen, stats). Settings → Playback → Crossfade; off by default.
@MainActor
final class Crossfade {
    static let secondsKey = "rp.crossfade"
    /// 0 means off
    static var seconds: Double { UserDefaults.standard.double(forKey: secondsKey) }

    private var tail: AVPlayer?
    private var fadeTask: Task<Void, Never>?
    /// the song the tail is ready for
    private(set) var armedFor: String?

    var isFading: Bool { fadeTask != nil }

    /// gets the ending song ready on the second player, waiting at the spot where the fade will start
    func arm(songId: String, stream: Stream, at start: Double) {
        guard armedFor != songId else { return }
        cancel()
        armedFor = songId
        let asset = AVURLAsset(url: stream.url, options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": stream.userAgent]])
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 20
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = false
        player.volume = 1
        tail = player
        player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// the ending song carries on on the second player and fades out; false when it wasn't ready in time
    func start(over seconds: Double) -> Bool {
        guard let tail, tail.currentItem?.status == .readyToPlay else {
            cancel()
            return false
        }
        tail.play()
        fadeTask = Task { [weak self] in
            let steps = max(Int(seconds * 20), 1)
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard !Task.isCancelled else { return }
                // an equal-power curve, so the middle of the fade doesn't dip
                let t = Double(step) / Double(steps)
                tail.volume = Float(cos(t * .pi / 2))
            }
            self?.cancel()
        }
        return true
    }

    /// stops the ending song's player, ready or fading
    func cancel() {
        fadeTask?.cancel()
        fadeTask = nil
        tail?.pause()
        tail?.replaceCurrentItem(with: nil)
        tail = nil
        armedFor = nil
    }
}
