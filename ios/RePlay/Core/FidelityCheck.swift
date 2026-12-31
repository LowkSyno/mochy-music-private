import Foundation

// Tells a truly lossless file from an MP3 saved as FLAC. A lossy encoder cuts the top of the sound off with a wall no
// recording has, so the check adds up the whole song's spectrum and looks for that wall. The maths and its limits are
// the ones in Mochy Music's audio analysis by realidkroo, brought over from Kotlin.

struct Fidelity: Codable, Equatable {
    enum Verdict: String, Codable { case lossless, lossyTranscode, upsampled, unclear }

    var verdict: Verdict
    /// 0...1, how sure it is
    var confidence: Double
    /// where the encoder's wall sits, when there is one
    var cutoffHz: Double?
    /// how high the sound really reaches
    var reachHz: Double
}

enum FidelityCheck {
    /// a CD master's own filter sits from about 20.5 kHz up; a wall under it was put there by a lossy encoder
    private static let lossyCeiling: Float = 20_500
    /// a hi-res file whose sound stops here was made from a 44.1 or 48 kHz master
    private static let upsampledCeiling: Float = 24_500
    /// drops steeper than this across one kHz don't happen in recorded sound
    private static let wallDb: Float = 24
    private static let lowestFloorDb: Float = -140
    /// a top this loud is music, not dither
    private static let soundAtTopDb: Float = -110

    /// `average` and `peak` are power per bin, `binHz` apart, from 0 Hz up to half the sample rate
    static func judge(average: [Float], peak: [Float], binHz: Float, sampleRate: Double) -> Fidelity {
        let nyquist = Float(sampleRate / 2)
        let radius = max(1, Int((150 / binHz).rounded()))
        let avgDb = smoothDb(average, radius), peakDb = smoothDb(peak, radius)
        let last = min(avgDb.count - 1, Int(nyquist * 0.995 / binHz))
        let first = min(Int(1_000 / binHz), last)
        // what's left at the very top is the floor; if there's still sound up there, the song simply reaches the top
        let topFrom = min(max(Int(nyquist * 0.975 / binHz), first), last)
        let top = avgDb[topFrom...last].sorted()
        let topLevel = top[top.count / 2]
        let floor = max(topLevel, lowestFloorDb)
        var reach = last
        if topLevel <= soundAtTopDb {
            reach = stride(from: last, through: first, by: -1).first { avgDb[$0] > floor + 12 } ?? first
        }
        let reachHz = Float(reach) * binHz
        let wall = steepestDrop(peakDb, avgDb, binHz, first, last, floor)
        let sure = min(max(((wall?.drop ?? 0) - 18) / 22, 0), 1) * 0.39 + 0.6

        func said(_ verdict: Fidelity.Verdict, _ confidence: Float) -> Fidelity {
            Fidelity(verdict: verdict, confidence: Double(confidence), cutoffHz: wall.map { Double($0.hz) }, reachHz: Double(reachHz))
        }
        if let wall, wall.hz < lossyCeiling { return said(.lossyTranscode, sure) }
        if sampleRate >= 88_200 {
            if let wall, wall.hz < upsampledCeiling { return said(.upsampled, sure) }
            if reachHz < upsampledCeiling { return said(.upsampled, 0.6) }
        }
        // reaching close to the top with no wall on the way is what a real lossless master looks like
        if reachHz >= min(18_000, nyquist * 0.8) { return said(.lossless, reachHz >= 19_500 ? 0.96 : 0.85) }
        return said(.unclear, 0.5)
    }

    /// where the spectrum falls hardest within one kHz and stays down, and by how much
    private static func steepestDrop(_ peakDb: [Float], _ avgDb: [Float], _ binHz: Float, _ first: Int, _ last: Int,
                                     _ floor: Float) -> (hz: Float, drop: Float)? {
        let span = max(2, Int((1_000 / binHz).rounded()))
        let from = max(first, Int(4_000 / binHz))
        guard from < last - span else { return nil }
        var at = -1
        var most: Float = 0
        for i in from..<(last - span) {
            let drop = min(peakDb[i] - peakDb[i + span], avgDb[i] - avgDb[i + span])
            if drop > most { most = drop; at = i }
        }
        guard at >= 0, most >= wallDb else { return nil }
        // past the wall it has to stay down, not climb back like a notch
        let after = at + span
        let tail = avgDb[after..<max(after + 1, min(last + 1, after + span * 3))]
        guard tail.reduce(0, +) / Float(tail.count) <= floor + 10 else { return nil }
        let level = avgDb[at]
        var knee = at
        while knee < after, avgDb[knee + 1] > level - 6 { knee += 1 }
        return (Float(knee) * binHz, most)
    }

    private static func smoothDb(_ power: [Float], _ radius: Int) -> [Float] {
        var sums = [Double](repeating: 0, count: power.count + 1)
        for i in power.indices { sums[i + 1] = sums[i] + Double(power[i]) }
        return power.indices.map { i in
            let a = max(0, i - radius), b = min(power.count, i + radius + 1)
            let mean = (sums[b] - sums[a]) / Double(b - a)
            return mean <= 1e-30 ? -300 : Float(10 * log10(mean))
        }
    }
}

/// The whole song's spectrum, added up as it's read: the average power of every bin and the loudest each one got.
/// A full-scale sine reads 1.
final class SpectrumMeter {
    let binHz: Float
    private let size: Int, half: Int, hop: Int
    private let window: [Float], cosines: [Float], sines: [Float], reversed: [Int]
    private let calibration: Float
    private var left: [Float], right: [Float], re: [Float], im: [Float]
    private var averages: [Double], peaks: [Float]
    private var spectra = 0, written = 0, nextStart = 0

    init(sampleRate: Double, expectedFrames: Int) {
        let size = sampleRate <= 48_000 ? 4_096 : sampleRate <= 96_000 ? 8_192 : 16_384
        self.size = size
        half = size / 2
        binHz = Float(sampleRate / Double(size))
        // a long song steps further between looks, so it never takes more than some 13,000 of them
        hop = max(size / 4, Int((Double(max(expectedFrames, Int(sampleRate))) / 12_800).rounded(.up)))
        let shape = (0..<size).map { i -> Float in
            let x = 2 * Double.pi * Double(i) / Double(size - 1)
            let a = 0.35875 - 0.48829 * cos(x)
            let b = 0.14128 * cos(2 * x) - 0.01168 * cos(3 * x)
            return Float(a + b)
        }
        window = shape
        let level = shape.reduce(0, +) / 2
        calibration = 1 / (level * level)
        cosines = (0..<(size / 2)).map { Float(cos(2 * Double.pi * Double($0) / Double(size))) }
        sines = (0..<(size / 2)).map { Float(sin(2 * Double.pi * Double($0) / Double(size))) }
        let bits = size.trailingZeroBitCount
        reversed = (0..<size).map { i in
            var from = i, to = 0
            for _ in 0..<bits { to = to << 1 | from & 1; from >>= 1 }
            return to
        }
        left = [Float](repeating: 0, count: size)
        right = left
        re = left
        im = left
        averages = [Double](repeating: 0, count: size / 2 + 1)
        peaks = [Float](repeating: 0, count: size / 2 + 1)
    }

    /// a mono file gives the same samples twice
    func add(_ l: UnsafePointer<Float>, _ r: UnsafePointer<Float>, count: Int) {
        for i in 0..<count {
            let at = written & (size - 1)
            left[at] = l[i]
            right[at] = r[i]
            written += 1
            if written - nextStart == size {
                look()
                nextStart += hop
            }
        }
    }

    /// average and loudest power per bin, 0 Hz to half the sample rate; nil for a file too short to say anything
    func result() -> (average: [Float], peak: [Float])? {
        guard spectra > 0 else { return nil }
        return (averages.map { Float($0 / Double(spectra)) }, peaks)
    }

    /// both sides go through one transform: left as its even part, right as its odd part
    private func look() {
        let oldest = written & (size - 1), mask = size - 1
        for i in 0..<size {
            let at = (oldest + i) & mask, to = reversed[i]
            re[to] = left[at] * window[i]
            im[to] = right[at] * window[i]
        }
        transform()
        let scale = calibration / 4
        for k in 0...half {
            let n = (size - k) & mask
            let ar = re[k], ai = im[k], br = re[n], bi = im[n]
            let l = ((ar + br) * (ar + br) + (ai - bi) * (ai - bi)) * scale
            let r = ((ar - br) * (ar - br) + (ai + bi) * (ai + bi)) * scale
            averages[k] += Double(l + r) / 2
            peaks[k] = max(peaks[k], l, r)
        }
        spectra += 1
    }

    private func transform() {
        re.withUnsafeMutableBufferPointer { re in
            im.withUnsafeMutableBufferPointer { im in
                cosines.withUnsafeBufferPointer { cosines in
                    sines.withUnsafeBufferPointer { sines in
                        var width = 2
                        while width <= size {
                            let half = width / 2, step = size / width
                            var start = 0
                            while start < size {
                                for k in 0..<half {
                                    let c = cosines[k * step], s = -sines[k * step]
                                    let a = start + k, b = a + half
                                    let tr = re[b] * c - im[b] * s
                                    let ti = re[b] * s + im[b] * c
                                    re[b] = re[a] - tr
                                    im[b] = im[a] - ti
                                    re[a] += tr
                                    im[a] += ti
                                }
                                start += width
                            }
                            width *= 2
                        }
                    }
                }
            }
        }
    }
}

/// How many bits of a lossless file carry sound: 16-bit music saved as 24-bit leaves the lowest eight always empty.
struct BitGrid {
    private var used: Int32 = 0
    private var off = 0, seen = 0

    mutating func add(_ samples: UnsafePointer<Float>, count: Int) {
        for i in 0..<count {
            let scaled = samples[i] * 8_388_608
            guard scaled.isFinite, abs(scaled) <= 8_388_608 else { off += 1; continue }
            let whole = scaled.rounded()
            if abs(scaled - whole) > 0.001 { off += 1 } else { used |= Int32(abs(whole)) }
        }
        seen += count
    }

    /// nil when the samples don't sit on whole steps, as in a float file
    var bits: Int? {
        guard used != 0, off <= seen / 1_000 else { return nil }
        return 24 - min(used.trailingZeroBitCount, 23)
    }
}
