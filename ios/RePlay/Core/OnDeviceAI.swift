import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple Intelligence's own language model, running on the phone (iOS 26, on iPhones that have
/// Apple Intelligence switched on). Nothing is sent anywhere and there's no key or account. It writes
/// the DJ's lines and turns "sad drive at 2am" into a playlist. Every use has a plain fallback, so
/// phones without it still get the DJ's written-in lines and a vibe mix made from search.
@MainActor
enum OnDeviceAI {
    /// Settings: let the DJ write its own lines when Apple Intelligence is there
    static let djWritesKey = "rp.djWritesLines"

    /// the model can answer right now
    static var isReady: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    /// how it stands on this phone, in plain words for Settings
    static var status: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let availability = SystemLanguageModel.default.availability
            if case .available = availability { return "On" }
            if case .unavailable(.deviceNotEligible) = availability { return "Not on this iPhone" }
            if case .unavailable(.appleIntelligenceNotEnabled) = availability { return "Switched off in iPhone Settings" }
            if case .unavailable(.modelNotReady) = availability { return "Still downloading" }
            return "Not available right now"
        }
        #endif
        return "Needs iOS 26"
    }

    static var djWrites: Bool {
        isReady && (UserDefaults.standard.object(forKey: djWritesKey) as? Bool ?? true)
    }

    // MARK: - the DJ's lines

    /// a line for the DJ to say, written from a short brief; nil means use the written-in line.
    /// Gives up after a few seconds so the music never waits on it.
    static func djLine(_ brief: String, mustMention title: String, by artist: String, within seconds: Double = 6) async -> String? {
        guard djWrites else { return nil }
        let line = await withTaskGroup(of: String?.self) { group -> String? in
            group.addTask { await write(brief) }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard var line, !line.isEmpty else { return nil }
        // the song has to be named right, whatever the model did with it
        if !title.isEmpty, !line.localizedCaseInsensitiveContains(title) {
            line += artist.isEmpty ? " Here's \(title)." : " Here's \(title) by \(artist)."
        }
        return line
    }

    private static let djInstructions = """
    You are the radio DJ inside Re:Play, a music app, talking to one listener between songs. \
    Write exactly what you say out loud: one or two short sentences, 30 words at most. \
    Sound like a warm, upbeat radio host, casual and natural. \
    When you're given a song title and artist, say them exactly as written. \
    No emojis, hashtags, quotation marks, lists or stage directions. Never make up facts about the songs.
    """

    private static func write(_ brief: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            do {
                let session = LanguageModelSession(instructions: djInstructions)
                let answer = try await session.respond(to: brief)
                return tidy(answer.content)
            } catch {
                AppLog.note("on-device AI: a DJ line didn't come")
                return nil
            }
        }
        #endif
        return nil
    }

    /// one clean spoken line: no quotes, emojis or line breaks, not too long
    static func tidy(_ text: String) -> String {
        var line = text.replacingOccurrences(of: "\n", with: " ")
        line = String(line.unicodeScalars.filter { !($0.properties.isEmojiPresentation || $0.properties.isEmoji && $0.value > 0x2000) })
        line = line.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”' ").union(.whitespaces))
        while line.contains("  ") { line = line.replacingOccurrences(of: "  ", with: " ") }
        if line.count > 320 { line = String(line.prefix(320)) }
        return line
    }

    // MARK: - a playlist from a vibe

    struct Vibe {
        var name: String
        var intro: String
        var songs: [Song]
        /// Apple Intelligence picked it (rather than plain search)
        var smart: Bool
    }

    enum VibeError: LocalizedError {
        case nothing, refused

        var errorDescription: String? {
            switch self {
            case .nothing: return "Couldn't find songs for that one. Try saying it another way."
            case .refused: return "Apple Intelligence wouldn't make that one. Try other words."
            }
        }
    }

    /// a playlist for a vibe: with Apple Intelligence, songs you have that fit plus ones it suggests;
    /// without it, what YouTube Music finds for the words
    static func vibe(_ ask: String, from library: [Song]) async throws -> Vibe {
        let words = ask.trimmingCharacters(in: .whitespacesAndNewlines)
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isReady {
            do {
                return try await smartVibe(words, from: library)
            } catch let error as LanguageModelSession.GenerationError {
                if case .guardrailViolation = error { throw VibeError.refused }
                AppLog.note("on-device AI: vibe plan didn't come, using search")
            } catch VibeError.nothing {
                AppLog.note("on-device AI: vibe songs not found, using search")
            }
        }
        #endif
        let found = try await searchMix(for: [words + " songs", words])
        guard found.count >= 3 else { throw VibeError.nothing }
        return Vibe(name: words.capitalized, intro: "Here's a mix for \(words). Let's go.", songs: found, smart: false)
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func smartVibe(_ ask: String, from library: [Song]) async throws -> Vibe {
        // the songs you have, numbered, so it can pick some of yours too
        let yours = Array(library.prefix(40))
        let listed = yours.enumerated().map { "\($0.offset + 1). \($0.element.title) - \($0.element.artist)" }.joined(separator: "\n")
        let prompt = """
        The vibe: \(ask)

        Songs the listener already has:
        \(listed.isEmpty ? "(none yet)" : listed)

        Make a playlist for this vibe.
        """
        let session = LanguageModelSession(instructions: """
        You make playlists inside Re:Play, a music app. You know a lot of popular music. \
        Suggest real, well-known songs only, never invent songs. Keep the name and intro friendly and short.
        """)
        let started = Date()
        let plan = try await session.respond(to: prompt, generating: VibePlan.self).content

        let mine = plan.fromLibrary.compactMap { yours[safe: $0 - 1] }
        let picks = Array(plan.suggestions.prefix(14))
        var found = try await searchMix(for: picks, perSearch: 1)
        if found.count < 6 { found += try await searchMix(for: [ask + " songs"]) }
        // yours and new ones in turn, no song twice
        var songs: [Song] = []
        var seen = Set<String>()
        let longest = max(mine.count, found.count)
        for i in 0..<longest {
            for song in [mine[safe: i], found[safe: i]].compactMap({ $0 }) where seen.insert(song.id).inserted {
                songs.append(song)
            }
        }
        AppLog.note("on-device AI: vibe made, \(mine.count) of yours, \(found.count) found, \(Int(Date().timeIntervalSince(started) * 1000)) ms")
        guard songs.count >= 3 else { throw VibeError.nothing }
        let name = tidy(plan.name)
        let intro = tidy(plan.intro)
        return Vibe(name: name.isEmpty ? ask.capitalized : name,
                    intro: intro.isEmpty ? "Here's a mix for \(ask)." : intro,
                    songs: Array(songs.prefix(30)), smart: true)
    }
    #endif

    /// the top songs for each search, in order, no song twice; a few searches at a time
    private static func searchMix(for searches: [String], perSearch: Int = 12) async throws -> [Song] {
        let terms = searches.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var results = [[Song]](repeating: [], count: terms.count)
        await withTaskGroup(of: (Int, [Song]).self) { group in
            for (i, term) in terms.enumerated() {
                group.addTask {
                    let songs = (try? await YouTube.shared.search(term)) ?? []
                    return (i, Array(songs.prefix(perSearch)))
                }
            }
            for await (i, songs) in group { results[i] = songs }
        }
        var seen = Set<String>()
        return results.flatMap { $0 }.filter { seen.insert($0.id).inserted }
    }
}

#if canImport(FoundationModels)
/// what the model hands back for a vibe
@available(iOS 26.0, *)
@Generable
struct VibePlan {
    @Guide(description: "A short, catchy playlist name, 2 to 5 words")
    var name: String
    @Guide(description: "What the DJ says to start the playlist: one or two short, warm sentences, like a radio host")
    var intro: String
    @Guide(description: "The numbers of the listener's songs that fit the vibe, best first. Empty when none fit.")
    var fromLibrary: [Int]
    @Guide(description: "10 to 14 real, well-known songs that fit the vibe, each written as: Song title - Artist")
    var suggestions: [String]
}
#endif
