import Foundation
import UIKit
import WebKit

/// How far reading a Spotify or Apple Music list is, for the import sheet to show while a long playlist comes in.
@MainActor @Observable
final class ImportReading {
    static let shared = ImportReading()
    private(set) var read = 0
    private(set) var total = 0

    func show(_ read: Int, of total: Int) {
        self.read = read
        self.total = total
    }

    func clear() {
        read = 0
        total = 0
    }
}

/// Reads Spotify the way its own web player does, the way Android's Spotify import does it. Spotify stopped answering
/// its public API for playlists and your library, so a hidden copy of the web player opens the playlist (or your
/// library), Re:Play waits for the page's own question to Spotify, then asks the same question page after page until
/// every song is in. If the page never asks (Spotify moves things around a lot), the question's fingerprint is looked up
/// in the web player's own scripts instead. Signed in, it reads your playlists and Liked Songs; signed out, any public
/// playlist. The page lives only while it reads and keeps nothing on the phone; the cookie stays in the Keychain.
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

    struct Shelf: Decodable {
        /// how many Liked Songs, when Spotify says
        let liked: Int?
        let lists: [Playlist]
    }

    private struct Read: Decodable {
        let name: String?
        let cover: String?
        let owner: String?
        let total: Int?
        /// Spotify stopped answering before the end
        let cut: Bool
        let tracks: [Track]

        var note: String? {
            if cut {
                guard let total, total > tracks.count else { return "Spotify stopped answering early, so some songs may be missing. Try again in a few minutes." }
                return "Spotify stopped after \(tracks.count) of \(total) songs. Try again in a few minutes to get the rest."
            }
            return tracks.count >= LinkReader.most ? "Brought over the first \(LinkReader.most) songs." : nil
        }
    }

    private var web: WKWebView?
    static let desktopChrome = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/136.0.0.0 Safari/537.36"

    // MARK: - what the import screens call

    /// every song on a playlist; nil when the page wouldn't give it up
    static func playlist(id: String) async -> ImportedList? {
        let cookie = SpotifyLink.shared.signedIn ? SpotifyKeychain.read() : nil
        guard let read = await tracks(page: "https://open.spotify.com/playlist/\(id)", cookie: cookie,
                                      wanted: ["fetchPlaylistContents", "fetchPlaylist", "fetchPlaylistWithGatedEntityRelations"],
                                      uri: "spotify:playlist:\(id)") else { return nil }
        return ImportedList(source: .spotify, name: read.name ?? "Spotify playlist", by: read.owner,
                            cover: read.cover.flatMap(URL.init(string:)), tracks: read.tracks.map(\.track), single: false,
                            note: read.note)
    }

    /// your Liked Songs, signed in only
    static func liked() async -> ImportedList? {
        guard let cookie = SpotifyKeychain.read(),
              let read = await tracks(page: "https://open.spotify.com/collection/tracks", cookie: cookie,
                                      wanted: ["fetchLibraryTracks"], uri: "") else { return nil }
        return ImportedList(source: .spotify, name: "Liked Songs", by: nil, cover: nil, tracks: read.tracks.map(\.track), single: false,
                            note: read.cut || read.tracks.count < LinkReader.most
                                ? read.note : "Brought over your newest \(LinkReader.most) liked songs.")
    }

    /// the playlists in your library, signed in only; nil when the page wouldn't give them up
    static func library() async -> Shelf? {
        guard let cookie = SpotifyKeychain.read() else { return nil }
        let reader = SpotifyPages()
        guard let text = await reader.run(page: "https://open.spotify.com/collection/playlists", cookie: cookie,
                                          wanted: ["libraryV3", "libraryV4", "libraryV5", "libraryV2"],
                                          script: libraryScript, arguments: [:]),
              let shelf = try? JSONDecoder().decode(Shelf.self, from: Data(text.utf8)) else { return nil }
        AppLog.note("spotify import: \(shelf.lists.count) playlists in the library")
        return shelf
    }

    private static func tracks(page: String, cookie: String?, wanted: [String], uri: String) async -> Read? {
        ImportReading.shared.clear()
        defer { ImportReading.shared.clear() }
        let reader = SpotifyPages()
        guard let text = await reader.run(page: page, cookie: cookie, wanted: wanted, script: tracksScript,
                                          arguments: ["uri": uri, "most": LinkReader.most]),
              let read = try? JSONDecoder().decode(Read.self, from: Data(text.utf8)), !read.tracks.isEmpty else { return nil }
        AppLog.note("spotify import: read \(read.tracks.count) of \(read.total ?? 0) through the web player\(read.cut ? ", cut short" : "")")
        return read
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
        var tried = Set<String>()
        let started = Date()
        var looked = Date.distantPast
        while Date().timeIntervalSince(started) < 35, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(400))
            let seen = (try? await web.evaluateJavaScript(Self.askable)) as? String ?? "[]"
            let names = (try? JSONDecoder().decode([String].self, from: Data(seen.utf8))) ?? []
            if let name = wanted.first(where: { names.contains($0) && !tried.contains($0) }) {
                tried.insert(name)
                var args = arguments
                args["name"] = name
                do {
                    if let answer = try await answer(of: script, arguments: args, in: web) { return answer }
                    AppLog.note("spotify import: \(name) had nothing")
                } catch {
                    AppLog.note("spotify import: \(name) failed")
                }
                continue
            }
            // the page isn't asking on its own: find the question in its scripts, again as more of them load
            if Date().timeIntervalSince(started) > 7, Date().timeIntervalSince(looked) > 3 {
                looked = Date()
                _ = try? await web.evaluateJavaScript(Self.findQuestions)
            }
        }
        if !Task.isCancelled { AppLog.note("spotify import: the web player gave nothing for \(wanted.first ?? "")") }
        return nil
    }

    /// runs one of the reading scripts; stopping the import empties the page, which ends the script
    private func answer(of script: String, arguments: [String: Any], in web: WKWebView) async throws -> String? {
        try await withTaskCancellationHandler {
            try await web.callAsyncJavaScript(script, arguments: arguments, contentWorld: .page) as? String
        } onCancel: {
            Task { @MainActor in web.loadHTMLString("", baseURL: nil) }
        }
    }

    // the scripts say how far they are; the page's own pass shows up here too, and this reader doesn't need it
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let text = message.body as? String, text.hasPrefix("read:") else { return }
        let numbers = text.dropFirst(5).split(separator: "/").compactMap { Int($0) }
        guard numbers.count == 2 else { return }
        ImportReading.shared.show(numbers[0], of: numbers[1])
        ImportStayUp.shared.moved()
    }

    // MARK: - the questions, asked from inside the page

    /// the questions that can be asked right now: a found one also needs the page's pass, which its own traffic shows
    private static let askable = #"""
    JSON.stringify(Object.keys(window.__rpQ || {}).filter(function(n) {
      return !window.__rpQ[n].guessed || !!(window.__rpH && window.__rpH.authorization);
    }))
    """#

    /// looks the questions up in the web player's own scripts, like Android does when the page doesn't ask by itself
    private static let findQuestions = #"""
    (function() {
      try {
        if (window.__rpFinding) return 'busy';
        var scanned = window.__rpScanned = window.__rpScanned || {};
        var sources = [];
        [].forEach.call(document.scripts, function(s) { if (s.src) sources.push(s.src); });
        (performance.getEntriesByType('resource') || []).forEach(function(e) { sources.push(e.name); });
        sources = sources.filter(function(src, i) {
          return /spotifycdn\.com\/.*\.js(?:[?#]|$)/.test(src) && !scanned[src] && sources.indexOf(src) === i;
        });
        if (!sources.length) return 'waiting';
        window.__rpFinding = true;
        var names = 'libraryV\\d+|fetchLibraryTracks|fetchPlaylistContents|fetchPlaylistWithGatedEntityRelations|fetchPlaylist';
        function defaults(name) {
          if (/^libraryV/.test(name)) {
            return { filters: [], order: null, textFilter: '',
              features: ['LIKED_SONGS', 'YOUR_EPISODES_V2', 'PRERELEASES', 'PRERELEASES_V2', 'CLIPS', 'EVENTS'],
              limit: 50, offset: 0, flatten: true, expandedFolders: [], folderUri: null, includeFoldersWhenFlattening: true };
          }
          if (name === 'fetchLibraryTracks') return { offset: 0, limit: 50 };
          if (name === 'fetchPlaylistContents') return { offset: 0, limit: 100 };
          return { offset: 0, limit: 100, enableWatchFeedEntrypoint: false };
        }
        function add(name, hash) {
          window.__rpQ = window.__rpQ || {};
          if (window.__rpQ[name]) return;
          window.__rpQ[name] = { url: 'https://api-partner.spotify.com/pathfinder/v2/query', hash: hash,
            vars: defaults(name), headers: {}, post: true, guessed: true };
        }
        Promise.all(sources.map(function(src) {
          scanned[src] = true;
          return fetch(src).then(function(r) { return r.text(); }).then(function(text) {
            var m;
            var tuple = new RegExp('["\'](' + names + ')["\']\\s*,\\s*["\']query["\']\\s*,\\s*["\']([0-9a-f]{64})["\']', 'g');
            while ((m = tuple.exec(text))) add(m[1], m[2]);
            var named = new RegExp('(?:operationName|name)\\s*:\\s*["\'](' + names + ')["\'][^}]{0,220}?(?:sha256Hash|hash)\\s*:\\s*["\']([0-9a-f]{64})["\']', 'g');
            while ((m = named.exec(text))) add(m[1], m[2]);
          }).catch(function() {});
        })).then(function() { window.__rpFinding = false; });
        return 'looking';
      } catch (e) { window.__rpFinding = false; return 'error'; }
    })()
    """#

    /// shared by both scripts: asks the page's question again with other settings, and waits when Spotify says slow down
    private static let ask = #"""
    const q = window.__rpQ[name];
    const limit = Math.max(10, Math.min(100, (q.vars && q.vars.limit) || 50));
    function pause(seconds) { return new Promise(function(done) { setTimeout(done, seconds * 1000); }); }
    async function ask(patch) {
      const vars = Object.assign({}, q.vars, patch);
      const ext = { persistedQuery: { version: 1, sha256Hash: q.hash } };
      let last = 'no answer';
      // patient: giving up here cuts the list short
      for (let attempt = 0; attempt < 9; attempt++) {
        // the newest pass the page has, so a long read survives Spotify handing out a fresh one
        const headers = Object.assign({}, q.headers, window.__rpH || {});
        let res;
        try {
          if (q.post) {
            headers['content-type'] = 'application/json;charset=UTF-8';
            res = await fetch(q.url, { method: 'POST', headers: headers,
              body: JSON.stringify({ variables: vars, operationName: name, extensions: ext }) });
          } else {
            const link = q.url + '?operationName=' + encodeURIComponent(name) + '&variables=' + encodeURIComponent(JSON.stringify(vars)) +
              '&extensions=' + encodeURIComponent(JSON.stringify(ext));
            res = await fetch(link, { headers: headers });
          }
        } catch (e) {
          last = 'offline';
          await pause(Math.min(20, 1 + attempt * 2));
          continue;
        }
        if (res.ok) {
          let json = null;
          try { json = await res.json(); } catch (e) {}
          if (json && json.data) return json;
          last = 'no data';
          if (attempt >= 3) break;
          await pause(1 + attempt * 2);
          continue;
        }
        last = 'status ' + res.status;
        if (res.status === 429 || res.status >= 500) {
          const told = parseInt(res.headers.get('retry-after') || '', 10);
          await pause(Math.min(30, told > 0 ? told : Math.pow(2, attempt + 1)));
        } else if (res.status === 401 && attempt < 4) {
          await pause(2 + attempt);
        } else {
          break;
        }
      }
      throw new Error(last);
    }
    function at(node, path) {
      for (const key of path) { if (!node || typeof node !== 'object') return null; node = node[key]; }
      return node === undefined ? null : node;
    }
    // the list itself (its rows and how many there are in all), from the places Spotify has kept it
    function rows(json, places) {
      for (const place of places) {
        const list = at(json, place);
        if (list && Array.isArray(list.items)) {
          return { items: list.items, total: typeof list.totalCount === 'number' ? list.totalCount : null };
        }
      }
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
    // a thing's address is on itself, or on the wrapper around its "data"
    function address(node, outer) { return typeof node.uri === 'string' ? node.uri : (outer || ''); }
    function each(node, outer, visit) {
      if (Array.isArray(node)) { for (const n of node) each(n, null, visit); return; }
      if (!node || typeof node !== 'object') return;
      if (visit(node, address(node, outer))) return;
      for (const k in node) each(node[k], k === 'data' && typeof node._uri === 'string' ? node._uri : null, visit);
    }
    """#

    /// every song on a playlist (or Liked Songs, with no uri), page after page
    private static let tracksScript = ask + #"""
    const places = uri
      ? [['data', 'playlistV2', 'content'], ['data', 'playlist', 'content'], ['data', 'playlistV2', 'tracks'], ['data', 'playlist', 'tracks']]
      : [['data', 'me', 'library', 'tracks'], ['data', 'me', 'libraryV3', 'tracks'], ['data', 'me', 'tracks']];
    const out = [];
    const meta = { name: null, cover: null, owner: null };
    function artists(node) {
      const names = [];
      for (const a of (at(node, ['artists', 'items']) || [])) {
        const n = at(a, ['profile', 'name']) || at(a, ['data', 'profile', 'name']) || (a && a.name);
        if (n) names.push(String(n));
      }
      if (!names.length && typeof node.artistName === 'string') names.push(node.artistName);
      return names;
    }
    function collect(node) {
      each(node, null, function(n, u) {
        const type = n.__typename;
        if (type === 'Episode' || u.indexOf('spotify:episode:') === 0) return true;
        const song = type === 'Track' || type === 'LocalTrack' || u.indexOf('spotify:track:') === 0 || u.indexOf('spotify:local:') === 0;
        if (!song || typeof n.name !== 'string' || !n.name) return false;
        const ms = at(n, ['trackDuration', 'totalMilliseconds']) || at(n, ['duration', 'totalMilliseconds']) ||
          at(n, ['localTrackDuration', 'totalMilliseconds']) || n.duration_ms || 0;
        out.push({ t: n.name, a: artists(n), s: Math.round(ms / 1000) });
        return true;
      });
    }
    let offset = 0, total = null, before = null, cut = false, blank = 0;
    for (let page = 0; page < 1200 && out.length < most; page++) {
      const patch = { offset: offset, limit: limit };
      if (uri) patch.uri = uri;
      let json;
      try { json = await ask(patch); } catch (e) {
        if (!out.length) throw e;
        cut = true;
        break;
      }
      const info = at(json, ['data', 'playlistV2']) || at(json, ['data', 'playlist']);
      if (info && !meta.name && typeof info.name === 'string') {
        meta.name = info.name;
        meta.cover = picture(info);
        meta.owner = at(info, ['ownerV2', 'data', 'name']);
      }
      const list = rows(json, places);
      const had = out.length;
      // the same rows again means Spotify ignored the page number
      const same = JSON.stringify(list ? list.items : json.data);
      if (list && list.total !== null) total = list.total;
      if (same === before || (list && !list.items.length)) {
        // an empty page, or the last one again, before the end: Spotify slipped, so the same page is asked again
        if (!list || total === null || offset >= total) break;
        // rows Spotify hides count in its total, so a few short of it is all there is
        if (++blank > 4) { cut = total - offset > limit; break; }
        await pause(blank * 2);
        page--;
        continue;
      }
      blank = 0;
      before = same;
      collect(list ? list.items : json.data);
      try { window.webkit.messageHandlers.rpSpotify.postMessage('read:' + out.length + '/' + (total || 0)); } catch (e) {}
      if (list) {
        // podcasts count as rows too, so a page with no songs isn't the end
        offset += list.items.length;
        if (total !== null && offset >= total) break;
      } else {
        if (out.length === had) break;
        offset += limit;
      }
    }
    if (!out.length) return null;
    if (!meta.name && uri) {
      const title = /^(.+?) [-–|] .*Spotify\s*$/.exec(document.title || '');
      if (title && title[1].indexOf('Spotify') !== 0) meta.name = title[1];
    }
    return JSON.stringify({ name: meta.name, cover: meta.cover, owner: meta.owner, total: total, cut: cut, tracks: out.slice(0, most) });
    """#

    /// the playlists in your library, folders flattened
    private static let libraryScript = ask + #"""
    const found = {};
    const order = [];
    let liked = null;
    function collect(node) {
      each(node, null, function(n, u) {
        if ((n.__typename === 'PseudoPlaylist' || u === 'spotify:collection:tracks') && typeof n.count === 'number' && liked === null) {
          liked = n.count;
        }
        const m = u.match(/^spotify:(?:user:[^:]+:)?playlist:([A-Za-z0-9]+)$/);
        if (!m || typeof n.name !== 'string') return false;
        if (!found[m[1]]) {
          const count = at(n, ['content', 'totalCount']);
          found[m[1]] = { id: m[1], name: n.name, cover: picture(n), owner: at(n, ['ownerV2', 'data', 'name']),
            count: typeof count === 'number' ? count : null };
          order.push(m[1]);
        }
        return true;
      });
    }
    const changes = { filters: [], textFilter: '', flatten: true, expandedFolders: [], folderUri: null };
    let offset = 0, before = null;
    for (let page = 0; page < 100; page++) {
      const patch = { offset: offset, limit: limit };
      for (const k in changes) { if (q.vars && (k in q.vars)) patch[k] = changes[k]; }
      let json;
      try { json = await ask(patch); } catch (e) {
        if (!order.length) throw e;
        break;
      }
      const me = at(json, ['data', 'me']);
      // signed out: the web player has nobody behind it
      if (!me) return null;
      let list = rows(json, [['data', 'me', name], ['data', 'me', 'libraryV3'], ['data', 'me', 'libraryV2'], ['data', 'me', 'library']]);
      if (!list) { for (const k in me) { list = list || rows(json, [['data', 'me', k]]); } }
      const had = order.length;
      const same = JSON.stringify(list ? list.items : me);
      if (same === before) break;
      before = same;
      collect(list ? list.items : me);
      if (list) {
        // albums and artists are rows too, so a page without playlists isn't the end
        if (!list.items.length) break;
        offset += list.items.length;
        if (list.total !== null && offset >= list.total) break;
      } else {
        if (order.length === had) break;
        offset += limit;
      }
    }
    return JSON.stringify({ liked: liked, lists: order.map(function(id) { return found[id]; }) });
    """#
}

private extension SpotifyPages.Track {
    var track: ImportTrack { ImportTrack(title: t, artists: a, seconds: s) }
}
