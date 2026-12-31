import Observation
import UIKit

/// Looks whether a newer Re:Play is out and hands it to the app that installs it. iOS doesn't let an app update itself,
/// so SideStore or AltStore does the installing.
@MainActor
@Observable
final class AppUpdate {
    static let shared = AppUpdate()
    private static let seenKey = "rp.update.seen"

    enum Store: String, CaseIterable {
        case sidestore, altstore
        var name: String { self == .sidestore ? "SideStore" : "AltStore" }
    }

    private(set) var found: AppRelease?
    private(set) var checking = false
    var presented = false
    @ObservationIgnored private var last = Date.distantPast

    private init() {}

    /// by itself at most every six hours, and it brings each version up once; `asked` always answers
    func check(asked: Bool = false) async {
        guard !checking, asked || Date().timeIntervalSince(last) > 6 * 3600 else { return }
        checking = true
        defer { checking = false }
        var request = URLRequest(url: AppRelease.list, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("RePlay", forHTTPHeaderField: "User-Agent")
        guard let (data, reply) = try? await URLSession.shared.data(for: request) else {
            if asked { Toaster.shared.show("Couldn't check", detail: "Look at your connection and try again", icon: "wifi.slash") }
            return
        }
        last = Date()
        guard (reply as? HTTPURLResponse)?.statusCode == 200, let newest = AppRelease.newest(in: data) else {
            if asked { Toaster.shared.show("No updates posted yet", icon: "checkmark.circle") }
            return
        }
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = Int(info?["CFBundleVersion"] as? String ?? "") ?? 0
        guard newest.isNewer(than: version, build: build) else {
            if asked { Toaster.shared.show("You're up to date", detail: "Re:Play \(version)", icon: "checkmark.circle") }
            return
        }
        found = newest
        let mark = "\(newest.version)-\(newest.build)"
        guard asked || UserDefaults.standard.string(forKey: Self.seenKey) != mark else { return }
        UserDefaults.standard.set(mark, forKey: Self.seenKey)
        presented = true
    }

    func install(with store: Store) {
        guard let found else { return }
        open(store, "install", found.file)
    }

    func addSource(to store: Store) { open(store, "source", AppRelease.list) }

    func download() {
        guard let found else { return }
        UIApplication.shared.open(found.file)
    }

    private func open(_ store: Store, _ what: String, _ link: URL) {
        var parts = URLComponents()
        parts.scheme = store.rawValue
        parts.host = what
        parts.queryItems = [URLQueryItem(name: "url", value: link.absoluteString)]
        guard let url = parts.url else { return }
        UIApplication.shared.open(url, options: [:]) { opened in
            guard !opened else { return }
            Task { @MainActor in
                Toaster.shared.show("\(store.name) isn't on this iPhone", icon: "exclamationmark.circle")
            }
        }
    }
}
