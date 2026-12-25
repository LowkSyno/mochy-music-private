import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import UIKit
import VideoToolbox

/// iOS 26 plays a moving wallpaper on the Lock Screen while a song plays, when the app hands it a short video saved on
/// the phone: a tall 3:4 one that fills the Lock Screen and a square one for the smaller spots, each with a still that
/// is its first frame. This makes those out of the song's real canvas (Apple Music's moving cover, or a Tidal or
/// Spotify canvas). A song with no canvas keeps its still cover.
///
/// The best copy is cut to the exact shapes, which takes the phone's video encoder, and iOS keeps that from an app in
/// the background. So with the phone locked, a canvas that already has the right shape is packed again as it is, with no
/// encoding; that works any time. The next songs in the queue are made ahead either way.
actor LockLoops {
    static let shared = LockLoops()
    static let onKey = "rp.lockLoops"

    /// on unless it's switched off in Settings → Lock Screen
    static var isOn: Bool {
        UserDefaults.standard.object(forKey: onKey) as? Bool ?? true
    }

    /// one moving wallpaper: its videos, and a still of each one's first frame
    struct Loop: Sendable, Equatable {
        /// what it was made from, so the Lock Screen can tell a new one from the one it's showing
        let key: String
        var tall: URL?
        var square: URL?
        var tallStill: URL?
        var squareStill: URL?
        /// cut to the exact shapes, not just packed again
        var exact = true

        var videos: [URL] { [tall, square].compactMap { $0 } }
        var stills: [URL] { [tallStill, squareStill].compactMap { $0 } }
    }

    private let folder: URL
    private let session: URLSession
    private var working: [String: Task<Loop?, Never>] = [:]
    /// song id → the last wallpaper made for it, for a locked phone when the song's cover changed since
    private var bySong: [String: String] = [:]
    /// how often a canvas couldn't be cut with the app open. One the phone was locked in the middle of doesn't count
    private var failures: [String: Int] = [:]
    /// the most wallpapers kept, up to about 20 MB each
    private let keep = 10

    init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        folder = caches.appendingPathComponent("LockLoops", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        // a canvas is a few MB: fine on mobile data, but not in Low Data Mode
        config.allowsConstrainedNetworkAccess = false
        session = URLSession(configuration: config)
    }

    /// one cut before for this song, without making anything
    func ready(for song: Song, canvas: URL) -> Loop? {
        if let made = existing(Self.canvasKey(canvas)) { return made }
        if let key = bySong[song.id] { return existing(key) }
        return nil
    }

    /// the best one there can be right now: cut to the exact shapes with the app open, else packed again as it is
    func make(for song: Song, canvas: URL) async -> Loop? {
        if let made = ready(for: song, canvas: canvas) { return made }
        if await Self.appOpen, let made = await cut(for: song, canvas: canvas) { return made }
        guard !Task.isCancelled else { return nil }
        return await pack(canvas)
    }

    /// the song's canvas was changed by hand: the wallpaper made from the old one isn't its own any more
    func forget(_ songId: String) {
        bySong[songId] = nil
    }

    /// gets the next songs' canvases ready ahead of time, so they move straight away on a locked phone
    func prepare(_ songs: [Song]) async {
        let appleFirst = CanvasOrder.enabled.first == .apple
        for song in songs {
            guard !Task.isCancelled else { return }
            if await CanvasPicks.shared.keepsStill(song.id) { continue }
            var canvas = await CanvasPicks.shared.url(for: song.id)
            if canvas == nil, appleFirst { canvas = await Self.appleCanvas(song) }
            if canvas == nil { canvas = await CanvasSources.shared.find(for: song) }
            if canvas == nil, !appleFirst, CanvasOrder.isOn(.apple) { canvas = await Self.appleCanvas(song) }
            guard !Task.isCancelled else { return }
            if let canvas { _ = await make(for: song, canvas: canvas) }
        }
    }

    private static func appleCanvas(_ song: Song) async -> URL? {
        let found = await AppleMusicArt.shared.motion(title: song.title, album: song.album, artist: song.artist)
        return found?.tall ?? found?.square
    }

    @MainActor private static var appOpen: Bool { UIApplication.shared.applicationState != .background }

    private func cut(for song: Song, canvas: URL) async -> Loop? {
        let key = Self.canvasKey(canvas)
        guard failures[key, default: 0] < 2,
              let fetched = await LoopMaker.fetch(canvas, into: folder, session: session) else { return nil }
        defer { if fetched.temporary { try? FileManager.default.removeItem(at: fetched.file) } }
        let made = await once(key) { target in await LoopMaker.cut(fetched.file, into: target) }
        if made != nil {
            bySong[song.id] = key
        } else if await Self.appOpen {
            failures[key, default: 0] += 1
        }
        return made
    }

    /// a canvas that already has the Lock Screen's shape, packed again into one clean file with nothing encoded
    private func pack(_ canvas: URL) async -> Loop? {
        let key = "p" + Self.hash(Self.name(canvas))
        for tall in [true, false] {
            let kept = packed(key, tall: tall)
            if kept.videos.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) { return kept }
        }
        guard let fetched = await LoopMaker.fetch(canvas, into: folder, session: session) else { return nil }
        defer { if fetched.temporary { try? FileManager.default.removeItem(at: fetched.file) } }
        guard let tall = await LoopMaker.isTall(fetched.file) else { return nil }
        let target = packed(key, tall: tall)
        guard let video = target.videos.first, let still = target.stills.first,
              await LoopMaker.pack(fetched.file, into: video, still: still) else {
            await AppLog.note("lock screen wallpaper not packed")
            return nil
        }
        clearOut()
        await AppLog.note("lock screen wallpaper packed")
        return target
    }

    // MARK: - the files

    /// makes one wallpaper at a time per key, away from everything else, and keeps it
    private func once(_ key: String, _ make: @escaping @Sendable (Loop) async -> Bool) async -> Loop? {
        if let made = existing(key) { return made }
        if let task = working[key] { return await task.value }
        let target = paths(for: key)
        let task = Task.detached(priority: .userInitiated) { () -> Loop? in
            let started = Date()
            let done = await make(target)
            await AppLog.note(done
                ? "lock screen wallpaper made in \(Int(Date().timeIntervalSince(started) * 1000)) ms"
                : "lock screen wallpaper not made")
            return done ? target : nil
        }
        working[key] = task
        let made = await task.value
        working[key] = nil
        if made != nil { clearOut() }
        return made
    }

    private func existing(_ key: String) -> Loop? {
        let loop = paths(for: key)
        // the stills are written last, so a wallpaper cut off halfway isn't used
        guard (loop.videos + loop.stills).allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) else { return nil }
        // used again: it moves to the back of the line for clearing out
        for video in loop.videos {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: video.path)
        }
        return loop
    }

    private func paths(for key: String) -> Loop {
        Loop(key: key,
             tall: folder.appendingPathComponent("\(key)-tall.mp4"),
             square: folder.appendingPathComponent("\(key)-square.mp4"),
             tallStill: folder.appendingPathComponent("\(key)-tall.jpg"),
             squareStill: folder.appendingPathComponent("\(key)-square.jpg"))
    }

    private func packed(_ key: String, tall: Bool) -> Loop {
        var loop = Loop(key: key, exact: false)
        let video = folder.appendingPathComponent("\(key)-\(tall ? "tall" : "square").mp4")
        let still = video.deletingPathExtension().appendingPathExtension("jpg")
        if tall { (loop.tall, loop.tallStill) = (video, still) } else { (loop.square, loop.squareStill) = (video, still) }
        return loop
    }

    /// keeps the newest wallpapers, the oldest go first. A wallpaper's files all start with its key
    private func clearOut() {
        let dates: [URLResourceKey] = [.contentModificationDateKey]
        guard let found = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: dates) else { return }
        var newest: [String: Date] = [:]
        func owner(_ file: URL) -> String? {
            let name = file.lastPathComponent
            // a canvas still coming down has a plain random name, and is somebody else's to clear
            guard ["-tall.mp4", "-square.mp4", "-tall.jpg", "-square.jpg", "-still.jpg"].contains(where: { name.hasSuffix($0) }) else { return nil }
            return name.split(separator: "-").first.map(String.init)
        }
        for file in found {
            guard let key = owner(file) else { continue }
            let date = (try? file.resourceValues(forKeys: Set(dates)).contentModificationDate) ?? .distantPast
            newest[key] = max(newest[key] ?? .distantPast, date)
        }
        let old = Set(newest.sorted { $0.value > $1.value }.dropFirst(keep).map(\.key))
        for file in found {
            if let key = owner(file), old.contains(key), working[key] == nil { try? FileManager.default.removeItem(at: file) }
        }
    }

    // MARK: - names

    /// "x" since 15.4: older ones kept black bars that were baked into the canvas
    private static func canvasKey(_ canvas: URL) -> String {
        "x" + hash(name(canvas))
    }

    /// a clip saved on the phone goes by its file name, since the app's folder moves with every update
    private static func name(_ canvas: URL) -> String {
        canvas.isFileURL ? canvas.lastPathComponent : canvas.absoluteString
    }

    /// a short stable name for a text
    private static func hash(_ text: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for byte in text.utf8 {
            hash = (hash ^ UInt64(byte)) &* 1099511628211
        }
        return String(hash, radix: 36)
    }
}

/// How a Lock Screen wallpaper gets made, away from the main thread.
enum LoopMaker {
    /// a canvas brought down to the phone: an mp4 as it is, Apple's stream of pieces joined by MovingCoverFiles;
    /// `temporary` when it's this download's own copy, thrown away after
    static func fetch(_ canvas: URL, into folder: URL, session: URLSession) async -> (file: URL, temporary: Bool)? {
        if canvas.isFileURL { return (canvas, false) }
        if canvas.absoluteString.lowercased().contains(".m3u8") {
            guard let joined = await MovingCoverFiles.shared.file(for: canvas) else { return nil }
            return (joined, false)
        }
        guard let (download, response) = try? await session.download(from: canvas),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let size = (try? download.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let kept = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        guard size > 0, size <= 40 * 1024 * 1024, (try? FileManager.default.moveItem(at: download, to: kept)) != nil else {
            try? FileManager.default.removeItem(at: download)
            return nil
        }
        return (kept, true)
    }

    // MARK: packed again as it is

    /// true for a 3:4 video, false for a square one, nil for any other shape
    static func isTall(_ file: URL) async -> Bool? {
        guard let track = try? await AVURLAsset(url: file).loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize), size.width > 0, size.height > 0 else { return nil }
        let shape = size.width / size.height
        if abs(shape - 0.75) < 0.01 { return true }
        if abs(shape - 1) < 0.01 { return false }
        return nil
    }

    /// the same pictures in one ordinary file. A joined stream is stored in pieces, which not every player takes
    static func pack(_ file: URL, into target: URL, still: URL) async -> Bool {
        let asset = AVURLAsset(url: file)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else { return false }
        // written beside it first, so one cut off halfway is never used
        let part = target.deletingLastPathComponent().appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        export.outputURL = part
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true
        await export.export()
        guard export.status == .completed else {
            try? FileManager.default.removeItem(at: part)
            return false
        }
        // no still is fine: the song's cover stands in for it
        let frames = AVAssetImageGenerator(asset: AVURLAsset(url: part))
        if let first = try? await frames.image(at: .zero).image { _ = save(first, to: still) }
        try? FileManager.default.removeItem(at: target)
        return (try? FileManager.default.moveItem(at: part, to: target)) != nil
    }

    // MARK: cut to the exact shapes

    /// The canvas cut to both shapes, the middle of it filling each, up to 40 seconds of it. The phone's video chip does
    /// the scaling and the encoding, frame by frame, so nothing goes through a slow drawing step.
    static func cut(_ file: URL, into target: LockLoops.Loop) async -> Bool {
        guard let tallFile = target.tall, let squareFile = target.square,
              let tallStill = target.tallStill, let squareStill = target.squareStill else { return false }
        let asset = AVURLAsset(url: file)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let turn = try? await track.load(.preferredTransform),
              let natural = try? await track.load(.naturalSize), natural.width > 0, natural.height > 0,
              // a video stored on its side would need turning
              abs(turn.b) < 0.01, abs(turn.c) < 0.01,
              let reader = try? AVAssetReader(asset: asset) else { return false }
        reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: 40, preferredTimescale: 600))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return false }
        reader.add(output)
        guard reader.startReading() else { return false }

        // black bars baked into the video would leave the Lock Screen half empty
        let picture = await withoutBars(asset, size: natural)
        let seen = picture ?? natural
        // as sharp as the canvas is and no bigger; 48 x 64 blocks keep it exactly 3:4
        let blocks = min(max(Int(min(seen.width, seen.height * 0.75)) / 48, 10), 22)
        let side = min(max(Int(min(seen.width, seen.height)) / 16, 30), 45) * 16
        guard let tall = LoopWriter(url: tallFile, width: blocks * 48, height: blocks * 64, seen: picture),
              let square = LoopWriter(url: squareFile, width: side, height: side, seen: picture) else {
            reader.cancelReading()
            return failed(target)
        }
        func stop() -> Bool {
            reader.cancelReading()
            tall.cancel()
            square.cancel()
            return failed(target)
        }

        var first: CMTime?
        var last = CMTime.zero
        var step = CMTime(value: 1, timescale: 30)
        var firsts: (tall: CGImage, square: CGImage)?
        var count = 0
        while let sample = output.copyNextSampleBuffer() {
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            let stamp = CMSampleBufferGetPresentationTimeStamp(sample)
            let start = first ?? stamp
            first = start
            let time = CMTimeSubtract(stamp, start)
            // each frame after the one before, as the file has to be
            if count > 0 {
                guard CMTimeCompare(time, last) > 0 else { continue }
                step = CMTimeSubtract(time, last)
            }
            guard let tallFrame = await tall.append(pixels, at: time),
                  let squareFrame = await square.append(pixels, at: time) else { return stop() }
            if firsts == nil, let one = still(of: tallFrame), let two = still(of: squareFrame) { firsts = (one, two) }
            last = time
            count += 1
        }
        guard reader.status == .completed, count >= 8, let stills = firsts else { return stop() }
        let end = CMTimeAdd(last, step)
        let tallDone = await tall.finish(at: end)
        let squareDone = await square.finish(at: end)
        guard tallDone, squareDone, save(stills.tall, to: tallStill), save(stills.square, to: squareStill) else { return failed(target) }
        return true
    }

    // MARK: a piece of a longer video

    /// `seconds` of a video from `start` on, in its own shape but without black bars, saved as one small silent file
    static func clip(_ file: URL, from start: Double, seconds: Double, into target: URL) async -> Bool {
        let asset = AVURLAsset(url: file)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let natural = try? await track.load(.naturalSize), natural.width > 0, natural.height > 0,
              let reader = try? AVAssetReader(asset: asset) else { return false }
        reader.timeRange = CMTimeRange(start: CMTime(seconds: max(start, 0), preferredTimescale: 600),
                                       duration: CMTime(seconds: seconds, preferredTimescale: 600))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return false }
        reader.add(output)
        let picture = await withoutBars(asset, size: natural)
        let seen = picture ?? natural
        let scale = min(1, 1080 / min(seen.width, seen.height))
        let width = max(Int(seen.width * scale) / 16, 10) * 16
        let height = max(Int(seen.height * scale) / 16, 10) * 16
        guard reader.startReading() else { return false }
        guard let writer = LoopWriter(url: target, width: width, height: height, seen: picture) else {
            reader.cancelReading()
            return false
        }
        var first: CMTime?
        var last = CMTime.zero
        var step = CMTime(value: 1, timescale: 30)
        var count = 0
        var fine = true
        while let sample = output.copyNextSampleBuffer() {
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            let stamp = CMSampleBufferGetPresentationTimeStamp(sample)
            let begin = first ?? stamp
            first = begin
            let time = CMTimeSubtract(stamp, begin)
            if count > 0 {
                guard CMTimeCompare(time, last) > 0 else { continue }
                step = CMTimeSubtract(time, last)
            }
            guard !Task.isCancelled, await writer.append(pixels, at: time) != nil else { fine = false; break }
            last = time
            count += 1
        }
        var done = false
        if fine, reader.status == .completed, count >= 8 {
            done = await writer.finish(at: CMTimeAdd(last, step))
        }
        if !done {
            reader.cancelReading()
            writer.cancel()
            try? FileManager.default.removeItem(at: target)
        }
        return done
    }

    // MARK: black bars

    /// How big the picture is without the black bars baked into the video, or nil when there are none. Only counts bars
    /// that are even on both sides and end in a hard edge, in every frame looked at, so dark artwork isn't cut into.
    static func withoutBars(_ asset: AVURLAsset, size: CGSize) async -> CGSize? {
        let length = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
        guard length.isFinite, length > 0 else { return nil }
        let frames = AVAssetImageGenerator(asset: asset)
        frames.maximumSize = CGSize(width: 320, height: 320)
        var upDown: [Edge] = []
        var sides: [Edge] = []
        for part in [0.1, 0.3, 0.5, 0.7, 0.9] {
            guard let image = try? await frames.image(at: CMTime(seconds: length * part, preferredTimescale: 600)).image,
                  let light = Light(image) else { continue }
            // a black frame says nothing
            guard let rows = light.edge(rows: true), let columns = light.edge(rows: false) else { continue }
            upDown.append(rows)
            sides.append(columns)
        }
        guard upDown.count >= 3 else { return nil }
        let top = bar(upDown), side = bar(sides)
        guard top > 0 || side > 0 else { return nil }
        return CGSize(width: size.width * (1 - 2 * side), height: size.height * (1 - 2 * top))
    }

    /// the bar's share of the whole on each side, 0 for none
    private static func bar(_ edges: [Edge]) -> CGFloat {
        guard let least = edges.min(by: { min($0.before, $0.after) < min($1.before, $1.after) }) else { return 0 }
        let before = edges.map(\.before).min() ?? 0, after = edges.map(\.after).min() ?? 0
        guard least.hard, abs(before - after) <= 0.03 else { return 0 }
        let size = max(before, after)
        // a little extra, so no thin dark line is left at the edge
        return size >= 0.02 && size <= 0.4 ? size + 0.006 : 0
    }

    /// how much black there is before and after the picture, and whether the picture starts at a hard edge
    struct Edge {
        let before: CGFloat
        let after: CGFloat
        let hard: Bool
    }

    /// a small grey copy of a frame, to look for black rows and columns in
    private struct Light {
        let width: Int
        let height: Int
        let dots: [UInt8]

        init?(_ image: CGImage) {
            let w = image.width, h = image.height
            guard w >= 40, h >= 40 else { return nil }
            var dots = [UInt8](repeating: 0, count: w * h)
            let drawn = dots.withUnsafeMutableBytes { raw -> Bool in
                guard let page = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                           space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                page.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            guard drawn else { return nil }
            width = w
            height = h
            self.dots = dots
        }

        /// how much of one row or column isn't black, 0 to 1
        private func lit(_ line: Int, rows: Bool) -> Double {
            let count = rows ? width : height
            var bright = 0
            for i in 0..<count where dots[rows ? line * width + i : i * width + line] > 24 { bright += 1 }
            return Double(bright) / Double(count)
        }

        func edge(rows: Bool) -> Edge? {
            let count = rows ? height : width
            guard let first = (0..<count).first(where: { lit($0, rows: rows) > 0.01 }),
                  let last = (0..<count).last(where: { lit($0, rows: rows) > 0.01 }), last > first else { return nil }
            let inside = min(first + 2, count - 1), outside = max(last - 2, 0)
            let hard = lit(inside, rows: rows) > 0.5 && lit(outside, rows: rows) > 0.5
            return Edge(before: CGFloat(first) / CGFloat(count), after: CGFloat(count - 1 - last) / CGFloat(count), hard: hard)
        }
    }

    // MARK: helpers

    private static func still(of pixels: CVPixelBuffer) -> CGImage? {
        var made: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &made)
        return made
    }

    private static func save(_ image: CGImage, to url: URL) -> Bool {
        guard let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.9) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    private static func failed(_ target: LockLoops.Loop) -> Bool {
        for url in target.videos + target.stills {
            try? FileManager.default.removeItem(at: url)
        }
        return false
    }
}

/// writes frames into an H.264 video of one size, each one scaled to fill it with the overhang cut off
private final class LoopWriter {
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let scaler: VTPixelTransferSession
    /// the middle part of each frame that's used, when the edges are black bars; already in the target's shape
    private var middle: CGSize?

    init?(url: URL, width: Int, height: Int, seen: CGSize? = nil) {
        if let seen {
            let shape = CGFloat(width) / CGFloat(height)
            middle = seen.width / seen.height > shape
                ? CGSize(width: (seen.height * shape).rounded(.down), height: seen.height.rounded(.down))
                : CGSize(width: seen.width.rounded(.down), height: (seen.width / shape).rounded(.down))
        }
        try? FileManager.default.removeItem(at: url)
        var session: VTPixelTransferSession?
        guard VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session) == noErr, let session,
              VTSessionSetProperty(session, key: kVTPixelTransferPropertyKey_ScalingMode, value: seen == nil ? kVTScalingMode_Trim : kVTScalingMode_CropSourceToCleanAperture) == noErr,
              let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        writer.shouldOptimizeForNetworkUse = true
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                // about 4.5 Mbit/s for the biggest tall one
                AVVideoAverageBitRateKey: width * height * 3,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: 60,
            ],
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attributes)
        guard writer.canAdd(input) else { return nil }
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)
        self.writer = writer
        self.input = input
        self.adaptor = adaptor
        scaler = session
    }

    /// scales one frame and adds it at `time`; hands back the frame as it went in
    func append(_ pixels: CVPixelBuffer, at time: CMTime) async -> CVPixelBuffer? {
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing else { return nil }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        guard writer.status == .writing, let pool = adaptor.pixelBufferPool else { return nil }
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &made)
        guard let buffer = made else { return nil }
        if let middle {
            let part: [CFString: Any] = [
                kCVImageBufferCleanApertureWidthKey: middle.width,
                kCVImageBufferCleanApertureHeightKey: middle.height,
                kCVImageBufferCleanApertureHorizontalOffsetKey: 0,
                kCVImageBufferCleanApertureVerticalOffsetKey: 0,
            ]
            CVBufferSetAttachment(pixels, kCVImageBufferCleanApertureKey, part as CFDictionary, .shouldNotPropagate)
        }
        guard VTPixelTransferSessionTransferImage(scaler, from: pixels, to: buffer) == noErr else { return nil }
        if middle != nil {
            // both are whole frames again: the mark was only for the scaler
            CVBufferRemoveAttachment(pixels, kCVImageBufferCleanApertureKey)
            CVBufferRemoveAttachment(buffer, kCVImageBufferCleanApertureKey)
        }
        guard adaptor.append(buffer, withPresentationTime: time) else { return nil }
        return buffer
    }

    func finish(at end: CMTime) async -> Bool {
        guard writer.status == .writing else { return false }
        input.markAsFinished()
        writer.endSession(atSourceTime: end)
        await writer.finishWriting()
        return writer.status == .completed
    }

    func cancel() {
        if writer.status == .writing {
            writer.cancelWriting()
        }
    }
}
