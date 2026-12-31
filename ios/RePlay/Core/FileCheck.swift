import AVFoundation
import AudioToolbox
import Foundation

/// Reads one of your own lossless files from start to end and says whether it's the real thing (FidelityCheck).
/// The answer is kept, so a file is only read once.
@MainActor @Observable
final class FileChecks {
    static let shared = FileChecks()
    private static let key = "rp.fileChecks"

    struct Report: Codable, Equatable, Sendable {
        var fidelity: Fidelity
        /// bits that carry sound, nil when they couldn't be read
        var bitsUsed: Int?
    }

    private(set) var reports: [String: Report]
    /// the file being read now, and how far it is
    private(set) var reading: String?
    private(set) var progress = 0.0
    private(set) var failed: Set<String> = []

    private init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
        reports = saved.flatMap { try? JSONDecoder().decode([String: Report].self, from: $0) } ?? [:]
    }

    func check(_ url: URL) async {
        let id = url.lastPathComponent
        guard reading == nil else { return }
        reading = id
        progress = 0
        failed.remove(id)
        defer { reading = nil }
        do {
            let report = try await Self.read(url) { done in
                Task { @MainActor in
                    if FileChecks.shared.reading == id { FileChecks.shared.progress = done }
                }
            }
            reports[id] = report
            save()
        } catch is CancellationError {
            // the page was closed before the end; the next look starts over
        } catch {
            failed.insert(id)
            AppLog.note("file check: couldn't read a file")
        }
    }

    func forget(_ name: String) {
        guard reports.removeValue(forKey: name) != nil else { return }
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(reports), forKey: Self.key)
    }

    private struct TooShort: Error {}

    /// off the main thread, a little at a time, so the music and the screen keep going
    nonisolated private static func read(_ url: URL, told: @escaping @Sendable (Double) -> Void) async throws -> Report {
        try await withThrowingTaskGroup(of: Report.self) { group in
            group.addTask(priority: .utility) {
                let file = try AVAudioFile(forReading: url)
                let format = file.processingFormat
                let step: AVAudioFrameCount = 32_768
                guard file.length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: step) else { throw TooShort() }
                let meter = SpectrumMeter(sampleRate: format.sampleRate, expectedFrames: Int(file.length))
                var grid = BitGrid()
                var lastTold = 0.0
                while file.framePosition < file.length {
                    try Task.checkCancellation()
                    try file.read(into: buffer, frameCount: step)
                    let count = Int(buffer.frameLength)
                    guard count > 0, let sides = buffer.floatChannelData else { break }
                    let left = sides[0], right = format.channelCount > 1 ? sides[1] : sides[0]
                    meter.add(left, right, count: count)
                    grid.add(left, count: count)
                    if format.channelCount > 1 { grid.add(right, count: count) }
                    let done = Double(file.framePosition) / Double(file.length)
                    if done - lastTold > 0.02 {
                        lastTold = done
                        told(done)
                    }
                }
                guard let spectrum = meter.result() else { throw TooShort() }
                let fidelity = FidelityCheck.judge(average: spectrum.average, peak: spectrum.peak, binHz: meter.binHz, sampleRate: format.sampleRate)
                return Report(fidelity: fidelity, bitsUsed: grid.bits)
            }
            guard let report = try await group.next() else { throw TooShort() }
            return report
        }
    }
}

/// What the phone knows about the sound playing now, read off the file or the stream itself; nothing guessed
struct SoundFacts: Equatable, Sendable {
    var sampleRate: Double?
    var bits: Int?
    var channels: Int?
    var kbps: Int?
    var bytes: Int?

    @MainActor
    static func now(_ item: AVPlayerItem?, file: URL?) async -> SoundFacts {
        var facts = SoundFacts()
        guard let item else { return facts }
        var track = try? await item.asset.loadTracks(withMediaType: .audio).first
        // a stream in pieces only shows its track once it plays
        if track == nil { track = item.tracks.compactMap(\.assetTrack).first { $0.mediaType == .audio } }
        if let track {
            if let description = try? await track.load(.formatDescriptions).first,
               let shape = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee {
                if shape.mSampleRate > 0 { facts.sampleRate = shape.mSampleRate }
                if shape.mChannelsPerFrame > 0 { facts.channels = Int(shape.mChannelsPerFrame) }
                facts.bits = bits(of: shape)
            }
            if let rate = try? await track.load(.estimatedDataRate), rate > 0 { facts.kbps = Int((Double(rate) / 1000).rounded()) }
        }
        if facts.kbps == nil, let said = item.accessLog()?.events.last?.indicatedBitrate, said > 0 {
            facts.kbps = Int((said / 1000).rounded())
        }
        if let file {
            let size = try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int
            facts.bytes = size
        }
        return facts
    }

    /// FLAC and ALAC say in their flags how many bits the music had before it was packed
    private static func bits(of shape: AudioStreamBasicDescription) -> Int? {
        switch shape.mFormatID {
        case kAudioFormatFLAC, kAudioFormatAppleLossless:
            return [1: 16, 2: 20, 3: 24, 4: 32][shape.mFormatFlags]
        case kAudioFormatLinearPCM:
            return shape.mBitsPerChannel > 0 ? Int(shape.mBitsPerChannel) : nil
        default:
            return nil
        }
    }
}
