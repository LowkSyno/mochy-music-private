import Foundation
import Observation
import os
import UIKit

/// The little pill that drops in from the top: "Added to queue", a friend's reaction, an error.
@MainActor
@Observable
final class Toaster {
    static let shared = Toaster()

    struct Toast: Identifiable, Equatable {
        let id = UUID()
        var title: String
        var detail: String?
        var icon: String?
        var emoji: String?
        var picture: URL?
    }

    private(set) var current: Toast?
    @ObservationIgnored private var hideTask: Task<Void, Never>?

    private init() {}

    func show(_ title: String, detail: String? = nil, icon: String? = nil, emoji: String? = nil, picture: URL? = nil, seconds: Double = 2.8) {
        current = Toast(title: title, detail: detail, icon: icon, emoji: emoji, picture: picture)
        AppLog.note("toast: \(title) \(detail ?? "")")
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.current = nil
        }
    }

    func dismiss() {
        hideTask?.cancel()
        current = nil
    }
}

enum Haptics {
    @MainActor static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// the little tick of something sliding past a notch, like the nav pill crossing a tab
    @MainActor static func tick() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    @MainActor static func thud() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    @MainActor static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

/// The last things that went wrong, kept in memory only, so a bug report can say what happened.
enum AppLog {
    @MainActor private static var lines: [String] = []

    private static let logger = Logger(subsystem: "com.replay.music", category: "app")

    @MainActor static func note(_ text: String) {
        logger.notice("\(text, privacy: .public)")
        let stamp = ISO8601DateFormatter().string(from: Date())
        lines.append("\(stamp) \(text)")
        if lines.count > 120 { lines.removeFirst(lines.count - 120) }
    }

    @MainActor static var text: String { lines.joined(separator: "\n") }
}
