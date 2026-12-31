import AVFoundation
import MediaPlayer
import Observation
import SwiftUI
import UIKit

enum RepeatMode: Int, Codable {
    case off, all, one
}

/// The music player: one queue, background audio, lock screen and Control Center controls,
/// and YouTube Music radio that keeps the queue going after the song you picked.
@MainActor
@Observable
final class Player {
    static let shared = Player()

    private(set) var queue: [Song] = []
    private(set) var index: Int = 0
    private(set) var isPlaying = false
    private(set) var isLoading = false
    private(set) var duration: Double = 0
    private(set) var shuffled = false
    /// Smart Shuffle: songs you might like get mixed into the list. Kept for the next time shuffle goes on
    private(set) var smartShuffle = SmartShuffle.on
    /// the songs Smart Shuffle added
    private(set) var suggested: Set<String> = []
    /// the list as it was before shuffle, so turning shuffle off puts it back in order
    @ObservationIgnored private var plainOrder: [Song] = []
    /// songs you queued or moved by hand: smart shuffle leaves them where you put them
    @ObservationIgnored private var pinned: Set<String> = []
    /// what has played since this list started, so turning shuffle on knows what's left of it
    @ObservationIgnored private var heardHere: Set<String> = []
    @ObservationIgnored private var shuffleTask: Task<Void, Never>?
    private(set) var sleepAt: Date?
    /// the sleep timer waits for the song (or episode) that's playing to end
    private(set) var sleepAtEnd = false
    /// the big cover, also used to tint the player
    private(set) var cover: UIImage?
    var position: Double = 0
    var repeatMode: RepeatMode = .off
    var showFullPlayer = false
    /// the album page's lyrics button: the next time the player opens, it opens on the lyrics
    var openOnLyrics = false
    /// Apple Music's moving cover for what's playing, for the full screen player: Apple's own stream, which plays
    /// smoothly (the copy saved for the iOS 26 Lock Screen could stall on one frame in the app)
    private(set) var movingCover: URL?
    /// the square one, when Apple Music has it, for a cover drawn as a square (the Simple look)
    private(set) var movingCoverSquare: URL?
    /// the saved copy on iOS 26, for when the stream won't play
    private(set) var movingCoverBackup: URL?
    static let movingCoversKey = "rp.movingCovers"
    /// paused because the volume hit zero (Settings → Playback), so turning it up plays again
    @ObservationIgnored private var pausedForMute = false
    @ObservationIgnored private var volumeObservation: NSKeyValueObservation?

    var current: Song? { queue[safe: index] }
    /// where the song is right now, read straight off the player; `position` only moves twice a second
    var exactPosition: Double {
        guard !seeking else { return position }
        let now = player.currentTime().seconds
        return now.isFinite ? now : position
    }
    /// true while sound is actually coming out, not while the song waits for data
    var isSounding: Bool { player.timeControlStatus == .playing }
    var upNext: [Song] { index + 1 < queue.count ? Array(queue[(index + 1)...]) : [] }
    var progress: Double { duration > 0 ? min(max(position / duration, 0), 1) : 0 }

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    /// crossfade (Settings → Playback): the ending song's own player, and the moment the fade starts
    @ObservationIgnored private let crossfade = Crossfade()
    @ObservationIgnored private var fadeBoundary: Any?
    @ObservationIgnored private var currentStream: Stream?
    /// the next song is fading in, so the volume is on its way up
    @ObservationIgnored private var fadingIn = false
    @ObservationIgnored private var crossing = false
    @ObservationIgnored private var tempoAskedFor: String?
    @ObservationIgnored private var beatsAskedFor: String?
    /// how long the booked fade lasts, when it was moved onto a bar
    @ObservationIgnored private var fadeLength: Double?
    @ObservationIgnored private var itemObservation: NSKeyValueObservation?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var radioTask: Task<Void, Never>?
    @ObservationIgnored private var sleepTask: Task<Void, Never>?
    /// the next song gets ready but waits for you to press play (after the sleep timer stopped the music)
    @ObservationIgnored private var startPaused = false
    /// set when YouTube hands over a stream far longer than the song (a song with its video glued on after it, say):
    /// the song ends here instead of playing on into whatever comes next
    @ObservationIgnored private var cutAt: Double?
    /// how long the song really is by YouTube's own count, nil for downloaded songs
    @ObservationIgnored private var realLength: Double?
    /// gives a song that ran dry right at its end a moment, then moves on
    @ObservationIgnored private var endWatch: Task<Void, Never>?
    @ObservationIgnored private var streams: [String: (stream: Stream, at: Date, net: String)] = [:]
    /// links being asked for right now, so skipping to a song that's already on its way joins in instead of starting over
    @ObservationIgnored private var fetching: [String: (task: Task<Stream, Error>, net: String)] = [:]
    @ObservationIgnored private var moreTask: Task<Void, Never>?
    @ObservationIgnored private var radioRetry: Task<Void, Never>?
    @ObservationIgnored private var radioMisses = 0
    @ObservationIgnored private var triedClients: Set<String> = []
    /// songs in a row that wouldn't play; after a few we stop skipping instead of burning through the queue
    @ObservationIgnored private var failuresInARow = 0
    /// a link that never starts (YouTube can leave it hanging) counts as refused after a while
    @ObservationIgnored private var stallTask: Task<Void, Never>?
    @ObservationIgnored private var radioOn = false
    /// what the radio was started from, so it stays close to that song however long it plays
    @ObservationIgnored private var radioTrail: RadioTrail?
    /// songs autoplay lined up, not ones you picked; the player can say why they came on
    private(set) var autoPicked: Set<String> = []
    @ObservationIgnored private var coverFor: String?
    @ObservationIgnored private var motionTask: Task<Void, Never>?
    @ObservationIgnored private var albumCoverTask: Task<Void, Never>?
    /// the iOS 26 Lock Screen's moving cover entries, made once per song (the now playing info is
    /// refreshed often, and a new cover object every time could restart the video)
    @ObservationIgnored private var lockMotion: (entries: [String: Any], songId: String)?
    /// iOS 27: the same wallpaper, for LockSession
    @ObservationIgnored private var lockLoop: (loop: LockLoops.Loop, songId: String)?
    @ObservationIgnored private var infoTask: Task<Void, Never>?
    /// iOS 26: the song a moving Lock Screen wallpaper is wanted for (LockLoops), with its canvas if it has one
    @ObservationIgnored private var lockWanted: (songId: String, canvas: URL?)?
    /// the LockLoops wallpaper on the Lock Screen now, so the same one isn't handed over again (that restarts it)
    @ObservationIgnored private var lockLoopKey: String?
    @ObservationIgnored private var lockLoopTask: Task<Void, Never>?
    @ObservationIgnored private var seeking = false
    @ObservationIgnored private var listened: Double = 0
    /// seconds of the current song heard; at 30 it counts as a play (for the DJ)
    @ObservationIgnored private var songListened: Double = 0
    /// the DJ turns the music down while it talks
    @ObservationIgnored private var volumeTask: Task<Void, Never>?
    /// where to pick up again after a broken link was swapped for a fresh one
    @ObservationIgnored private var resumeAt: Double?

    private init() {
        configureSession()
        observePlayer()
        configureRemote()
        restore()
    }

    // MARK: - starting music

    /// plays a song; with a list it plays through that list, without one YouTube Music radio follows it
    func play(_ song: Song, in list: [Song]? = nil) {
        stopRadio()
        forgetOrder()
        newList()
        Taste.shared.chose([song] + (list ?? []))
        if let list, let start = list.firstIndex(where: { $0.id == song.id }) {
            queue = list
            index = start
            radioOn = false
        } else {
            queue = [song]
            index = 0
            radioOn = true
            radioTrail = RadioTrail(start: song)
            fetchRadio()
        }
        // Settings → Playback → Keep shuffle on: tapping a song in a list keeps shuffle going, the rest comes after it mixed up
        if shuffled, PlaybackPrefs.keepShuffle {
            plainOrder = queue
            var rest = queue
            rest.remove(at: index)
            queue = [song] + SmartShuffle.arrange(rest, after: song)
            index = 0
        } else {
            shuffled = false
        }
        load(index)
        tuneShuffle()
    }

    /// one song out of a row that's mixed on purpose (search results, What's hot, played lately): that song and more like
    /// it, not whatever happens to sit beside it. Your own files and a phone with no internet have no radio, so there
    /// the row carries on
    func playOne(_ song: Song, from row: [Song]) {
        if NetworkNow.offline || MyFiles.isFile(song.id) { play(song, in: row) } else { play(song) }
    }

    func playAll(_ list: [Song], shuffle: Bool = false) {
        guard !list.isEmpty else { return }
        stopRadio()
        forgetOrder()
        newList()
        Taste.shared.chose(list)
        if shuffle { plainOrder = list }
        queue = shuffle ? SmartShuffle.arrange(list, after: nil) : list
        index = 0
        shuffled = shuffle
        load(0)
        tuneShuffle()
    }

    /// podcast episodes: plays one from a list, picking up where you stopped
    func playEpisodes(_ list: [Song], from id: String, at start: Double?) {
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        stopRadio()
        forgetOrder()
        queue = list
        shuffled = false
        load(i)
        if let start { resumeAt = start }
    }

    /// the podcast speed changed: use it now if an episode is playing
    func speedChanged() {
        let rate = Float(currentSpeed)
        player.defaultRate = rate
        if player.timeControlStatus != .paused { player.rate = rate }
        updateNowPlaying()
    }

    /// podcasts play at your chosen speed, music always at normal speed
    var currentSpeed: Double {
        Podcasts.shared.isEpisode(current?.id) ? Podcasts.shared.speed : 1
    }

    /// the sound of the song playing now, for the player's badge: the real bitrate, never a made-up "lossless"
    private(set) var quality = "AAC"
    /// what's really playing, for the Stream info page
    var nowStream: Stream? { currentStream }
    var nowItem: AVPlayerItem? { player.currentItem }

    var isPodcast: Bool { Podcasts.shared.isEpisode(current?.id) }

    func skip(by seconds: Double) {
        let target = min(max(position + seconds, 0), max(duration - 1, 0))
        seek(to: target)
        Haptics.tap()
    }

    func playNext(_ song: Song) {
        guard current != nil else { play(song); return }
        if let existing = queue.firstIndex(where: { $0.id == song.id }), existing != index {
            queue.remove(at: existing)
            if existing < index { index -= 1 }
        }
        queue.insert(song, at: min(index + 1, queue.count))
        pinned.insert(song.id)
        Toaster.shared.show("Plays next", detail: song.title, icon: "text.line.first.and.arrowtriangle.forward")
    }

    func addToQueue(_ song: Song) {
        guard current != nil else { play(song); return }
        if let existing = queue.indices.last(where: { $0 > index && queue[$0].id == song.id }) {
            queue.remove(at: existing)
        }
        queue.append(song)
        pinned.insert(song.id)
        Toaster.shared.show("Added to queue", detail: song.title, icon: "text.append")
    }

    func jump(to song: Song) {
        guard let i = queue.firstIndex(of: song) else { return }
        load(i)
    }

    func remove(_ song: Song) {
        guard let i = queue.firstIndex(of: song), i != index else { return }
        queue.remove(at: i)
        if i < index { index -= 1 }
        save()
    }

    /// true while YouTube Music radio keeps the queue going after a single song (the queue page calls it Autoplay)
    var isRadio: Bool { radioOn }

    /// plays the song at a spot in the queue; the queue page can hold the same song twice, so it goes by spot
    func play(at spot: Int) {
        guard queue.indices.contains(spot) else { return }
        Taste.shared.chose([queue[spot]])
        load(spot)
        // picked by hand: that's the mood now
        tuneShuffle()
    }

    /// the queue page's Clear: takes the songs already played out of the queue
    func clearHistory() {
        guard index > 0, index < queue.count else { return }
        queue.removeFirst(index)
        index = 0
        save()
    }

    /// takes one song out of what's up next, by its place there
    func removeUpNext(at offset: Int) {
        let spot = index + 1 + offset
        guard offset >= 0, queue.indices.contains(spot) else { return }
        queue.remove(at: spot)
        save()
    }

    /// moves one up-next song to the very end of the queue
    func moveToEnd(at offset: Int) {
        let spot = index + 1 + offset
        guard offset >= 0, queue.indices.contains(spot) else { return }
        let song = queue.remove(at: spot)
        queue.append(song)
        save()
    }

    /// puts a whole saved queue back and starts it
    func playSaved(_ songs: [Song]) {
        // in the order it was saved, whatever shuffle is set to
        playAll(songs)
    }

    func moveUpNext(from source: IndexSet, to destination: Int) {
        var rest = upNext
        rest.move(fromOffsets: source, toOffset: destination)
        // everything down to where you dropped it is how you want it now
        pinned.formUnion(rest.prefix(max(destination, 1)).map(\.id))
        queue.replaceSubrange((index + 1)..., with: rest)
        save()
    }

    // MARK: - controls

    func toggle() {
        guard player.currentItem != nil else {
            if current != nil { load(index) }
            return
        }
        if player.timeControlStatus == .paused {
            player.play()
        } else {
            crossfade.cancel()
            player.pause()
        }
    }

    func pause() {
        crossfade.cancel()
        player.pause()
    }

    /// the mini player pulled down, like Android: the music stops and the queue goes, so nothing's left playing
    func close() {
        crossfade.cancel()
        clearFadeBoundary()
        loadTask?.cancel()
        stopRadio()
        forgetOrder()
        stallTask?.cancel()
        endWatch?.cancel()
        motionTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        queue = []
        index = 0
        position = 0
        duration = 0
        isLoading = false
        shuffled = false
        showFullPlayer = false
        cover = nil
        movingCover = nil
        movingCoverSquare = nil
        movingCoverBackup = nil
        lockMotion = nil
        lockLoop = nil
        lockWanted = nil
        lockLoopKey = nil
        lockLoopTask?.cancel()
        resumeAt = nil
        updateNowPlaying()
        Social.shared.nowPlaying(nil)
        VideoMode.shared.follow(nil, at: 0, playing: false)
        save()
    }

    /// plays again after a pause (a listen together guest following the host)
    func resume() {
        if player.currentItem != nil { player.play() } else if current != nil { load(index) }
    }

    /// turns the music down under the DJ's voice (true) and back up after (false), smoothly
    func duck(_ down: Bool) {
        volumeTask?.cancel()
        let target: Float = down ? 0.22 : 1
        volumeTask = Task { [weak self] in
            guard let self else { return }
            let start = self.player.volume
            for step in 1...8 {
                try? await Task.sleep(nanoseconds: 40_000_000)
                guard !Task.isCancelled else { return }
                self.player.volume = start + (target - start) * Float(step) / 8
            }
        }
    }

    func next() {
        if let song = current, !isPodcast, position > 1, position < 25 {
            if !Taste.shared.wasPicked(song) { Taste.shared.skipped(song) }
            easeShuffle(song)
        }
        if index + 1 < queue.count {
            load(index + 1)
        } else if repeatMode == .all, !queue.isEmpty {
            startOver()
        } else {
            _ = waitForRadio {}
        }
    }

    func previous() {
        if position > 3 || index == 0 {
            seek(to: 0)
        } else {
            load(index - 1)
        }
    }

    func seek(to seconds: Double) {
        // moved somewhere else in the song: the fade is set up again for the new spot
        crossfade.cancel()
        clearFadeBoundary()
        seeking = true
        position = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.seeking = false
                self?.updateNowPlaying()
            }
        }
    }

    /// off, Shuffle, Smart Shuffle, and round again, like Spotify's button
    func toggleShuffle() {
        Haptics.tap()
        if shuffled, !smartShuffle, !isPodcast, !radioOn, !DJ.shared.isOn {
            setSmart(true)
            Toaster.shared.show("Smart Shuffle", detail: "Songs you might like, mixed into this list", icon: "sparkles")
            return
        }
        shuffled.toggle()
        if shuffled {
            smartShuffle = false
            SmartShuffle.on = false
            plainOrder = queue
            if let song = current {
                // the whole list gets mixed, with the songs above the one you started on too, not only what came after it
                let missed = queue[..<index].filter { !heardHere.contains($0.id) && $0.id != song.id }
                let before = queue[..<index].filter { heardHere.contains($0.id) }
                let next = Array(upNext.prefix { pinned.contains($0.id) })
                let left: [Song] = missed + Array(upNext.dropFirst(next.count))
                let dealt = SmartShuffle.arrange(left, after: next.last ?? song)
                queue = before + [song] + next + dealt
                index = before.count
                tuneShuffle()
            }
        } else {
            shuffleTask?.cancel()
            dropSuggested()
            backInOrder()
        }
        Toaster.shared.show(shuffled ? "Shuffle on" : "Shuffle off", icon: "shuffle")
        save()
    }

    /// Shuffle's two kinds, from the button or Settings
    func setSmart(_ on: Bool) {
        smartShuffle = on
        SmartShuffle.on = on
        guard shuffled else { return }
        if on {
            tuneShuffle()
        } else {
            shuffleTask?.cancel()
            dropSuggested()
        }
        save()
    }

    /// Smart Shuffle's songs still to come leave the list again; one you moved up yourself stays
    private func dropSuggested() {
        guard !suggested.isEmpty, index < queue.count else { return }
        queue.replaceSubrange((index + 1)..., with: upNext.filter { !suggested.contains($0.id) || pinned.contains($0.id) })
    }

    /// another list is another mood: skips and "Not this vibe" start over
    private func newList() {
        noteHeard()
        songListened = 0
        autoPicked = []
        heardHere = []
        VibeMemory.shared.newList()
    }

    /// the song that was on is over or skipped, so autoplay doesn't bring it (or, skipped, more like it) straight back
    private func noteHeard() {
        guard let song = current, !isPodcast else { return }
        VibeMemory.shared.left(song, after: songListened)
    }

    /// an artist autoplay put on that got skipped twice: what it still had lined up by them goes
    private func dropTired(of song: Song) {
        let artist = Taste.key(song.artist)
        guard autoPicked.contains(song.id), !artist.isEmpty, VibeMemory.shared.skips(of: artist) >= 2, index + 1 < queue.count else { return }
        let keep = upNext.filter { !autoPicked.contains($0.id) || pinned.contains($0.id) || Taste.key($0.artist) != artist }
        queue.replaceSubrange((index + 1)..., with: keep)
    }

    // MARK: - why this song

    /// why autoplay put the song playing on, in a few words; nil when you chose it yourself
    var pickedAfter: String? {
        guard let song = current, !isPodcast, autoPicked.contains(song.id), !pinned.contains(song.id) else { return nil }
        return suggested.contains(song.id) ? "Suggested by Smart Shuffle" : radioTrail?.reason
    }

    /// The song playing isn't the mood: it leaves, what was lined up like it goes too, and closer songs take their place
    func notThisVibe() {
        guard let song = current, pickedAfter != nil else { return }
        let taste = Taste.shared
        let list = plainOrder.isEmpty ? queue.filter { !suggested.contains($0.id) } : plainOrder
        let started = Set((radioTrail?.starts ?? list).compactMap { taste.family(of: $0) })
        let family = taste.family(of: song)
        let artist = Taste.key(song.artist)
        VibeMemory.shared.reject(song, family: family, started: started)
        taste.skipped(song)
        clearFadeBoundary()
        crossfade.cancel()
        let rest = upNext.filter { next in
            guard autoPicked.contains(next.id), !pinned.contains(next.id) else { return true }
            let theirs = taste.family(of: next)
            if let family, !started.contains(family), theirs == family { return false }
            // one nobody can place goes when the odd one out couldn't be placed either
            if family == nil, theirs == nil, !started.isEmpty { return false }
            return Taste.key(next.artist) != artist
        }
        queue.replaceSubrange((index + 1)..., with: rest)
        Toaster.shared.show("Got it, finding something closer", detail: nil, icon: "waveform.slash")
        Haptics.tap()
        Task { [weak self] in
            guard let self else { return }
            if self.index + 1 >= self.queue.count {
                // everything lined up was more of the same: wait for the new ones before moving on
                self.radioTask?.cancel()
                self.radioTask = nil
                self.fetchRadio()
                await self.radioTask?.value
            }
            guard self.current?.id == song.id, self.index + 1 < self.queue.count else { return }
            let old = self.index
            self.load(old + 1)
            // it doesn't stay behind in the history either
            if self.queue[safe: old]?.id == song.id {
                self.queue.remove(at: old)
                self.index -= 1
                self.save()
            }
        }
    }

    /// you blocked an artist or a song: what autoplay had lined up of it goes, what you queued yourself stays
    func dropBlocked() {
        guard index + 1 < queue.count, !ListenTogether.shared.isGuest else { return }
        let keep = upNext.filter { !autoPicked.contains($0.id) || pinned.contains($0.id) || !Blocked.shared.hides($0) }
        guard keep.count != upNext.count else { return }
        if keep.first?.id != upNext.first?.id {
            clearFadeBoundary()
            crossfade.cancel()
        }
        queue.replaceSubrange((index + 1)..., with: keep)
        if radioOn, keep.count < 3 { fetchRadio() }
        prefetchNext()
        save()
    }

    private func forgetOrder() {
        shuffleTask?.cancel()
        plainOrder = []
        pinned = []
        suggested = []
    }

    /// shuffle went off: the list goes on from this song the way it was, after anything you queued to play next
    private func backInOrder() {
        // one of Smart Shuffle's songs isn't in the list: go on after the last song that is
        var found: Int?
        for one in queue.prefix(index + 1).reversed() where found == nil {
            found = plainOrder.firstIndex { $0.id == one.id }
        }
        guard let song = current, let spot = found else {
            plainOrder = []
            return
        }
        let place = plainOrder[spot].id == song.id ? spot : spot + 1
        let next = Array(upNext.prefix { pinned.contains($0.id) })
        let waiting = Set(next.map(\.id))
        let after = plainOrder[(spot + 1)...].filter { !waiting.contains($0.id) }
        // songs that joined later (added by hand, or by autoplay) go to the end
        let listed = Set(plainOrder.map(\.id))
        let joined = upNext.filter { !listed.contains($0.id) && !waiting.contains($0.id) }
        let before = plainOrder[..<place].filter { !waiting.contains($0.id) }
        queue = before + [song]
        queue += next + after + joined
        index = before.count
        plainOrder = []
    }

    /// Smart Shuffle: YouTube Music's stations for the song that's on and a few from the list say which songs of the list
    /// go together, so some of those come up early, and bring songs you might like, one after every three of yours.
    /// `deal`: the list gets a new order for it (shuffle just started, or you picked a song yourself); otherwise the order
    /// stays and only more suggestions join it.
    private func tuneShuffle(deal: Bool = true) {
        shuffleTask?.cancel()
        // the DJ lines its own sets up, and its talking belongs to that order
        guard shuffled, smartShuffle, !isPodcast, !radioOn, !DJ.shared.isOn, !ListenTogether.shared.isGuest,
              let song = current, index + 2 < queue.count else { return }
        let list = (plainOrder.isEmpty ? queue : plainOrder).filter { !MyFiles.isFile($0.id) && !suggested.contains($0.id) }
        guard let start = MyFiles.isFile(song.id) || suggested.contains(song.id) ? list.randomElement() : song else { return }
        let others = list.filter { $0.id != start.id }.shuffled()
        shuffleTask = Task { [weak self] in
            // skipping through songs quickly asks for nothing
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            async let first = YouTubeRadio.songs(start.id)
            async let second = YouTubeRadio.songs(others.first?.id)
            async let third = YouTubeRadio.songs(others.dropFirst().first?.id)
            let stations = await [first, second, third]
            guard let self, !Task.isCancelled, stations.contains(where: { !$0.isEmpty }) else { return }
            let had = Set(self.queue.map(\.id)).union(list.map(\.id))
            let picks = await Taste.shared.line(stations.map { $0.filter { !had.contains($0.id) } }, after: start,
                                                starts: [start] + others.prefix(40), queued: self.queuedKeys)
            guard !Task.isCancelled, self.shuffled, self.smartShuffle, !self.radioOn, self.current?.id == song.id,
                  let next = self.upNext.first else { return }
            // the very next one is already loading, and ones you queued by hand stay where you put them
            let keep = max(1, self.upNext.prefix { self.pinned.contains($0.id) }.count)
            var rest = Array(self.upNext.dropFirst(keep))
            if deal {
                rest = SmartShuffle.arrange(rest.filter { !self.suggested.contains($0.id) || self.pinned.contains($0.id) }, after: next,
                                            station: stations[0])
            }
            let known = Set(self.queue.map(\.id))
            let fresh = Array(picks.filter { !known.contains($0.id) }.prefix(12))
            let from = (rest.lastIndex { self.suggested.contains($0.id) } ?? -1) + 1
            let mixed = Array(rest[..<from]) + ShuffleOrder.weave(Array(rest[from...]), with: fresh, every: 3, first: from == 0 ? 1 : 3)
            let added = Set(mixed.map(\.id)).intersection(fresh.map(\.id))
            self.suggested.formUnion(added)
            self.queue.replaceSubrange((self.index + 1 + keep)..., with: mixed)
            self.cameOn(fresh.filter { added.contains($0.id) })
            AppLog.note("smart shuffle: \(added.count) songs mixed in")
            self.save()
            self.prefetchNext()
        }
    }

    /// round again with Repeat on: a shuffled list gets a new order instead of the same one twice
    private func startOver() {
        if shuffled, !isPodcast, !DJ.shared.isOn, queue.count > 2 {
            if plainOrder.isEmpty { plainOrder = queue }
            noteHeard()
            songListened = 0
            // last round's suggestions make room for new ones
            queue = SmartShuffle.arrange(queue.filter { !suggested.contains($0.id) || $0.id == current?.id }, after: current)
            suggested = []
            index = 0
            pinned = []
            heardHere = []
        }
        load(0)
        tuneShuffle()
    }

    /// skipped within seconds while on shuffle: more by the same artist waits a while
    private func easeShuffle(_ song: Song) {
        guard shuffled, smartShuffle, !DJ.shared.isOn, index + 3 < queue.count else { return }
        let next = upNext.prefix { pinned.contains($0.id) }.count
        let rest = Array(upNext.dropFirst(next))
        queue.replaceSubrange((index + 1 + next)..., with: SmartShuffle.ease(rest, skipped: song))
    }

    /// the shuffled list is about to run out: songs that go with it carry on after it, as autoplay
    /// (and a playlist or album played in order, with Settings → Playback → Keep playing on)
    private func keepGoing(after song: Song) {
        guard (shuffled && smartShuffle) || PlaybackPrefs.keepPlaying, !radioOn, repeatMode == .off, !isPodcast, !DJ.shared.isOn,
              !ListenTogether.shared.isGuest, !MyFiles.isFile(song.id), queue.count > 1, queue.count - index <= 2 else { return }
        radioOn = true
        // what comes next goes with the whole list, not just its last song
        radioTrail = RadioTrail(start: song, list: queue.filter { !MyFiles.isFile($0.id) })
    }

    func cycleRepeat() {
        repeatMode = RepeatMode(rawValue: (repeatMode.rawValue + 1) % 3) ?? .off
        Haptics.tap()
        save()
    }

    /// stops the music after this many minutes; nil turns the timer off
    func sleep(after minutes: Int?) {
        sleepTask?.cancel()
        sleepAtEnd = false
        guard let minutes else {
            sleepAt = nil
            return
        }
        sleepAt = Date().addingTimeInterval(Double(minutes) * 60)
        sleepTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.player.pause()
            self?.sleepAt = nil
        }
        Toaster.shared.show("Sleep timer on", detail: "Music stops in \(minutes) min", icon: "moon.zzz.fill")
    }

    /// stops the music when the song (or episode) that's playing now ends
    func sleepAtEndOfSong() {
        sleepTask?.cancel()
        sleepAt = nil
        sleepAtEnd = true
        Toaster.shared.show("Sleep timer on", detail: isPodcast ? "Stops when this episode ends" : "Music stops when this song ends", icon: "moon.zzz.fill")
    }

    // MARK: - loading a song

    private func load(_ i: Int) {
        guard var song = queue[safe: i] else { return }
        clearFadeBoundary()
        currentStream = nil
        if !crossing {
            // skipped by hand: the ending song stops and the volume comes straight back up
            crossfade.cancel()
            if fadingIn {
                fadingIn = false
                volumeTask?.cancel()
                player.volume = 1
            }
        }
        let before = current
        noteHeard()
        index = i
        heardHere.insert(song.id)
        if let before { dropTired(of: before) }
        song = withAlbumCover(song)
        position = 0
        duration = Double(song.duration)
        cutAt = nil
        realLength = nil
        endWatch?.cancel()
        isLoading = true
        triedClients = []
        resumeAt = nil
        // an episode you started picks up where you stopped
        if let saved = Podcasts.shared.progress[song.id], !saved.played, saved.position > 5, saved.left > 30 {
            resumeAt = saved.position
        }
        player.pause()
        player.replaceCurrentItem(with: nil)
        loadCover(for: song)
        loadMovingCover(for: song)
        updateNowPlaying()
        Library.shared.recordPlay(song)
        songListened = 0
        DJ.shared.songStarted(song)
        Social.shared.nowPlaying(song)
        save()
        stallTask?.cancel()
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            await self?.start(song)
        }
        keepGoing(after: song)
        if radioOn, queue.count - i <= 4 {
            fetchRadio()
        }
        // a station still on its way was for the song before this one; Smart Shuffle's songs get topped up before they run out
        shuffleTask?.cancel()
        if shuffled, smartShuffle, upNext.filter({ suggested.contains($0.id) }).count <= 1 { tuneShuffle(deal: false) }
    }

    private func start(_ song: Song) async {
        // your own file from Library → My files: plays from the phone at its own quality
        if MyFiles.isFile(song.id) {
            guard let file = MyFiles.shared.url(for: song.id) else {
                failed(song, because: "That file isn't on this iPhone any more")
                return
            }
            triedClients.insert("file")
            attach(Stream(url: file, userAgent: "", client: "file", quality: MyFiles.shared.format(of: song.id)), for: song)
            prefetchNext()
            return
        }
        // you own this song as a better file: that one plays, not the stream
        if !triedClients.contains("own"), let own = MyFiles.shared.ownCopy(of: song) {
            triedClients.insert("own")
            AppLog.note("play \(song.id) from my files")
            attach(Stream(url: own.url, userAgent: "", client: "own", quality: own.format), for: song)
            prefetchNext()
            return
        }
        // a downloaded song plays from the phone: no internet needed
        if let file = Downloads.shared.localAudio(for: song.id), !triedClients.contains("offline") {
            triedClients.insert("offline")
            AppLog.note("play \(song.id) from the phone")
            attach(Stream(url: file, userAgent: "", client: "offline"), for: song)
            prefetchNext()
            return
        }
        do {
            let stream: Stream
            if let ready = readyLink(song.id), !triedClients.contains(ready.client) {
                stream = ready
            } else if triedClients.isEmpty {
                stream = try await link(for: song)
            } else {
                let net = linkNet
                stream = try await StandIns.stream(for: song, skipping: triedClients)
                streams[song.id] = (stream, Date(), net)
            }
            guard !Task.isCancelled, current?.id == song.id else { return }
            triedClients.insert(stream.client)
            AppLog.note("play \(song.id) via \(stream.client)\(stream.isHLS ? " (hls)" : "")\(stream.standIn.map { " as \($0)" } ?? "")")
            attach(stream, for: song)
            if stream.newStandIn {
                // said once, not every time it plays
                streams[song.id]?.stream.newStandIn = false
                if stream.standIn != nil {
                    Toaster.shared.show("Played another upload", detail: "This one is blocked where you live", icon: "globe")
                } else {
                    Toaster.shared.show("Playing through your proxy", detail: "This song is blocked where you live", icon: "globe")
                }
            }
            prefetchNext()
        } catch {
            guard !Task.isCancelled, current?.id == song.id else { return }
            failed(song, because: error.localizedDescription)
        }
    }

    /// what a link was asked for with: the quality, the network and the proxy. When one of them changes it's asked for again
    private var linkNet: String { "\(YouTube.tier.rawValue)|\(NetworkNow.stamp)|\(AppProxy.stamp)" }

    /// a link from before that still works; YouTube's run out after some hours
    private func readyLink(_ id: String) -> Stream? {
        guard let kept = streams[id], kept.net == linkNet, Date().timeIntervalSince(kept.at) < 3 * 3600 else { return nil }
        return kept.stream
    }

    /// the song's link, asked for once however many are waiting for it
    private func link(for song: Song) async throws -> Stream {
        if let ready = readyLink(song.id) { return ready }
        let net = linkNet
        if let going = fetching[song.id], going.net == net, let stream = try? await going.task.value { return stream }
        // the one that was going failed, or there was none
        if let ready = readyLink(song.id) { return ready }
        try Task.checkCancellation()
        let task = Task { try await StandIns.stream(for: song) }
        fetching[song.id] = (task, net)
        defer { if fetching[song.id]?.task == task { fetching[song.id] = nil } }
        let stream = try await task.value
        streams[song.id] = (stream, Date(), net)
        return stream
    }

    private func attach(_ stream: Stream, for song: Song) {
        realLength = stream.length
        currentStream = stream
        quality = stream.quality ?? "AAC"
        let asset = AppProxy.asset(for: stream)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 30
        // sped-up talk keeps its normal pitch
        item.audioTimePitchAlgorithm = .timeDomain
        // AirPods can turn the stereo into spatial audio, with head tracking (Control Center → Spatialize Stereo)
        item.allowedAudioSpatializationFormats = .monoStereoAndMultichannel
        // 8D audio, when it's on, takes the song's sound round in a circle (only a song that comes as one file)
        EightD.shared.songStarted(item, oneFile: !stream.isHLS)
        player.defaultRate = Float(currentSpeed)
        let songId = song.id
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            let status = observed.status
            let problem = observed.error?.localizedDescription
            Task { @MainActor in
                self?.itemStatusChanged(status, problem: problem, songId: songId)
            }
        }
        player.replaceCurrentItem(with: item)
        stallTask?.cancel()
        let client = stream.client
        stallTask = Task { [weak self, weak item] in
            // a good link answers within a second or two; mobile data and a proxy get longer
            let patience: UInt64 = NetworkNow.onMobileData || AppProxy.isOn || stream.proxied ? 13 : 8
            try? await Task.sleep(nanoseconds: patience * 1_000_000_000)
            guard !Task.isCancelled, let self, let item, self.player.currentItem === item, item.status != .readyToPlay else { return }
            AppLog.note("\(client) link never started for \(songId)")
            self.itemStatusChanged(.failed, problem: "The song took too long to start", songId: songId)
        }
        if startPaused {
            startPaused = false
        } else {
            player.play()
        }
    }

    private func itemStatusChanged(_ status: AVPlayerItem.Status, problem: String?, songId: String) {
        guard let song = current, song.id == songId else { return }
        switch status {
        case .readyToPlay:
            isLoading = false
            failuresInARow = 0
            if let seconds = player.currentItem?.duration.seconds, seconds.isFinite, seconds > 0 {
                duration = trusted(seconds)
                if cutAt != nil {
                    AppLog.note("the phone reads the stream as \(Int(seconds))s but the song is \(Int(duration))s, stopping at the song's end")
                }
            }
            if let resume = resumeAt, resume > 1 {
                resumeAt = nil
                seek(to: resume)
            }
            updateNowPlaying()
        case .failed:
            // the link was refused: ask YouTube again with the next phone client before giving up
            streams[songId] = nil
            if triedClients.subtracting(["offline", "own"]).count < YouTube.Client.playback.count {
                loadTask?.cancel()
                loadTask = Task { [weak self] in
                    await self?.start(song)
                }
            } else {
                failed(song, because: problem ?? "The song wouldn't load")
            }
            AppLog.note("link refused for \(songId): \(problem ?? "no reason")")
        default:
            break
        }
    }

    private func failed(_ song: Song, because reason: String) {
        isLoading = false
        // no internet: on to the next song that's on this iPhone, and when there's none it stays on this one instead of
        // running through the queue
        if NetworkNow.offline {
            if let at = queue.indices.dropFirst(index + 1).first(where: { onPhone(queue[$0]) }) {
                AppLog.note("no internet for \(song.id), on to one that's on the phone")
                load(at)
                return
            }
            AppLog.note("no internet for \(song.id), waiting")
            Toaster.shared.show("No internet", detail: "Press play when you're back online", icon: "wifi.slash")
            return
        }
        failuresInARow += 1
        AppLog.note("gave up on \(song.id) (\(failuresInARow) in a row): \(reason)")
        // several songs in a row means YouTube is turning everything away: stop here instead of skipping through the whole queue
        if failuresInARow >= 3 {
            failuresInARow = 0
            Toaster.shared.show("Songs won't play right now", detail: "YouTube is turning them away. Try again in a minute.", icon: "exclamationmark.triangle.fill")
            return
        }
        Toaster.shared.show("Couldn't play \(song.title)", detail: reason, icon: "exclamationmark.triangle.fill")
        // move on instead of getting stuck on a song that won't play
        guard index + 1 < queue.count else { return }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self, self.current?.id == song.id else { return }
            self.load(self.index + 1)
        }
    }

    private func onPhone(_ song: Song) -> Bool {
        MyFiles.isFile(song.id) || Downloads.shared.localAudio(for: song.id) != nil || MyFiles.shared.ownCopy(of: song) != nil
    }

    /// gets the next songs' links ready, so skipping ahead starts right away (how many is in Settings → Playback)
    private func prefetchNext() {
        let ahead = PlaybackPrefs.songsReady
        guard ahead > 0 else { return }
        for offset in 1...ahead {
            guard let next = queue[safe: index + offset], !MyFiles.isFile(next.id), readyLink(next.id) == nil,
                  Downloads.shared.localAudio(for: next.id) == nil, MyFiles.shared.ownCopy(of: next) == nil else { continue }
            Task { [weak self] in
                if offset > 1 { try? await Task.sleep(nanoseconds: UInt64(offset - 1) * 3_000_000_000) }
                // skipped on meanwhile: whatever is next by now asks for its own
                guard let self, self.readyLink(next.id) == nil,
                      offset == 1 || self.upNext.prefix(ahead).contains(where: { $0.id == next.id }) else { return }
                _ = try? await self.link(for: next)
            }
        }
    }

    /// lines up more songs like the one the radio was started from
    private func fetchRadio() {
        guard radioTask == nil, var trail = radioTrail, !MyFiles.isFile(trail.start.id) else { return }
        let opening = trail.near.isEmpty
        let seeds = opening ? [trail.start.id] : trail.seeds()
        radioTrail = trail
        let start = trail.start
        radioTask = Task { [weak self] in
            if opening {
                // YouTube's own list goes on right away so there's always a next song, minus what's known not to fit...
                let station = await YouTubeRadio.songs(start.id)
                guard let self, !Task.isCancelled else { return }
                let known = Set(self.queue.map(\.id))
                let keys = self.queuedKeys
                let added = station.filter { song in
                    let key = TasteRules.songKey(title: song.title, artist: song.artist)
                    return !known.contains(song.id) && !keys.contains(key) && !Blocked.shared.hides(song) && !Taste.shared.clashes(song, with: start)
                        && !VibeMemory.shared.turnedAway(key: key, artist: Taste.key(song.artist), family: Taste.shared.family(of: song))
                        && !TasteRules.oddCopy(song.title, after: [start.title])
                }
                // the ones that surely fit go first, for when you skip before the rest is checked
                let sure = TasteRules.sureFirst(added) { Taste.shared.surelyFits($0, with: start) }
                self.queue.append(contentsOf: sure)
                self.cameOn(added)
                self.save()
                self.prefetchNext()
                // ...and a moment later it's put in order by what really goes with the song
                let picked = await Taste.shared.line([station], after: start, wide: true, queued: keys)
                guard !Task.isCancelled else { return }
                self.settle(added, as: picked)
                self.radioTrail?.opened(with: picked.isEmpty ? added : picked)
                AppLog.note("autoplay: \(station.count) from the station, \(picked.count) fit")
            } else {
                async let first = YouTubeRadio.songs(seeds.first)
                async let second = YouTubeRadio.songs(seeds.dropFirst().first)
                async let third = YouTubeRadio.songs(seeds.dropFirst(2).first)
                let stations = await [first, second, third]
                guard let self, !Task.isCancelled else { return }
                let had = Set(self.queue.map(\.id))
                let picked = await Taste.shared.line(stations.map { $0.filter { !had.contains($0.id) } }, after: start,
                                                     starts: trail.starts, queued: self.queuedKeys)
                // something else was started meanwhile: these songs belong to the radio before it
                guard !Task.isCancelled else { return }
                let known = Set(self.queue.map(\.id))
                let added = picked.filter { !known.contains($0.id) }
                self.queue.append(contentsOf: added)
                self.cameOn(added)
                self.prefetchNext()
            }
            self?.radioTask = nil
            self?.save()
            self?.radioAnswered()
        }
    }

    /// nothing came, from a dropped connection most likely: asked again a few times, so the music doesn't stop after this song
    private func radioAnswered() {
        radioRetry?.cancel()
        guard radioOn, index + 1 >= queue.count else {
            radioMisses = 0
            return
        }
        guard radioMisses < 3 else { return }
        radioMisses += 1
        let wait = UInt64(radioMisses * 6)
        radioRetry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: wait * 1_000_000_000)
            guard !Task.isCancelled, let self, self.radioOn, self.index + 1 >= self.queue.count else { return }
            self.fetchRadio()
        }
    }

    /// The end of the list with a station on: its next songs are still on their way, so they're waited for instead of
    /// stopping there. False when there's no station to wait for.
    private func waitForRadio(otherwise stop: @escaping @MainActor () -> Void) -> Bool {
        guard radioOn, let trail = radioTrail, !MyFiles.isFile(trail.start.id), !ListenTogether.shared.isGuest, let song = current else { return false }
        guard moreTask == nil else { return true }
        isLoading = true
        fetchRadio()
        moreTask = Task { [weak self] in
            // the first of them is enough, the rest gets sorted while it plays
            for _ in 0..<80 {
                guard let self, !Task.isCancelled, self.radioTask != nil, self.index + 1 >= self.queue.count else { break }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            guard !Task.isCancelled, let self else { return }
            self.moreTask = nil
            guard self.current?.id == song.id else { return }
            if self.index + 1 < self.queue.count {
                self.load(self.index + 1)
            } else {
                self.isLoading = false
                stop()
            }
        }
        return true
    }

    /// every song in the queue under one name, however many uploads of it there are
    private var queuedKeys: Set<String> { Set(queue.map { TasteRules.songKey(title: $0.title, artist: $0.artist) }) }

    private func cameOn(_ songs: [Song]) {
        autoPicked.formUnion(songs.map(\.id))
        Taste.shared.cameOnByThemselves(songs)
    }

    /// swaps the songs autoplay just added for the better picks; what you queued yourself stays, and so does the next song
    /// when the fade into it is set up already
    private func settle(_ added: [Song], as picked: [Song]) {
        let from = index + (fadeBoundary == nil ? 1 : 2)
        guard !picked.isEmpty, from <= queue.count else { return }
        let ours = Set(added.map(\.id)).subtracting(pinned)
        let rest = Array(queue[from...])
        let first = Array(rest.prefix { !ours.contains($0.id) })
        let last = rest.dropFirst(first.count).filter { !ours.contains($0.id) }
        let taken = Set((queue[..<from] + first + last).map(\.id))
        let fresh = picked.filter { !taken.contains($0.id) }
        guard !fresh.isEmpty else { return }
        queue.replaceSubrange(from..., with: first + fresh + last)
        cameOn(fresh)
        prefetchNext()
    }

    /// the radio is over: songs still on their way for it don't land in whatever plays next
    private func stopRadio() {
        radioTask?.cancel()
        radioTask = nil
        radioRetry?.cancel()
        radioMisses = 0
        moreTask?.cancel()
        moreTask = nil
        radioTrail = nil
        radioOn = false
    }

    /// How long the song really is. The phone works the length out from the audio file and with YouTube's files
    /// that guess often runs long: "Let You Down" read as 7:11 for a 3:32 song, and most songs a little over, so they
    /// sat in silence at the end waiting for a finish that never came. YouTube's own count for the stream wins, or
    /// the song's listed length for downloaded songs, and the song ends there.
    private func trusted(_ seconds: Double) -> Double {
        guard let song = current, !isPodcast else { return seconds }
        let listed = Double(song.duration)
        // listed lengths are whole seconds, so being a little over them is only rounding
        var known = listed, slack: Double = 3, tail: Double = 1.5
        // YouTube's count wins, unless it's way past the listing too (a song with its video glued on after it)
        if let real = realLength, !(listed > 30 && real > listed * 1.8) {
            known = real
            slack = 1.5
            tail = 0.5
        }
        guard known > 30, seconds > known + slack else {
            cutAt = nil
            return seconds
        }
        cutAt = known + tail
        return known
    }

    /// within a few seconds of where the song really ends
    private var nearEnd: Bool {
        guard let song = current, !isPodcast else { return false }
        let candidates: [Double?] = [realLength, song.duration > 30 ? Double(song.duration) : nil, duration > 30 ? duration : nil]
        let ends = candidates.compactMap { $0 }
        guard let end = ends.min(), position > 30 else { return false }
        return position >= end - 4
    }

    private func finished() {
        if let song = current, let episode = Podcasts.shared.episode(song.id) {
            Podcasts.shared.setPlayed(episode, true)
        }
        if sleepAtEnd {
            // the sleep timer was waiting for this one to end: stop, and start on the next one next time
            sleepAtEnd = false
            if index + 1 < queue.count {
                startPaused = true
                load(index + 1)
            } else {
                player.pause()
                player.seek(to: .zero)
                position = 0
            }
            return
        }
        if repeatMode == .one {
            player.seek(to: .zero)
            player.play()
            return
        }
        if index + 1 < queue.count {
            load(index + 1)
        } else if repeatMode == .all, !queue.isEmpty {
            startOver()
        } else if !waitForRadio(otherwise: { [weak self] in self?.stopAtEnd() }) {
            stopAtEnd()
        }
    }

    private func stopAtEnd() {
        player.pause()
        player.seek(to: .zero)
        position = 0
    }

    private func loadCover(for song: Song) {
        coverFor = nil
        Task { [weak self] in
            // the sharpest square cover there is: the lock screen shows it full screen
            guard let image = await Covers.lockScreenCover(for: song) else { return }
            guard let self, self.current?.id == song.id else { return }
            self.cover = image
            AppTheme.shared.coverChanged(image)
            self.coverFor = song.id
            self.updateNowPlaying()
            // the live lyrics card takes its colours and little cover from it
            LiveLyrics.shared.cover(image, for: song.id)
        }
    }

    /// a song playing from its music video only has a video still for a cover: its real album cover from Apple Music
    /// or Deezer takes its place, everywhere the song shows (Mochy's Cover & Artist Art pack)
    private func withAlbumCover(_ song: Song) -> Song {
        albumCoverTask?.cancel()
        guard !isPodcast, AlbumCovers.needsOne(song) else { return song }
        // found before: swapped in straight away, before anything shows the still
        if let known = AlbumCovers.known(song.id) { return swapCover(known, of: song) }
        albumCoverTask = Task { [weak self] in
            guard let found = await AlbumCovers.shared.cover(for: song) else { return }
            guard !Task.isCancelled, let self, self.current?.id == song.id else { return }
            let better = self.swapCover(found, of: song)
            // the Lock Screen and the player's colours follow the new cover
            self.loadCover(for: better)
        }
        return song
    }

    private func swapCover(_ link: String, of song: Song) -> Song {
        var better = song
        better.artwork = link
        if queue[safe: index]?.id == song.id { queue[index] = better }
        save()
        return better
    }

    /// finds the album's moving cover on Apple Music; on iOS 26 saves it for the Lock Screen too. A song without one
    /// gets a moving Lock Screen wallpaper all the same: its canvas cut to shape, or one made from its cover (LockLoops).
    private func loadMovingCover(for song: Song) {
        motionTask?.cancel()
        lockLoopTask?.cancel()
        movingCover = nil
        movingCoverSquare = nil
        movingCoverBackup = nil
        lockMotion = nil
        lockLoop = nil
        lockWanted = nil
        lockLoopKey = nil
        let on = UserDefaults.standard.object(forKey: Self.movingCoversKey) as? Bool ?? true
        guard !isPodcast, !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            LockCanvas.shared.note(isPodcast ? "Podcasts keep their still cover" : "Low Power Mode is on")
            return
        }
        LockCanvas.shared.note("Looking for this song's canvas…")
        guard on else {
            // moving covers are off: the Lock Screen keeps the still cover too
            return
        }
        // the one you picked for this song (player menu → Find a canvas) comes before anything Re:Play finds
        if CanvasPicks.shared.keepsStill(song.id) {
            LockCanvas.shared.note("You kept the still cover for this song")
            return
        }
        if let own = CanvasPicks.shared.url(for: song.id) {
            motionTask = Task { [weak self] in
                guard !Task.isCancelled, let self, self.current?.id == song.id else { return }
                self.movingCover = own
                self.wantLockLoop(for: song, canvas: own)
            }
            return
        }
        // Apple Music first unless Settings → Canvas puts another source ahead of it or switches it off
        let appleFirst = CanvasOrder.enabled.first == .apple
        let appleLater = !appleFirst && CanvasOrder.isOn(.apple)
        motionTask = Task { [weak self] in
            let apple = appleFirst ? await AppleMusicArt.shared.motion(title: CanvasMatch.original(song.title), album: song.album, artist: song.artist) : nil
            guard !Task.isCancelled, let self, self.current?.id == song.id else { return }
            guard let found = apple else {
                // no Apple Music moving cover yet: Mochy's other canvas sources
                var other = await CanvasSources.shared.find(for: song)
                var square: URL?
                if other == nil, appleLater,
                   let late = await AppleMusicArt.shared.motion(title: CanvasMatch.original(song.title), album: song.album, artist: song.artist) {
                    other = late.tall ?? late.square
                    square = late.square
                }
                guard !Task.isCancelled, self.current?.id == song.id else { return }
                self.movingCoverSquare = square
                self.movingCover = other
                if other == nil { LockCanvas.shared.note("This song has no canvas, so it keeps its still cover") }
                // the Lock Screen gets it too, cut to its shape; with none it keeps the still cover
                self.wantLockLoop(for: song, canvas: other)
                return
            }
            let stream = found.tall ?? found.square
            // the player starts on Apple's stream straight away, no waiting for the Lock Screen copy
            self.movingCoverSquare = found.square
            self.movingCover = stream
            guard #available(iOS 26.0, *) else { return }
            // the Lock Screen only ever gets LockLoops' clean copy, never Apple's file of joined pieces
            guard let stream else { return }
            self.wantLockLoop(for: song, canvas: stream)
            // the saved copy stands by for the player in case the stream won't play
            let saved = await MovingCoverFiles.shared.file(for: stream)
            guard !Task.isCancelled, self.current?.id == song.id else { return }
            self.movingCoverBackup = saved
        }
    }

    /// another canvas was picked for a song: when it's the one playing, it changes right away
    func canvasChanged(for songId: String) {
        guard let song = current, song.id == songId else { return }
        loadMovingCover(for: song)
        DiscordPresence.shared.canvasChanged(for: song.id)
        updateNowPlaying()
    }

    /// iOS 26: asks LockLoops for the song's canvas cut to the Lock Screen's shape (nil: no canvas, the still cover stays)
    private func wantLockLoop(for song: Song, canvas: URL?) {
        guard LockLoops.isOn, current?.id == song.id else { return }
        lockWanted = (song.id, canvas)
        makeLockLoop()
    }

    /// Shows the song's canvas on the Lock Screen: one made before straight away, else the best that can be made now
    /// (LockLoops), then the next songs' canvases get ready ahead.
    private func makeLockLoop() {
        guard #available(iOS 26.0, *), let wanted = lockWanted, let song = current, song.id == wanted.songId else { return }
        lockLoopTask?.cancel()
        lockLoopTask = Task { [weak self] in
            if let canvas = wanted.canvas {
                var made = await LockLoops.shared.ready(for: song, canvas: canvas)
                if made == nil {
                    // a moment first, so skipping through songs doesn't make one for each
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    guard !Task.isCancelled else { return }
                    LockCanvas.shared.note("Getting this song's canvas ready…")
                    made = await LockLoops.shared.make(for: song, canvas: canvas)
                }
                guard !Task.isCancelled else { return }
                if let made {
                    self?.showLockLoop(made, for: song)
                } else {
                    LockCanvas.shared.note("This song's canvas didn't download, or can only be cut with Re:Play open")
                }
            }
            guard !Task.isCancelled, let next = self?.upNext.prefix(3) else { return }
            await LockLoops.shared.prepare(Array(next))
        }
    }

    private func showLockLoop(_ made: LockLoops.Loop, for song: Song) {
        guard #available(iOS 26.0, *), current?.id == song.id, lockWanted?.songId == song.id else { return }
        // the same one again stays as it is, so the video on the Lock Screen doesn't start over
        if lockLoopKey == made.key, lockMotion?.songId == song.id || lockLoop?.songId == song.id { return }
        lockLoopKey = made.key
        if #available(iOS 27.0, *) {
            lockLoop = (made, song.id)
            updateNowPlaying()
            return
        }
        var entries: [String: Any] = [:]
        Player.addMovingCover(to: &entries, loop: made, cover: cover, id: "\(song.id)-\(made.key)")
        lockMotion = (entries, song.id)
        updateNowPlaying()
    }

    // MARK: - system hooks

    /// Settings → Playback → Play alongside other apps: mixing lets another app's sound keep going under ours,
    /// but iOS then leaves Re:Play off the Lock Screen's music controls
    func applySessionMode() {
        setSessionCategory()
        try? AVAudioSession.sharedInstance().setActive(true)
        if !PlaybackPrefs.playAlongside { updateNowPlaying() }
    }

    /// an import's silence had the session while nothing played: the player's own settings go back on it. Switched off first
    /// when nothing plays, or taking it back would stop another app's music
    func takeSessionBack() {
        if isPlaying {
            applySessionMode()
            return
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false)
        setSessionCategory()
    }

    private func setSessionCategory() {
        let session = AVAudioSession.sharedInstance()
        if PlaybackPrefs.playAlongside {
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        } else {
            try? session.setCategory(.playback, mode: .default, policy: .longFormAudio)
        }
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        setSessionCategory()
        try? session.setActive(true)
        // Settings → Playback → Pause when muted: volume all the way down pauses, turning it back up plays again
        volumeObservation = session.observe(\.outputVolume, options: [.new]) { [weak self] observed, _ in
            let level = observed.outputVolume
            Task { @MainActor in self?.volumeChanged(level) }
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let info = note.userInfo
            let rawType = info?[AVAudioSessionInterruptionTypeKey] as? UInt
            let rawOptions = info?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                guard let rawType, AVAudioSession.InterruptionType(rawValue: rawType) == .ended else { return }
                // the call cut off an import's silence, not a song: nothing to start again
                guard !ImportStayUp.shared.silent else { return }
                if let rawOptions, AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume) {
                    self?.player.play()
                }
            }
        })
        // headphones unplugged: pause like every music app does
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            MainActor.assumeIsolated {
                guard let raw, let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
                if reason == .oldDeviceUnavailable {
                    self?.player.pause()
                } else if reason == .newDeviceAvailable {
                    self?.bluetoothConnected()
                }
            }
        })
    }

    /// Settings → Playback → Resume on Bluetooth: earbuds or a car connecting picks the music back up
    private func bluetoothConnected() {
        guard PlaybackPrefs.resumeOnBluetooth, !isPlaying, current != nil else { return }
        let wireless: Set<AVAudioSession.Port> = [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .carAudio]
        guard AVAudioSession.sharedInstance().currentRoute.outputs.contains(where: { wireless.contains($0.portType) }) else { return }
        resume()
    }

    private func volumeChanged(_ level: Float) {
        guard PlaybackPrefs.pauseWhenMuted else { pausedForMute = false; return }
        if level <= 0.001 {
            if isPlaying {
                pausedForMute = true
                player.pause()
            }
        } else if pausedForMute {
            pausedForMute = false
            if !isPlaying { resume() }
        }
    }

    private func observePlayer() {
        player.automaticallyWaitsToMinimizeStalling = true
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
            let seconds = time.seconds
            MainActor.assumeIsolated {
                self?.tick(seconds)
            }
        }
        itemObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
            let status = observed.timeControlStatus
            Task { @MainActor in
                self?.playbackChanged(status)
            }
        }
        // the link broke halfway (expired or refused): get a fresh one and carry on from the same spot
        observers.append(NotificationCenter.default.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            let broken = note.object as AnyObject?
            MainActor.assumeIsolated {
                guard let self, let broken, broken === self.player.currentItem, let song = self.current else { return }
                self.resumeAt = self.position
                self.streams[song.id] = nil
                self.isLoading = true
                self.loadTask?.cancel()
                self.loadTask = Task { [weak self] in
                    await self?.start(song)
                }
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            let ended = note.object as AnyObject?
            MainActor.assumeIsolated {
                guard let self, let ended, ended === self.player.currentItem else { return }
                self.finished()
            }
        })
        // back in the app: the Lock Screen wallpaper the locked phone couldn't make gets made now
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.makeLockLoop()
            }
        })
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite else { return }
        if !seeking { position = seconds }
        // the Video switch's picture keeps in step with the song
        VideoMode.shared.follow(current, at: position, playing: player.timeControlStatus == .playing)
        if let total = player.currentItem?.duration.seconds, total.isFinite, total > 0 {
            let length = trusted(total)
            if abs(length - duration) > 0.5 {
                duration = length
                updateNowPlaying()
            }
        }
        // the stream runs on past the song: end it where the song ends
        if let cutAt, position >= cutAt, !seeking, player.timeControlStatus != .paused {
            self.cutAt = nil
            finished()
            return
        }
        if player.timeControlStatus == .playing {
            prepareCrossfade()
            // moves the live lyrics card on to the next line when it's time
            if let song = current {
                LiveLyrics.shared.update(song: song, position: position, duration: duration, isPlaying: isPlaying)
            }
            songListened += 0.5
            if songListened == 30, let song = current, !isPodcast {
                Library.shared.countPlay(song)
            }
            // where you are in an episode, every 5 seconds
            if let song = current, isPodcast, Int(songListened * 2) % 10 == 0 {
                Podcasts.shared.savePosition(song.id, position: position, duration: duration)
            }
            listened += 0.5
            if listened >= 30 {
                Library.shared.addListening(seconds: listened)
                listened = 0
            }
        }
    }

    // MARK: - crossfade

    /// where the song really ends: the cut-off point, else its trusted length
    private var songEnd: Double? {
        let end = cutAt ?? duration
        return end > 30 ? end : nil
    }

    /// a few seconds before the fade: the ending song waits on the second player, and the fade is booked for the
    /// exact moment it should start
    private func prepareCrossfade() {
        let fade = Crossfade.seconds
        guard fade > 0, !isPodcast, repeatMode != .one, !sleepAtEnd, !seeking, fadeBoundary == nil,
              let song = current, let stream = currentStream, let end = songEnd,
              index + 1 < queue.count || (repeatMode == .all && queue.count > 1) else { return }
        var start = end - fade
        if Crossfade.beatMatch, SongBeatFinder.works {
            // downloaded songs: the phone listens to this one and the next early on, so it's done well before the fade
            if beatsAskedFor != song.id, position > 3 {
                beatsAskedFor = song.id
                let two = [song] + Array(upNext.prefix(1))
                Task { for one in two { await SongBeatFinder.shared.find(one) } }
            }
            // the fade starts right on a bar, or where a new part of the song begins
            if let spot = SongBeatFinder.shared.beats(song)?.spot(near: start, earliest: max(start - 3, 1), latest: start + min(fade / 3, 2)) {
                start = spot
            }
        }
        if (Crossfade.beatMatch || Crossfade.beatPick), position >= start - 45, tempoAskedFor != song.id {
            tempoAskedFor = song.id
            let ahead = [song] + Array(upNext.prefix(Crossfade.beatPick ? 5 : 1))
            Task { for one in ahead { await Tempo.shared.lookUp(one) } }
        }
        guard position >= start - 10, position < start - 0.5 else { return }
        if Crossfade.beatPick, mayReorder { pickSameBeat(after: song) }
        crossfade.arm(songId: song.id, stream: stream, at: start)
        fadeLength = min(end - start, fade + 3)
        let id = song.id
        fadeBoundary = player.addBoundaryTimeObserver(forTimes: [NSValue(time: CMTime(seconds: start, preferredTimescale: 600))],
                                                      queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                self?.crossfadeNow(from: id)
            }
        }
    }

    /// out of the next five songs, the one closest to this song's tempo moves up to play next
    /// only on shuffle or radio, so albums and playlists keep their order
    private var mayReorder: Bool { shuffled || radioOn }

    private func pickSameBeat(after song: Song) {
        guard let now = Tempo.shared.bpm(song), index + 1 < queue.count else { return }
        func gap(_ other: Song) -> Double {
            guard let bpm = Tempo.shared.bpm(other) else { return .infinity }
            return min(abs(bpm - now), abs(bpm / 2 - now), abs(bpm * 2 - now))
        }
        let window = (index + 1)..<min(index + 6, queue.count)
        guard let best = window.min(by: { gap(queue[$0]) < gap(queue[$1]) }), best != index + 1,
              gap(queue[best]) + 6 < gap(queue[index + 1]) else { return }
        let picked = queue.remove(at: best)
        queue.insert(picked, at: index + 1)
        save()
        AppLog.note("beat pick moved a song up")
    }

    private func clearFadeBoundary() {
        if let fadeBoundary { player.removeTimeObserver(fadeBoundary) }
        fadeBoundary = nil
    }

    /// the fade starts: the ending song carries on fading out on its own player, the next one loads and fades in
    private func crossfadeNow(from id: String) {
        clearFadeBoundary()
        let fade = Crossfade.seconds > 0 ? fadeLength ?? Crossfade.seconds : 0
        let style = Crossfade.style
        let nextSong = index + 1 < queue.count ? queue[index + 1] : queue.first
        let bend = Crossfade.beatMatch ? Crossfade.bend(from: current.flatMap { Tempo.shared.bpm($0) },
                                                        to: nextSong.flatMap { Tempo.shared.bpm($0) }) : nil
        guard current?.id == id, isPlaying, !seeking, fade > 0, crossfade.start(over: fade, style: style, bend: bend) else {
            crossfade.cancel()
            return
        }
        AppLog.note("crossfade \(Int(fade))s")
        player.volume = 0
        crossing = true
        if index + 1 < queue.count { load(index + 1) } else { startOver() }
        crossing = false
        fadingIn = true
        volumeTask?.cancel()
        volumeTask = Task { [weak self] in
            let steps = max(Int(fade * 20), 1)
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard !Task.isCancelled, let self else { return }
                let t = Double(step) / Double(steps)
                self.player.volume = Float(style.into(t))
            }
            self?.fadingIn = false
        }
    }

    private func playbackChanged(_ status: AVPlayer.TimeControlStatus) {
        let playing = status != .paused
        if playing != isPlaying {
            isPlaying = playing
            Social.shared.nowPlaying(playing ? current : nil)
        }
        if status == .playing { isLoading = false }
        updateNowPlaying()
        VideoMode.shared.follow(current, at: position, playing: status == .playing)
        // right at the end the stream can run dry before the player thinks the song is over, leaving it waiting
        // in silence: give it a moment, then move on
        endWatch?.cancel()
        if status == .waitingToPlayAtSpecifiedRate, nearEnd, !seeking {
            let songId = current?.id
            endWatch = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                guard !Task.isCancelled, let self, self.current?.id == songId,
                      self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate, self.nearEnd else { return }
                AppLog.note("the stream ran dry at the end of the song, moving on")
                self.finished()
            }
        }
    }

    /// play and pause from the Lock Screen, headphones and the car
    func remotePlay() { resume() }
    func remotePause() { player.pause() }

    private func configureRemote() {
        // iOS 27 gets its buttons from LockSession, and the two must not be mixed
        if #available(iOS 27.0, *) { return }
        let center = MPRemoteCommandCenter.shared()
        onRemote(center.playCommand) { $0.resume() }
        onRemote(center.pauseCommand) { $0.player.pause() }
        onRemote(center.togglePlayPauseCommand) { $0.toggle() }
        onRemote(center.nextTrackCommand) { $0.next() }
        onRemote(center.previousTrackCommand) { $0.previous() }
        // podcasts get 15 back / 30 forward on the Lock Screen, like Apple Podcasts
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.preferredIntervals = [30]
        onRemote(center.skipBackwardCommand) { $0.skip(by: -15) }
        onRemote(center.skipForwardCommand) { $0.skip(by: 30) }
        center.skipBackwardCommand.isEnabled = false
        center.skipForwardCommand.isEnabled = false
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let time = event.positionTime
            MainActor.assumeIsolated {
                self?.seek(to: time)
            }
            return .success
        }
    }

    private func onRemote(_ command: MPRemoteCommand, _ action: @escaping @MainActor (Player) -> Void) {
        command.addTarget { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
            return .success
        }
    }

    /// tells the Lock Screen, the live lyrics card and a listen together room what's playing
    private func updateNowPlaying() {
        if #available(iOS 27.0, *) {
            updateLockSession()
        } else {
            // a song change calls this many times in a row, and iOS ignores an app (covers included) that sends too
            // much at once: only the last of a burst goes out
            infoTask?.cancel()
            infoTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled else { return }
                self?.updateInfoCenter()
            }
        }
        guard let song = current else {
            LiveLyrics.shared.update(song: nil, position: 0, duration: 0, isPlaying: false)
            DiscordPresence.shared.nudge()
            return
        }
        LiveLyrics.shared.update(song: song, position: position, duration: duration, isPlaying: isPlaying)
        DiscordPresence.shared.nudge()
        // a listen together host tells the room
        ListenTogether.shared.playerChanged()
    }

    @available(iOS 27.0, *)
    private func updateLockSession() {
        #if canImport(NowPlaying)
        guard let song = current else { return LockSession.shared.show(nil) }
        let state: LockCard.Moment.State
        switch player.timeControlStatus {
        case .playing: state = .playing
        case .waitingToPlayAtSpecifiedRate: state = .loading
        default: state = isLoading ? .loading : .paused
        }
        LockSession.shared.move(LockCard.Moment(state: state, speed: currentSpeed, seconds: position))
        LockSession.shared.show(LockCard.Item(
            songId: song.id, title: song.title, artist: song.artist, album: song.album ?? "", seconds: duration, podcast: isPodcast,
            cover: coverFor == song.id ? cover : nil, loop: lockLoop?.songId == song.id ? lockLoop?.loop : nil))
        #endif
    }

    /// iOS 26 and older
    private func updateInfoCenter() {
        guard let song = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: player.timeControlStatus == .playing ? currentSpeed : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: currentSpeed,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let album = song.album { info[MPMediaItemPropertyAlbumTitle] = album }
        if let cover, coverFor == song.id { info[MPMediaItemPropertyArtwork] = Player.artwork(cover) }
        if let motion = lockMotion, motion.songId == song.id {
            info.merge(motion.entries) { _, moving in moving }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        // the Lock Screen shows skip-back/forward for podcasts and previous/next for music
        let center = MPRemoteCommandCenter.shared()
        let podcast = isPodcast
        if center.skipForwardCommand.isEnabled != podcast {
            center.skipForwardCommand.isEnabled = podcast
            center.skipBackwardCommand.isEnabled = podcast
            center.nextTrackCommand.isEnabled = !podcast
            center.previousTrackCommand.isEnabled = !podcast
        }
    }

    // built outside the main actor: the system asks for the picture from its own thread
    nonisolated private static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    /// iOS 26's moving Lock Screen cover: the system asks for a still and the video file when it shows it. It throws a
    /// moving cover away when the still isn't the same shape as its spot (1:1 or 3:4), so each video brings the still of
    /// its own first frame, ready before iOS asks for it
    @available(iOS 26.0, *)
    nonisolated private static func addMovingCover(to info: inout [String: Any], loop: LockLoops.Loop, cover: UIImage?, id: String) {
        let supported = MPNowPlayingInfoCenter.supportedAnimatedArtworkKeys
        var shown = 0
        func add(_ key: String, _ video: URL?, _ still: URL?, wide: CGFloat, high: CGFloat, name: String) {
            guard let video, supported.contains(key) else { return }
            let picture = (still.flatMap { UIImage(contentsOfFile: $0.path) } ?? cover).map { LockCanvas.crop($0, wide: wide, high: high) }
            info[key] = MPMediaItemAnimatedArtwork(
                artworkID: "\(id)-\(name)",
                previewImageRequestHandler: { _ in picture },
                videoAssetFileURLRequestHandler: { _ in
                    let there = FileManager.default.fileExists(atPath: video.path)
                    Task { @MainActor in LockCanvas.shared.asked(there: there) }
                    return there ? video : nil
                }
            )
            shown += 1
        }
        add(MPNowPlayingInfoProperty1x1AnimatedArtwork, loop.square, loop.squareStill, wide: 1, high: 1, name: "square")
        add(MPNowPlayingInfoProperty3x4AnimatedArtwork, loop.tall, loop.tallStill, wide: 3, high: 4, name: "tall")
        let handed = shown
        let exact = loop.exact
        Task { @MainActor in
            LockCanvas.shared.handedOver(shapes: handed, supported: supported.count, exact: exact)
        }
    }

    // MARK: - remembering the queue between launches

    private struct Saved: Codable {
        var queue: [Song]
        var index: Int
        var repeatMode: RepeatMode
        /// left out by older builds
        var shuffled: Bool?
        /// what autoplay was going by, and which songs came from it
        var radioFrom: Song?
        var autoPicked: [String]?
        /// which songs Smart Shuffle added
        var suggested: [String]?
    }

    private func save() {
        // Settings → Playback → Remember what was playing, off: nothing is kept for next time
        guard PlaybackPrefs.rememberQueue else {
            UserDefaults.standard.removeObject(forKey: "rp.queue")
            return
        }
        // the part around the song that's on: a long list used to come back at the wrong song
        let from = max(0, min(index, queue.count) - 30)
        let saved = Saved(queue: Array(queue.dropFirst(from).prefix(500)), index: index - from, repeatMode: repeatMode, shuffled: shuffled,
                          radioFrom: radioOn ? radioTrail?.start : nil, autoPicked: radioOn ? Array(autoPicked) : nil,
                          suggested: shuffled && !suggested.isEmpty ? Array(suggested) : nil)
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: "rp.queue")
        }
    }

    private func restore() {
        guard PlaybackPrefs.rememberQueue,
              let data = UserDefaults.standard.data(forKey: "rp.queue"),
              let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.queue.indices.contains(saved.index) else { return }
        queue = saved.queue
        index = saved.index
        repeatMode = saved.repeatMode
        if PlaybackPrefs.keepShuffle { shuffled = saved.shuffled ?? false }
        if shuffled {
            suggested = Set(saved.suggested ?? [])
            autoPicked = suggested
        }
        if saved.shuffled == true { heardHere = Set(saved.queue.prefix(saved.index + 1).map(\.id)) }
        duration = Double(saved.queue[saved.index].duration)
        // autoplay carries on where it was when the app was last closed
        if let from = saved.radioFrom {
            autoPicked = Set(saved.autoPicked ?? [])
            radioOn = true
            radioTrail = RadioTrail(start: from, near: saved.queue.filter { autoPicked.contains($0.id) })
        }
        if let song = current { loadCover(for: song) }
    }
}

/// the switches on Settings → Playback, like Android's Playback page
enum PlaybackPrefs {
    static let playAlongsideKey = "rp.playAlongside"
    static let resumeOnBluetoothKey = "rp.resumeBluetooth"
    static let pauseWhenMutedKey = "rp.pauseWhenMuted"
    static let rememberQueueKey = "rp.saveState"
    static let keepShuffleKey = "rp.keepShuffle"
    static let keepPlayingKey = "rp.keepPlaying"
    static let songsReadyKey = "rp.songsReady"

    private static func flag(_ key: String, _ fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
    }

    static var playAlongside: Bool { flag(playAlongsideKey, false) }
    static var resumeOnBluetooth: Bool { flag(resumeOnBluetoothKey, false) }
    static var pauseWhenMuted: Bool { flag(pauseWhenMutedKey, false) }
    static var rememberQueue: Bool { flag(rememberQueueKey, true) }
    static var keepShuffle: Bool { flag(keepShuffleKey, true) }
    /// how many songs after this one get ready ahead of time
    static var songsReady: Int { min(max(UserDefaults.standard.object(forKey: songsReadyKey) as? Int ?? 2, 0), 5) }
    static var keepPlaying: Bool { flag(keepPlayingKey, true) }
}
