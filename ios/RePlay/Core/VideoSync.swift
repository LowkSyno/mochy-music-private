import AVFoundation
import Foundation

// MARK: - where the song sits in its video

/// Where a song's moments sit in its music video: stretches of steady shift, split where the video adds an intro or
/// a skit, or cuts a part out. In each stretch the video runs `deltaMs` ahead of the song (behind, when negative).
/// The same idea as Mochy's SongVideoMap on Android.
struct SongVideoMap: Codable, Equatable, Sendable {
    struct Run: Codable, Equatable, Sendable {
        var fromSongMs: Int64
        var toSongMs: Int64
        var deltaMs: Int64
    }

    var runs: [Run]

    /// how far the video is from the song at a song time; between two stretches, a cut goes to the nearer one
    func deltaAt(_ songMs: Int64) -> Int64 {
        guard let last = runs.last else { return 0 }
        guard let after = runs.firstIndex(where: { $0.toSongMs >= songMs }) else { return last.deltaMs }
        let run = runs[after]
        if songMs >= run.fromSongMs || after == 0 { return run.deltaMs }
        let before = runs[after - 1]
        return songMs - before.toSongMs < run.fromSongMs - songMs ? before.deltaMs : run.deltaMs
    }

    /// the moment in the video that goes with a moment in the song, both in seconds
    func videoTime(at songSeconds: Double) -> Double {
        guard songSeconds.isFinite else { return songSeconds }
        return songSeconds + Double(deltaAt(Int64(songSeconds * 1000))) / 1000
    }
}

// MARK: - listening

/// A recording boiled down to one 32-bit print every 32 ms. A print survives a different codec, volume or mix of the
/// same master, so the song and the sound of its video print alike wherever they share the recording.
struct AudioPrints: Sendable {
    static let sampleRate = 8_000
    static let frameSize = 2_048
    static let hop = 256
    static let frameMs: Int64 = 32

    let prints: [UInt32]
    /// false where the recording is quiet (a fade, a gap), which never casts a vote
    let loud: [Bool]
    let originMs: Int64

    var count: Int { prints.count }

    func timeMs(_ frame: Int) -> Int64 { originMs + Int64(frame) * AudioPrints.frameMs }
}

/// Turns sound into prints: for each pair of neighbouring pitch bands, whether the lower one gained on the upper since
/// the moment before. Fed one sample at a time, 8,000 a second, in one channel.
final class AudioPrinter {
    /// 33 bands make 32 bits; 300 Hz to 2 kHz is where music keeps its shape through any codec
    private static let bandCount = 33
    private static let quietFraction: Float = 0.001
    /// under 20 seconds there's too little to place anything
    private static let minFrames = 600
    private static let hann: [Float] = (0..<AudioPrints.frameSize).map { i in
        Float(0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(AudioPrints.frameSize - 1)))
    }
    private static let bandStart: [Int] = {
        let low = 300.0
        let high = 2_000.0
        var edges = (0...AudioPrinter.bandCount).map { band -> Int in
            let hz = low * pow(high / low, Double(band) / Double(AudioPrinter.bandCount))
            return Int((hz * Double(AudioPrints.frameSize) / Double(AudioPrints.sampleRate)).rounded())
        }
        for i in 1..<edges.count where edges[i] <= edges[i - 1] {
            edges[i] = edges[i - 1] + 1
        }
        return edges
    }()

    private let fft = FFT(size: AudioPrints.frameSize)
    private var origin: Int64?
    private var window = [Float](repeating: 0, count: AudioPrints.frameSize)
    private var filled = 0
    private var next = 0
    private var sinceFrame = 0
    private var real = [Float](repeating: 0, count: AudioPrints.frameSize)
    private var imaginary = [Float](repeating: 0, count: AudioPrints.frameSize)
    private var bands = [Float](repeating: 0, count: AudioPrinter.bandCount)
    private var previousBands = [Float](repeating: 0, count: AudioPrinter.bandCount)
    private var hasPrevious = false
    private var prints: [UInt32] = []
    private var energies: [Float] = []

    /// where in the recording the first sample sits
    func begin(atMs ms: Int64) {
        if origin == nil { origin = ms }
    }

    func add(_ sample: Float) {
        // a ring of the newest frame's worth of samples; next is where the oldest one sits
        window[next] = sample
        next = (next + 1) % AudioPrints.frameSize
        if filled < AudioPrints.frameSize { filled += 1 }
        if filled < AudioPrints.frameSize { return }
        sinceFrame += 1
        if sinceFrame < AudioPrints.hop && !prints.isEmpty { return }
        sinceFrame = 0
        analyzeFrame()
    }

    func finish() -> AudioPrints? {
        guard prints.count >= AudioPrinter.minFrames else { return nil }
        let sorted = energies.sorted()
        // quiet against the recording's own loud parts, so a fade or a silent gap never casts a vote
        let floor = sorted[Int(Double(sorted.count) * 0.9)] * AudioPrinter.quietFraction
        return AudioPrints(prints: prints, loud: energies.map { $0 > floor }, originMs: origin ?? 0)
    }

    private func analyzeFrame() {
        let size = AudioPrints.frameSize
        for i in 0..<size {
            real[i] = window[(next + i) % size] * AudioPrinter.hann[i]
            imaginary[i] = 0
        }
        fft.transform(&real, &imaginary)
        var total: Float = 0
        for band in 0..<AudioPrinter.bandCount {
            var energy: Float = 0
            for bin in AudioPrinter.bandStart[band]..<AudioPrinter.bandStart[band + 1] {
                energy += real[bin] * real[bin] + imaginary[bin] * imaginary[bin]
            }
            bands[band] = energy
            total += energy
        }
        var mark: UInt32 = 0
        if hasPrevious {
            for bit in 0..<(AudioPrinter.bandCount - 1) {
                let now = bands[bit] - bands[bit + 1]
                let before = previousBands[bit] - previousBands[bit + 1]
                if now - before > 0 { mark |= UInt32(1) << UInt32(bit) }
            }
        }
        previousBands = bands
        hasPrevious = true
        prints.append(mark)
        energies.append(total)
    }
}

/// A plain radix-2 Fourier transform, worked in place on the two halves of a complex signal.
final class FFT {
    private let size: Int
    private let cosines: [Float]
    private let sines: [Float]
    private let swaps: [(Int, Int)]

    init(size: Int) {
        self.size = size
        var levels = 0
        while (1 << levels) < size { levels += 1 }
        cosines = (0..<size / 2).map { Float(cos(2 * Double.pi * Double($0) / Double(size))) }
        sines = (0..<size / 2).map { Float(sin(2 * Double.pi * Double($0) / Double(size))) }
        var pairs: [(Int, Int)] = []
        for i in 0..<size {
            var rest = i
            var flipped = 0
            for _ in 0..<levels {
                flipped = (flipped << 1) | (rest & 1)
                rest >>= 1
            }
            if flipped > i { pairs.append((i, flipped)) }
        }
        swaps = pairs
    }

    func transform(_ real: inout [Float], _ imaginary: inout [Float]) {
        for (a, b) in swaps {
            real.swapAt(a, b)
            imaginary.swapAt(a, b)
        }
        var half = 1
        while half < size {
            let step = size / (half * 2)
            var start = 0
            while start < size {
                var k = 0
                for j in start..<(start + half) {
                    let l = j + half
                    let wr = cosines[k]
                    let wi = -sines[k]
                    let tr = real[l] * wr - imaginary[l] * wi
                    let ti = real[l] * wi + imaginary[l] * wr
                    real[l] = real[j] - tr
                    imaginary[l] = imaginary[j] - ti
                    real[j] += tr
                    imaginary[j] += ti
                    k += step
                }
                start += half * 2
            }
            half *= 2
        }
    }
}

// MARK: - matching

/// Finds where each stretch of a song is in its music video by their prints, which a chorus heard twice can't fool.
/// A straight port of Mochy's AudioMatcher on Android.
enum AudioMatcher {
    /// about five seconds of song per block
    private static let blockFrames = 156
    private static let maxRepeats = 24
    private static let maxCandidates = 4
    /// two unrelated prints differ in 16 bits of 32; the same music, even re-encoded, in well under 11
    private static let randomBitErrors: Float = 16
    private static let maxBitErrors: Float = 10.5
    private static let sameShiftFrames = 2
    private static let slackFrames = 6
    private static let jumpCost: Float = 0.6
    private static let minBlocks = 3
    private static let minMatchedShare: Float = 0.35

    private struct Node {
        let block: Int
        let from: Int
        let to: Int
        let offset: Int
        let score: Float
    }

    /// nil when the two don't share a recording (a live version, a remix) or too little lines up to trust
    static func match(song: AudioPrints, video: AudioPrints) -> SongVideoMap? {
        guard song.count > 0, video.count > 0 else { return nil }
        let index = indexOf(video)
        var nodes: [Node] = []
        let blocks = (song.count + blockFrames - 1) / blockFrames
        var loudSongFrames = 0
        for block in 0..<blocks {
            let from = block * blockFrames
            let to = min(song.count, from + blockFrames)
            let loudHere = loudCount(song, from, to)
            loudSongFrames += loudHere
            if loudHere < blockFrames / 4 { continue }
            for offset in candidates(song, from, to, index) {
                let (best, errors) = refine(song, video, from, to, offset)
                if errors <= maxBitErrors {
                    nodes.append(Node(block: block, from: from, to: to, offset: best, score: 1 - errors / randomBitErrors))
                }
            }
        }
        let path = bestPath(nodes)
        let matchedFrames = path.reduce(0) { $0 + loudCount(song, $1.from, $1.to) }
        guard path.count >= minBlocks, Float(matchedFrames) >= Float(loudSongFrames) * minMatchedShare else { return nil }
        return SongVideoMap(runs: runsOf(path, song, video))
    }

    private static func loudCount(_ prints: AudioPrints, _ from: Int, _ to: Int) -> Int {
        var count = 0
        for frame in from..<to where prints.loud[frame] { count += 1 }
        return count
    }

    /// every print the video has, minus the ones it's full of (silence, a held note), which say nothing about where you are
    private static func indexOf(_ video: AudioPrints) -> [UInt32: [Int]] {
        var positions: [UInt32: [Int]] = [:]
        for frame in 0..<video.count where video.loud[frame] {
            positions[video.prints[frame], default: []].append(frame)
        }
        return positions.filter { $0.value.count <= maxRepeats }
    }

    /// where a block could sit in the video: the shifts its prints (and their one-bit slips) vote for most
    private static func candidates(_ song: AudioPrints, _ from: Int, _ to: Int, _ index: [UInt32: [Int]]) -> [Int] {
        var votes: [Int: Int] = [:]
        for frame in from..<to where song.loud[frame] {
            let mark = song.prints[frame]
            for bit in -1..<32 {
                let probe = bit < 0 ? mark : mark ^ (UInt32(1) << UInt32(bit))
                guard let found = index[probe] else { continue }
                for videoFrame in found {
                    votes[videoFrame - frame, default: 0] += 1
                }
            }
        }
        // each shift's votes plus its neighbours', since a shift can land a frame either side
        var ranked: [(offset: Int, weight: Int)] = []
        for (offset, count) in votes {
            let near: Int = (votes[offset - 1] ?? 0) + (votes[offset + 1] ?? 0)
            ranked.append((offset: offset, weight: count + near))
        }
        ranked.sort { $0.weight > $1.weight }
        var picked: [Int] = []
        for entry in ranked {
            if picked.count >= maxCandidates { break }
            if !picked.contains(where: { abs($0 - entry.offset) <= 3 }) { picked.append(entry.offset) }
        }
        return picked
    }

    /// the exact shift near a guess, and how many of 32 bits differ there on average
    private static func refine(_ song: AudioPrints, _ video: AudioPrints, _ from: Int, _ to: Int, _ guess: Int) -> (Int, Float) {
        var best = guess
        var bestErrors = Float.greatestFiniteMagnitude
        for offset in (guess - 2)...(guess + 2) {
            let errors = bitErrors(song, video, from, to, offset)
            if errors < bestErrors {
                bestErrors = errors
                best = offset
            }
        }
        return (best, bestErrors)
    }

    private static func bitErrors(_ song: AudioPrints, _ video: AudioPrints, _ from: Int, _ to: Int, _ offset: Int) -> Float {
        var errors = 0
        var compared = 0
        for frame in from..<to {
            let videoFrame = frame + offset
            guard song.loud[frame], videoFrame >= 0, videoFrame < video.count else { continue }
            errors += (song.prints[frame] ^ video.prints[videoFrame]).nonzeroBitCount
            compared += 1
        }
        guard compared > 0, compared >= (to - from) / 4 else { return .greatestFiniteMagnitude }
        return Float(errors) / Float(compared)
    }

    /// the best run of blocks that only moves forward through the video, a change of shift costing about one block
    private static func bestPath(_ nodes: [Node]) -> [Node] {
        guard !nodes.isEmpty else { return [] }
        let sorted = nodes.sorted { $0.block < $1.block }
        var total = [Float](repeating: 0, count: sorted.count)
        var previous = [Int](repeating: -1, count: sorted.count)
        for i in sorted.indices {
            let node = sorted[i]
            total[i] = node.score
            for j in 0..<i {
                let before = sorted[j]
                if before.block >= node.block { continue }
                // the video plays on: this block can't start before the last one ended there
                if node.from + node.offset < before.to + before.offset - slackFrames { continue }
                let penalty: Float = abs(node.offset - before.offset) > sameShiftFrames ? jumpCost : 0
                let candidate = total[j] - penalty + node.score
                if candidate > total[i] {
                    total[i] = candidate
                    previous[i] = j
                }
            }
        }
        guard var at = total.indices.max(by: { total[$0] < total[$1] }) else { return [] }
        var path: [Node] = []
        while at != -1 {
            path.append(sorted[at])
            at = previous[at]
        }
        return path.reversed()
    }

    /// blocks on one shift become one stretch; where two meet, the cut goes on the exact frame the prints agree with
    private static func runsOf(_ path: [Node], _ song: AudioPrints, _ video: AudioPrints) -> [SongVideoMap.Run] {
        var groups: [[Node]] = []
        for node in path {
            if let last = groups.last?.last, abs(node.offset - last.offset) <= sameShiftFrames {
                groups[groups.count - 1].append(node)
            } else {
                groups.append([node])
            }
        }
        let shifts = groups.map { group in group.map(\.offset).sorted()[group.count / 2] }
        var starts = groups.map { $0[0].from }
        var ends = groups.map { $0[$0.count - 1].to }
        if groups.count > 1 {
            for g in 0..<(groups.count - 1) {
                let split = splitPoint(song, video, groups[g][groups[g].count - 1].from, groups[g + 1][0].to, shifts[g], shifts[g + 1])
                ends[g] = split
                starts[g + 1] = split
            }
        }
        return groups.indices.map { g in
            let delta = video.originMs - song.originMs + Int64(shifts[g]) * AudioPrints.frameMs
            return SongVideoMap.Run(fromSongMs: song.timeMs(starts[g]), toSongMs: song.timeMs(ends[g]) - 1, deltaMs: delta)
        }
    }

    private static func splitPoint(_ song: AudioPrints, _ video: AudioPrints, _ from: Int, _ to: Int, _ before: Int, _ after: Int) -> Int {
        guard from < to else { return from }
        func errorsAt(_ frame: Int, _ offset: Int) -> Int {
            let videoFrame = frame + offset
            guard song.loud[frame], videoFrame >= 0, videoFrame < video.count else { return 16 }
            return (song.prints[frame] ^ video.prints[videoFrame]).nonzeroBitCount
        }
        // the errors if the cut were at each frame: the earlier shift before it, the later one after
        var cost = 0
        for frame in from..<to { cost += errorsAt(frame, after) }
        var bestCost = cost
        var best = from
        for frame in from..<to {
            cost += errorsAt(frame, before) - errorsAt(frame, after)
            if cost < bestCost {
                bestCost = cost
                best = frame + 1
            }
        }
        return best
    }
}

// MARK: - the two recordings

/// Listens to a song and its music video side by side and works out where the song sits in the video, the way Mochy
/// does it on Android, so a video with a long intro, a skit in the middle or a cut verse still moves in step with the
/// song. Only the first 90 seconds of each are heard: about a megabyte and a half of plain audio each, fetched once.
/// A match is remembered for good; no match is tried again after ten minutes.
actor VideoSync {
    static let shared = VideoSync()

    private static let storeKey = "rp.videoSync"
    /// enough to line up any intro or cut without downloading two whole streams
    private static let listenSeconds = 90.0
    private static let missRetry: TimeInterval = 10 * 60
    private static let keepMaps = 400

    private struct Stored: Codable {
        var maps: [String: SongVideoMap]
        var order: [String]
    }

    private var maps: [String: SongVideoMap] = [:]
    private var order: [String] = []
    private var misses: [String: Date] = [:]
    private var heard: [String: AudioPrints] = [:]
    private var heardOrder: [String] = []
    private var working: Set<String> = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: VideoSync.storeKey),
           let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            maps = stored.maps
            order = stored.order
        }
    }

    /// the map for a song and its video, or nil when they don't share a recording or one of them couldn't be heard
    func map(song: String, video: String) async -> SongVideoMap? {
        let key = "\(song)>\(video)"
        if let known = maps[key] { return known }
        if let missed = misses[key], Date().timeIntervalSince(missed) < VideoSync.missRetry { return nil }
        guard !working.contains(key) else { return nil }
        working.insert(key)
        defer { working.remove(key) }
        guard let songPrints = await prints(of: song), !Task.isCancelled,
              let videoPrints = await prints(of: video), !Task.isCancelled else {
            if !Task.isCancelled { misses[key] = Date() }
            return nil
        }
        guard let map = AudioMatcher.match(song: songPrints, video: videoPrints) else {
            misses[key] = Date()
            return nil
        }
        remember(map, for: key)
        return map
    }

    private func remember(_ map: SongVideoMap, for key: String) {
        maps[key] = map
        order.removeAll { $0 == key }
        order.append(key)
        while order.count > VideoSync.keepMaps {
            maps[order.removeFirst()] = nil
        }
        if let data = try? JSONEncoder().encode(Stored(maps: maps, order: order)) {
            UserDefaults.standard.set(data, forKey: VideoSync.storeKey)
        }
    }

    private func prints(of id: String) async -> AudioPrints? {
        if let known = heard[id] { return known }
        let file: URL
        var fetched = false
        if let local = await Downloads.shared.localAudio(for: id) {
            file = local
        } else {
            guard let head = await VideoSync.fetchStart(of: id) else { return nil }
            file = head
            fetched = true
        }
        defer {
            if fetched { try? FileManager.default.removeItem(at: file) }
        }
        guard let prints = await VideoSync.listen(to: file) else { return nil }
        heard[id] = prints
        heardOrder.removeAll { $0 == id }
        heardOrder.append(id)
        while heardOrder.count > 6 {
            heard[heardOrder.removeFirst()] = nil
        }
        return prints
    }

    /// The start of a recording as a small file of its own. YouTube's audio comes in whole pieces listed up front, so
    /// it's cut where a piece ends and the phone reads it as a complete, shorter recording.
    private static func fetchStart(of id: String) async -> URL? {
        guard let link = try? await YouTube.shared.downloadLink(for: id) else { return nil }
        do {
            let head = try await piece(of: link, from: 0, to: 65_535)
            var end = Int64(cutPoint(in: head, seconds: listenSeconds + 6) ?? 1_800_000)
            if let size = link.size { end = min(end, size) }
            var data = Data(head.prefix(Int(min(end, Int64(head.count)))))
            while Int64(data.count) < end {
                try Task.checkCancellation()
                let from = Int64(data.count)
                let more = try await piece(of: link, from: from, to: min(from + 2_000_000, end) - 1)
                if more.isEmpty { break }
                data.append(more)
            }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("rp-listen", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent("\(id)-\(UUID().uuidString.prefix(8)).m4a")
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            return nil
        }
    }

    private static func piece(of link: YouTube.DownloadLink, from: Int64, to: Int64) async throws -> Data {
        var request = URLRequest(url: link.url, timeoutInterval: 20)
        request.setValue(link.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("bytes=\(from)-\(to)", forHTTPHeaderField: "Range")
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 || code == 206 else { throw URLError(.badServerResponse) }
        // 200 means the whole file came back from the start: keep just the part that was asked for
        if code == 200 { return Data(data.dropFirst(Int(from)).prefix(Int(to - from + 1))) }
        return data
    }

    /// Where to cut a recording so it holds at least `seconds` of sound in whole pieces, read off the index ("sidx")
    /// at the top of YouTube's audio files. Nil when the file has no such index.
    static func cutPoint(in head: Data, seconds: Double) -> Int? {
        let bytes = [UInt8](head)
        func number(_ at: Int, _ width: Int) -> UInt64? {
            guard at >= 0, at + width <= bytes.count else { return nil }
            var value: UInt64 = 0
            for i in 0..<width { value = value << 8 | UInt64(bytes[at + i]) }
            return value
        }
        var at = 0
        while at + 8 <= bytes.count {
            guard var size = number(at, 4) else { return nil }
            let type = String(decoding: bytes[(at + 4)..<(at + 8)], as: UTF8.self)
            var header = 8
            if size == 1 {
                guard let large = number(at + 8, 8) else { return nil }
                size = large
                header = 16
            }
            guard size >= UInt64(header), size < UInt64(Int32.max) else { return nil }
            if type == "sidx" {
                var p = at + header
                guard let version = number(p, 1) else { return nil }
                p += 8
                guard let timescale = number(p, 4), timescale > 0 else { return nil }
                p += 4
                let firstOffset: UInt64
                if version == 0 {
                    guard let value = number(p + 4, 4) else { return nil }
                    firstOffset = value
                    p += 8
                } else {
                    guard let value = number(p + 8, 8) else { return nil }
                    firstOffset = value
                    p += 16
                }
                guard let count = number(p + 2, 2) else { return nil }
                p += 4
                var offset = UInt64(at) + size + firstOffset
                var heard = 0.0
                for _ in 0..<Int(count) {
                    guard let reference = number(p, 4), let length = number(p + 4, 4) else { break }
                    p += 12
                    offset += reference & 0x7FFF_FFFF
                    heard += Double(length) / Double(timescale)
                    if heard >= seconds { break }
                }
                return Int(offset)
            }
            at += Int(size)
        }
        return nil
    }

    /// the recording's first 90 seconds as prints, read at 8,000 samples a second in one channel
    private static func listen(to file: URL) async -> AudioPrints? {
        let asset = AVURLAsset(url: file)
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: AudioPrints.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: listenSeconds, preferredTimescale: 1000))
        guard reader.startReading() else { return nil }
        let printer = AudioPrinter()
        var samples = [Int16]()
        // a file cut short can end on an error: whatever was read up to there still counts
        while let buffer = output.copyNextSampleBuffer() {
            if Task.isCancelled {
                reader.cancelReading()
                return nil
            }
            let start = CMSampleBufferGetPresentationTimeStamp(buffer)
            if start.isValid, start.seconds.isFinite { printer.begin(atMs: Int64(start.seconds * 1000)) }
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let count = CMBlockBufferGetDataLength(block) / 2
            guard count > 0 else { continue }
            if samples.count < count { samples = [Int16](repeating: 0, count: count) }
            let copied = samples.withUnsafeMutableBytes { raw -> Bool in
                guard let base = raw.baseAddress else { return false }
                return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count * 2, destination: base) == kCMBlockBufferNoErr
            }
            guard copied else { continue }
            for i in 0..<count {
                printer.add(Float(samples[i]) / 32_768)
            }
        }
        return printer.finish()
    }
}
