import AVFoundation
import Foundation
import Observation

/// The DJ: a set built from your own listening, cut into short runs (what you have on repeat, fresh finds,
/// what friends are playing, throwbacks, deep likes, all-timers) with a voice between them saying what's
/// coming, like a radio host. The voice is the iPhone's own (the Enhanced and Premium ones sound the best),
/// so nothing leaves the phone, and the music dips under it. Same idea as the DJ in the Android app.
@MainActor
@Observable
final class DJ {
    static let shared = DJ()
    static let talkKey = "rp.djTalk"
    static let voiceKey = "rp.djVoice"

    enum Run: String {
        case rotation = "On repeat"
        case fresh = "Fresh finds"
        case friends = "From your friends"
        case throwbacks = "Throwbacks"
        case likes = "Deep in your likes"
        case allTime = "All-timers"
        /// a playlist made from words you typed ("sad drive at 2am")
        case vibe = "Your vibe"
    }

    /// how much the DJ talks
    enum Talk: String, CaseIterable, Identifiable {
        case every, sometimes, captions

        var id: String { rawValue }

        var label: String {
            switch self {
            case .every: return "Every new run"
            case .sometimes: return "Now and then"
            case .captions: return "Captions only"
            }
        }
    }

    struct Segment: Identifiable, Equatable {
        let id = UUID()
        let run: Run
        let songs: [Song]
        /// what the DJ says when the run starts; Apple Intelligence may rewrite it while the set plays
        var line: String
        /// a vibe's own name, shown instead of the run's
        var title: String? = nil

        var name: String { title ?? run.rawValue }

        static func == (a: Segment, b: Segment) -> Bool { a.id == b.id }
    }

    /// what the DJ is saying, and how far into it the voice is (in characters), for the captions
    struct Caption: Equatable {
        var text: String
        var spokenTo: Int
        var done = false
    }

    private(set) var segments: [Segment] = []
    private(set) var current: Segment?
    private(set) var caption: Caption?
    private(set) var starting = false

    var isOn: Bool { !segments.isEmpty }

    @ObservationIgnored private let synth = AVSpeechSynthesizer()
    @ObservationIgnored private let listener = SpeechListener()
    @ObservationIgnored private var speaking: ObjectIdentifier?
    @ObservationIgnored private var captionTask: Task<Void, Never>?

    /// songs per run, and the fewest a run needs to be played at all
    private let runSize = 5
    private let runMinimum = 2

    private init() {
        synth.delegate = listener
        listener.onRange = { [weak self] id, end in
            guard let self, id == self.speaking, let caption = self.caption else { return }
            self.caption = Caption(text: caption.text, spokenTo: end)
        }
        listener.onEnd = { [weak self] id in
            guard let self, id == self.speaking else { return }
            self.finished()
        }
    }

    static var talk: Talk {
        Talk(rawValue: UserDefaults.standard.string(forKey: talkKey) ?? "") ?? .every
    }

    // MARK: - running a set

    /// builds a set and starts it; nil when it's playing, otherwise why it couldn't
    @discardableResult
    func start() async -> String? {
        guard !starting else { return nil }
        // a guest's player follows the room's host; a DJ set would fight it
        if ListenTogether.shared.isGuest { return "Leave the listening room first, the host is picking the songs" }
        starting = true
        defer { starting = false }
        let runs = await pickRuns()
        guard runs.reduce(0, { $0 + $1.songs.count }) >= 6, let first = runs.first else {
            return "Play a few more songs first so your DJ gets your taste"
        }
        // with Apple Intelligence the DJ writes its own hello (a few seconds at most, else the usual one)
        var hello = "\(opening()) \(first.line)"
        if OnDeviceAI.djWrites, let lead = first.songs.first,
           let written = await OnDeviceAI.djLine(brief(for: first.run, lead: lead, friends: friendNames(in: first), opening: true),
                                                 mustMention: Lyrics.clean(lead.title, artist: lead.artist), by: Lyrics.cleanArtist(lead.artist)) {
            hello = written
        }
        segments = runs
        current = first
        Player.shared.playAll(runs.flatMap(\.songs))
        Haptics.success()
        speak(hello)
        rewriteLines()
        return nil
    }

    /// plays a vibe playlist with the DJ introducing it
    func startVibe(_ vibe: OnDeviceAI.Vibe) {
        guard !vibe.songs.isEmpty else { return }
        if ListenTogether.shared.isGuest {
            Toaster.shared.show("Leave the listening room first", detail: "The host is picking the songs", icon: "person.2.fill")
            return
        }
        let segment = Segment(run: .vibe, songs: vibe.songs, line: vibe.intro, title: vibe.name)
        segments = [segment]
        current = segment
        Player.shared.playAll(vibe.songs)
        Haptics.success()
        speak(vibe.intro)
    }

    /// Apple Intelligence rewrites the other runs' intros while the first run plays
    private func rewriteLines() {
        guard OnDeviceAI.djWrites, segments.count > 1 else { return }
        let rest = Array(segments.dropFirst())
        Task { [weak self] in
            for segment in rest {
                guard let self, let lead = segment.songs.first else { continue }
                let brief = self.brief(for: segment.run, lead: lead, friends: self.friendNames(in: segment), opening: false)
                guard let written = await OnDeviceAI.djLine(brief, mustMention: Lyrics.clean(lead.title, artist: lead.artist),
                                                            by: Lyrics.cleanArtist(lead.artist), within: 12),
                      let i = self.segments.firstIndex(where: { $0.id == segment.id }) else { continue }
                self.segments[i].line = written
            }
        }
    }

    /// what the run is, for Apple Intelligence to write a line from
    private func brief(for run: Run, lead: Song, friends: [String], opening: Bool) -> String {
        let title = Lyrics.clean(lead.title, artist: lead.artist)
        let artist = Lyrics.cleanArtist(lead.artist)
        let about: String
        switch run {
        case .rotation: about = "songs the listener has had on repeat lately"
        case .fresh: about = "new songs the listener hasn't heard yet, picked from what they've been playing"
        case .friends: about = "what the listener's friends are playing right now" + (friends.isEmpty ? "" : " (\(friends.prefix(3).joined(separator: ", ")))")
        case .throwbacks: about = "songs the listener used to play a lot but hasn't for a while"
        case .likes: about = "liked songs the listener hasn't played in a while"
        case .allTime: about = "the listener's most played songs ever"
        case .vibe: about = "a playlist for a mood the listener asked for"
        }
        let hour = Calendar.current.component(.hour, from: Date())
        let time = hour < 5 ? "late at night" : hour < 12 ? "morning" : hour < 17 ? "afternoon" : hour < 22 ? "evening" : "late at night"
        var lines = ["Introduce the next part of the set: \(about).", "The first song is \(title) by \(artist).", "It's \(time)."]
        if opening {
            let name = Social.shared.me.flatMap { $0.name.split(separator: " ").first.map(String.init) } ?? ""
            lines.insert("This is the start of the set, so say hello first" + (name.isEmpty ? "." : " to \(name)."), at: 0)
        }
        return lines.joined(separator: " ")
    }

    /// the friends a friends run names
    private func friendNames(in segment: Segment) -> [String] {
        guard segment.run == .friends else { return [] }
        let ids = Set(segment.songs.map(\.id))
        return Social.shared.listeningNow.compactMap { friend -> String? in
            guard let song = friend.listening, ids.contains(song.id) else { return nil }
            return friend.profile.name.split(separator: " ").first.map(String.init) ?? friend.profile.name
        }
    }

    /// jumps to the start of the next run, the DJ introducing it
    func switchItUp() {
        guard isOn else { return }
        let index = current.flatMap { segments.firstIndex(of: $0) } ?? -1
        let next = segments[safe: index + 1] ?? segments[0]
        guard let song = next.songs.first else { return }
        Haptics.tap()
        Player.shared.jump(to: song)
    }

    /// ends the set's voice and captions; the songs already queued keep playing
    func stop() {
        segments = []
        current = nil
        hideCaption()
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        speaking = nil
        Player.shared.duck(false)
        LiveLyrics.shared.djSays(nil)
    }

    /// the player started a song: a run's first song gets its intro, a song from outside the set ends the DJ
    func songStarted(_ song: Song) {
        guard isOn else { return }
        guard let segment = segments.first(where: { $0.songs.contains { $0.id == song.id } }) else {
            stop()
            return
        }
        let changed = segment != current
        current = segment
        // "now and then" skips every other intro; the run's name still changes on the card
        let index = segments.firstIndex(of: segment) ?? 0
        let quiet = Self.talk == .sometimes && index % 2 == 1
        if changed, segment.songs.first?.id == song.id, !quiet {
            speak(segment.line)
        }
    }

    // MARK: - what it plays

    private func pickRuns() async -> [Segment] {
        let library = Library.shared
        let now = Date()
        var used = Set<String>()
        // the first n songs not already in another run
        func take(_ songs: [Song], _ n: Int) -> [Song] {
            var out: [Song] = []
            for song in songs where out.count < n && !used.contains(song.id) && !Blocked.shared.hides(song) {
                used.insert(song.id)
                out.append(song)
            }
            return out
        }

        let stats = Array(library.plays.values)
        let hot = stats.filter { $0.heat(at: now) >= 1 }
            .sorted { $0.heat(at: now) > $1.heat(at: now) }
            .map(\.song)
        // a new install has no counts yet: what you played lately stands in
        let rotationPool = hot.count >= 4 ? Array(hot.prefix(12)) : Array(library.recent.prefix(12))
        let rotation = take(rotationPool.shuffled(), runSize)

        // what friends are playing right now, the DJ names them
        let friendsNow = Social.shared.listeningNow.compactMap { friend -> (name: String, song: Song)? in
            guard let song = friend.listening else { return nil }
            let first = friend.profile.name.split(separator: " ").first.map(String.init) ?? friend.profile.name
            return (first, song)
        }
        let friendSongs = take(friendsNow.map { $0.song }, runSize)
        let friendNames = friendsNow.filter { pair in friendSongs.contains { $0.id == pair.song.id } }.map { $0.name }

        // songs like the ones on repeat that you've never played
        var known = Set(library.plays.keys)
        known.formUnion(library.liked.map(\.id))
        known.formUnion(library.recent.map(\.id))
        var finds: [Song] = []
        for seed in rotation.prefix(2) {
            let more = (try? await YouTube.shared.radio(after: seed.id)) ?? []
            finds.append(contentsOf: more.filter { !known.contains($0.id) })
        }
        let fresh = take(finds.shuffled(), runSize)

        let throwbacks = take(
            stats.filter { $0.count >= 2 && now.timeIntervalSince($0.last) > 21 * 86_400 }.map(\.song).shuffled(),
            runSize
        )
        let likes = take(
            Array(library.liked.sorted { (library.plays[$0.id]?.count ?? 0) < (library.plays[$1.id]?.count ?? 0) }.prefix(60)).shuffled(),
            runSize
        )
        let allTime = take(
            Array(stats.filter { $0.count >= 3 }.sorted { $0.count > $1.count }.prefix(40)).map(\.song).shuffled(),
            runSize
        )

        let picked: [(Run, [Song])] = [
            (.rotation, rotation),
            (.fresh, fresh),
            (.friends, friendSongs),
            (.throwbacks, throwbacks),
            (.likes, likes),
            (.allTime, allTime),
        ]
        return picked
            .filter { $0.1.count >= ($0.0 == .friends ? 1 : runMinimum) }
            .map { Segment(run: $0.0, songs: $0.1, line: line(for: $0.0, songs: $0.1, friends: friendNames)) }
    }

    // MARK: - what it says

    private func opening() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        let greet: String
        switch hour {
        case 5...11: greet = "Good morning"
        case 12...16: greet = "Good afternoon"
        case 17...21: greet = "Good evening"
        default: greet = "Up late, huh"
        }
        let first = Social.shared.me.flatMap { $0.name.split(separator: " ").first.map(String.init) } ?? ""
        let who = first.isEmpty ? "" : ", \(first)"
        return [
            "\(greet)\(who). It's your Replay DJ.",
            "Hey\(who), your Replay DJ here. \(greet).",
            "\(greet)\(who). Replay DJ on the decks.",
        ].randomElement() ?? greet
    }

    private func line(for run: Run, songs: [Song], friends: [String]) -> String {
        let title = songs.first.map { Lyrics.clean($0.title, artist: $0.artist) } ?? ""
        let artist = songs.first.map { Lyrics.cleanArtist($0.artist) } ?? ""
        let opener = !title.isEmpty && !artist.isEmpty ? "\(title) by \(artist)" : title
        let who: String
        switch friends.count {
        case 0: who = "your friends"
        case 1: who = friends[0]
        case 2: who = "\(friends[0]) and \(friends[1])"
        default: who = "\(friends[0]), \(friends[1]) and the others"
        }
        let firstFriend = friends.first ?? "a friend"
        let options: [String]
        switch run {
        case .friends:
            options = [
                "Let's see what \(who) \(friends.count == 1 ? "is" : "are") playing right now. \(firstFriend)'s on \(opener).",
                "Checking in on \(who). Here's what \(firstFriend) has on right now, \(opener).",
            ]
        case .rotation:
            options = [
                "Starting with what you've had on repeat lately. Here's \(opener).",
                "You've been looping these all week, so let's start there. \(opener).",
            ]
        case .throwbacks:
            options = [
                "Let's take it back. These were on your rotation a while ago. Starting with \(opener).",
                "Throwback time. It's been a minute since you played \(opener).",
            ]
        case .fresh:
            options = [
                "Now something new. Picked these off what you've been playing. First up, \(opener).",
                "Fresh finds, songs you haven't heard yet but probably should. Here's \(opener).",
            ]
        case .likes:
            options = [
                "Digging into your likes now, some you haven't heard in a while. \(opener).",
                "From your liked songs, the ones that don't get played enough. Starting with \(opener).",
            ]
        case .allTime:
            options = [
                "And these are your all-timers. You know every word. \(opener).",
                "Closing on your all-time favourites. Here's \(opener).",
            ]
        case .vibe:
            options = ["Here's a mix for your mood, starting with \(opener)."]
        }
        return options.randomElement() ?? opener
    }

    // MARK: - the voice

    /// the iPhone's English voices, the best sounding first
    static func voices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted {
                if $0.quality.rawValue != $1.quality.rawValue { return $0.quality.rawValue > $1.quality.rawValue }
                if $0.language != $1.language { return $0.language < $1.language }
                return $0.name < $1.name
            }
    }

    /// the voice picked in Settings, or the best English one on the phone
    private func voice() -> AVSpeechSynthesisVoice? {
        if let id = UserDefaults.standard.string(forKey: Self.voiceKey), !id.isEmpty,
           let picked = AVSpeechSynthesisVoice(identifier: id) {
            return picked
        }
        let all = Self.voices()
        let mine = Locale.current.language.languageCode?.identifier == "en" ? Locale.current.identifier.replacingOccurrences(of: "_", with: "-") : "en-US"
        return all.first { $0.language == mine } ?? all.first { $0.language == "en-US" } ?? all.first
    }

    /// says a short line in a voice so you can hear it before picking it
    func preview(_ voiceId: String) {
        let line = "Hey, it's your Replay DJ. This is how I'll sound."
        say(line, voice: AVSpeechSynthesisVoice(identifier: voiceId))
    }

    private func speak(_ line: String) {
        LiveLyrics.shared.djSays(line)
        if Self.talk == .captions {
            captionTask?.cancel()
            caption = Caption(text: line, spokenTo: 0)
            readAlong(line)
            return
        }
        say(line, voice: voice())
    }

    private func say(_ line: String, voice: AVSpeechSynthesisVoice?) {
        captionTask?.cancel()
        caption = Caption(text: line, spokenTo: 0)
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: line)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.03
        utterance.preUtteranceDelay = 0.3
        utterance.postUtteranceDelay = 0.2
        speaking = ObjectIdentifier(utterance)
        Player.shared.duck(true)
        synth.speak(utterance)
    }

    /// captions without a voice: a word about every third of a second
    private func readAlong(_ line: String) {
        captionTask = Task { [weak self] in
            var at = line.startIndex
            while at < line.endIndex {
                try? await Task.sleep(nanoseconds: 280_000_000)
                guard !Task.isCancelled else { return }
                let rest = line[line.index(after: at)...]
                at = rest.firstIndex(of: " ") ?? line.endIndex
                self?.caption = Caption(text: line, spokenTo: line.distance(from: line.startIndex, to: at))
            }
            self?.wrapUp()
        }
    }

    private func finished() {
        speaking = nil
        Player.shared.duck(false)
        captionTask?.cancel()
        captionTask = Task { [weak self] in self?.wrapUp() }
    }

    private func wrapUp() {
        guard let caption else { return }
        self.caption = Caption(text: caption.text, spokenTo: caption.text.count, done: true)
        captionTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            self?.caption = nil
            LiveLyrics.shared.djSays(nil)
        }
    }

    /// hides the caption; the voice carries on
    func hideCaption() {
        captionTask?.cancel()
        caption = nil
    }
}

/// hears the voice's progress and hands it to the DJ on the main thread
private final class SpeechListener: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    var onRange: (@MainActor (ObjectIdentifier, Int) -> Void)?
    var onEnd: (@MainActor (ObjectIdentifier) -> Void)?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        let end = characterRange.location + characterRange.length
        Task { @MainActor in self.onRange?(id, end) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.onEnd?(id) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.onEnd?(id) }
    }
}
