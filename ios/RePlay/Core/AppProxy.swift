import AVFoundation
import Foundation
import Network
import ObjectiveC
import Security
import UniformTypeIdentifiers

/// Settings → Proxy, like Android's: YouTube through another server (HTTP or SOCKS5), for countries YouTube Music
/// isn't in and networks that block it. Everything that talks to YouTube goes through it: search, pages, the song's
/// link and the song itself (YouTube ties a song's link to the address that asked for it, so the sound has to come
/// the same way). The password stays in the Keychain on this phone and is never logged.
enum AppProxy {
    static let onKey = "rp.proxy.on"
    static let addressKey = "rp.proxy.address"
    static let kindKey = "rp.proxy.kind"
    static let userKey = "rp.proxy.user"
    /// bumped on every change, so open connections are rebuilt without a restart
    static let versionKey = "rp.proxy.version"
    /// "Only for blocked songs": everything goes straight out (fast), and only a song YouTube won't play in your
    /// country is asked for, and played, through the proxy
    static let onlyBlockedKey = "rp.proxy.onlyBlocked"

    enum Kind: String, CaseIterable, Identifiable, Codable {
        case http, socks
        var id: String { rawValue }
        var label: String { self == .http ? "HTTP" : "SOCKS5" }
    }

    struct Config: Equatable {
        var host: String
        var port: UInt16
        var kind: Kind
        var user: String
        var password: String
    }

    /// "1.2.3.4:8080", "proxy.example.com:1080" or "[2001:db8::1]:3128", skipping a pasted scheme or login in front
    static func parse(_ text: String) -> (host: String, port: UInt16)? {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let scheme = rest.range(of: "://") { rest = String(rest[scheme.upperBound...]) }
        if let at = rest.lastIndex(of: "@") { rest = String(rest[rest.index(after: at)...]) }
        while rest.hasSuffix("/") { rest.removeLast() }
        guard let colon = rest.lastIndex(of: ":"), let port = UInt16(rest[rest.index(after: colon)...]), port > 0 else { return nil }
        var host = String(rest[..<colon])
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        guard !host.isEmpty, !host.contains(" ") else { return nil }
        return (host, port)
    }

    /// what's saved, with the switch on or not; nil while the address isn't host:port
    static func saved() -> Config? {
        let defaults = UserDefaults.standard
        guard let address = parse(defaults.string(forKey: addressKey) ?? "") else { return nil }
        return Config(host: address.host, port: address.port,
                      kind: Kind(rawValue: defaults.string(forKey: kindKey) ?? "") ?? .http,
                      user: defaults.string(forKey: userKey) ?? "",
                      password: ProxyKeychain.read() ?? "")
    }

    /// why YouTube is going straight out although the proxy is on: "down" (none of them answers) or "limit" (this
    /// month's data is used up); empty when nothing's wrong. ProxyHub sets it and clears it
    static let resting = "rp.proxy.resting"

    /// switched on with a usable address, in either mode, and not resting
    static var enabled: Bool {
        UserDefaults.standard.bool(forKey: onKey) && (UserDefaults.standard.string(forKey: resting) ?? "").isEmpty && parse(UserDefaults.standard.string(forKey: addressKey) ?? "") != nil
    }

    /// what goes through the proxy
    enum Mode: String, CaseIterable, Identifiable {
        /// search through the proxy (the full results of the proxy's country), songs straight from YouTube unless blocked
        case smart
        /// only songs YouTube won't play where you are
        case blocked
        /// search, Home and every song
        case all
        var id: String { rawValue }
        var label: String {
            switch self {
            case .smart: return "Search + blocked songs"
            case .blocked: return "Blocked songs only"
            case .all: return "Everything"
            }
        }
        var short: String {
            switch self {
            case .smart: return "On for search + blocked songs"
            case .blocked: return "On for blocked songs"
            case .all: return "On for everything"
            }
        }
    }
    static let modeKey = "rp.proxy.mode"
    static var mode: Mode {
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: modeKey), let picked = Mode(rawValue: raw) { return picked }
        return (defaults.object(forKey: onlyBlockedKey) as? Bool) == false ? .all : .smart
    }
    static var onlyBlocked: Bool { mode != .all }
    /// Smart mode: searches go through the proxy too
    static var searchToo: Bool { enabled && mode == .smart }

    /// everything goes through the proxy
    static var isOn: Bool { enabled && !onlyBlocked }

    /// the proxy waiting for blocked songs only; nil when it's off or sending everything
    static var standby: Config? { enabled && onlyBlocked ? saved() : nil }

    /// what a pasted link says: "socks5://user:pass@host:1080", "http://host:8080", or just "host:port"
    struct Link {
        var address: String
        var kind: Kind?
        var user: String?
        var password: String?
    }

    static func link(_ text: String) -> Link? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let hostPort = parse(raw) else { return nil }
        var kind: Kind?
        var rest = raw
        if let scheme = raw.range(of: "://") {
            let name = raw[..<scheme.lowerBound].lowercased()
            if name.hasPrefix("socks") { kind = .socks } else if name.hasPrefix("http") { kind = .http }
            rest = String(raw[scheme.upperBound...])
        }
        var user: String?
        var password: String?
        if let at = rest.lastIndex(of: "@") {
            let login = rest[..<at]
            if let colon = login.firstIndex(of: ":") {
                user = String(login[..<colon]).removingPercentEncoding
                password = String(login[login.index(after: colon)...]).removingPercentEncoding
            } else {
                user = String(login).removingPercentEncoding
            }
        }
        let host = hostPort.host.contains(":") ? "[\(hostPort.host)]" : hostPort.host
        return Link(address: "\(host):\(hostPort.port)", kind: kind, user: user, password: password)
    }

    /// what's in use now, nil when it's off
    static var current: Config? { isOn ? saved() : nil }

    /// changes whenever the proxy does
    static var stamp: String {
        "\(isOn)-\(mode.rawValue)-\(UserDefaults.standard.integer(forKey: versionKey))"
    }

    static func changed() {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: versionKey) + 1, forKey: versionKey)
    }

    /// a connection setup that goes through `config` (or straight out when it's nil)
    static func configuration(_ config: Config? = current, base: URLSessionConfiguration = .default) -> URLSessionConfiguration {
        guard let config, let port = NWEndpoint.Port(rawValue: config.port) else { return base }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(config.host), port: port)
        let proxy = config.kind == .socks
            ? ProxyConfiguration(socksv5Proxy: endpoint)
            : ProxyConfiguration(httpCONNECTProxy: endpoint)
        if !config.user.isEmpty || !config.password.isEmpty {
            proxy.applyCredential(username: config.user, password: config.password)
        }
        base.proxyConfigurations = [proxy]
        return base
    }

    /// the country a proxy comes out in ("US"), from Cloudflare's plain trace page; nil when it doesn't say
    static func country(of config: Config) async -> String? {
        let setup = configuration(config, base: .ephemeral)
        setup.timeoutIntervalForRequest = 8
        let session = URLSession(configuration: setup)
        defer { session.invalidateAndCancel() }
        guard let url = URL(string: "https://www.cloudflare.com/cdn-cgi/trace"),
              let (data, _) = try? await session.data(from: url) else { return nil }
        let line = String(decoding: data, as: UTF8.self).split(separator: "\n").first { $0.hasPrefix("loc=") }
        guard let code = line?.dropFirst(4), code.count == 2 else { return nil }
        return code.uppercased()
    }

    /// asks Google for an empty page through `config` (straight out when it's nil): how many ms it took, or why it failed
    static func check(_ config: Config?, patience: TimeInterval = 10) async -> Result<Int, Error> {
        let setup = configuration(config, base: .ephemeral)
        setup.timeoutIntervalForRequest = patience
        let session = URLSession(configuration: setup)
        defer { session.invalidateAndCancel() }
        guard let url = URL(string: "https://connectivitycheck.gstatic.com/generate_204") else { return .failure(URLError(.badURL)) }
        let started = Date()
        do {
            let (_, response) = try await session.data(from: url)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else { return .failure(ProxyError.refused(code)) }
            return .success(Int(Date().timeIntervalSince(started) * 1000))
        } catch {
            return .failure(error)
        }
    }

    /// the song for the player: through the proxy when it's on (a one-file song only), else straight from YouTube
    static func asset(for stream: Stream) -> AVURLAsset {
        if isOn || stream.proxied, !stream.isHLS, let config = saved() {
            return ProxiedAudio.asset(for: stream.url, userAgent: stream.userAgent, config: config)
        }
        return AVURLAsset(url: stream.url, options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": stream.userAgent]])
    }
}

enum ProxyError: LocalizedError {
    case refused(Int)
    var errorDescription: String? {
        switch self {
        case .refused(407): return "The proxy wants a username and password."
        case .refused(let code): return "The proxy answered with error \(code)."
        }
    }
}

/// the proxy's password, on this phone only
enum ProxyKeychain {
    private static let service = "com.replay.music.proxy"
    /// the one in use; every saved proxy also keeps its own, under its id
    static let inUse = "password"

    @discardableResult
    static func save(_ value: String, account: String = inUse) -> Bool {
        delete(account: account)
        guard !value.isEmpty else { return true }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(value.utf8),
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func read(account: String = inUse) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var found: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String = inUse) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// The iPhone's player can't be pointed at a proxy, so with one on, the player asks this for the song's bytes instead
/// (through a made-up "rpproxy" link) and this fetches them from YouTube through the proxy, piece by piece as the
/// player wants them.
final class ProxiedAudio: NSObject, AVAssetResourceLoaderDelegate {
    static let scheme = "rpproxy"
    private static var key: UInt8 = 0

    private let real: URL
    private let userAgent: String
    let queue = DispatchQueue(label: "replay.proxied-audio")
    private var session: URLSession!
    private var running: [Int: (task: URLSessionDataTask, request: AVAssetResourceLoadingRequest)] = [:]

    static func asset(for url: URL, userAgent: String, config: AppProxy.Config) -> AVURLAsset {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        parts?.scheme = scheme
        let asset = AVURLAsset(url: parts?.url ?? url)
        let loader = ProxiedAudio(real: url, userAgent: userAgent, config: config)
        asset.resourceLoader.setDelegate(loader, queue: loader.queue)
        // the player only holds on to its helper loosely, so the song keeps it
        objc_setAssociatedObject(asset, &key, loader, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return asset
    }

    private init(real: URL, userAgent: String, config: AppProxy.Config) {
        self.real = real
        self.userAgent = userAgent
        super.init()
        let operations = OperationQueue()
        operations.underlyingQueue = queue
        operations.maxConcurrentOperationCount = 1
        let setup = AppProxy.configuration(config, base: .ephemeral)
        setup.timeoutIntervalForRequest = 30
        session = URLSession(configuration: setup, delegate: Relay(owner: self), delegateQueue: operations)
    }

    deinit {
        session?.invalidateAndCancel()
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        var request = URLRequest(url: real)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let wanted = loadingRequest.dataRequest {
            let start = wanted.currentOffset != 0 ? wanted.currentOffset : wanted.requestedOffset
            if wanted.requestsAllDataToEndOfResource {
                request.setValue("bytes=\(start)-", forHTTPHeaderField: "Range")
            } else {
                let end = wanted.requestedOffset + Int64(wanted.requestedLength) - 1
                request.setValue("bytes=\(start)-\(max(end, start))", forHTTPHeaderField: "Range")
            }
        }
        let task = session.dataTask(with: request)
        running[task.taskIdentifier] = (task, loadingRequest)
        task.resume()
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        guard let (id, entry) = running.first(where: { $0.value.request === loadingRequest }) else { return }
        entry.task.cancel()
        running[id] = nil
    }

    fileprivate func received(_ response: URLResponse, on task: URLSessionDataTask) -> Bool {
        guard let entry = running[task.taskIdentifier] else { return false }
        let http = response as? HTTPURLResponse
        let code = http?.statusCode ?? 0
        guard code == 200 || code == 206 else {
            entry.request.finishLoading(with: ProxyError.refused(code))
            running[task.taskIdentifier] = nil
            return false
        }
        if let info = entry.request.contentInformationRequest {
            let mime = http?.mimeType ?? "audio/mp4"
            info.contentType = UTType(mimeType: mime)?.identifier ?? AVFileType.m4a.rawValue
            info.isByteRangeAccessSupported = true
            // "bytes 0-1/4012345" → the whole song's size
            if let range = http?.value(forHTTPHeaderField: "Content-Range"), let slash = range.lastIndex(of: "/"),
               let total = Int64(range[range.index(after: slash)...]) {
                info.contentLength = total
            } else if response.expectedContentLength > 0 {
                info.contentLength = response.expectedContentLength
            }
        }
        return true
    }

    fileprivate func received(_ data: Data, on task: URLSessionDataTask) {
        ProxyMeter.add(data.count)
        running[task.taskIdentifier]?.request.dataRequest?.respond(with: data)
    }

    fileprivate func finished(_ task: URLSessionTask, error: Error?) {
        guard let entry = running[task.taskIdentifier] else { return }
        running[task.taskIdentifier] = nil
        if let error, (error as? URLError)?.code != .cancelled {
            entry.request.finishLoading(with: error)
            // the player asks for the song again by itself; by then a working proxy is in use, if there is one
            Task { @MainActor in _ = await ProxyHub.shared.trouble() }
        } else if error == nil {
            entry.request.finishLoading()
        }
    }

    /// passes the connection's news on without holding on to the loader, so it goes away with its song
    private final class Relay: NSObject, URLSessionDataDelegate {
        weak var owner: ProxiedAudio?
        init(owner: ProxiedAudio) { self.owner = owner }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
            completionHandler(owner?.received(response, on: dataTask) == true ? .allow : .cancel)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            owner?.received(data, on: dataTask)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            owner?.finished(task, error: error)
        }
    }
}
