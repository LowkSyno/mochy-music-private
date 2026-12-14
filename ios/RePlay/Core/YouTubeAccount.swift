import CryptoKit
import Foundation
import Security
import WebKit

/// Signing in to YouTube Music, optional. Same idea as Mochy's YouTube login on Android: you sign in on Google's own page
/// inside the app, and Re:Play keeps only YouTube's sign-in cookies, in the Keychain on this phone. Songs still load
/// signed out first; the sign-in is only used when YouTube asks "confirm you're not a bot". Signing out wipes it.
@MainActor @Observable
final class YouTubeAccount {
    static let shared = YouTubeAccount()
    private static let nameKey = "rp.youtubeName"

    private(set) var signedIn: Bool
    /// the account name, shown in Settings only
    private(set) var name: String?

    private init() {
        signedIn = YouTubeKeychain.read() != nil
        name = UserDefaults.standard.string(forKey: Self.nameKey)
    }

    /// called by the sign-in page once YouTube Music has a signed-in session
    @discardableResult
    func finishSignIn(cookie: String, authUser: String?) async -> Bool {
        guard YouTubeAuth.sapisid(in: cookie) != nil else { return false }
        let saved = YouTubeAuth.Saved(cookie: cookie, authUser: authUser)
        guard YouTubeKeychain.save(saved) else {
            AppLog.note("youtube: keychain refused")
            return false
        }
        signedIn = true
        name = await YouTube.shared.accountName()
        UserDefaults.standard.set(name, forKey: Self.nameKey)
        AppLog.note("youtube: signed in")
        return true
    }

    func signOut() {
        YouTubeKeychain.delete()
        signedIn = false
        name = nil
        UserDefaults.standard.removeObject(forKey: Self.nameKey)
        AppLog.note("youtube: signed out")
    }
}

/// How signed-in requests prove who they are: the cookies, plus a SAPISIDHASH made from the SAPISID cookie, the time and
/// the website it's for, the way YouTube's own web player does it.
enum YouTubeAuth {
    struct Saved: Codable {
        var cookie: String
        var authUser: String?
    }

    static func sapisid(in cookie: String) -> String? {
        var found: [String: String] = [:]
        for pair in cookie.split(separator: ";") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            found[parts[0].trimmingCharacters(in: .whitespaces)] = parts[1].trimmingCharacters(in: .whitespaces)
        }
        let value = found["SAPISID"] ?? found["__Secure-3PAPISID"]
        return (value?.isEmpty ?? true) ? nil : value
    }

    static func header(sapisid: String, origin: String) -> String {
        let time = Int(Date().timeIntervalSince1970)
        let digest = Insecure.SHA1.hash(data: Data("\(time) \(sapisid) \(origin)".utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "SAPISIDHASH \(time)_\(hex)"
    }

    /// the youtube.com cookies from the sign-in page, as one Cookie header
    static func cookieHeader(from cookies: [HTTPCookie]) -> String {
        var seen = Set<String>()
        return cookies
            .filter { $0.domain.hasSuffix("youtube.com") && !$0.value.isEmpty }
            .filter { seen.insert($0.name).inserted }
            .map { "\($0.name)=\($0.value)" }
            .joined(separator: "; ")
    }
}

/// The sign-in cookies, kept in the Keychain on this phone only: not in backups, not synced to other devices.
enum YouTubeKeychain {
    private static let service = "com.replay.music.youtube"
    private static let account = "session"

    private static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func save(_ value: YouTubeAuth.Saved) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        delete()
        var item = base
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func read() -> YouTubeAuth.Saved? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data,
              let saved = try? JSONDecoder().decode(YouTubeAuth.Saved.self, from: data), !saved.cookie.isEmpty else { return nil }
        return saved
    }

    static func delete() {
        SecItemDelete(base as CFDictionary)
    }
}
