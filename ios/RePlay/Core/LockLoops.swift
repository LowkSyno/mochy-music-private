import AVFoundation
import CoreGraphics
import Foundation
import UIKit
import VideoToolbox

/// iOS 26 plays a moving wallpaper on the Lock Screen while a song plays, when the app hands it a short video saved on
/// the phone: a tall 3:4 one that fills the top of the Lock Screen and a square one for the smaller spots. Apple Music's
/// own moving covers are saved by MovingCoverFiles; this cuts every other song's real canvas (Tidal, Spotify or the
/// album's loop) to those two shapes. A song with no canvas keeps its still cover. The Lock Screen loops it until the
/// song ends.
///
/// They're made on the phone, a few seconds each, once per cover or canvas; the newest ones are kept. iOS doesn't let an
/// app in the background use the video encoder, so they're only made while Re:Play is open, with the next songs in the
/// queue made ahead of time so they're ready once the phone is locked.
actor LockLoops {
    static let shared = LockLoops()
    static let onKey = "rp.lockLoops"

    /// on unless it's switched off in Settings → Lock Screen
    static var isOn: Bool {
        UserDefaults.standard.object(forKey: onKey) as? Bool ?? true
    }

    /// one moving wallpaper: the tall video, the square one and a still of its first frame
    struct Loop: Sendable, Equatable {
        /// what it was made from, so the Lock Screen can tell a new one from the one it's showing
        let key: String
        let tall: URL
        let square: URL
        let still: URL
    }

    private let folder: URL
    private let session: URLSession
    private var working: [String: Task<Loop?, Never>] = [:]
    /// song id → the last wallpaper made for it, for a locked phone when the song's cover changed since
    private var bySong: [String: String] = [:]
    /// canvases that wouldn't come down or play, so they aren't tried again and again
    private var badCanvases: Set<String> = []
    /// the most wallpapers kept, about 3-4 MB each
    private let keep = 14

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

    /// one made before for this song, without making anything: what a locked phone can use
    func ready(for song: Song, canvas: URL) -> Loop? {
        if let made = existing(Self.canvasKey(canvas)) { return made }
        if let key = bySong[song.id], key.hasPrefix("v") { return existing(key) }
        return nil
    }

    /// the song's own canvas cut to the Lock Screen's shapes. Only while the app is open. A song with no canvas gets
    /// no moving wallpaper at all (its still cover stays), never a made-up zoom of the cover.
    func loop(for song: Song, canvas: URL) async -> Loop? {
        let key = Self.canvasKey(canvas)
        guard !badCanvases.contains(key) else { return nil }
        let folder = self.folder
        let session = self.session
        let made = await once(key, { target in
            guard let fetched = await LoopMaker.fetch(canvas, into: folder, session: session) else { return false }
            let done = await LoopMaker.cut(fetched.file, into: target)
            if fetched.temporary { try? FileManager.default.removeItem(at: fetched.file) }
            return done
        })
        if made != nil {
            bySong[song.id] = key
        } else {
            badCanvases.insert(key)
        }
        return made
    }

    /// gets the next songs' real canvases ready ahead of time, for when the phone is locked: Apple Music's moving cover
    /// saved, or another source's canvas cut to shape
    func prepare(_ songs: [Song]) async {
        let appleFirst = CanvasOrder.enabled.first == .apple
        for song in songs {
            guard !Task.isCancelled else { return }
            if appleFirst,
               let apple = await AppleMusicArt.shared.motion(title: song.title, album: song.album, artist: song.artist) {
                // saved now, so the Lock Screen has it straight away even when it's locked
                if let link = apple.tall { _ = await MovingCoverFiles.shared.file(for: link) }
                if let link = apple.square { _ = await MovingCoverFiles.shared.file(for: link) }
                // and cut to the Lock Screen's exact shapes, so it still moves once the phone is locked
                if let link = apple.tall ?? apple.square, existing(Self.canvasKey(link)) == nil {
                    _ = await loop(for: song, canvas: link)
                }
                continue
            }
            guard !Task.isCancelled, let canvas = await CanvasSources.shared.find(for: song) else { continue }
            guard !Task.isCancelled, existing(Self.canvasKey(canvas)) == nil else { continue }
            _ = await loop(for: song, canvas: canvas)
        }
    }

    // MARK: - the files

    /// makes one wallpaper at a time per key, away from everything else, and keeps it
    private func once(_ key: String, _ make: @escaping @Sendable (Loop) async -> Bool) async -> Loop? {
        if let made = existing(key) { return made }
        if let task = working[key] { return await task.value }
        let target = paths(for: key)
        let task = Task.detached(priority: .utility) { () -> Loop? in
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
        let files = FileManager.default
        // the still is written last, so a wallpaper cut off halfway isn't used
        guard files.fileExists(atPath: loop.still.path), files.fileExists(atPath: loop.tall.path),
              files.fileExists(atPath: loop.square.path) else { return nil }
        // used again: it moves to the back of the line for clearing out
        try? files.setAttributes([.modificationDate: Date()], ofItemAtPath: loop.tall.path)
        return loop
    }

    private func paths(for key: String) -> Loop {
        Loop(key: key,
             tall: folder.appendingPathComponent("\(key)-tall.mp4"),
             square: folder.appendingPathComponent("\(key)-square.mp4"),
             still: folder.appendingPathComponent("\(key)-still.jpg"))
    }

    /// keeps the newest wallpapers, the oldest go first
    private func clearOut() {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let found = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) else { return }
        let ending = "-tall.mp4"
        let talls = found.filter { $0.lastPathComponent.hasSuffix(ending) }
        guard talls.count > keep else { return }
        let dated = talls.map { file in
            (file, (try? file.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast)
        }
        for (file, _) in dated.sorted(by: { $0.1 > $1.1 }).dropFirst(keep) {
            let name = file.lastPathComponent
            let old = paths(for: String(name.dropLast(ending.count)))
            for url in [old.tall, old.square, old.still] {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    // MARK: - names

    /// the same cover makes the same wallpaper, so a whole album shares one
    private static func coverKey(_ song: Song) -> String {
        "c" + hash(song.artwork ?? "\(song.album ?? song.title)|\(song.artist)")
    }

    private static func canvasKey(_ canvas: URL) -> String {
        "v" + hash(canvas.absoluteString)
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

/// How a Lock Screen wallpaper gets made, a frame at a time, away from the main thread.
enum LoopMaker {
    static let tallSize = CGSize(width: 900, height: 1200)
    static let squareSize = CGSize(width: 720, height: 720)
    static let fps: Int32 = 30
    /// how long a cover's loop runs before it comes round again
    static let coverSeconds = 10
    static let srgb: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    // MARK: from the cover

    /// The cover filling the frame, breathing slowly in and out, swaying side to side and bobbing a little, with soft
    /// specks of light rising through it. Every movement comes back to where it started as the loop ends, so the Lock
    /// Screen's repeat is seamless.
    static func drift(_ cover: CGImage, into target: LockLoops.Loop) async -> Bool {
        // drawn once at about the size it's shown, so each frame only moves it
        guard let big = resized(cover, side: 1340), let small = resized(cover, side: 820) else { return false }
        let sprite = speckSprite()
        let specks = Speck.field(28)
        guard let tall = LoopWriter(url: target.tall, size: tallSize, bitrate: 2_400_000) else { return failed(target) }
        guard let square = LoopWriter(url: target.square, size: squareSize, bitrate: 1_200_000) else {
            tall.cancel()
            return failed(target)
        }
        let frames = coverSeconds * Int(fps)
        for frame in 0..<frames {
            let t = Double(frame) / Double(frames)
            let time = CMTime(value: CMTimeValue(frame), timescale: fps)
            let tallDrawn = await tall.append(at: time) { context in
                paint(big, specks: specks, sprite: sprite, at: t, in: context, size: tallSize)
            }
            let squareDrawn = await square.append(at: time) { context in
                paint(small, specks: specks, sprite: sprite, at: t, in: context, size: squareSize)
            }
            guard tallDrawn, squareDrawn else {
                tall.cancel()
                square.cancel()
                return failed(target)
            }
        }
        let end = CMTime(value: CMTimeValue(frames), timescale: fps)
        let tallDone = await tall.finish(at: end)
        let squareDone = await square.finish(at: end)
        let stillSaved = saveStill(target.still, size: tallSize) { context in
            paint(big, specks: specks, sprite: sprite, at: 0, in: context, size: tallSize)
        }
        guard tallDone, squareDone, stillSaved else { return failed(target) }
        return true
    }

    /// one frame of a cover's loop; `t` runs from 0 to 1 round the loop
    private static func paint(_ cover: CGImage, specks: [Speck], sprite: CGImage?, at t: Double, in context: CGContext, size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let turn = 2 * Double.pi * t
        // 6% to 11% past the frame's edges, so the sway never shows an edge
        let side = max(w, h) * (1.06 + 0.05 * (1 - cos(turn)) / 2)
        let sway = min((side - w) / 2, w * 0.045) * sin(turn)
        let bob = min((side - h) / 2, h * 0.018) * sin(2 * turn)
        context.setBlendMode(.normal)
        context.setAlpha(1)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        context.interpolationQuality = .medium
        context.draw(cover, in: CGRect(x: (w - side) / 2 + sway, y: (h - side) / 2 + bob, width: side, height: side))
        guard let sprite else { return }
        let unit = w / 900
        context.setBlendMode(.screen)
        for speck in specks {
            // each one fades in, rises a little way and fades out, a whole number of times round the loop
            let life = (speck.offset + Double(speck.lives) * t).truncatingRemainder(dividingBy: 1)
            let glow = speck.alpha * sin(Double.pi * life)
            guard glow > 0.01 else { continue }
            let x = speck.x * w + speck.sway * unit * sin(2 * Double.pi * life + speck.phase)
            let y = speck.y * h + speck.rise * unit * life
            let r = speck.radius * unit * 3
            context.setAlpha(CGFloat(glow))
            context.draw(sprite, in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        context.setAlpha(1)
        context.setBlendMode(.normal)
    }

    /// a soft round speck of warm white light, drawn once and reused for every speck
    private static func speckSprite() -> CGImage? {
        let side = 64
        let warm = [CGColor(red: 1, green: 0.98, blue: 0.94, alpha: 1),
                    CGColor(red: 1, green: 0.98, blue: 0.94, alpha: 0.3),
                    CGColor(red: 1, green: 0.98, blue: 0.94, alpha: 0)] as CFArray
        let stops: [CGFloat] = [0, 0.3, 1]
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
              let gradient = CGGradient(colorsSpace: srgb, colors: warm, locations: stops) else { return nil }
        let middle = CGPoint(x: 32, y: 32)
        context.drawRadialGradient(gradient, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: 32, options: [])
        return context.makeImage()
    }

    // MARK: from a canvas

    /// a canvas brought down to the phone: an mp4 as it is, Apple's stream of pieces joined by MovingCoverFiles
    /// (Wi-Fi only); `temporary` when it's this download's own copy, thrown away after
    static func fetch(_ canvas: URL, into folder: URL, session: URLSession) async -> (file: URL, temporary: Bool)? {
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

    /// a canvas cut to the two shapes, the middle of it filling each, up to 20 seconds of it
    static func cut(_ file: URL, into target: LockLoops.Loop) async -> Bool {
        let asset = AVURLAsset(url: file)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let turn = try? await track.load(.preferredTransform) else { return false }
        // a video stored on its side would need turning; the cover's own loop is the safer bet then
        guard abs(turn.b) < 0.01, abs(turn.c) < 0.01 else { return false }
        guard let reader = try? AVAssetReader(asset: asset) else { return false }
        reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: 20, preferredTimescale: 600))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return false }
        reader.add(output)
        guard reader.startReading() else { return false }
        guard let tall = LoopWriter(url: target.tall, size: tallSize, bitrate: 2_400_000) else {
            reader.cancelReading()
            return failed(target)
        }
        guard let square = LoopWriter(url: target.square, size: squareSize, bitrate: 1_200_000) else {
            reader.cancelReading()
            tall.cancel()
            return failed(target)
        }
        var first: CMTime?
        var last = CMTime.zero
        var step = CMTime(value: 1, timescale: fps)
        var still: CGImage?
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
            var made: CGImage?
            VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &made)
            guard let picture = made else { continue }
            let tallDrawn = await tall.append(at: time) { context in
                fill(picture, in: context, size: tallSize)
            }
            let squareDrawn = await square.append(at: time) { context in
                fill(picture, in: context, size: squareSize)
            }
            guard tallDrawn, squareDrawn else {
                reader.cancelReading()
                tall.cancel()
                square.cancel()
                return failed(target)
            }
            if still == nil { still = picture }
            last = time
            count += 1
        }
        guard reader.status == .completed, count >= 8, let still else {
            tall.cancel()
            square.cancel()
            return failed(target)
        }
        let end = CMTimeAdd(last, step)
        let tallDone = await tall.finish(at: end)
        let squareDone = await square.finish(at: end)
        let stillSaved = saveStill(target.still, size: tallSize) { context in
            fill(still, in: context, size: tallSize)
        }
        guard tallDone, squareDone, stillSaved else { return failed(target) }
        return true
    }

    /// a picture filling the frame from its middle, its edges cut off where it's the wrong shape
    private static func fill(_ image: CGImage, in context: CGContext, size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let iw = Double(image.width)
        let ih = Double(image.height)
        guard iw > 0, ih > 0 else { return }
        let scale = max(w / iw, h / ih)
        let dw = iw * scale
        let dh = ih * scale
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: (w - dw) / 2, y: (h - dh) / 2, width: dw, height: dh))
    }

    // MARK: - helpers

    private static func resized(_ image: CGImage, side: Int) -> CGImage? {
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()
    }

    /// the first frame as a picture, shown while the video gets going
    private static func saveStill(_ url: URL, size: CGSize, draw: (CGContext) -> Void) -> Bool {
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: srgb,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
        draw(context)
        guard let image = context.makeImage(), let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.85) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    private static func failed(_ target: LockLoops.Loop) -> Bool {
        for url in [target.tall, target.square, target.still] {
            try? FileManager.default.removeItem(at: url)
        }
        return false
    }
}

/// one soft speck of light in a cover's loop: it fades in, rises a little way and fades out
struct Speck {
    let x: Double
    let y: Double
    let radius: Double
    let alpha: Double
    /// how far it rises in one life, at a 900-wide frame
    let rise: Double
    let sway: Double
    let phase: Double
    /// where in its life it is as the loop starts
    let offset: Double
    /// whole lives per loop, so it's back where it started when the loop comes round
    let lives: Int

    static func field(_ count: Int) -> [Speck] {
        (0..<count).map { _ in
            Speck(x: Double.random(in: 0.04...0.96),
                  y: Double.random(in: 0.02...0.9),
                  radius: Double.random(in: 1.1...3.2),
                  alpha: Double.random(in: 0.18...0.55),
                  rise: Double.random(in: 50...170),
                  sway: Double.random(in: 3...12),
                  phase: Double.random(in: 0...6.28),
                  offset: Double.random(in: 0...1),
                  lives: Int.random(in: 1...2))
        }
    }
}

/// writes frames drawn with Core Graphics into a small H.264 video
private final class LoopWriter {
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor

    init?(url: URL, size: CGSize, bitrate: Int) {
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        let width = Int(size.width)
        let height = Int(size.height)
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
                AVVideoAverageBitRateKey: bitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: 60,
            ],
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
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
    }

    /// draws one frame into a fresh picture and adds it at `time`
    func append(at time: CMTime, draw: (CGContext) -> Void) async -> Bool {
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing else { return false }
            try? await Task.sleep(nanoseconds: 3_000_000)
        }
        guard writer.status == .writing, let pool = adaptor.pixelBufferPool else { return false }
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &made)
        guard let buffer = made else { return false }
        CVPixelBufferLockBaseAddress(buffer, [])
        let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer),
                                width: CVPixelBufferGetWidth(buffer),
                                height: CVPixelBufferGetHeight(buffer),
                                bitsPerComponent: 8,
                                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                space: LoopMaker.srgb,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        if let context {
            draw(context)
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard context != nil else { return false }
        return adaptor.append(buffer, withPresentationTime: time)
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
