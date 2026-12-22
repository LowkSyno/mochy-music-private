import Foundation
import Security
import WebKit

/// Signing in to Spotify, for its Canvas loops. Same trick as Mochy's Spotify module on Android: you sign in on Spotify's
/// own page inside the app, and Re:Play keeps only Spotify's sign-in cookie, in the Keychain on this phone. No developer
/// keys. Nothing happens until you sign in, and signing out wipes it. When the short-lived pass runs out, a hidden copy of
/// Spotify's web player opens with that cookie, hands over a fresh one and closes again.
@MainActor @Observable
final class SpotifyLink {
    static let shared = SpotifyLink()
    static let canvasKey = "rp.spotifyCanvas"
    private static let nameKey = "rp.spotifyName"

    private(set) var signedIn: Bool
    /// your Spotify display name, shown in Settings only
    private(set) var name: String?
    private(set) var canvasOn: Bool

    private var token: String?
    private var expires = Date.distantPast
    private var refreshing: Task<String?, Never>?

    private init() {
        signedIn = SpotifyKeychain.read() != nil
        name = UserDefaults.standard.string(forKey: Self.nameKey)
        canvasOn = UserDefaults.standard.object(forKey: Self.canvasKey) as? Bool ?? true
    }

    /// signed in, and Spotify Canvas is switched on
    var canvasReady: Bool { signedIn && canvasOn }

    func setCanvas(_ on: Bool) {
        canvasOn = on
        UserDefaults.standard.set(on, forKey: Self.canvasKey)
        Task { await CanvasSources.shared.forget() }
    }

    /// a signed-in pass for Spotify's servers, fetched again shortly before the old one runs out
    func accessToken() async -> String? {
        guard signedIn else { return nil }
        if let token, expires > Date().addingTimeInterval(60) { return token }
        if let refreshing { return await refreshing.value }
        let task = Task { await self.refresh() }
        refreshing = task
        let fresh = await task.value
        refreshing = nil
        return fresh
    }

    /// Spotify turned the pass down: the next call fetches a new one
    func dropToken() {
        token = nil
        expires = .distantPast
    }

    private func refresh() async -> String? {
        guard let cookie = SpotifyKeychain.read() else {
            forgetEverything()
            return nil
        }
        let caught = await SpotifyTokenCatcher().run(cookie: cookie)
        guard let caught else {
            AppLog.note("spotify: no pass this time")
            return nil
        }
        if caught.anonymous {
            // the cookie stopped working (signed out on Spotify's side, or it expired)
            AppLog.note("spotify: sign-in ran out")
            forgetEverything()
            Toaster.shared.show("Spotify signed you out", detail: "Sign in again in Settings → Integrations for Canvas",
                                icon: "exclamationmark.circle.fill", seconds: 4)
            return nil
        }
        token = caught.token
        expires = caught.expires
        return caught.token
    }

    /// called by the sign-in page once Spotify has a signed-in session. Without a pass from the page, a hidden web player
    /// checks the cookie first. Returns false when the cookie didn't work.
    @discardableResult
    func finishSignIn(cookie: String, session: SpotifyWeb.Session?) async -> Bool {
        var pass = session
        if pass == nil {
            pass = await SpotifyTokenCatcher().run(cookie: cookie)
        }
        guard let pass, !pass.anonymous else {
            AppLog.note("spotify: sign-in didn't stick")
            return false
        }
        guard SpotifyKeychain.save(cookie) else {
            AppLog.note("spotify: keychain refused")
            return false
        }
        token = pass.token
        expires = pass.expires
        signedIn = true
        canvasOn = true
        UserDefaults.standard.set(true, forKey: Self.canvasKey)
        AppLog.note("spotify: signed in")
        await CanvasSources.shared.forget()
        name = await Self.displayName(token: pass.token)
        UserDefaults.standard.set(name, forKey: Self.nameKey)
        return true
    }

    func signOut() {
        forgetEverything()
        AppLog.note("spotify: signed out")
    }

    private func forgetEverything() {
        SpotifyKeychain.delete()
        token = nil
        expires = .distantPast
        signedIn = false
        name = nil
        UserDefaults.standard.removeObject(forKey: Self.nameKey)
        Task {
            await CanvasSources.shared.forget()
            await SpotifyCanvas.shared.forget()
        }
    }

    /// your display name for the Settings row; Spotify sometimes won't say, then the row just reads "Spotify"
    private static func displayName(token: String) async -> String? {
        guard let url = URL(string: "https://api.spotify.com/v1/me") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await SpotifyCanvas.session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let json = J(data: data)
        return json["display_name"].string.flatMap { $0.isEmpty ? nil : $0 } ?? json["id"].string
    }
}

/// The sign-in cookie, kept in the Keychain on this phone only: not in backups, not synced to other devices.
enum SpotifyKeychain {
    private static let service = "com.replay.music.spotify"
    private static let account = "sp_dc"

    private static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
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

/// What the sign-in page and the hidden web player share: where they go, the desktop Safari name Spotify's web player
/// expects, and the small script that passes Spotify's own pass to the app as the page fetches it (Android's
/// CaptureWebView does the same).
enum SpotifyWeb {
    struct Session {
        let token: String
        let expires: Date
        let anonymous: Bool
    }

    static let messageName = "rpSpotify"
    static let signIn = URL(string: "https://accounts.spotify.com/en/login?continue=https%3A%2F%2Fopen.spotify.com%2F")!
    static let player = URL(string: "https://open.spotify.com/")!
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15"
    /// the sign-in page you see: plain iPhone Safari, since Spotify's new login page came up blank for a Mac on a phone
    static let signInUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"

    /// past Spotify's sign-in and "are you human" pages: the web player, the account pages, or the "you're signed in" page
    static func afterSignIn(_ url: URL?) -> Bool {
        guard let url, let host = url.host?.lowercased() else { return false }
        if host == "challenge.spotify.com" { return false }
        if host == "accounts.spotify.com" { return url.path.lowercased().hasSuffix("/status") }
        return host == "spotify.com" || host.hasSuffix(".spotify.com")
    }

    /// a web view setup that keeps nothing on disk and reports Spotify's pass
    @MainActor
    static func configuration(store: WKWebsiteDataStore, handler: WKScriptMessageHandler) -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        config.mediaTypesRequiringUserActionForPlayback = .all
        let content = WKUserContentController()
        content.addUserScript(WKUserScript(source: hook, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        content.addUserScript(WKUserScript(source: probe, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        content.add(handler, name: messageName)
        config.userContentController = content
        return config
    }

    /// the cookie the hidden web player signs in with
    static func cookie(_ value: String) -> HTTPCookie? {
        HTTPCookie(properties: [
            .domain: ".spotify.com",
            .path: "/",
            .name: "sp_dc",
            .value: value,
            .secure: "TRUE",
            .expires: Date().addingTimeInterval(60 * 60 * 24 * 365),
        ])
    }

    /// Spotify's pass from what the page sent, only when a Spotify page sent it
    @MainActor
    static func session(from message: WKScriptMessage) -> Session? {
        let host = message.frameInfo.securityOrigin.host.lowercased()
        guard host == "spotify.com" || host.hasSuffix(".spotify.com") else { return nil }
        return session(fromBody: message.body)
    }

    /// Spotify's pass from the /api/token answer or the page's own session script
    static func session(fromBody body: Any) -> Session? {
        guard let text = body as? String, text.first == "{", let data = text.data(using: .utf8) else { return nil }
        let json = J(data: data)
        guard let token = json["accessToken"].string, token.count >= 20 else { return nil }
        let expires = json["accessTokenExpirationTimestampMs"].double
            .map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date().addingTimeInterval(50 * 60)
        // no word on it counts as anonymous: a pass only counts as signed in when Spotify says so
        return Session(token: token, expires: expires, anonymous: json["isAnonymous"].bool ?? true)
    }

    /// wraps fetch and XHR so the answer to Spotify's own token request reaches the app; nothing else is read
    private static let hook = """
    (function() {
      // only the web player is listened to; the login pages are left exactly as Spotify made them
      if (location.hostname !== 'open.spotify.com') return;
      if (window.__rpHooked) return;
      window.__rpHooked = true;
      function wanted(url) {
        url = String(url || '');
        return url.indexOf('/api/token') >= 0 || url.indexOf('/get_access_token') >= 0;
      }
      // the web player's own library and playlist queries (name, fingerprint, settings and headers), kept inside this
      // hidden page so Re:Play can ask the same questions with another page number; nothing leaves the page
      function keep(name, hash, vars, headers, base, post) {
        if (!name || !hash) return;
        window.__rpQ = window.__rpQ || {};
        window.__rpQ[name] = { url: base, hash: hash, vars: vars || {}, headers: headers, post: post };
      }
      // the newest pass and client details the page itself sends, for the same reason
      function wear(headers) {
        if (!headers.authorization) return;
        var worn = window.__rpH = window.__rpH || {};
        ['authorization', 'client-token', 'app-platform', 'spotify-app-version'].forEach(function(k) { if (headers[k]) worn[k] = headers[k]; });
      }
      function headersOf(src) {
        var h = {};
        try {
          if (src && typeof src.forEach === 'function') { src.forEach(function(v, k) { h[String(k).toLowerCase()] = v; }); }
          else if (src) { for (var k in src) { h[String(k).toLowerCase()] = src[k]; } }
        } catch (e) {}
        return h;
      }
      function remember(url, init, input) {
        try {
          var u = new URL(url, location.href);
          var method = String((init && init.method) || (input && input.method) || 'GET').toUpperCase();
          var headers = headersOf((init && init.headers) || (input && input.headers));
          if (u.protocol !== 'https:' || !/\\.spotify\\.com$/.test(u.hostname)) return;
          wear(headers);
          var base = u.origin + u.pathname;
          if (method === 'POST') {
            var read = function(text) {
              try {
                var b = JSON.parse(text);
                var p = b.extensions && b.extensions.persistedQuery;
                keep(b.operationName, p && p.sha256Hash, b.variables, headers, base, true);
              } catch (e) {}
            };
            if (init && typeof init.body === 'string') read(init.body);
            else if (input && typeof input.clone === 'function') input.clone().text().then(read).catch(function() {});
          } else {
            var v = u.searchParams.get('variables');
            var x = u.searchParams.get('extensions');
            var ext = x ? JSON.parse(x) : {};
            keep(u.searchParams.get('operationName'), ext.persistedQuery && ext.persistedQuery.sha256Hash,
                 v ? JSON.parse(v) : {}, headers, base, false);
          }
        } catch (e) {}
      }
      function post(text) {
        try {
          if (!text || String(text).charAt(0) !== '{') return;
          window.webkit.messageHandlers.rpSpotify.postMessage(String(text));
        } catch (e) {}
      }
      try {
        var originalFetch = window.fetch;
        if (originalFetch) {
          window.fetch = function(input, init) {
            var url = '';
            try { url = (typeof input === 'string') ? input : (input && input.url) ? input.url : String(input || ''); } catch (e) {}
            if (url.indexOf('pathfinder') >= 0) remember(url, init, input);
            var promise = originalFetch.apply(this, arguments);
            if (wanted(url)) {
              try {
                promise.then(function(res) {
                  try { res.clone().text().then(post).catch(function() {}); } catch (e) {}
                }).catch(function() {});
              } catch (e) {}
            }
            return promise;
          };
        }
      } catch (e) {}
      try {
        var originalOpen = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(method, url) {
          try { this.__rpUrl = url; } catch (e) {}
          return originalOpen.apply(this, arguments);
        };
        var originalSend = XMLHttpRequest.prototype.send;
        XMLHttpRequest.prototype.send = function() {
          var xhr = this;
          try {
            if (wanted(xhr.__rpUrl)) {
              xhr.addEventListener('load', function() { try { post(xhr.responseText); } catch (e) {} });
            }
          } catch (e) {}
          return originalSend.apply(this, arguments);
        };
      } catch (e) {}
      // the web player checks for copy protection before it starts and gives up when a page inside an app says no;
      // nothing ever plays here, so it's told to carry on (Android does the same)
      try {
        var originalAccess = navigator.requestMediaKeySystemAccess;
        if (originalAccess) {
          navigator.requestMediaKeySystemAccess = function(keySystem, configs) {
            return originalAccess.apply(navigator, arguments).catch(function(error) {
              if (!configs || !configs.length) throw error;
              return {
                keySystem: keySystem,
                getConfiguration: function() { return configs[0]; },
                createMediaKeys: function() { return Promise.reject(error); }
              };
            });
          };
        }
      } catch (e) {}
    })();
    """

    /// in case the token request finished before the hook was in: the session script some versions of the page carry
    private static let probe = """
    (function() {
      try {
        var el = document.getElementById('session');
        if (el && el.textContent) window.webkit.messageHandlers.rpSpotify.postMessage(String(el.textContent));
      } catch (e) {}
    })();
    """
}

/// Opens Spotify's web player out of sight with the saved cookie, waits for its pass, then closes it.
@MainActor
final class SpotifyTokenCatcher: NSObject, WKScriptMessageHandler {
    private var web: WKWebView?
    private var caught: SpotifyWeb.Session?
    private var anonymousAt: Date?

    /// with no cookie it opens the web player signed out and hands back its guest pass, which can still read public playlists
    func run(cookie: String?) async -> SpotifyWeb.Session? {
        let store = WKWebsiteDataStore.nonPersistent()
        if let cookie {
            guard let jar = SpotifyWeb.cookie(cookie) else { return nil }
            await store.httpCookieStore.setCookie(jar)
        }
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844),
                            configuration: SpotifyWeb.configuration(store: store, handler: self))
        web.customUserAgent = SpotifyWeb.userAgent
        self.web = web
        web.load(URLRequest(url: SpotifyWeb.player, timeoutInterval: 20))

        let deadline = Date().addingTimeInterval(25)
        while Date() < deadline {
            if let caught, !caught.anonymous || cookie == nil { break }
            // only an anonymous pass so far: give the signed-in one a few seconds, then call it
            if let anonymousAt, Date().timeIntervalSince(anonymousAt) > 8 { break }
            try? await Task.sleep(for: .milliseconds(250))
        }
        web.stopLoading()
        web.configuration.userContentController.removeScriptMessageHandler(forName: SpotifyWeb.messageName)
        self.web = nil
        return caught
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let session = SpotifyWeb.session(from: message) else { return }
        if session.anonymous {
            if caught == nil { caught = session }
            if anonymousAt == nil { anonymousAt = Date() }
        } else {
            caught = session
        }
    }
}
