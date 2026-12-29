// Loops people collected by hand for songs the big services have none for: one list, kept by ViviMusic's maintainers.
// Ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord
import Foundation

actor CommunityLoops {
    static let shared = CommunityLoops()

    struct Loop: Sendable {
        let song: String
        let artist: String
        let url: URL
    }

    private var loops: [Loop] = []
    private var readAt = Date.distantPast
    private var reading: Task<[Loop]?, Never>?

    /// nil when the list didn't answer
    func options(_ ask: CanvasAsk) async -> [CanvasOption]? {
        guard let all = await all() else { return nil }
        let hits = all.filter { loop in
            if let typed = ask.typed {
                let words = typed.lowercased().split(separator: " ")
                let hay = "\(loop.song) \(loop.artist)".lowercased()
                return !words.isEmpty && words.allSatisfy { hay.contains($0) }
            }
            return Self.fits(loop, title: ask.title, artist: ask.artist)
        }
        return hits.prefix(6).map { CanvasOption(source: .community, url: $0.url, title: $0.song) }
    }

    func find(title: String, artist: String) async -> URL? {
        await all()?.first { Self.fits($0, title: title, artist: artist) }?.url
    }

    private static func fits(_ loop: Loop, title: String, artist: String) -> Bool {
        CanvasSources.sameSong(loop.song, wanted: title) && CanvasMatch.credited(loop.artist, wanted: artist)
    }

    /// the whole list, kept for half an hour; an old one beats none
    private func all() async -> [Loop]? {
        if !loops.isEmpty, Date().timeIntervalSince(readAt) < 1800 { return loops }
        if let reading { return await reading.value }
        let task = Task { await Self.read() }
        reading = task
        let fresh = await task.value
        reading = nil
        if let fresh, !fresh.isEmpty {
            loops = fresh
            readAt = Date()
        }
        return loops.isEmpty ? fresh : loops
    }

    private static func read() async -> [Loop]? {
        guard let json = await LyricSources.getJSON("https://vivimusicanvas.mkmdevilmi.workers.dev/canvas.json", [:]) else { return nil }
        return list(in: json)
    }

    static func list(in json: J) -> [Loop] {
        json["items"].array.compactMap { item in
            guard let song = item["song"].string, let artist = item["artist"].string, let link = item["url"].string,
                  link.hasPrefix("https://"), let url = URL(string: link),
                  // a moving picture isn't a video the player can loop
                  !["gif", "webp", "png", "jpg"].contains(url.pathExtension.lowercased()) else { return nil }
            return Loop(song: song, artist: artist, url: url)
        }
    }
}
