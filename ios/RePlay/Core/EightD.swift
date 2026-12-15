import AVFoundation
import Foundation
import MediaToolbox
import Observation

/// 8D audio, like the 8D card in Mochy's Audio FX on Android: the song circles slowly around your head. Best on
/// headphones.
///
/// The song's sound goes through a small processor on its way out (an audio "tap" on the player). The middle of the mix
/// is moved round in a circle; the ear it's moving away from hears it a split second later and a little duller, the way
/// a real head shades it; it's a touch duller again while it's behind you; and a little room keeps it from sounding dry.
/// Switching it on or off fades over a moment, so it never clicks.
///
/// iOS only lets an app reach into the sound of a song that comes as one file: most songs, and every downloaded one.
/// The few that come as a stream of pieces (HLS) play normally.
@MainActor @Observable
final class EightD {
    static let shared = EightD()
    static let onKey = "rp.eightD"
    static let speedKey = "rp.eightD.speed"
    static let depthKey = "rp.eightD.depth"
    static let roomKey = "rp.eightD.room"

    private(set) var isOn = UserDefaults.standard.bool(forKey: EightD.onKey)
    /// trips round a second, 0.05-0.5 like Android's; 0.15 is once round about every 7 seconds
    private(set) var speed = UserDefaults.standard.object(forKey: EightD.speedKey) as? Double ?? 0.15
    /// how far round it swings, 0-1
    private(set) var depth = UserDefaults.standard.object(forKey: EightD.depthKey) as? Double ?? 0.85
    /// how much room there is around it, 0-1
    private(set) var room = UserDefaults.standard.object(forKey: EightD.roomKey) as? Double ?? 0.4
    /// false while the song playing comes as a stream iOS keeps closed, so 8D can't reach it
    private(set) var reachesSong = true
    /// karaoke: how far the singer's voice is turned down, 0-1; 0 is off. Only while the karaoke screen is open.
    private(set) var karaoke: Double = 0

    /// the numbers the audio thread reads
    let dial = EightDDial()

    @ObservationIgnored private weak var item: AVPlayerItem?
    @ObservationIgnored private var itemCanTap = false
    @ObservationIgnored private var tapped: ObjectIdentifier?

    private init() {
        pushDial()
    }

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        UserDefaults.standard.set(on, forKey: Self.onKey)
        pushDial()
        // switched on mid-song: the tap goes on now (switched off, it stays and lets the sound through untouched)
        if on { tapCurrent() }
    }

    /// karaoke mode turns the vocals down by this much (0 puts them back)
    func setKaraoke(_ level: Double) {
        karaoke = min(max(level, 0), 1)
        pushDial()
        if karaoke > 0 { tapCurrent() }
    }

    func setSpeed(_ value: Double) {
        speed = min(max(value, 0.05), 0.5)
        UserDefaults.standard.set(speed, forKey: Self.speedKey)
        pushDial()
    }

    func setDepth(_ value: Double) {
        depth = min(max(value, 0), 1)
        UserDefaults.standard.set(depth, forKey: Self.depthKey)
        pushDial()
    }

    func setRoom(_ value: Double) {
        room = min(max(value, 0), 1)
        UserDefaults.standard.set(room, forKey: Self.roomKey)
        pushDial()
    }

    /// back to Android's starting point
    func reset() {
        setSpeed(0.15)
        setDepth(0.85)
        setRoom(0.4)
    }

    /// called by the player for every song it starts: `oneFile` is false for a song streamed in pieces (HLS)
    func songStarted(_ item: AVPlayerItem, oneFile: Bool) {
        self.item = item
        itemCanTap = oneFile
        tapped = nil
        reachesSong = oneFile
        if isOn || karaoke > 0 { tapCurrent() }
    }

    private func pushDial() {
        dial.on = isOn ? 1 : 0
        dial.speed = Float(speed)
        dial.depth = Float(depth)
        dial.room = Float(room)
        dial.vocalCut = Float(karaoke)
    }

    /// puts the tap on the playing song's sound, once
    private func tapCurrent() {
        guard let item, itemCanTap, tapped != ObjectIdentifier(item) else { return }
        tapped = ObjectIdentifier(item)
        let asset = item.asset
        let dial = self.dial
        Task { [weak self, weak item] in
            guard let mix = await EightDTap.audioMix(for: asset, dial: dial) else {
                AppLog.note("8d: no tap for this song")
                return
            }
            guard let self, let item, self.item === item else { return }
            item.audioMix = mix
        }
    }
}

/// The 8D settings as the audio thread sees them. Plain numbers, written on the main thread and read many times a second
/// by the audio thread: reading one halfway through a change is harmless.
final class EightDDial: @unchecked Sendable {
    var on: Float = 0
    var speed: Float = 0.15
    var depth: Float = 0.85
    var room: Float = 0.4
    /// karaoke: 0 leaves the voice alone, 1 takes out as much of it as it can
    var vocalCut: Float = 0
}

/// the audio tap that runs a song's sound through an EightDSound
enum EightDTap {
    /// the song's audio mix with the tap on its sound; nil when the song has no sound track to tap (a stream in pieces)
    static func audioMix(for asset: AVAsset, dial: EightDDial) async -> AVAudioMix? {
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first else { return nil }
        let sound = EightDSound(dial: dial)
        // the tap holds on to the processor until it's done with it, then lets go in `finalize`
        let held = Unmanaged.passRetained(sound).toOpaque()
        var callbacks = MTAudioProcessingTapCallbacks(
            version: numericCast(kMTAudioProcessingTapCallbacksVersion_0),
            clientInfo: held,
            init: { _, clientInfo, storage in
                storage.pointee = clientInfo
            },
            finalize: { tap in
                Unmanaged<EightDSound>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release()
            },
            prepare: { tap, _, format in
                Unmanaged<EightDSound>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue().prepare(format.pointee)
            },
            unprepare: { tap in
                Unmanaged<EightDSound>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue().unprepare()
            },
            process: { tap, frames, _, buffers, framesOut, flagsOut in
                guard MTAudioProcessingTapGetSourceAudio(tap, frames, buffers, flagsOut, nil, framesOut) == noErr else { return }
                Unmanaged<EightDSound>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                    .process(buffers, frames: Int(framesOut.pointee))
            })
        let flags: MTAudioProcessingTapCreationFlags = numericCast(kMTAudioProcessingTapCreationFlag_PostEffects)
        let made = creating { MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, flags, $0) }
        guard let made else {
            Unmanaged<EightDSound>.fromOpaque(held).release()
            return nil
        }
        let parameters = AVMutableAudioMixInputParameters(track: track)
        parameters.audioTapProcessor = tapValue(made)
        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        return mix
    }

    /// runs a "create" call that hands back what it made through a pointer
    private static func creating<Made>(_ create: (UnsafeMutablePointer<Made?>) -> OSStatus) -> Made? {
        var made: Made?
        guard create(&made) == noErr else { return nil }
        return made
    }

    // the tap comes back as an ordinary reference on newer SDKs and as an unmanaged one on older ones
    private static func tapValue(_ tap: MTAudioProcessingTap) -> MTAudioProcessingTap { tap }
    private static func tapValue(_ tap: Unmanaged<MTAudioProcessingTap>) -> MTAudioProcessingTap { tap.takeRetainedValue() }
}

/// The 8D sound itself, made fresh for each song. Everything it needs is set up in `prepare`, so the audio thread never
/// waits on anything while it plays.
final class EightDSound {
    private let dial: EightDDial
    /// only 32-bit float stereo, what iOS hands a tap, gets changed
    private var usable = false
    private var rate: Float = 44_100
    /// where round the circle the sound is: 0 in front, a quarter turn on the right, half behind
    private var angle: Float = 0
    /// how much of the 8D sound is heard, easing towards on or off so switching never clicks
    private var mix: Float = 0
    /// the middle of the mix a moment back, for the ear that hears it a little later
    private var ring: UnsafeMutablePointer<Float>?
    private let ringSize = 256
    private var ringAt = 0
    /// each ear's head-shadow filter
    private var shadeLeft: Float = 0
    private var shadeRight: Float = 0
    private var room: EightDRoom?
    /// karaoke: how much of the voice cut is heard (eases in and out), and the filters that keep the bass and the top
    private var cutMix: Float = 0
    private var lowState: Float = 0
    private var highState: Float = 0

    init(dial: EightDDial) {
        self.dial = dial
    }

    deinit {
        ring?.deallocate()
    }

    func prepare(_ format: AudioStreamBasicDescription) {
        let flags = format.mFormatFlags
        usable = flags & kAudioFormatFlagIsFloat != 0 && format.mBitsPerChannel == 32 && format.mChannelsPerFrame == 2
        rate = Float(format.mSampleRate)
        if rate < 8_000 { rate = 44_100 }
        ring?.deallocate()
        let fresh = UnsafeMutablePointer<Float>.allocate(capacity: ringSize)
        fresh.initialize(repeating: 0, count: ringSize)
        ring = fresh
        ringAt = 0
        shadeLeft = 0
        shadeRight = 0
        room = EightDRoom(rate: rate)
        mix = 0
        cutMix = 0
        lowState = 0
        highState = 0
    }

    func unprepare() {
        usable = false
    }

    func process(_ list: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
        karaoke(list, frames: frames)
        let target = dial.on
        guard usable, frames > 0, target > 0 || mix > 0, let ring, let room else { return }
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        // two buffers (left, right) is what iOS gives a tap; one buffer with both, side by side, is handled too
        let left: UnsafeMutablePointer<Float>
        let right: UnsafeMutablePointer<Float>
        let stride: Int
        if buffers.count >= 2, let l = buffers[0].mData, let r = buffers[1].mData {
            left = l.assumingMemoryBound(to: Float.self)
            right = r.assumingMemoryBound(to: Float.self)
            stride = 1
        } else if buffers.count == 1, buffers[0].mNumberChannels == 2, let both = buffers[0].mData {
            left = both.assumingMemoryBound(to: Float.self)
            right = left + 1
            stride = 2
        } else {
            return
        }

        let speed = min(max(dial.speed, 0.05), 0.5)
        let depth = min(max(dial.depth, 0), 1)
        let roomLevel = min(max(dial.room, 0), 1) * 1.5
        let turn = 2 * Float.pi
        let step = turn * speed / rate
        // 60 ms to fade in or out
        let fade = 1 / (0.06 * rate)
        // the far ear hears it up to about half a millisecond later, like across a head
        let longest = 0.00055 * rate
        // how much of the song's own left-right spread stays: less the deeper the circle
        let spread = 0.65 - 0.45 * depth
        let size = ringSize

        var i = 0
        while i < frames {
            // the circle moves on in short runs; the gains are worked out once a run
            let run = min(32, frames - i)
            let pan = sin(angle) * depth
            let behind = max(-cos(angle), 0) * depth
            let swing = (pan + 1) * Float.pi / 4
            let gainLeft = cos(swing) * 1.41421356
            let gainRight = sin(swing) * 1.41421356
            let lagLeft = max(pan, 0) * longest
            let lagRight = max(-pan, 0) * longest
            let keepLeft = exp(-turn * EightDSound.cutoff(far: max(pan, 0), behind: behind) / rate)
            let keepRight = exp(-turn * EightDSound.cutoff(far: max(-pan, 0), behind: behind) / rate)
            for _ in 0..<run {
                let at = i * stride
                let dryLeft = left[at]
                let dryRight = right[at]
                let middle = 0.5 * (dryLeft + dryRight)
                let sides = 0.5 * (dryLeft - dryRight)
                ring[ringAt] = middle
                let heardLeft = EightDSound.read(ring, size: size, at: ringAt, lag: lagLeft)
                let heardRight = EightDSound.read(ring, size: size, at: ringAt, lag: lagRight)
                ringAt = ringAt + 1 == size ? 0 : ringAt + 1
                shadeLeft = heardLeft + (shadeLeft - heardLeft) * keepLeft
                shadeRight = heardRight + (shadeRight - heardRight) * keepRight
                var wetLeft = shadeLeft * gainLeft + sides * spread
                var wetRight = shadeRight * gainRight - sides * spread
                let space = room.run(0.5 * (wetLeft + wetRight))
                wetLeft += space.left * roomLevel
                wetRight += space.right * roomLevel
                if mix < target {
                    mix = min(mix + fade, target)
                } else if mix > target {
                    mix = max(mix - fade, target)
                }
                left[at] = EightDSound.soft(dryLeft + (wetLeft * 0.9 - dryLeft) * mix)
                right[at] = EightDSound.soft(dryRight + (wetRight * 0.9 - dryRight) * mix)
                i += 1
            }
            angle += step * Float(run)
            if angle >= turn { angle -= turn }
        }
    }

    /// Karaoke: a voice is nearly always mixed dead centre, the same in both ears, while most instruments are spread
    /// left and right. So the centre is taken down, except its bass (kick drum, bass guitar) and its very top (cymbals),
    /// which are kept so the song doesn't go thin. Songs with a lot in the centre keep some voice; that's the trade-off.
    private func karaoke(_ list: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
        let target = min(max(dial.vocalCut, 0), 1)
        guard usable, frames > 0, target > 0 || cutMix > 0 else { return }
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        let left: UnsafeMutablePointer<Float>
        let right: UnsafeMutablePointer<Float>
        let stride: Int
        if buffers.count >= 2, let l = buffers[0].mData, let r = buffers[1].mData {
            left = l.assumingMemoryBound(to: Float.self)
            right = r.assumingMemoryBound(to: Float.self)
            stride = 1
        } else if buffers.count == 1, buffers[0].mNumberChannels == 2, let both = buffers[0].mData {
            left = both.assumingMemoryBound(to: Float.self)
            right = left + 1
            stride = 2
        } else {
            return
        }
        // the centre below about 160 Hz and above about 7 kHz stays
        let lowKeep = exp(-2 * Float.pi * 160 / rate)
        let highKeep = exp(-2 * Float.pi * 7_000 / rate)
        let fade = 1 / (0.08 * rate)
        for i in 0..<frames {
            let at = i * stride
            let l = left[at], r = right[at]
            let middle = 0.5 * (l + r)
            let sides = 0.5 * (l - r)
            lowState = middle + (lowState - middle) * lowKeep
            highState = middle + (highState - middle) * highKeep
            let bass = lowState
            let top = middle - highState
            let voice = middle - bass - top
            if cutMix < target {
                cutMix = min(cutMix + fade, target)
            } else if cutMix > target {
                cutMix = max(cutMix - fade, target)
            }
            let kept = bass + top + voice * (1 - cutMix)
            // the sides come up a touch to make up for the loudness taken out of the middle
            let lift = 1 + 0.25 * cutMix
            left[at] = kept + sides * lift
            right[at] = kept - sides * lift
        }
    }

    /// the far ear's filter: open (18 kHz) in front, down to 4 kHz with the sound right at the other side, and up to a
    /// third lower again while it's behind
    private static func cutoff(far: Float, behind: Float) -> Float {
        (18_000 - 14_000 * far) * (1 - 0.3 * behind)
    }

    /// the middle of the mix `lag` samples back, in between samples too
    @inline(__always)
    private static func read(_ ring: UnsafeMutablePointer<Float>, size: Int, at now: Int, lag: Float) -> Float {
        let whole = Int(lag)
        let part = lag - Float(whole)
        let a = ring[(now - whole + size) % size]
        let b = ring[(now - whole - 1 + size) % size]
        return a + (b - a) * part
    }

    /// keeps the loud bits under full scale without a hard edge
    @inline(__always)
    private static func soft(_ x: Float) -> Float {
        let size = abs(x)
        guard size > 0.9 else { return x }
        let over = 0.9 + 0.1 * tanh((size - 0.9) / 0.1)
        return x < 0 ? -over : over
    }
}

/// A small, soft room, after Freeverb: four combs and two all-passes an ear, the right ear's a touch longer so the
/// two sides differ. It takes the middle of the 8D sound and gives back its echo.
final class EightDRoom {
    private let combsLeft: [EightDLine]
    private let combsRight: [EightDLine]
    private let passesLeft: [EightDLine]
    private let passesRight: [EightDLine]

    init(rate: Float) {
        let scale = rate / 44_100
        let combs = [1116, 1188, 1277, 1356]
        let passes = [556, 441]
        combsLeft = combs.map { EightDLine(Int(Float($0) * scale)) }
        combsRight = combs.map { EightDLine(Int(Float($0 + 23) * scale)) }
        passesLeft = passes.map { EightDLine(Int(Float($0) * scale)) }
        passesRight = passes.map { EightDLine(Int(Float($0 + 23) * scale)) }
    }

    func run(_ input: Float) -> (left: Float, right: Float) {
        let feed = input * 0.06
        var left: Float = 0
        var right: Float = 0
        for line in combsLeft { left += line.comb(feed) }
        for line in combsRight { right += line.comb(feed) }
        for line in passesLeft { left = line.allPass(left) }
        for line in passesRight { right = line.allPass(right) }
        return (left, right)
    }
}

/// one delay line of the room
final class EightDLine {
    private let size: Int
    private let data: UnsafeMutablePointer<Float>
    private var at = 0
    private var store: Float = 0

    init(_ length: Int) {
        let size = max(length, 1)
        self.size = size
        data = UnsafeMutablePointer<Float>.allocate(capacity: size)
        data.initialize(repeating: 0, count: size)
    }

    deinit {
        data.deallocate()
    }

    /// what went in a while ago, fed back in softly with its highs worn down
    @inline(__always)
    func comb(_ input: Float) -> Float {
        let out = data[at]
        store = out * 0.65 + store * 0.35
        data[at] = input + store * 0.82
        at = at + 1 == size ? 0 : at + 1
        return out
    }

    /// smears the sound in time without colouring it
    @inline(__always)
    func allPass(_ input: Float) -> Float {
        let delayed = data[at]
        data[at] = input + delayed * 0.5
        at = at + 1 == size ? 0 : at + 1
        return delayed - input
    }
}
