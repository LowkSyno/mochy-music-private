import Foundation
import Security

/// Signing in to Apple Music, for bringing your library over. Same idea as Mochy's Apple Music sign-in on Android: you
/// sign in on Apple's own page inside the app, and Re:Play keeps only the pass Apple Music gives that page, in the
/// Keychain on this phone. No developer account or keys. It reads your playlists and library songs, never changes them,
/// and signing out wipes the pass.
@MainActor @Observable
final class AppleMusicLink {
    static let shared = AppleMusicLink()
    private static let regionKey = "rp.appleMusicRegion"
    private static let api = "https://amp-api.music.apple.com"

    enum Problem: Error { case signedOut, noLibrary, busy, offline }

    private(set) var signedIn: Bool
    /// the store your account is in ("Austria"), shown in Settings only
    private(set) var region: String?

    private let session: URLSession

    private init() {
        signedIn = AppleMusicKeychain.read() != nil
        region = UserDefaults.standard.string(forKey: Self.regionKey)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        session = URLSession(configuration: config)
    }

    /// called by the sign-in page once Apple gave it a pass. Asks Apple which store the account is in, which only works
    /// when the pass is good. Returns false when it isn't.
    func finishSignIn(pass: String) async -> Bool {
        do {
            let answer = try await get("/v1/me/storefront", pass: pass)
            guard AppleMusicKeychain.save(pass) else {
                AppLog.note("apple music: keychain refused")
                return false
            }
            let store = answer["data"][0]
            region = store["attributes"]["name"].string ?? store["id"].string?.uppercased()
            UserDefaults.standard.set(region, forKey: Self.regionKey)
            signedIn = true
            AppLog.note("apple music: signed in")
            return true
        } catch {
            AppLog.note("apple music: sign-in didn't stick")
            return false
        }
    }

    func signOut() {
        AppleMusicKeychain.delete()
        signedIn = false
        region = nil
        UserDefaults.standard.removeObject(forKey: Self.regionKey)
        AppLog.note("apple music: signed out")
    }

    /// every row behind a library address, page after page, up to `most`. `cut` says Apple stopped answering early.
    func rows(_ path: String, most: Int, onPage: ((_ read: Int, _ total: Int) -> Void)? = nil) async throws -> (rows: [J], cut: Bool) {
        guard let pass = AppleMusicKeychain.read() else { throw Problem.signedOut }
        var found: [J] = []
        var next: String? = path
        var pages = 0
        while let page = next, pages < 400, found.count < most {
            try Task.checkCancellation()
            pages += 1
            let answer: J
            do {
                answer = try await get(page, pass: pass)
            } catch Problem.signedOut {
                signOut()
                throw Problem.signedOut
            } catch {
                if found.isEmpty { throw error }
                return (found, true)
            }
            found += answer["data"].array
            onPage?(found.count, answer["meta"]["total"].int ?? 0)
            // the next page's address comes without the page size and the extras
            next = answer["next"].string.flatMap { address in
                guard address.hasPrefix("/v1/me/") else { return nil }
                return address.contains("limit=") ? address : address + (address.contains("?") ? "&" : "?") + "limit=100"
            }
        }
        return (Array(found.prefix(most)), false)
    }

    /// one question to Apple Music as the web player asks it. An empty playlist answers 404, which counts as no rows.
    private func get(_ path: String, pass: String) async throws -> J {
        guard let url = URL(string: Self.api + path) else { throw Problem.offline }
        var freshened = false
        var attempt = 0
        while attempt < 4 {
            try Task.checkCancellation()
            attempt += 1
            guard let web = await AppleMusicArt.shared.webPass(fresh: freshened) else { throw Problem.offline }
            var request = URLRequest(url: url)
            request.setValue("Bearer \(web)", forHTTPHeaderField: "Authorization")
            request.setValue(pass, forHTTPHeaderField: "Media-User-Token")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("https://music.apple.com", forHTTPHeaderField: "Origin")
            request.setValue("https://music.apple.com/", forHTTPHeaderField: "Referer")
            guard let fetched = try? await session.data(for: request) else {
                if attempt >= 3 { throw Problem.offline }
                try await Task.sleep(for: .seconds(attempt))
                continue
            }
            let answer = fetched.1 as? HTTPURLResponse
            switch answer?.statusCode ?? 0 {
            case 200: return J(data: fetched.0)
            case 404: return J(nil)
            case 401:
                // the web player's own pass runs out too: fetch a new one before blaming your sign-in
                if freshened { throw Problem.signedOut }
                freshened = true
            case 403: throw Problem.noLibrary
            case 429, 500...599:
                let told = answer?.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? pow(2, Double(attempt))
                try await Task.sleep(for: .seconds(min(20, max(1, told))))
            default: throw Problem.offline
            }
        }
        throw Problem.busy
    }
}

/// Apple Music's pass, kept in the Keychain on this phone only: not in backups, not synced to other devices.
private enum AppleMusicKeychain {
    private static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.replay.music.applemusic",
         kSecAttrAccount as String: "media-user-token"]
    }

    static func save(_ value: String) -> Bool {
        delete()
        var item = base
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func read() -> String? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess,
              let data = found as? Data, let value = String(data: data, encoding: .utf8), !value.isEmpty else { return nil }
        return value
    }

    static func delete() {
        SecItemDelete(base as CFDictionary)
    }
}
