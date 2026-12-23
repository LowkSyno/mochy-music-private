import AVFoundation
import Foundation
import UIKit

/// Saves Apple Music's moving covers to the phone as small video files. The full screen player can
/// stream them, but the iOS 26 Lock Screen only plays a video that's already on the phone.
///
/// Apple sends a moving cover as a stream cut into short mp4 pieces. Laid end to end those pieces are
/// one ordinary video file, so that's all this does: pick a sensible size, fetch the pieces, join them.
/// On mobile data it takes a much smaller size, in Low Data Mode none at all. It keeps the last dozen files and throws the rest away.
actor MovingCoverFiles {
    static let shared = MovingCoverFiles()

    private let folder: URL
    private let session: URLSession
    private var working: [URL: Task<URL?, Never>] = [:]

    /// the most covers kept on the phone, and the biggest single one
    private let keep = 12
    private let biggest = 40 * 1024 * 1024

    init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        folder = caches.appendingPathComponent("MovingCovers", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        // full quality is 10-30 MB, so this one is for Wi-Fi
        config.allowsConstrainedNetworkAccess = false
        config.allowsExpensiveNetworkAccess = false
        session = URLSession(configuration: config)
        let cellular = URLSessionConfiguration.default
        cellular.timeoutIntervalForRequest = 20
        cellular.allowsConstrainedNetworkAccess = false
        cellularSession = URLSession(configuration: cellular)
    }

    /// Settings → Lock Screen → Full quality on mobile data: off takes a small size there instead
    static let cellularKey = "rp.lockLoops.cellular"
    private let cellularSession: URLSession
    /// the biggest small size
    private let biggestSmall = 12 * 1024 * 1024

    /// the cover as a video file on the phone, made once and kept; nil when it can't be made
    func file(for stream: URL) async -> URL? {
        let target = folder.appendingPathComponent(Self.name(for: stream)).appendingPathExtension("mp4")
        if FileManager.default.fileExists(atPath: target.path) {
            // used again: it moves to the back of the line for clearing out
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: target.path)
            return target
        }
        if let task = working[stream] { return await task.value }
        let task = Task { await self.build(stream, into: target) }
        working[stream] = task
        let made = await task.value
        working[stream] = nil
        return made
    }

    /// a still picture, like the moving cover's first frame
    func picture(_ url: URL?) async -> UIImage? {
        guard let url, let (data, response) = try? await cellularSession.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return UIImage(data: data)
    }

    // MARK: - making the file

    private func build(_ stream: URL, into target: URL) async -> URL? {
        let started = Date()
        var net = UserDefaults.standard.bool(forKey: Self.cellularKey) ? cellularSession : session
        var small = false
        var first = await text(stream, net)
        if first == nil, net === session {
            // not on Wi-Fi: the same video in a small size
            net = cellularSession
            small = true
            first = await text(stream, net)
        }
        guard let top = first else { return await give("list didn't load") }
        let biggest = small ? biggestSmall : self.biggest
        // the first list names the same video in several sizes; the second lists that size's pieces
        var media = stream
        var list = top
        if top.contains("#EXT-X-STREAM-INF") {
            guard let pick = Self.pickSize(top, base: stream, widest: small ? 720 : 1200) else { return await give("no size to use") }
            media = pick
            guard let picked = await text(pick, net) else { return await give("pieces list didn't load") }
            list = picked
        }
        if list.contains("#EXT-X-KEY"), !list.contains("METHOD=NONE") { return await give("locked") }
        let pieces = Self.pieces(of: list, base: media)
        // .ts pieces can't be joined into a file the Lock Screen takes; mp4 pieces start with a header part
        guard pieces.first?.isHeader == true, pieces.count > 1 || list.contains("#EXT-X-BYTERANGE") else {
            return await give("not mp4 pieces")
        }
        guard pieces.count <= 600 else { return await give("too many pieces") }

        let temporary = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension("part")
        guard FileManager.default.createFile(atPath: temporary.path, contents: nil),
              let handle = try? FileHandle(forWritingTo: temporary) else { return await give("couldn't write") }
        var written = 0
        var fine = true
        for piece in pieces {
            guard !Task.isCancelled,
                  let (data, response) = try? await net.data(from: piece.url),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { fine = false; break }
            written += data.count
            guard written <= biggest, (try? handle.write(contentsOf: data)) != nil else { fine = false; break }
        }
        try? handle.close()
        guard fine else {
            try? FileManager.default.removeItem(at: temporary)
            return await give("a piece didn't load (\(pieces.count) pieces)")
        }
        try? FileManager.default.removeItem(at: target)
        guard (try? FileManager.default.moveItem(at: temporary, to: target)) != nil else {
            try? FileManager.default.removeItem(at: temporary)
            return await give("couldn't save")
        }

        // only keep it if it really plays
        let asset = AVURLAsset(url: target)
        let playable = (try? await asset.load(.isPlayable)) ?? false
        let seconds = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
        guard playable, seconds > 0.5 else {
            try? FileManager.default.removeItem(at: target)
            return await give("joined file doesn't play")
        }
        // a joined file that reads much shorter than the list says only plays its first bit, then sits on one frame
        let listed = Self.listedSeconds(list)
        guard listed <= 0 || seconds >= listed * 0.8 else {
            try? FileManager.default.removeItem(at: target)
            return await give("joined file runs \(Int(seconds)) s of \(Int(listed)) s")
        }
        clearOut()
        await AppLog.note("moving cover saved\(small ? " small" : ""): \(pieces.count) pieces, \(written / 1024) KB, \(Int(seconds)) s, \(Int(Date().timeIntervalSince(started) * 1000)) ms")
        return target
    }

    private func give(_ why: String) async -> URL? {
        await AppLog.note("moving cover not saved: \(why)")
        return nil
    }

    private func text(_ url: URL, _ net: URLSession) async -> String? {
        guard let (data, response) = try? await net.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// keeps the newest covers, oldest go first
    private func clearOut() {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) else { return }
        let videos = files.filter { $0.pathExtension == "mp4" }
        guard videos.count > keep else { return }
        let dated = videos.map { file in
            (file, (try? file.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast)
        }
        for (file, _) in dated.sorted(by: { $0.1 > $1.1 }).dropFirst(keep) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    // MARK: - reading the lists

    /// a size that's sharp on a phone without being huge: the widest up to `widest`, ordinary colour (not HDR)
    static func pickSize(_ list: String, base: URL, widest: Int) -> URL? {
        let lines = list.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        var options: [(url: URL, width: Int, bandwidth: Int)] = []
        for (i, line) in lines.enumerated() where line.hasPrefix("#EXT-X-STREAM-INF:") {
            guard let uri = lines[(i + 1)...].first(where: { !$0.isEmpty && !$0.hasPrefix("#") }),
                  let url = URL(string: uri, relativeTo: base)?.absoluteURL else { continue }
            let range = attribute("VIDEO-RANGE", in: line)
            let codecs = attribute("CODECS", in: line)?.lowercased() ?? ""
            if let range, range != "SDR" { continue }
            if codecs.contains("dvh") || codecs.contains("dva") { continue }
            let width = attribute("RESOLUTION", in: line).flatMap { Int($0.split(separator: "x").first ?? "") } ?? 0
            let bandwidth = attribute("BANDWIDTH", in: line).flatMap { Int($0) } ?? 0
            options.append((url, width, bandwidth))
        }
        let fits = options.filter { $0.width > 0 && $0.width <= widest }
        if let best = fits.max(by: { ($0.width, -$0.bandwidth) < ($1.width, -$1.bandwidth) }) { return best.url }
        return options.min(by: { ($0.width, $0.bandwidth) < ($1.width, $1.bandwidth) })?.url
    }

    /// the pieces in order, header first, each file once (byte ranges of one file come down as the whole file)
    static func pieces(of list: String, base: URL) -> [(url: URL, isHeader: Bool)] {
        var out: [(url: URL, isHeader: Bool)] = []
        var seen = Set<URL>()
        for raw in list.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-MAP:") {
                if let uri = attribute("URI", in: line), let url = URL(string: uri, relativeTo: base)?.absoluteURL, seen.insert(url).inserted {
                    out.append((url, true))
                }
            } else if !line.isEmpty, !line.hasPrefix("#") {
                if let url = URL(string: line, relativeTo: base)?.absoluteURL, seen.insert(url).inserted {
                    out.append((url, false))
                }
            }
        }
        return out
    }

    /// how long the list says the video runs: its pieces' lengths added up
    static func listedSeconds(_ list: String) -> Double {
        list.components(separatedBy: .newlines).reduce(0) { total, raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("#EXTINF:") else { return total }
            let number = line.dropFirst(8).prefix { $0 != "," }
            return total + (Double(number.trimmingCharacters(in: .whitespaces)) ?? 0)
        }
    }

    /// NAME=value or NAME="value" out of a list line
    static func attribute(_ name: String, in line: String) -> String? {
        guard let start = line.range(of: name + "=") else { return nil }
        let rest = line[start.upperBound...]
        if rest.hasPrefix("\"") {
            let inner = rest.dropFirst()
            return inner.firstIndex(of: "\"").map { String(inner[..<$0]) }
        }
        return String(rest.prefix { $0 != "," })
    }

    /// a short stable file name for a link
    private static func name(for url: URL) -> String {
        var hash: UInt64 = 1469598103934665603
        for byte in url.absoluteString.utf8 {
            hash = (hash ^ UInt64(byte)) &* 1099511628211
        }
        return String(hash, radix: 36)
    }
}
