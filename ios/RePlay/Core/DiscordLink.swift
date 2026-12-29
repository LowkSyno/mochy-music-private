import AuthenticationServices
import CryptoKit
import Foundation
import Observation
import Security
import UIKit

/// Discord's web API as the status needs it. Android's DiscordHttp, from Mochy Music by realidkroo.
enum DiscordWeb {
    /// Re:Play's public id at Discord: it only says which app is asking, it opens nothing by itself
    static let app = "1587587956644909058"
    static let callbackScheme = "discord-\(app)"
    static let callback = "\(callbackScheme):/authorize/callback"
    private static let api = "https://discord.com/api/v10"

    struct Reply {
        let code: Int
        let data: Data
        var ok: Bool { (200..<300).contains(code) }
        /// too busy, or Discord's own trouble: worth another try later
        var passing: Bool { code == 408 || code == 429 || code >= 500 }
    }

    /// the login never lands in a cache or a cookie, and is never passed on to another address
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config, delegate: StayHome(), delegateQueue: nil)
    }()

    private final class StayHome: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func get(_ path: String, token: String) async throws -> Reply {
        try await send(request(path, token: token))
    }

    static func form(_ path: String, _ fields: [String: String]) async throws -> Reply {
        var plain = CharacterSet.alphanumerics
        plain.insert(charactersIn: "-_.~")
        var ask = request(path, token: nil)
        ask.httpMethod = "POST"
        ask.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        ask.httpBody = Data(fields.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: plain) ?? "")" }
            .joined(separator: "&").utf8)
        return try await send(ask)
    }

    static func json(_ path: String, token: String, _ body: [String: Any]) async throws -> Reply {
        var ask = request(path, token: token)
        ask.httpMethod = "POST"
        ask.setValue("application/json", forHTTPHeaderField: "Content-Type")
        ask.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(ask)
    }

    static func file(_ path: String, token: String, _ bytes: Data, name: String, mime: String) async throws -> Reply {
        let edge = "replay-\(UUID().uuidString)"
        var body = Data("--\(edge)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8)
        body.append(bytes)
        body.append(Data("\r\n--\(edge)--\r\n".utf8))
        var ask = request(path, token: token)
        ask.httpMethod = "POST"
        ask.timeoutInterval = 60
        ask.setValue("multipart/form-data; boundary=\(edge)", forHTTPHeaderField: "Content-Type")
        ask.httpBody = body
        return try await send(ask)
    }

    private static func request(_ path: String, token: String?) -> URLRequest {
        var ask = URLRequest(url: URL(string: api + path)!)
        if let token { ask.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return ask
    }

    private static func send(_ ask: URLRequest) async throws -> Reply {
        let (data, response) = try await session.data(for: ask)
        return Reply(code: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
    }
}

/// Signing in to Discord on Discord's own page (OAuth with PKCE), so your password never passes through Re:Play and no
/// secret ships inside it. Android's DiscordAuth and DiscordProfile, from Mochy Music by realidkroo.
@MainActor
@Observable
final class DiscordLink {
    static let shared = DiscordLink()

    struct Profile: Codable, Equatable {
        let id: String
        let username: String
        let name: String
        let avatar: String
    }

    private(set) var profile: Profile?
    private(set) var signedIn = false
    private(set) var working = false
    /// why the last sign-in didn't work, in words
    var problem: String?

    @ObservationIgnored private var keys: DiscordKeys?
    @ObservationIgnored private var renewing: Task<String?, Never>?
    @ObservationIgnored private var sheet: ASWebAuthenticationSession?
    @ObservationIgnored private let window = SignInWindow()

    private static let profileKey = "rp.discord.profile"

    private init() {
        keys = DiscordKeys.read()
        signedIn = keys != nil
        if signedIn, let saved = UserDefaults.standard.data(forKey: Self.profileKey) {
            profile = try? JSONDecoder().decode(Profile.self, from: saved)
        }
        #if DEBUG && targetEnvironment(simulator)
        // a made-up account for the build's screenshots
        if ShotPlan.players, UserDefaults.standard.string(forKey: "rpTab") != nil {
            signedIn = true
            profile = Profile(id: "0", username: "replay", name: "Re:Play", avatar: "https://cdn.discordapp.com/embed/avatars/0.png")
        }
        #endif
    }

    // MARK: in and out

    func signIn() {
        guard !working else { return }
        working = true
        problem = nil
        Task {
            problem = await run()
            working = false
            sheet = nil
            if signedIn { DiscordPresence.shared.nudge() }
        }
    }

    /// nil when it worked or you closed the page, otherwise what went wrong
    private func run() async -> String? {
        let state = Self.random(24), verifier = Self.random(64)
        var page = URLComponents(string: "https://discord.com/oauth2/authorize")!
        page.queryItems = [
            .init(name: "client_id", value: DiscordWeb.app), .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: DiscordWeb.callback), .init(name: "scope", value: "openid identify sdk.social_layer_presence"),
            .init(name: "state", value: state), .init(name: "code_challenge", value: Self.challenge(verifier)),
            .init(name: "code_challenge_method", value: "S256"),
        ]
        guard let url = page.url else { return "Couldn't open Discord's page." }
        let back: URL
        do {
            back = try await open(url)
        } catch {
            if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin { return nil }
            return "Couldn't open Discord's page. Try again."
        }
        let answer = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func said(_ name: String) -> String? { answer.first { $0.name == name }?.value }
        guard said("state") == state else { return "That sign-in didn't match. Try logging in again." }
        guard let code = said("code") else {
            return said("error") == "access_denied" ? "You said no on Discord's page, so Re:Play isn't connected."
                : "Discord didn't let the sign-in through. Try again."
        }
        let failed = "Couldn't finish signing in to Discord. Check your connection and try again."
        guard let reply = try? await DiscordWeb.form("/oauth2/token", [
            "client_id": DiscordWeb.app, "grant_type": "authorization_code", "code": code,
            "redirect_uri": DiscordWeb.callback, "code_verifier": verifier,
        ]), reply.ok, let fresh = DiscordKeys(reply.data, before: nil) else {
            AppLog.note("discord: sign-in didn't finish")
            return failed
        }
        guard fresh.save() else { return "Couldn't keep the login on this phone. Try again." }
        keys = fresh
        signedIn = true
        AppLog.note("discord: signed in")
        await refreshProfile()
        return nil
    }

    private func open(_ url: URL) async throws -> URL {
        let once = Once()
        return try await withCheckedThrowingContinuation { done in
            once.answer = { done.resume(with: $0) }
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: DiscordWeb.callbackScheme) { back, error in
                DispatchQueue.main.async {
                    if let back { once.say(.success(back)) } else { once.say(.failure(error ?? URLError(.cancelled))) }
                }
            }
            session.presentationContextProvider = window
            sheet = session
            if !session.start() { once.say(.failure(URLError(.cannotLoadFromNetwork))) }
        }
    }

    /// the page answers once, whichever way it goes
    private final class Once {
        var answer: ((Result<URL, Error>) -> Void)?

        func say(_ result: Result<URL, Error>) {
            answer?(result)
            answer = nil
        }
    }

    /// signs out here and tells Discord to forget both keys
    func signOut() {
        let old = keys
        forget()
        AppLog.note("discord: signed out")
        Task {
            await DiscordPresence.shared.leave()
            guard let old else { return }
            for (key, kind) in [(old.refresh, "refresh_token"), (old.access, "access_token")] {
                guard let key else { continue }
                _ = try? await DiscordWeb.form("/oauth2/token/revoke", ["client_id": DiscordWeb.app, "token": key, "token_type_hint": kind])
            }
        }
    }

    private func forget() {
        DiscordKeys.delete()
        keys = nil
        signedIn = false
        profile = nil
        UserDefaults.standard.removeObject(forKey: Self.profileKey)
    }

    // MARK: the key

    /// a key that still works, renewed first when it's about to run out; nil when signed out
    func token() async -> String? {
        guard let keys else { return nil }
        if let ends = keys.ends, ends.timeIntervalSinceNow < 600 { return await renew(keys.access) }
        return keys.access
    }

    /// Discord turned `rejected` down (or it's about to run out): one new key, however many ask at once. When Discord says
    /// the login itself is gone, because you removed Re:Play there, this signs out so the page says so.
    func renew(_ rejected: String) async -> String? {
        if let renewing { return await renewing.value }
        guard let old = keys else { return nil }
        guard old.access == rejected else { return old.access }
        let task = Task { () -> String? in
            guard let refresh = old.refresh else {
                forget()
                return nil
            }
            guard let reply = try? await DiscordWeb.form("/oauth2/token", [
                "client_id": DiscordWeb.app, "grant_type": "refresh_token", "refresh_token": refresh,
            ]) else { return old.access }
            // signed out, or in again as someone else, while this was away
            guard keys?.access == old.access else { return keys?.access }
            if reply.ok, let fresh = DiscordKeys(reply.data, before: old) {
                keys = fresh
                if !fresh.save() { AppLog.note("discord: couldn't keep the new key") }
                return fresh.access
            }
            if reply.code == 400 || reply.code == 401 {
                forget()
                problem = "Discord signed Re:Play out. Log in again to bring your status back."
                AppLog.note("discord: login no longer valid")
                return nil
            }
            return old.access
        }
        renewing = task
        let fresh = await task.value
        renewing = nil
        return fresh
    }

    /// the name and picture again: people change them
    func refreshProfile() async {
        guard let token = await token(), let reply = try? await DiscordWeb.get("/users/@me", token: token), reply.ok else { return }
        let me = J(data: reply.data)
        guard signedIn, let id = me["id"].string else { return }
        let username = me["username"].string ?? id
        let picture: String
        if let hash = me["avatar"].string {
            picture = "https://cdn.discordapp.com/avatars/\(id)/\(hash).png?size=256"
        } else {
            picture = "https://cdn.discordapp.com/embed/avatars/\(((UInt64(id) ?? 0) >> 22) % 6).png"
        }
        let found = Profile(id: id, username: username, name: me["global_name"].string ?? username, avatar: picture)
        profile = found
        UserDefaults.standard.set(try? JSONEncoder().encode(found), forKey: Self.profileKey)
    }

    // MARK: PKCE

    private static func random(_ length: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        var pick = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in letters.randomElement(using: &pick)! })
    }

    private static func challenge(_ verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private final class SignInWindow: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            MainActor.assumeIsolated {
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
                return scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first ?? ASPresentationAnchor()
            }
        }
    }
}

/// Discord's keys, kept in the Keychain on this phone only: not in backups, not synced to other devices.
struct DiscordKeys: Codable {
    let access: String
    let refresh: String?
    let ends: Date?

    /// what Discord's token page sent; a renewal without a new refresh key keeps the old one
    init?(_ data: Data, before: DiscordKeys?) {
        let json = J(data: data)
        guard let access = json["access_token"].string, !access.isEmpty else { return nil }
        self.access = access
        refresh = json["refresh_token"].string ?? before?.refresh
        ends = json["expires_in"].double.flatMap { $0 > 0 ? Date().addingTimeInterval($0) : nil }
    }

    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.replay.music.discord",
        kSecAttrAccount as String: "login",
    ]

    func save() -> Bool {
        guard let data = try? JSONEncoder().encode(self) else { return false }
        Self.delete()
        var item = Self.base
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func read() -> DiscordKeys? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(DiscordKeys.self, from: data)
    }

    static func delete() { SecItemDelete(base as CFDictionary) }
}
