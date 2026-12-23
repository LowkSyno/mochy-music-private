#if canImport(NowPlaying)
import Foundation
import NowPlaying
import Observation
import UIKit

/// iOS 27's own way onto the Lock Screen, Control Center, the Dynamic Island and headphones: the app describes what's
/// playing (LockCard) and iOS reads it. Older iPhones keep MPNowPlayingInfoCenter (Player.updateNowPlaying); Apple says
/// the two must never be mixed, so on iOS 27 nothing else may touch MPNowPlayingInfoCenter or MPRemoteCommandCenter.
@available(iOS 27.0, *)
@MainActor
final class LockSession {
    static let shared = LockSession()

    private let card = LockCard()
    private var session: MediaSession<LockCard>?
    private var asking: Task<Void, Never>?
    private var waiting: Task<Void, Never>?

    /// The song and its covers. A song change sends several of these in a row, and iOS stops listening (covers
    /// included) when too many come at once, so only the last of a burst goes out
    func show(_ item: LockCard.Item?) {
        waiting?.cancel()
        guard let item else {
            asking?.cancel()
            asking = nil
            session = nil
            card.item = nil
            return
        }
        waiting = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self else { return }
            if self.card.item != item {
                self.card.item = item
                self.handedOver(item)
            }
            self.start()
        }
    }

    /// playing or paused, and where in the song: straight away, so a tap on pause doesn't lag
    func move(_ now: LockCard.Moment) {
        if let old = card.moment, old.state == now.state, old.speed == now.speed,
           abs(old.position(at: now.at) - now.seconds) < 0.7 { return }
        card.moment = now
        start()
    }

    /// Apple wants the audio running before a session asks for the Lock Screen, so it starts with the first sound
    private func start() {
        guard session == nil, asking == nil, card.item != nil, card.moment?.state == .playing else { return }
        let made = MediaSession(card)
        session = made
        asking = Task { [weak self] in
            for attempt in 1...3 {
                do {
                    try await made.requestToBecomeApplicationPrimary()
                    guard !Task.isCancelled else { return }
                    LockCanvas.shared.sessionReady = true
                    AppLog.note("lock screen session started")
                    self?.asking = nil
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    AppLog.note("lock screen session refused, try \(attempt)")
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                }
            }
            // the next song or the next press on play asks again
            LockCanvas.shared.sessionReady = false
            self?.session = nil
            self?.asking = nil
        }
    }

    private var handed: String?

    private func handedOver(_ item: LockCard.Item) {
        guard let loop = item.loop, handed != item.id else { return }
        handed = item.id
        let takes = AnimatedArtwork.compatibleAspectRatios
        let shapes = LockCard.shapes(of: loop).filter { takes.contains($0) }
        LockCanvas.shared.handedOver(shapes: shapes.count, supported: takes.count, exact: loop.exact)
    }
}

/// What's playing, as iOS 27 reads it. iOS watches it and picks up every change by itself.
/// Nothing from the NowPlaying framework may be kept in a stored property: older iPhones don't have those types
@available(iOS 27.0, *)
@Observable
@MainActor
final class LockCard: @MainActor MediaSessionRepresentable {
    struct Item: Equatable {
        var songId: String
        var title: String
        var artist: String
        var album: String
        var seconds: Double
        var podcast: Bool
        var cover: UIImage?
        var loop: LockLoops.Loop?

        /// iOS reads a song's length and covers once per id, so the id changes whenever one of those does
        var id: String {
            "\(songId)|\(Int(seconds))|\(coverId)|\(loop?.key ?? "still")"
        }

        var coverId: String {
            guard let cover else { return "none" }
            return "\(songId)-\(Int(cover.size.width * cover.scale))-\(UInt(bitPattern: ObjectIdentifier(cover).hashValue))"
        }

        static func == (a: Item, b: Item) -> Bool {
            a.id == b.id && a.title == b.title && a.artist == b.artist && a.album == b.album && a.podcast == b.podcast
        }
    }

    struct Moment: Equatable {
        enum State { case playing, loading, paused }
        var state: State
        var speed: Double
        var seconds: Double
        var at = Date()

        func position(at date: Date) -> Double {
            state == .playing ? seconds + date.timeIntervalSince(at) * speed : seconds
        }
    }

    let id = "com.replay.music.player"
    fileprivate(set) var item: Item?
    fileprivate(set) var moment: Moment?

    var content: (any MediaContentRepresentable)? {
        guard let item else { return nil }
        let length: MediaDuration? = item.seconds > 0 ? .finite(item.seconds) : nil
        let art = still(for: item)
        if item.podcast {
            return PodcastContent(id: item.id, episodeTitle: item.title, showName: item.artist, releaseDate: nil,
                                  type: .audio, duration: length, artwork: art)
        }
        if let art, let moving = moving(for: item) {
            return MusicContent(id: item.id, songTitle: item.title, artistName: item.artist, albumName: item.album,
                                type: .audio, duration: length, artwork: art, animatedArtwork: moving)
        }
        return MusicContent(id: item.id, songTitle: item.title, artistName: item.artist, albumName: item.album,
                            type: .audio, duration: length, artwork: art)
    }

    var playbackSnapshot: MediaPlaybackSnapshot? {
        guard let moment else { return nil }
        let state: MediaPlaybackSnapshot.PlaybackState
        switch moment.state {
        case .playing: state = .playing(rate: Float(max(moment.speed, 0.1)))
        case .loading: state = .buffering
        case .paused: state = .paused
        }
        return MediaPlaybackSnapshot(state: state, defaultPlaybackRate: Float(max(moment.speed, 0.1)),
                                     elapsedTime: moment.seconds, timestamp: moment.at)
    }

    var commands: [MediaCommand] {
        guard let item else { return [] }
        var list: [MediaCommand] = [
            .play { @MainActor in Player.shared.remotePlay() },
            .pause { @MainActor in Player.shared.remotePause() },
            .togglePlayPause { @MainActor in Player.shared.toggle() },
            .seekToPosition { @MainActor seconds in Player.shared.seek(to: seconds) },
        ]
        if item.podcast {
            // 15 back and 30 forward, like Apple Podcasts
            list.append(.skipBackward(preferredIntervals: [15]) { @MainActor seconds in Player.shared.skip(by: -seconds) })
            list.append(.skipForward(preferredIntervals: [30]) { @MainActor seconds in Player.shared.skip(by: seconds) })
            return list
        }
        list.append(.previous { @MainActor in Player.shared.previous() })
        list.append(.next { @MainActor in Player.shared.next() })
        // the star: a like in Re:Play. Reading Library here keeps it right when you like the song inside the app
        let songId = item.songId
        let liked = Library.shared.liked.contains { $0.id == songId }
        list.append(.feedback(title: "Favorite", status: liked ? .positive : .neutral) { @MainActor status in
            guard let song = Player.shared.current, song.id == songId else { return }
            if Library.shared.isLiked(song) != (status == .positive) { Library.shared.toggleLike(song) }
        })
        return list
    }

    // MARK: - covers

    private func still(for item: Item) -> NowPlaying.Artwork? {
        // no cover came: the moving one's first frame stands in
        let backup = item.loop.flatMap { $0.squareStill ?? $0.tallStill }
        guard item.cover != nil || backup != nil else { return nil }
        let cover = item.cover
        return NowPlaying.Artwork(id: cover == nil ? "\(item.id)-first" : item.coverId) { _ in
            let data = cover?.jpegData(compressionQuality: 0.92) ?? backup.flatMap { try? Data(contentsOf: $0) }
            return try ArtworkRepresentation(data: data ?? Data())
        }
    }

    private func moving(for item: Item) -> AnimatedArtwork? {
        guard let loop = item.loop else { return nil }
        let takes = AnimatedArtwork.compatibleAspectRatios
        let shapes = Self.shapes(of: loop).filter { takes.contains($0) }
        guard !shapes.isEmpty else { return nil }
        let cover = item.cover
        return AnimatedArtwork(
            id: "\(item.songId)-\(loop.key)",
            supportedAspectRatios: shapes,
            preview: { _, shape in
                let square = shape == .square
                if let file = square ? loop.squareStill : loop.tallStill, let data = try? Data(contentsOf: file) {
                    return try ArtworkRepresentation(data: data)
                }
                let cut = cover.map { LockCanvas.crop($0, wide: square ? 1 : 3, high: square ? 1 : 4) }
                return try ArtworkRepresentation(data: cut?.jpegData(compressionQuality: 0.9) ?? Data())
            },
            video: { _, shape in
                let file = shape == .square ? loop.square : loop.tall
                let there = file.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
                await LockCanvas.shared.asked(there: there)
                guard there, let file else { throw CocoaError(.fileNoSuchFile) }
                return file
            }
        )
    }

    static func shapes(of loop: LockLoops.Loop) -> [AnimatedArtwork.AspectRatio] {
        var list: [AnimatedArtwork.AspectRatio] = []
        if loop.tall != nil { list.append(.tall) }
        if loop.square != nil { list.append(.square) }
        return list
    }
}
#endif
