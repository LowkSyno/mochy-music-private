import Foundation

/// The import that's running, kept in a file until it's finished, so one iOS closed halfway carries on by itself the next
/// time the app opens. The songs it had found are kept by ImportFound, so it doesn't look for them again.
struct PendingImport: Codable {
    /// the list being brought over, or the ones still to come from a signed-in account
    var list: ImportedList?
    var lists: [AccountList] = []
    var from: AccountSource?
    var startedAt = Date()
    /// how often it was picked up again; one that keeps failing isn't tried for ever
    var tries = 0

    static let mostTries = 12
    /// the one being started again, so its count of tries is kept
    @MainActor static var running: PendingImport?
    static let keep: TimeInterval = 3 * 24 * 60 * 60

    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("pending_import.json")
    }

    func save(to file: URL? = nil) {
        let place = file ?? Self.file
        try? FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(self) else { return }
        // written beside it first: being closed halfway must not leave half a file
        try? data.write(to: place, options: .atomic)
    }

    /// the one to carry on with, counted as another try; nil when there's none worth it
    static func next(from file: URL? = nil, now: Date = Date()) -> PendingImport? {
        let place = file ?? Self.file
        guard let data = try? Data(contentsOf: place) else { return nil }
        guard var saved = try? JSONDecoder().decode(PendingImport.self, from: data), saved.tries < mostTries,
              now.timeIntervalSince(saved.startedAt) < keep else {
            clear(place)
            return nil
        }
        saved.tries += 1
        saved.save(to: place)
        return saved
    }

    static func clear(_ file: URL? = nil) {
        try? FileManager.default.removeItem(at: file ?? Self.file)
    }
}

/// where a signed-in account's lists come from, and how to read one
struct AccountSource: Codable, Equatable, Sendable {
    /// ImportSource's own name
    var source: ImportSource
    /// Apple Music from this phone's own library rather than the account
    var onPhone = false

    func read(_ list: AccountList) async throws -> ImportedList {
        switch source {
        case .spotify: return try await LinkReader.spotifyRead(list)
        case .youtube: return try await LinkReader.youTubeRead(list)
        case .appleMusic:
            if onPhone { return try await LinkReader.appleRead(list) }
            return try await LinkReader.appleAccountRead(list)
        case .deezer: throw AccountImportError.nothing
        }
    }
}
