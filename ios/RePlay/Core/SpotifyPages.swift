import Foundation
import UIKit
import WebKit

/// Reads Spotify the way its own web player does, the way Android's Spotify import does it. Spotify stopped answering
/// its public API for playlists and your library, so a hidden copy of the web player opens the playlist (or your
/// library), Re:Play waits for the page's own question to Spotify, then asks the same question page after page until
/// every song is in. Signed in, it reads your playlists and Liked Songs; signed out, any public playlist.
/// The page lives only while it reads and keeps nothing on the phone; the cookie stays in the Keychain.
@MainActor
final class SpotifyPages: NSObject, WKScriptMessageHandler {
    struct Track: Decodable {
        let t: String
        let a: [String]
        let s: Int
    }

    struct Playlist: Decodable {
        let id: String
        let name: String
        let cover: String?
        let owner: String?
        let count: Int?
    }

    private struct Read: Decodable {
        let name: String?
        let cover: String?
        let owner: String?
        let tracks: [Track]
    }

    private var web: WKWebView?
    static let desktopChrome = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/136.0.0.0 Safari/537.36"

    // MARK: - what the import screens call

    /// every song on a playlist; nil when the page wouldn't give it up
    static func playlist(id: String) async -> ImportedList? {
        let reader = SpotifyPages()
        let cookie = SpotifyLink.shared.signedIn ? SpotifyKeychain.read() : nil
        guard let text = await reader.run(page: "https://open.spotify.com/playlist/\(id)", cookie: cookie,
                                          wanted: ["fetchPlaylistContents", "fetchPlaylist", "fetchPlaylistWithGatedEntityRelations"],
                                          script: tracksScript, arguments: ["uri": "spotify:playlist:\(id)", "most": LinkReader.most]),
              let read = try? JSONDecoder().decode(Read.self, from: Data(text.utf8)), !read.tracks.isEmpty else { return nil }
        AppLog.note("spotify import: read \(read.tracks.count) songs through the web player")
        return ImportedList(source: .spotify, name: read.name ?? "Spotify playlist", by: read.owner,
                            cover: read.cover.flatMap(URL.init(string:)), tracks: read.tracks.map(\.track), single: false,
                            note: read.tracks.count >= LinkReader.most ? "Brought over the first \(LinkReader.most) songs." : nil)
    }

    /// your Liked Songs, signed in only
    static func liked() async -> ImportedList? {
        guard let cookie = SpotifyKeychain.read() else { return nil }
        let reader = SpotifyPages()
        guard let text = await reader.run(page: "https://open.spotify.com/collection/tracks", cookie: cookie,
                                          wanted: ["fetchLibraryTracks"], script: tracksScript,
                                          arguments: ["uri": "", "most": LinkReader.most]),
              let read = try? JSONDecoder().decode(Read.self, from: Data(text.utf8)), !read.tracks.isEmpty else { return nil }
        return ImportedList(source: .spotify, name: "Liked Songs", by: nil, cover: nil, tracks: read.tracks.map(\.track), single: false,
                            note: read.tracks.count >= LinkReader.most ? "Brought over your newest \(LinkReader.most) liked songs." : nil)
    }

    /// the playlists in your library, signed in only; nil when the page wouldn't give them up
    static func library() async -> [Playlist]? {
        guard let cookie = SpotifyKeychain.read() else { return nil }
        let reader = SpotifyPages()
        guard let text = await reader.run(page: "https://open.spotify.com/collection/playlists", cookie: cookie,
                                          wanted: ["libraryV3", "libraryV4", "libraryV2", "libraryV5"], script: libraryScript, arguments: [:]),
              let lists = try? JSONDecoder().decode([Playlist].self, from: Data(text.utf8)) else { return nil }
        return lists
    }

    // MARK: - the hidden page

    private func run(page: String, cookie: String?, wanted: [String], script: String, arguments: [String: Any]) async -> String? {
        guard let url = URL(string: page) else { return nil }
        let store = WKWebsiteDataStore.nonPersistent()
        if let cookie, let jar = SpotifyWeb.cookie(cookie) {
            await store.httpCookieStore.setCookie(jar)
        }
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 1280, height: 900),
                            configuration: SpotifyWeb.configuration(store: store, handler: self))
        // the same desktop Chrome on Windows that Android's import shows Spotify; it gets the full web player
        web.customUserAgent = Self.desktopChrome
        // iOS slows down a page that isn't on screen until it barely runs; tucked into the window, see-through and
        // out of the way, it runs like a real web player
        web.alpha = 0.01
        web.isUserInteractionEnabled = false
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first { $0.isKeyWindow }
        if let window {
            web.frame = CGRect(x: 0, y: window.bounds.height - 2, width: 1280, height: 900)
            window.insertSubview(web, at: 0)
        }
        self.web = web
        defer {
            web.removeFromSuperview()
            web.stopLoading()
            web.configuration.userContentController.removeScriptMessageHandler(forName: SpotifyWeb.messageName)
            self.web = nil
        }
        web.load(URLRequest(url: url, timeoutInterval: 25))

        // wait for the page to ask Spotify its own question, so its fingerprint and headers are known
        var name: String?
        let deadline = Date().addingTimeInterval(25)
        while Date() < deadline, name == nil {
            try? await Task.sleep(for: .milliseconds(400))
            let seen = (try? await web.evaluateJavaScript("JSON.stringify(Object.keys(window.__rpQ || {}))")) as? String ?? "[]"
            let names = (try? JSONDecoder().decode([String].self, from: Data(seen.utf8))) ?? []
            name = wanted.first { names.contains($0) }
        }
        guard let name else {
            AppLog.note("spotify import: the web player didn't ask for \(wanted.first ?? "")")
            return nil
        }
        var args = arguments
        args["name"] = name
        do {
            let answer = try await web.callAsyncJavaScript(script, arguments: args, contentWorld: .page)
            return answer as? String
        } catch {
            AppLog.note("spotify import: reading through the web player failed")
            return nil
        }
    }

    // the page's own pass shows up here too; this reader doesn't need it
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {}

    // MARK: - the questions, asked from inside the page

    /// shared by both scripts: asks the page's question again with other settings
    private static let ask = """
    const q = window.__rpQ[name];
    async function ask(patch) {
      const vars = Object.assign({}, q.vars, patch);
      const ext = { persistedQuery: { version: 1, sha256Hash: q.hash } };
      let res;
      if (q.post) {
        res = await fetch(q.url, { method: 'POST', headers: q.headers, credentials: 'include',
          body: JSON.stringify({ variables: vars, operationName: name, extensions: ext }) });
      } else {
        const link = q.url + '?operationName=' + encodeURIComponent(name) + '&variables=' + encodeURIComponent(JSON.stringify(vars)) +
          '&extensions=' + encodeURIComponent(JSON.stringify(ext));
        res = await fetch(link, { headers: q.headers, credentials: 'include' });
      }
      if (!res.ok) throw new Error('status ' + res.status);
      return await res.json();
    }
    function total(node) {
      if (!node || typeof node !== 'object') return null;
      if (typeof node.totalCount === 'number') return node.totalCount;
      for (const k in node) { const t = total(node[k]); if (t !== null) return t; }
      return null;
    }
    function picture(node) {
      try {
        const list = (node.images && node.images.items) || [];
        const sources = (list[0] && list[0].sources) || [];
        let best = null;
        for (const s of sources) { if (!best || (s.width || 0) > (best.width || 0)) best = s; }
        return best ? best.url : null;
      } catch (e) { return null; }
    }
    """

    /// every song on a playlist (or Liked Songs, with no uri), page after page
    private static let tracksScript = ask + """
    const limit = Math.max(10, Math.min(100, (q.vars && q.vars.limit) || 100));
    const out = [];
    let meta = { name: null, cover: null, owner: null };
    function walk(node) {
      if (Array.isArray(node)) { for (const n of node) walk(n); return; }
      if (!node || typeof node !== 'object') return;
      const u = typeof node.uri === 'string' ? node.uri : (typeof node._uri === 'string' ? node._uri : '');
      if (uri && u === uri && typeof node.name === 'string' && !meta.name) {
        meta.name = node.name;
        meta.cover = picture(node);
        try { meta.owner = node.ownerV2.data.name; } catch (e) {}
      }
      const isTrack = node.__typename === 'Track' || u.indexOf('spotify:track:') === 0;
      if (isTrack && typeof node.name === 'string') {
        const artists = [];
        try { for (const a of node.artists.items) { if (a.profile && a.profile.name) artists.push(a.profile.name); } } catch (e) {}
        let ms = 0;
        try { ms = node.trackDuration.totalMilliseconds || node.duration.totalMilliseconds || 0; } catch (e) {}
        out.push({ t: node.name, a: artists, s: Math.round(ms / 1000) });
        return;
      }
      for (const k in node) walk(node[k]);
    }
    let offset = 0;
    for (let page = 0; page < 120 && out.length < most; page++) {
      const patch = { offset: offset, limit: limit };
      if (uri) patch.uri = uri;
      let json;
      try { json = await ask(patch); } catch (e) { break; }
      const before = out.length;
      walk(json);
      const all = total(json);
      offset += limit;
      if (out.length === before) break;
      if (all !== null && offset >= all) break;
    }
    return JSON.stringify({ name: meta.name, cover: meta.cover, owner: meta.owner, tracks: out.slice(0, most) });
    """

    /// the playlists in your library, folders flattened
    private static let libraryScript = ask + """
    const limit = 50;
    const found = {};
    const order = [];
    function walk(node) {
      if (Array.isArray(node)) { for (const n of node) walk(n); return; }
      if (!node || typeof node !== 'object') return;
      const u = typeof node.uri === 'string' ? node.uri : (typeof node._uri === 'string' ? node._uri : '');
      const m = u.match(/^spotify:(?:user:[^:]+:)?playlist:([A-Za-z0-9]+)$/);
      if (m && typeof node.name === 'string') {
        if (!found[m[1]]) {
          let owner = null;
          try { owner = node.ownerV2.data.name; } catch (e) {}
          let count = null;
          try { count = node.content.totalCount; } catch (e) {}
          found[m[1]] = { id: m[1], name: node.name, cover: picture(node), owner: owner, count: (typeof count === 'number') ? count : null };
          order.push(m[1]);
        }
        return;
      }
      for (const k in node) walk(node[k]);
    }
    const changes = { filters: [], textFilter: '', flatten: true, expandedFolders: [], folderUri: null };
    let offset = 0;
    for (let page = 0; page < 40; page++) {
      const patch = { offset: offset, limit: limit };
      for (const k in changes) { if (q.vars && (k in q.vars)) patch[k] = changes[k]; }
      let json;
      try { json = await ask(patch); } catch (e) { break; }
      const before = order.length;
      walk(json);
      const all = total(json);
      offset += limit;
      if (order.length === before) break;
      if (all !== null && offset >= all) break;
    }
    return JSON.stringify(order.map(function(id) { return found[id]; }));
    """
}

private extension SpotifyPages.Track {
    var track: ImportTrack { ImportTrack(title: t, artists: a, seconds: s) }
}
