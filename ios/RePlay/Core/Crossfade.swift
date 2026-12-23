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
    static let styleKey = "rp.crossfadeStyle"
    static let beatMatchKey = "rp.crossfadeBeatMatch"
    static let beatPickKey = "rp.crossfadeBeatPick"
    static var style: FadeStyle { FadeStyle(rawValue: UserDefaults.standard.string(forKey: styleKey) ?? "") ?? .smooth }
    /// bends the ending song's speed toward the next song's tempo while they overlap
    static var beatMatch: Bool { UserDefaults.standard.bool(forKey: beatMatchKey) }
    /// moves a song with a close tempo to play next, out of the next few
    static var beatPick: Bool { UserDefaults.standard.bool(forKey: beatPickKey) }

    /// how far the ending song's speed may bend: 8% either way, so voices don't sound odd
    static func bend(from current: Double?, to next: Double?) -> Float? {
        guard let current, let next, current > 40, next > 40 else { return nil }
        var ratio = next / current
        // 70 against 140 is the same beat, just counted twice as fast
        if ratio > 1.5 { ratio /= 2 } else if ratio < 0.67 { ratio *= 2 }
        guard ratio >= 0.92, ratio <= 1.08, abs(ratio - 1) > 0.005 else { return nil }
        return Float(ratio)
    }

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
        let asset = AppProxy.asset(for: stream)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 20
        // speed changes keep the song in key
        item.audioTimePitchAlgorithm = .spectral
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = false
        player.volume = 1
        tail = player
        player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// the ending song carries on on the second player and fades out; false when it wasn't ready in time
    func start(over seconds: Double, style: FadeStyle = .smooth, bend: Float? = nil) -> Bool {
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
                tail.volume = Float(style.out(t))
                // eases into the next song's tempo over the first third of the fade
                if let bend { tail.rate = 1 + (bend - 1) * Float(min(t * 3, 1)) }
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


/// how the two songs swap over
enum FadeStyle: String, CaseIterable, Identifiable {
    case smooth, punch, wash, swap
    var id: String { rawValue }

    var label: String {
        switch self {
        case .smooth: "Smooth"
        case .punch: "Punch"
        case .wash: "Wash"
        case .swap: "DJ swap"
        }
    }

    var blurb: String {
        switch self {
        case .smooth: "Even blend, no dip in the middle"
        case .punch: "The old song holds on, then the new one hits"
        case .wash: "The old song lingers like an echo"
        case .swap: "Straight swap, like a DJ's fader"
        }
    }

    var icon: String {
        switch self {
        case .smooth: "water.waves"
        case .punch: "bolt.fill"
        case .wash: "cloud.fill"
        case .swap: "slider.horizontal.below.rectangle"
        }
    }

    /// the ending song's volume, t going 0 to 1 through the fade
    func out(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        switch self {
        case .smooth: return cos(t * .pi / 2)
        case .punch: return t < 0.6 ? 1 : cos((t - 0.6) / 0.4 * .pi / 2)
        case .wash: return sqrt(max(cos(t * .pi / 2), 0))
        case .swap: return 1 - t
        }
    }

    /// the next song's volume
    func into(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        switch self {
        case .smooth: return sin(t * .pi / 2)
        case .punch: return sin(min(t / 0.35, 1) * .pi / 2)
        case .wash: return pow(sin(t * .pi / 2), 2)
        case .swap: return t
        }
    }
}

/// a song's tempo (beats a minute), looked up on Deezer once and kept on the phone
@MainActor
final class Tempo {
    static let shared = Tempo()
    private let key = "rp.bpm"
    private var known: [String: Double]
    private var asking: Set<String> = []

    private init() {
        known = (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
    }

    /// the tempo if it's been looked up already; 0 is stored for "Deezer doesn't know"
    func bpm(_ song: Song) -> Double? {
        guard let value = known[song.id], value > 0 else { return nil }
        return value
    }

    /// worked out from the song itself (SongBeats), which beats Deezer's number
    func measured(_ bpm: Double, for song: Song) {
        guard bpm > 40, bpm < 250 else { return }
        known[song.id] = bpm
        UserDefaults.standard.set(known, forKey: key)
    }

    func lookUp(_ song: Song) async {
        guard known[song.id] == nil, !asking.contains(song.id) else { return }
        asking.insert(song.id)
        defer { asking.remove(song.id) }
        let found = await Self.fetch(title: song.title, artist: song.artist)
        known[song.id] = found ?? 0
        if known.count > 3000 { known = known.filter { $0.value > 0 } }
        UserDefaults.standard.set(known, forKey: key)
    }

    private static func fetch(title: String, artist: String) async -> Double? {
        let lead = artist.components(separatedBy: CharacterSet(charactersIn: ",&")).first?
            .trimmingCharacters(in: .whitespaces) ?? artist
        let answer = await LyricSources.getJSON("https://api.deezer.com/search",
                                                ["q": "artist:\"\(lead)\" track:\"\(title)\"", "limit": "5"])
        let wanted = YouTube.plain(title)
        let wantedArtist = YouTube.plain(lead)
        guard let hit = (answer?["data"].array ?? []).first(where: { track in
            let theirs = YouTube.plain(track["title"].string ?? "")
            let who = YouTube.plain(track["artist"]["name"].string ?? "")
            return (theirs.hasPrefix(wanted) || wanted.hasPrefix(theirs)) && !theirs.isEmpty
                && (who.contains(wantedArtist) || wantedArtist.contains(who)) && !who.isEmpty
        }), let id = hit["id"].int else { return nil }
        let track = await LyricSources.getJSON("https://api.deezer.com/track/\(id)")
        guard let bpm = track?["bpm"].double, bpm > 40, bpm < 250 else { return nil }
        return bpm
    }
}
