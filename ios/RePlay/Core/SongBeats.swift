import AVFoundation
import Foundation
#if canImport(MusicUnderstanding)
import MusicUnderstanding
#endif

/// Where a song's bars and parts start, worked out on the phone itself from the saved file (iOS 27's Music
/// Understanding). It needs the whole file, so only downloaded songs and your own files get it. Streams keep Deezer's tempo.
struct SongBeats: Codable, Sendable {
    var bpm: Double?
    /// seconds into the song
    var bars: [Double]
    /// where the verse, chorus and so on begin
    var parts: [Double]

    /// the best spot to start a fade near `wanted`: a new part if one starts right there, else the closest bar
    func spot(near wanted: Double, earliest: Double, latest: Double) -> Double? {
        func closest(_ list: [Double]) -> Double? {
            list.filter { $0 >= earliest && $0 <= latest }.min { abs($0 - wanted) < abs($1 - wanted) }
        }
        return closest(parts) ?? closest(bars)
    }
}

@MainActor
final class SongBeatFinder {
    static let shared = SongBeatFinder()

    static var works: Bool {
        #if canImport(MusicUnderstanding)
        if #available(iOS 27.0, *) { return true }
        #endif
        return false
    }

    private var known: [String: SongBeats] = [:]
    /// looked at since the app opened, so one that can't be read isn't tried on every tick
    private var tried: Set<String> = []
    private let file: URL
    private let most = 300

    private init() {
        file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("song_beats.json")
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([String: SongBeats].self, from: data) {
            known = saved
        }
    }

    func beats(_ song: Song) -> SongBeats? { known[song.id] }

    /// the song's file on this phone, if it has one
    private func localFile(_ song: Song) -> URL? {
        if MyFiles.isFile(song.id) { return MyFiles.shared.url(for: song.id) }
        if let own = MyFiles.shared.ownCopy(of: song) { return own.url }
        let saved = OfflineFiles.audio(song.id)
        return Downloads.shared.isSaved(song.id) && FileManager.default.fileExists(atPath: saved.path) ? saved : nil
    }

    func find(_ song: Song) async {
        guard Self.works, known[song.id] == nil, !tried.contains(song.id), let source = localFile(song) else { return }
        tried.insert(song.id)
        let started = Date()
        guard let found = await Self.listen(to: source) else {
            AppLog.note("song beats: couldn't read one")
            return
        }
        if known.count >= most { known.removeAll() }
        known[song.id] = found
        if let bpm = found.bpm { Tempo.shared.measured(bpm, for: song) }
        if let data = try? JSONEncoder().encode(known) { try? data.write(to: file, options: .atomic) }
        AppLog.note("song beats: \(found.bars.count) bars, \(found.parts.count) parts in \(Int(Date().timeIntervalSince(started) * 1000)) ms")
    }

    nonisolated private static func listen(to source: URL) async -> SongBeats? {
        #if canImport(MusicUnderstanding)
        if #available(iOS 27.0, *) {
            let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            guard let session = try? await MusicUnderstandingSession(asset: asset),
                  let result = try? await session.analyze(for: [.rhythm, .structure]),
                  let rhythm = result.rhythm else { return nil }
            func clean(_ times: [CMTime]) -> [Double] {
                times.map { CMTimeGetSeconds($0) }.filter { $0.isFinite && $0 >= 0 }
            }
            let bpm = rhythm.beatsPerMinute.map { Double($0) }
            return SongBeats(bpm: bpm, bars: clean(rhythm.bars), parts: clean(result.structure?.sections.map { $0.start } ?? []))
        }
        #endif
        return nil
    }
}
