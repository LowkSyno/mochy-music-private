import Foundation
import Observation

/// What lives only on this phone: songs you liked, what you played lately, your searches and how
/// long you listened each week (that last number is what the friends leaderboard shows).
@MainActor
@Observable
final class Library {
    static let shared = Library()

    private(set) var liked: [Song] = []
    private(set) var recent: [Song] = []
    private(set) var searches: [String] = []
    /// seconds listened, by the monday that starts the week ("2026-12-07")
    private(set) var listening: [String: Double] = [:]

    @ObservationIgnored private var saveTask: Task<Void, Never>?

    private struct Stored: Codable {
        var liked: [Song] = []
        var recent: [Song] = []
        var searches: [String] = []
        var listening: [String: Double] = [:]
    }

    private static var fileURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("library.json")
    }

    private init() {
        guard let data = try? Data(contentsOf: Library.fileURL),
              let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return }
        liked = stored.liked
        recent = stored.recent
        searches = stored.searches
        listening = stored.listening
    }

    func isLiked(_ song: Song) -> Bool { liked.contains { $0.id == song.id } }

    func toggleLike(_ song: Song) {
        if let i = liked.firstIndex(where: { $0.id == song.id }) {
            liked.remove(at: i)
        } else {
            liked.insert(song, at: 0)
            Toaster.shared.show("Added to Liked songs", detail: song.title, icon: "heart.fill")
        }
        Haptics.tap()
        save()
    }

    func recordPlay(_ song: Song) {
        recent.removeAll { $0.id == song.id }
        recent.insert(song, at: 0)
        if recent.count > 100 { recent.removeLast(recent.count - 100) }
        save()
    }

    func clearRecent() {
        recent = []
        save()
    }

    func remember(search: String) {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searches.removeAll { $0.caseInsensitiveCompare(text) == .orderedSame }
        searches.insert(text, at: 0)
        if searches.count > 12 { searches.removeLast(searches.count - 12) }
        save()
    }

    func forget(search: String) {
        searches.removeAll { $0 == search }
        save()
    }

    func addListening(seconds: Double) {
        let week = Library.weekStart()
        listening[week, default: 0] += seconds
        // only the last few weeks matter
        if listening.count > 6 {
            for key in listening.keys.sorted().dropLast(6) { listening[key] = nil }
        }
        save()
    }

    func minutes(weeksAgo: Int = 0) -> Int {
        Int((listening[Library.weekStart(weeksAgo: weeksAgo)] ?? 0) / 60)
    }

    /// the monday of this week (or an earlier one), written like the server stores it
    static func weekStart(weeksAgo: Int = 0) -> String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let now = Date()
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let day = calendar.date(byAdding: .weekOfYear, value: -weeksAgo, to: start) ?? start
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: day)
    }

    // writes a moment later, so a burst of changes is one write
    private func save() {
        saveTask?.cancel()
        let stored = Stored(liked: liked, recent: recent, searches: searches, listening: listening)
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            if let data = try? JSONEncoder().encode(stored) {
                try? data.write(to: Library.fileURL, options: .atomic)
            }
        }
    }
}
