import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Where the friends server lives. The GitHub build fills these in from the repository's secrets;
/// a build without them simply has friends switched off.
struct SupabaseConfig {
    let url: URL
    let key: String

    static var current: SupabaseConfig? {
        let info = Bundle.main.infoDictionary ?? [:]
        let rawURL = (info["RPSupabaseURL"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawKey = (info["RPSupabaseKey"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawURL.isEmpty, !rawKey.isEmpty, !rawURL.hasPrefix("$("), let url = URL(string: rawURL), url.host != nil else { return nil }
        return SupabaseConfig(url: url, key: rawKey)
    }
}

enum SupabaseError: LocalizedError {
    case http(Int, String)
    case signIn(String)

    var errorDescription: String? {
        switch self {
        case .http(let code, let message): return message.isEmpty ? "The server answered \(code)" : message
        case .signIn(let message): return message
        }
    }

    var status: Int {
        if case .http(let code, _) = self { return code }
        return 0
    }
}

/// The same server the Android app uses, spoken to directly: an anonymous account (no email, no
/// password), table reads and writes, and sending a reaction to a friend.
actor Supabase {
    struct Session: Codable {
        var accessToken: String
        var refreshToken: String
        var expiresAt: Double
        var userId: String
    }

    let config: SupabaseConfig
    private var session: Session?
    private let http: URLSession
    private static let storeKey = "rp.supabase.session"

    init(config: SupabaseConfig) {
        self.config = config
        let settings = URLSessionConfiguration.default
        settings.timeoutIntervalForRequest = 15
        http = URLSession(configuration: settings)
        if let data = UserDefaults.standard.data(forKey: Supabase.storeKey) {
            session = try? JSONDecoder().decode(Session.self, from: data)
        }
    }

    var userId: String? { session?.userId }

    /// your account, signed in (made the first time, kept after that)
    @discardableResult
    func signIn() async throws -> Session {
        if let current = session {
            if current.expiresAt - 60 > Date().timeIntervalSince1970 { return current }
            do {
                return try await refresh(current)
            } catch let error as SupabaseError where error.status == 400 || error.status == 401 || error.status == 403 {
                // the saved sign-in is gone for good; a new anonymous one follows
                await AppLog.note("refresh refused: \(error.localizedDescription)")
            }
        }
        let data = try await send("POST", "auth/v1/signup", body: ["data": [String: String]()], token: nil)
        return try keep(data)
    }

    func accessToken() async throws -> String {
        try await signIn().accessToken
    }

    private func refresh(_ old: Session) async throws -> Session {
        let data = try await send("POST", "auth/v1/token", query: [URLQueryItem(name: "grant_type", value: "refresh_token")],
                                  body: ["refresh_token": old.refreshToken], token: nil)
        return try keep(data)
    }

    private func keep(_ data: Data) throws -> Session {
        let json = J(data: data)
        guard let access = json["access_token"].string,
              let refresh = json["refresh_token"].string,
              let uid = json["user"]["id"].string else {
            throw SupabaseError.signIn("Couldn't sign in")
        }
        let expires = json["expires_at"].double ?? (Date().timeIntervalSince1970 + (json["expires_in"].double ?? 3600))
        let fresh = Session(accessToken: access, refreshToken: refresh, expiresAt: expires, userId: uid)
        session = fresh
        if let stored = try? JSONEncoder().encode(fresh) {
            UserDefaults.standard.set(stored, forKey: Supabase.storeKey)
        }
        return fresh
    }

    /// one table call, e.g. `rest("GET", "profiles", ["id": "eq.\(id)"])`
    @discardableResult
    func rest(_ method: String, _ table: String, _ filters: [String: String] = [:], body: Any? = nil, prefer: String? = nil) async throws -> J {
        let query = filters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        do {
            let token = try await accessToken()
            return J(data: try await send(method, "rest/v1/\(table)", query: query, body: body, token: token, prefer: prefer))
        } catch let error as SupabaseError where error.status == 401 {
            // the pass ran out mid-flight: get a fresh one and try once more
            if let current = session { session?.expiresAt = 0; _ = try? await refresh(current) }
            let token = try await accessToken()
            return J(data: try await send(method, "rest/v1/\(table)", query: query, body: body, token: token, prefer: prefer))
        }
    }

    /// one file from the server's storage, e.g. a friend's banner
    func file(_ path: String, version: String) async throws -> Data {
        let token = try await accessToken()
        return try await send("GET", "storage/v1/object/authenticated/\(path)", query: [URLQueryItem(name: "v", value: version)], token: token)
    }

    /// puts a file in the server's storage, over the one that's there
    func putFile(_ path: String, _ data: Data, type: String) async throws {
        let token = try await accessToken()
        var request = URLRequest(url: config.url.appendingPathComponent("storage/v1/object/\(path)"))
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue(config.key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(type, forHTTPHeaderField: "Content-Type")
        request.setValue("true", forHTTPHeaderField: "x-upsert")
        request.setValue("no-cache", forHTTPHeaderField: "cache-control")
        let (_, response) = try await http.upload(for: request, from: data)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw SupabaseError.http(code, "") }
    }

    /// takes a file off the server's storage; already gone is fine too
    func removeFile(_ path: String) async throws {
        let token = try await accessToken()
        do {
            _ = try await send("DELETE", "storage/v1/object/\(path)", token: token)
        } catch let error as SupabaseError where error.status == 400 || error.status == 404 {}
    }

    /// says something on a friend's live channel without joining it (how reactions travel)
    func broadcast(topic: String, event: String, payload: [String: Any]) async throws {
        let token = try await accessToken()
        let message: [String: Any] = ["topic": topic, "event": event, "payload": payload, "private": false]
        _ = try await send("POST", "realtime/v1/api/broadcast", body: ["messages": [message]], token: token)
    }

    private func send(_ method: String, _ path: String, query: [URLQueryItem] = [], body: Any? = nil, token: String?, prefer: String? = nil) async throws -> Data {
        guard var parts = URLComponents(url: config.url.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw SupabaseError.http(0, "Bad server address")
        }
        if !query.isEmpty { parts.queryItems = query }
        guard let url = parts.url else { throw SupabaseError.http(0, "Bad server address") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(config.key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token ?? config.key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await http.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let json = J(data: data)
            let message = json["message"].string ?? json["msg"].string ?? json["error_description"].string
                ?? json["error"].string ?? String(data: data, encoding: .utf8) ?? ""
            throw SupabaseError.http(code, String(message.prefix(300)))
        }
        return data
    }
}
