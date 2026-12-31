import Foundation

/// A version of the iPhone app that's out, read from the list SideStore and AltStore use too.
struct AppRelease: Equatable, Sendable {
    let version: String
    let build: Int
    let notes: String
    let file: URL
    let size: Int

    /// the list, next to the builds it points at
    static let list = URL(string: home + "iphone/apps.json")!
    private static let home = "https://github.com/LowkSyno/replay-releases/releases/download/"

    /// the newest one in the list; nothing when the list is broken or points somewhere that isn't ours
    static func newest(in data: Data) -> AppRelease? {
        let json = J(data: data)
        guard let apps = json["apps"].raw as? [Any] else { return nil }
        for at in apps.indices where json["apps"][at]["bundleIdentifier"].string == "com.replay.music" {
            let top = json["apps"][at]["versions"][0]
            guard let version = top["version"].string, let link = top["downloadURL"].string, link.hasPrefix(home),
                  !link.contains(".."), let file = URL(string: link) else { return nil }
            return AppRelease(version: version, build: Int(top["buildVersion"].string ?? "") ?? 0,
                              notes: top["localizedDescription"].string ?? "", file: file, size: top["size"].raw as? Int ?? 0)
        }
        return nil
    }

    /// newer than the app on this phone: by version first, then by build
    func isNewer(than version: String, build: Int) -> Bool {
        let mine = Self.numbers(version), out = Self.numbers(self.version)
        for at in 0..<max(mine.count, out.count) {
            let a = at < out.count ? out[at] : 0, b = at < mine.count ? mine[at] : 0
            if a != b { return a > b }
        }
        return self.build > build
    }

    private static func numbers(_ version: String) -> [Int] { version.split(separator: ".").map { Int($0) ?? 0 } }
}
