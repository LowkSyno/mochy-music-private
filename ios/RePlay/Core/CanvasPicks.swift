import AVFoundation
import Foundation
import Observation

/// one moving cover that turned up while looking for a song's canvas
struct CanvasOption: Identifiable, Equatable, Sendable {
    let source: CanvasSource
    let url: URL
    /// a still of it, when the source gives one
    var still: URL?
    /// the album or song it belongs to, so it's clear whose it is
    var title: String

    var id: String { url.absoluteString }
}

/// what's being looked for
struct CanvasAsk: Equatable, Sendable {
    let title: String
    let artist: String
    var album: String?
    /// words typed by hand: every result counts, since the person looks at them before picking
    var typed: String?

    init(song: Song) {
        title = Self.clean(song.title)
        artist = song.artist
        album = song.album.flatMap { $0.isEmpty ? nil : $0 }
    }

    init(album: String, artist: String) {
        title = album
        self.artist = artist
        self.album = album
    }

    var words: String { typed ?? "\(title) \(ArtistParse.leadArtist(artist))" }

    /// a video's title without its "(Official Video)", which no music catalog has in a song's name
    static func clean(_ title: String) -> String {
        let bare = CanvasMatch.original(title).replacingOccurrences(
            of: #"\s*[(\[][^)\]]*\b(official|video|audio|lyrics?|visuali[sz]er|hd|hq|4k)\b[^)\]]*[)\]]"#,
            with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return bare.isEmpty ? title : bare
    }
}

/// The canvas you picked yourself for a song (player menu → Find a canvas). It plays in the player and on the Lock
/// Screen in place of the one Re:Play finds on its own. A clip from YouTube is cut and saved on the phone; the others
/// are kept as their link.
@MainActor
@Observable
final class CanvasPicks {
    static let shared = CanvasPicks()

    struct Pick: Codable, Equatable {
        /// a moving cover's link
        var link: String?
        /// or a clip saved on the phone (its name only: the app's folder moves with every update)
        var file: String?
        /// or no canvas at all, on purpose
        var still = false
        var when = Date()
    }

    private(set) var picks: [String: Pick] = [:]
    private static let key = "rp.canvasPicks"
    /// clips are a few MB each; the oldest go first
    private let keepClips = 40

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([String: Pick].self, from: data) {
            picks = saved
        }
    }

    /// what plays for this song, nil when nothing was picked (or the clip is gone)
    func url(for songId: String) -> URL? {
        guard let pick = picks[songId] else { return nil }
        if let link = pick.link { return URL(string: link) }
        guard let file = pick.file else { return nil }
        let url = CanvasClips.folder.appendingPathComponent(file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func keepsStill(_ songId: String) -> Bool { picks[songId]?.still == true }

    func use(link: URL, for songId: String) async { await set(Pick(link: link.absoluteString), for: songId) }
    func use(clip: String, for songId: String) async { await set(Pick(file: clip), for: songId) }
    func keepStill(_ songId: String) async { await set(Pick(still: true), for: songId) }
    /// back to the one Re:Play finds on its own, looked up again
    func automatic(_ songId: String) async { await set(nil, for: songId) }

    private func set(_ pick: Pick?, for songId: String) async {
        if let old = picks[songId]?.file, old != pick?.file { drop(old) }
        picks[songId] = pick
        let clips = picks.filter { $0.value.file != nil }.sorted { $0.value.when > $1.value.when }
        for extra in clips.dropFirst(keepClips) {
            if let file = extra.value.file { drop(file) }
            picks[extra.key] = nil
        }
        if let data = try? JSONEncoder().encode(picks) { UserDefaults.standard.set(data, forKey: Self.key) }
        await LockLoops.shared.forget(songId)
        await CanvasSources.shared.forget()
        await SpotifyCanvas.shared.forget()
        await AppleMusicArt.shared.forgetMisses()
        Player.shared.canvasChanged(for: songId)
    }

    private func drop(_ file: String) {
        try? FileManager.default.removeItem(at: CanvasClips.folder.appendingPathComponent(file))
    }
}

/// cuts a piece out of a YouTube video and keeps it on the phone, so it can loop on the Lock Screen
enum CanvasClips {
    static let seconds: Double = 15

    static let folder: URL = {
        var base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Canvases", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? base.setResourceValues(values)
        return base
    }()

    /// the saved clip's file name; black bars baked into the video are cut off
    static func make(from videoId: String, start: Double, progress: @escaping @Sendable (Double) async -> Void) async throws -> String {
        let whole = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        defer { try? FileManager.default.removeItem(at: whole) }
        var tried: Set<String> = []
        while true {
            let link = try await YouTube.shared.clipLink(for: videoId, skipping: tried)
            do {
                try await Downloads.fetch(link, to: whole, progress: progress)
                break
            } catch {
                try? FileManager.default.removeItem(at: whole.appendingPathExtension("part"))
                try Task.checkCancellation()
                // that link was refused: the next client's may work
                tried.insert(link.client)
            }
        }
        let name = UUID().uuidString + ".mp4"
        guard await LoopMaker.clip(whole, from: start, seconds: seconds, into: folder.appendingPathComponent(name)) else {
            throw YouTubeError.noStream("This video couldn't be cut. Try another one, and keep Re:Play open while it works")
        }
        return name
    }
}

/// Asks Apple Music, Tidal, Spotify and the community list at the same time for every moving cover that could fit, and says how each did.
@MainActor
@Observable
final class CanvasSearch {
    enum State: Equatable { case looking, found, nothing, noAnswer, signedOut }

    private(set) var options: [CanvasOption] = []
    private(set) var states: [CanvasSource: State] = [:]
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    var looking: Bool { states.values.contains(.looking) }

    func start(_ ask: CanvasAsk) {
        stop()
        options = []
        for source in CanvasSource.allCases {
            if source == .spotify, !SpotifyLink.shared.signedIn {
                states[source] = .signedOut
                continue
            }
            states[source] = .looking
            tasks.append(Task { [weak self] in
                let found = await Self.ask(source, ask)
                guard !Task.isCancelled else { return }
                self?.add(found, from: source)
            })
        }
    }

    func stop() {
        for task in tasks { task.cancel() }
        tasks = []
    }

    private func add(_ found: [CanvasOption]?, from source: CanvasSource) {
        guard let found else {
            states[source] = .noAnswer
            return
        }
        var fresh: [CanvasOption] = []
        for option in found where !options.contains(option) && !fresh.contains(option) { fresh.append(option) }
        options += fresh
        states[source] = found.isEmpty ? .nothing : .found
    }

    /// nil when the source didn't answer, which isn't the same as having nothing
    nonisolated private static func ask(_ source: CanvasSource, _ ask: CanvasAsk) async -> [CanvasOption]? {
        switch source {
        case .apple: return await AppleMusicArt.shared.loops(ask)
        case .tidal: return await CanvasSources.tidalLoops(ask)
        case .spotify: return await SpotifyCanvas.shared.loops(ask)
        case .community: return await CommunityLoops.shared.options(ask)
        }
    }
}
