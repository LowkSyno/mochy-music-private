import AVFoundation
import CryptoKit
import ImageIO
import Observation
import UIKit
import UniformTypeIdentifiers

/// The pictures of the Discord status that are made on this phone: the song's canvas or a turning record as a small
/// looping picture, your own picture, and covers of your own files. They go straight to Discord, which deletes them after
/// a day, never to a public file host. Looping the canvas on the status is Morphe's idea (https://github.com/MorpheApp);
/// this is Re:Play's own code for it.
@MainActor
@Observable
final class DiscordPictures {
    static let shared = DiscordPictures()

    /// what the page says about the song's moving picture
    enum Making: Equatable { case none, looking, making, sending, ready, noCanvas, failed, saving }

    private struct Made {
        let asset: String
        let until: Date
    }

    private struct Problem: Error {
        let making: Making
    }

    private(set) var making = Making.none
    /// the picture you chose yourself, for the page
    private(set) var own: UIImage?

    @ObservationIgnored private var made: [String: Made] = [:]
    @ObservationIgnored private var failed: [String: Date] = [:]
    @ObservationIgnored private var working: Set<String> = []
    /// Discord said no to a picture: not worth asking about every song
    @ObservationIgnored private var refusedUntil = Date.distantPast
    @ObservationIgnored private var ownVersion = 0

    private init() { own = UIImage(contentsOfFile: Self.ownFile.path) }

    /// what can stand for the picture, best first: Discord's own name for it, or a web address it still has to be given.
    /// Something that has to be made first starts being made, and the still cover stands in meanwhile.
    func candidates(_ picture: DiscordPicture?) -> [String] {
        switch picture {
        case nil: return []
        case .web(let link): return DiscordPicture.covers(link)
        case .logo: return [DiscordPicture.logoLink]
        case .status(let step, let playing): return [DiscordPicture.badgeLink(step: step, playing: playing)]
        case .custom:
            guard own != nil else { return [DiscordPicture.logoLink] }
            let mine = ready("own|\(ownVersion)") { try await Self.photo(DiscordPictures.shared.own) }
            return [mine, DiscordPicture.logoLink].compactMap { $0 }
        case .local(let id): return [cover(id), DiscordPicture.logoLink].compactMap { $0 }
        case .canvas(let id, let still):
            let moving = ready("canvas|\(id)", moving: true) { try await DiscordPictures.shared.canvas(id) }
            return [moving].compactMap { $0 } + stills(still, id) + [DiscordPicture.logoLink]
        case .spinning(let id, let still):
            let moving = ready("record|\(id)", moving: true) { try await DiscordPictures.shared.record(id) }
            return [moving].compactMap { $0 } + stills(still, id) + [DiscordPicture.logoLink]
        }
    }

    private func stills(_ web: String?, _ id: String) -> [String] {
        if let web { return DiscordPicture.covers(web) }
        return [cover(id)].compactMap { $0 }
    }

    /// something may work now that didn't before: the app is open again, or another canvas was picked
    func tryAgain(song: String? = nil) {
        failed = [:]
        guard let song else { return }
        made["canvas|\(song)"] = nil
        try? FileManager.default.removeItem(at: Self.file(for: "canvas|\(song)"))
        making = .none
    }

    func newSong() { making = .none }

    // MARK: your own picture

    func choose(_ image: UIImage?) {
        ownVersion += 1
        guard let image, let small = Self.square(image, 512), let data = small.jpegData(compressionQuality: 0.9) else {
            try? FileManager.default.removeItem(at: Self.ownFile)
            own = nil
            return
        }
        try? data.write(to: Self.ownFile, options: .atomic)
        own = small
    }

    private static let ownFile: URL = {
        let folder = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("discord-picture.jpg")
    }()

    // MARK: making

    private func cover(_ id: String) -> String? {
        let player = Player.shared
        guard player.current?.id == id, let image = player.cover else { return nil }
        return ready("cover|\(id)") { try await Self.photo(image) }
    }

    private func ready(_ key: String, moving: Bool = false, _ make: @escaping @MainActor () async throws -> Data) -> String? {
        if let there = made[key], there.until > Date() {
            if moving { making = .ready }
            return there.asset
        }
        if let last = failed[key], Date().timeIntervalSince(last) < 300 { return nil }
        guard refusedUntil < Date() else {
            if moving { making = .failed }
            return nil
        }
        guard working.insert(key).inserted else { return nil }
        Task {
            defer { working.remove(key) }
            do {
                var bytes = moving ? try? Data(contentsOf: Self.file(for: key)) : nil
                if bytes == nil {
                    let fresh = try await make()
                    if moving { Self.keep(fresh, for: key) }
                    bytes = fresh
                }
                guard let bytes else { return }
                if moving { say(.sending, key) }
                made[key] = try await send(bytes, moving: moving)
                if moving { say(.ready, key) }
                DiscordPresence.shared.nudge()
            } catch {
                let why = (error as? Problem)?.making ?? .failed
                // skipped before it was done: it gets another go the next time the song's on
                if why != .none { failed[key] = Date() }
                if moving { say(why, key) }
            }
        }
        return nil
    }

    /// only about the song that's still playing
    private func say(_ now: Making, _ key: String) {
        guard let id = Player.shared.current?.id, key.hasSuffix("|\(id)") else { return }
        making = now
    }

    private func send(_ bytes: Data, moving: Bool) async throws -> Made {
        guard let token = await DiscordLink.shared.token() else { throw Problem(making: .none) }
        let path = "/applications/\(DiscordWeb.app)/attachment"
        let name = moving ? "cover.gif" : "cover.jpg", mime = moving ? "image/gif" : "image/jpeg"
        var reply = try await DiscordWeb.file(path, token: token, bytes, name: name, mime: mime)
        if reply.code == 401, let fresh = await DiscordLink.shared.renew(token) {
            reply = try await DiscordWeb.file(path, token: fresh, bytes, name: name, mime: mime)
        }
        guard reply.ok, let (asset, until) = DiscordAnswers.attachment(reply.data, moving: moving) else {
            AppLog.note("discord: picture turned down, HTTP \(reply.code), \(bytes.count / 1024) KB")
            if (400..<500).contains(reply.code), !reply.passing { refusedUntil = Date().addingTimeInterval(3600) }
            throw Problem(making: .failed)
        }
        return Made(asset: asset, until: until)
    }

    // MARK: the canvas

    private func canvas(_ id: String) async throws -> Data {
        // skipping through songs shouldn't make a picture for each
        making = .looking
        try await Task.sleep(nanoseconds: 4_000_000_000)
        guard let song = Player.shared.current, song.id == id else { throw Problem(making: .none) }
        guard !ProcessInfo.processInfo.isLowPowerModeEnabled else { throw Problem(making: .saving) }
        guard let link = await canvasLink(song) else { throw Problem(making: .noCanvas) }
        guard Player.shared.current?.id == id else { throw Problem(making: .none) }
        say(.making, "canvas|\(id)")
        let folder = FileManager.default.temporaryDirectory
        guard let (file, temporary) = await LoopMaker.fetch(link, into: folder, session: .shared) else { throw Problem(making: .failed) }
        defer { if temporary { try? FileManager.default.removeItem(at: file) } }
        return try await Task.detached(priority: .utility) { try await DiscordGif.loop(of: file) }.value
    }

    /// the one the player is showing; the player doesn't look for any when moving covers are off
    private func canvasLink(_ song: Song) async -> URL? {
        if CanvasPicks.shared.keepsStill(song.id) { return nil }
        if UserDefaults.standard.object(forKey: Player.movingCoversKey) as? Bool ?? true {
            for _ in 0..<12 {
                let player = Player.shared
                guard player.current?.id == song.id else { return nil }
                if let there = player.movingCoverSquare ?? player.movingCover { return there }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            return nil
        }
        if let picked = CanvasPicks.shared.url(for: song.id) { return picked }
        if CanvasOrder.isOn(.apple), let found = await AppleMusicArt.shared.motion(title: CanvasMatch.original(song.title), album: song.album, artist: song.artist),
           let link = found.square ?? found.tall { return link }
        return await CanvasSources.shared.find(for: song)
    }

    private func record(_ id: String) async throws -> Data {
        making = .looking
        try await Task.sleep(nanoseconds: 4_000_000_000)
        let player = Player.shared
        guard player.current?.id == id, let art = player.cover?.cgImage else { throw Problem(making: .none) }
        say(.making, "record|\(id)")
        return try await Task.detached(priority: .utility) { try DiscordGif.record(art) }.value
    }

    // MARK: small pictures

    private static func photo(_ image: UIImage?) async throws -> Data {
        guard let image, let data = square(image, 512)?.jpegData(compressionQuality: 0.88) else { throw Problem(making: .failed) }
        return data
    }

    private static func square(_ image: UIImage, _ side: CGFloat) -> UIImage? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = side / min(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
    }

    // MARK: kept for next time, up to 40 MB, the oldest go first

    private static let folder: URL = {
        let folder = URL.cachesDirectory.appendingPathComponent("discord", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    private static func file(for key: String) -> URL {
        let name = SHA256.hash(data: Data(key.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(name).appendingPathExtension("gif")
    }

    private static func keep(_ bytes: Data, for key: String) {
        try? bytes.write(to: file(for: key), options: .atomic)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
        var all = files.map { file -> (file: URL, size: Int, made: Date) in
            let facts = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return (file, facts?.fileSize ?? 0, facts?.contentModificationDate ?? .distantPast)
        }
        all.sort { $0.made > $1.made }
        var total = 0
        for one in all {
            total += one.size
            if total > 40 * 1024 * 1024 { try? FileManager.default.removeItem(at: one.file) }
        }
    }
}

/// Small looping pictures. iOS can't write a moving WebP (what Android sends), so these are GIFs.
enum DiscordGif {
    struct Failed: Error {}

    private static let mostBytes = 6 * 1024 * 1024

    /// a video as a square loop: 240 px and 12 pictures a second, or smaller when that gets too heavy
    static func loop(of file: URL) async throws -> Data {
        let asset = AVURLAsset(url: file)
        let length = min(try await asset.load(.duration).seconds, 15)
        guard length.isFinite, length > 0.3 else { throw Failed() }
        for (side, rate, most) in [(240, 12.0, 100), (180, 8.0, 64), (128, 6.0, 48)] {
            let count = min(max(Int(length * rate), 4), most)
            let gap = length / Double(count)
            let maker = AVAssetImageGenerator(asset: asset)
            maker.appliesPreferredTrackTransform = true
            maker.maximumSize = CGSize(width: side * 2, height: side * 2)
            let near = CMTime(seconds: gap / 2, preferredTimescale: 600)
            maker.requestedTimeToleranceBefore = near
            maker.requestedTimeToleranceAfter = near
            var frames: [CGImage] = []
            for await result in maker.images(for: (0..<count).map { CMTime(seconds: Double($0) * gap, preferredTimescale: 600) }) {
                if let image = try? result.image, let small = square(image, side) { frames.append(small) }
            }
            // half of them missing would look broken; the still cover is better
            guard frames.count > count / 2 else { throw Failed() }
            let data = try write(frames, length: length)
            if data.count <= mostBytes { return data }
        }
        throw Failed()
    }

    /// the cover as a record, one full turn in eight seconds
    static func record(_ art: CGImage) throws -> Data {
        let side = 200, count = 80
        guard let cover = square(art, side) else { throw Failed() }
        let whole = CGRect(x: 0, y: 0, width: side, height: side), middle = CGFloat(side) / 2
        let frames = (0..<count).compactMap { step -> CGImage? in
            guard let canvas = context(side) else { return nil }
            canvas.setFillColor(CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1))
            canvas.fill(whole)
            canvas.saveGState()
            canvas.addEllipse(in: whole.insetBy(dx: 4, dy: 4))
            canvas.clip()
            canvas.translateBy(x: middle, y: middle)
            canvas.rotate(by: -2 * .pi * CGFloat(step) / CGFloat(count))
            canvas.translateBy(x: -middle, y: -middle)
            canvas.draw(cover, in: whole)
            canvas.restoreGState()
            canvas.setFillColor(CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1))
            canvas.fillEllipse(in: CGRect(x: middle - 15, y: middle - 15, width: 30, height: 30))
            return canvas.makeImage()
        }
        guard frames.count == count else { throw Failed() }
        let data = try write(frames, length: 8)
        guard data.count <= mostBytes else { throw Failed() }
        return data
    }

    private static func write(_ frames: [CGImage], length: Double) throws -> Data {
        let data = NSMutableData()
        guard let out = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, frames.count, nil) else { throw Failed() }
        CGImageDestinationSetProperties(out, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        var told = 0
        for (index, frame) in frames.enumerated() {
            // a GIF counts in whole hundredths of a second: the odd ones take turns, so the total still fits
            let until = Int((length * 100 * Double(index + 1) / Double(frames.count)).rounded())
            let delay = Double(max(until - told, 2)) / 100
            told = until
            let facts = [kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay]
            CGImageDestinationAddImage(out, frame, [kCGImagePropertyGIFDictionary: facts] as CFDictionary)
        }
        guard CGImageDestinationFinalize(out) else { throw Failed() }
        return data as Data
    }

    private static func context(_ side: Int) -> CGContext? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    }

    /// the middle of a picture as a square
    private static func square(_ image: CGImage, _ side: Int) -> CGImage? {
        guard let canvas = context(side), image.width > 0, image.height > 0 else { return nil }
        canvas.interpolationQuality = .high
        let scale = CGFloat(side) / CGFloat(min(image.width, image.height))
        let width = CGFloat(image.width) * scale, height = CGFloat(image.height) * scale
        canvas.draw(image, in: CGRect(x: (CGFloat(side) - width) / 2, y: (CGFloat(side) - height) / 2, width: width, height: height))
        return canvas.makeImage()
    }
}
