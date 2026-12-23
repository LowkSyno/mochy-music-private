import Foundation
import Observation

/// YouTube wouldn't answer for a long while, so the import stops there instead of calling every song left "not found".
struct ImportStalled: LocalizedError {
    var errorDescription: String? {
        "YouTube stopped answering for now. The songs found so far are saved, so start this import again in a while and it carries on from there."
    }
}

/// What the import page shows while the search has to wait for YouTube.
@MainActor
@Observable
final class ImportRest {
    static let shared = ImportRest()
    private(set) var until: Date?

    func show(_ seconds: Int) { until = Date().addingTimeInterval(Double(seconds)) }
    func clear() { if until != nil { until = nil } }
}

/// Keeps a big import at a speed YouTube puts up with, the same way Android does. Thousands of searches in a row get a
/// phone turned away for a while, so when they start failing every search rests together, a little longer each time,
/// and goes gentler afterwards. While they keep working it slowly runs more of them side by side.
actor ImportPace {
    static let mostAtOnce = 8
    private static let afterRest = 2
    private static let streakToSpeedUp = 15
    private static let failuresBeforeRest = 4
    /// seconds, one after another while nothing gets through: about 12 minutes in all
    private static let rests = [15, 30, 60, 90, 120, 180, 240]

    /// how many searches may run side by side right now, and the most it goes up to
    private var atOnce = 4
    private var ceiling = ImportPace.mostAtOnce
    private var running = 0
    private var streak = 0
    private var failedInRow = 0
    private var restsTaken = 0
    private var restUntil = Date.distantPast
    private var gap: TimeInterval = 0
    private var nextStart = Date.distantPast
    /// how many searches have worked, to see whether others got through while one kept failing
    private(set) var worked = 0

    /// waits for the rest to end and for this search's turn. Every turn ends with done()
    func turn() async throws {
        while true {
            try Task.checkCancellation()
            let now = Date()
            let start = max(restUntil, nextStart)
            if start > now {
                try await Task.sleep(for: .seconds(start.timeIntervalSince(now)))
            } else if running >= atOnce {
                try await Task.sleep(for: .milliseconds(25))
            } else {
                running += 1
                nextStart = now.addingTimeInterval(gap)
                return
            }
        }
    }

    /// the search came back, whatever it brought
    func done() { running -= 1 }

    func succeeded() async {
        worked += 1
        failedInRow = 0
        restsTaken = 0
        streak += 1
        if streak >= Self.streakToSpeedUp {
            streak = 0
            if atOnce < ceiling { atOnce += 1 }
            gap = gap <= 0.25 ? 0 : gap / 2
        }
        await ImportRest.shared.clear()
    }

    /// a few failures with nothing getting through in between means YouTube is turning everything away
    func failed() async throws {
        // searches that were already on their way when the rest began
        guard Date() >= restUntil else { return }
        failedInRow += 1
        streak = 0
        guard failedInRow >= Self.failuresBeforeRest else { return }
        guard restsTaken < Self.rests.count else { throw ImportStalled() }
        let rest = Self.rests[restsTaken]
        restsTaken += 1
        failedInRow = 0
        // this many was too many, so it stays under that from here on
        if atOnce > Self.afterRest { ceiling = max(atOnce - 1, Self.afterRest + 1) }
        atOnce = Self.afterRest
        gap = min(max(gap * 2, 0.25), 1.5)
        restUntil = Date().addingTimeInterval(Double(rest))
        await AppLog.note("import: resting \(rest) s")
        await ImportRest.shared.show(rest)
    }
}

/// Every song an import finds, written down the moment it's found, so one that was stopped or closed picks up where it
/// was instead of searching again.
actor ImportFound {
    static let shared = ImportFound()

    private struct Found: Codable {
        var key: String
        var at: Date
        var song: Song
    }

    private static let keep: TimeInterval = 14 * 24 * 60 * 60
    private var songs: [String: Found]?

    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("import_found.jsonl")
    }

    private static func key(_ track: ImportTrack) -> String {
        "\(track.title.lowercased())|\(track.artists.joined(separator: ",").lowercased())|\(track.seconds)"
    }

    func song(for track: ImportTrack) -> Song? { all()[Self.key(track)]?.song }

    func add(_ song: Song, for track: ImportTrack) {
        let found = Found(key: Self.key(track), at: Date(), song: song)
        _ = all()
        songs?[found.key] = found
        // one line per song: adding to the end is quick however long the list gets
        guard var line = try? JSONEncoder().encode(found) else { return }
        line.append(0x0A)
        if let handle = try? FileHandle(forWritingTo: Self.file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? line.write(to: Self.file, options: .atomic)
        }
    }

    private func all() -> [String: Found] {
        if let songs { return songs }
        var read: [String: Found] = [:]
        var lines = 0
        let decoder = JSONDecoder()
        for line in ((try? Data(contentsOf: Self.file)) ?? Data()).split(separator: 0x0A) {
            lines += 1
            // the last line can be cut short when the app was closed in the middle of it
            guard let found = try? decoder.decode(Found.self, from: Data(line)),
                  Date().timeIntervalSince(found.at) < Self.keep else { continue }
            read[found.key] = found
        }
        if read.count < lines {
            var kept = Data()
            for found in read.values {
                guard let line = try? JSONEncoder().encode(found) else { continue }
                kept.append(line)
                kept.append(0x0A)
            }
            try? kept.write(to: Self.file, options: .atomic)
        }
        songs = read
        return read
    }
}
