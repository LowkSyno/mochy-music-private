// Re:Play profile banners friends can see, the same way Android does it. A built-in banner is only a name; your own
// picture or GIF goes to a private folder on the friends server, one file per person, that only accepted friends can open.
// Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
import Foundation
import UIKit

/// What friends are told about a banner: "xmas:SnowyNight", "own:1734000000000.gif", or nothing.
enum BannerWire {
    private static let builtInStart = "xmas:"

    /// `wire` when it's one this app understands, else nil; it comes from another phone, so nothing else gets through
    static func clean(_ wire: String?) -> String? {
        guard let wire else { return nil }
        return isOwn(wire) || builtIn(wire) != nil ? wire : nil
    }

    static func isOwn(_ wire: String?) -> Bool {
        wire?.range(of: "^own:[0-9]{1,16}\\.(jpg|png|gif|webp)\\z", options: .regularExpression) != nil
    }

    /// the name of a built-in banner's moving picture in the app's assets
    static func builtIn(_ wire: String?) -> String? {
        guard let wire, wire.hasPrefix(builtInStart) else { return nil }
        return ChristmasBanner(rawValue: String(wire.dropFirst(builtInStart.count)))?.asset
    }

    static func forBuiltIn(asset: String) -> String? {
        ChristmasBanner.allCases.first { $0.asset == asset }.map { builtInStart + $0.rawValue }
    }

    static func own(at milliseconds: Int, kind: String) -> String { "own:\(milliseconds).\(kind)" }

    /// what kind of picture this is, from its first bytes; nil for kinds the server doesn't take
    static func kind(of data: Data) -> String? {
        let head = [UInt8](data.prefix(12))
        guard head.count == 12 else { return nil }
        if head[0] == 0xFF, head[1] == 0xD8 { return "jpg" }
        if head[0] == 0x89, head[1] == 0x50 { return "png" }
        if head[0] == 0x47, head[1] == 0x49, head[2] == 0x46 { return "gif" }
        if head[0] == 0x52, head[1] == 0x49, head[8] == 0x57, head[9] == 0x45 { return "webp" }
        return nil
    }

    static func type(of kind: String) -> String { kind == "jpg" ? "image/jpeg" : "image/\(kind)" }
}

@MainActor
enum Banners {
    /// the server's own limit for one file
    static let maxBytes = 10 * 1024 * 1024
    private static var loading: [String: Task<Data?, Never>] = [:]

    private static var folder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("friend_banners", isDirectory: true)
    }

    private static func safe(_ person: String) -> String {
        String(person.filter { $0.isLetter || $0.isNumber || $0 == "-" }.prefix(40))
    }

    /// a friend's banner, loaded once per banner; nil when there's none or it couldn't be read
    static func of(_ friendId: String, wire: String?) async -> Data? {
        guard let wire = BannerWire.clean(wire) else { return nil }
        if let asset = BannerWire.builtIn(wire) { return NSDataAsset(name: asset)?.data }
        let key = "\(safe(friendId))_\(wire.dropFirst(4))"
        if let running = loading[key] { return await running.value }
        let file = folder.appendingPathComponent(key)
        let home = folder
        let task = Task { () -> Data? in
            if let kept = await Task.detached(operation: { try? Data(contentsOf: file) }).value, !kept.isEmpty { return kept }
            guard let data = await Social.shared.loadBanner(of: friendId, version: String(wire.filter(\.isNumber))),
                  data.count <= maxBytes, BannerWire.kind(of: data) != nil else { return nil }
            await Task.detached {
                let files = FileManager.default
                try? files.createDirectory(at: home, withIntermediateDirectories: true)
                // the one this replaces isn't needed anymore
                let start = file.lastPathComponent.components(separatedBy: "_").first.map { $0 + "_" } ?? file.lastPathComponent
                for old in (try? files.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? []
                where old.lastPathComponent.hasPrefix(start) { try? files.removeItem(at: old) }
                try? data.write(to: file, options: .atomic)
            }.value
            return data
        }
        loading[key] = task
        let data = await task.value
        loading[key] = nil
        return data
    }

    /// forgets the pictures of people who aren't friends anymore
    static func keepOnly(_ friends: [String]) {
        let keep = Set(friends.map(safe))
        let files = FileManager.default
        for file in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            let who = file.lastPathComponent.components(separatedBy: "_").first ?? ""
            if !keep.contains(who) { try? files.removeItem(at: file) }
        }
    }
}
