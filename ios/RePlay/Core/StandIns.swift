import Foundation

/// When YouTube won't hand over a song (blocked in your country, taken down, members only), another upload of the same
/// song by the same artist plays in its place, and it's remembered so next time it starts straight away. Your own proxy
/// comes last, for the one song that has no other upload. Songs in playlists and imports go through here too.
/// (Android: utils/StandIns.kt)
enum StandIns {
    enum Refusal { case country, gone, botCheck, other }

    private static let key = "rp.standIns"
    private static let tries = 3

    struct Blocked: LocalizedError {
        var errorDescription: String? {
            AppProxy.enabled ? "Blocked in your country, and no other upload of it plays"
                : "Blocked in your country, and no other upload of it plays. Your own proxy can help: Settings → Playback → Proxy"
        }
    }

    /// why YouTube said no, from its own words
    static func refusal(_ error: Error) -> Refusal { refusal(error.localizedDescription) }

    static func refusal(_ reason: String) -> Refusal {
        let said = reason.lowercased()
        if YouTube.isRegionBlock(said) || said.contains("not made this video available") { return .country }
        if YouTube.isBotCheck(said) && said.contains("bot") { return .botCheck }
        let gone = ["video unavailable", "video is unavailable", "video is not available", "video isn't available", "no longer available",
                    "has been removed", "been terminated", "private video", "video is private", "copyright", "premium",
                    "confirm your age", "age-restricted", "inappropriate for some"]
        return gone.contains { said.contains($0) } ? .gone : .other
    }

    // MARK: - remembering

    /// the upload that plays in place of this one, when one is known
    static func known(_ id: String) -> String? {
        guard let parts = (UserDefaults.standard.dictionary(forKey: key)?[id] as? String)?.split(separator: "|"), parts.count == 2,
              let until = Double(parts[1]), until > Date().timeIntervalSince1970 else { return nil }
        return String(parts[0])
    }

    private static func remember(_ id: String, _ other: String) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        all[id] = "\(other)|\(Int(Date().timeIntervalSince1970) + 30 * 86_400)"
        if all.count > 500 {
            // the ones that run out first make room
            let old = all.sorted { until($0.value) < until($1.value) }.prefix(all.count - 480)
            for entry in old { all[entry.key] = nil }
        }
        UserDefaults.standard.set(all, forKey: key)
    }

    private static func until(_ entry: String) -> Double { entry.split(separator: "|").last.flatMap { Double($0) } ?? 0 }

    private static func forget(_ id: String) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        all[id] = nil
        UserDefaults.standard.set(all, forKey: key)
    }

    // MARK: - asking

    /// the song's sound, or another upload's when this one is refused
    static func stream(for song: Song, skipping: Set<String> = []) async throws -> Stream {
        let found = try await play(song, ask: { try await YouTube.shared.stream(for: $0, skipping: skipping, borrowProxy: false) },
                                   throughProxy: { try await YouTube.shared.stream(for: $0, skipping: []) })
        var stream = found.value
        stream.standIn = found.other
        stream.newStandIn = found.fresh
        return stream
    }

    /// the same for saving it to the phone
    static func downloadLink(for song: Song, skipping: Set<String> = []) async throws -> YouTube.DownloadLink {
        try await play(song, ask: { try await YouTube.shared.downloadLink(for: $0, skipping: skipping) },
                       throughProxy: { try await YouTube.shared.downloadLink(for: $0, skipping: skipping, viaProxy: true) }).value
    }

    private static func play<T>(_ song: Song, ask: (String) async throws -> T,
                                throughProxy: (String) async throws -> T) async throws -> (value: T, other: String?, fresh: Bool) {
        if let other = known(song.id) {
            do {
                return (try await ask(other), other, false)
            } catch {
                let why = refusal(error)
                if why == .country || why == .gone { forget(song.id) }
            }
        }
        do {
            return (try await ask(song.id), nil, false)
        } catch {
            let why = refusal(error)
            guard why == .country || why == .gone, !Task.isCancelled else { throw error }
            await AppLog.note("\(song.id) is refused (\(why)), looking for another upload")
            for other in await others(like: song).prefix(tries) {
                if Task.isCancelled { throw CancellationError() }
                guard let value = try? await ask(other.id) else { continue }
                remember(song.id, other.id)
                return (value, other.id, true)
            }
            guard why == .country else { throw error }
            if AppProxy.standby != nil, let value = try? await throughProxy(song.id) { return (value, nil, true) }
            throw Blocked()
        }
    }

    /// The artist's other uploads of the same song (another release, a Topic upload, its music video), closest length
    /// first. A longer copy, like a video with an intro, still beats silence.
    static func others(like song: Song) async -> [Song] {
        let query = "\(song.title) \(song.artist)"
        async let songs = try? YouTube.shared.search(query, in: .songs)
        async let videos = try? YouTube.shared.search(query, in: .videos)
        let pool = await (songs ?? []) + (videos ?? [])
        return arrange(pool, like: song)
    }

    static func arrange(_ pool: [Song], like song: Song) -> [Song] {
        var seen: Set<String> = [song.id]
        let lead = AutoplayPicks.names(song.artist).first ?? ""
        /// "Artist - Title" is how most video titles read
        func bare(_ title: String) -> String {
            guard !lead.isEmpty, let cut = title.range(of: " - "), title[..<cut.lowerBound].lowercased().contains(lead) else { return title }
            return String(title[cut.upperBound...])
        }
        let same = pool.filter { one in
            CanvasSources.sameSong(bare(one.title), wanted: bare(song.title))
                && (song.artist.isEmpty || CanvasSources.sameArtist(one.artist, wanted: song.artist))
                && seen.insert(one.id).inserted
        }
        guard song.duration > 0 else { return same }
        func gap(_ one: Song) -> Int { one.duration > 0 ? abs(one.duration - song.duration) : 45 }
        return same.enumerated().filter { gap($0.element) <= 60 }
            .sorted { a, b in gap(a.element) != gap(b.element) ? gap(a.element) < gap(b.element) : a.offset < b.offset }
            .map { $0.element }
    }
}
