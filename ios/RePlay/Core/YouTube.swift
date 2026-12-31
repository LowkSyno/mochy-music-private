import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum YouTubeError: LocalizedError {
    case http(Int)
    case noStream(String)

    var errorDescription: String? {
        switch self {
        case .http(let code): return "YouTube answered \(code)"
        case .noStream(let why): return why
        }
    }
}

/// Talks to YouTube Music the same way its website and apps do ("innertube"): no account and no key.
/// Search, home and radio use the website client; the playable link comes from the phone clients,
/// which hand out plain audio links an iPhone can play straight away.
actor YouTube {
    static let shared = YouTube()

    struct Client {
        let name: String
        let id: String
        let version: String
        let userAgent: String
        let host: String
        var extra: [String: Any] = [:]
        /// tells two versions of the same client apart (both are "VISIONOS")
        var label: String? = nil
        /// asks music.youtube.com for the song, like YouTube Music's own web player does
        var musicOrigin = false

        /// the name used to remember which clients a song already tried
        var tag: String { label ?? name }

        static let web = Client(
            name: "WEB_REMIX", id: "67", version: "1.20251208.01.00",
            userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            host: "https://music.youtube.com"
        )
        /// the same YouTube Music at the address Google's own apps ask, for imports when the website's stops answering
        static let webSecond = Client(
            name: web.name, id: web.id, version: web.version, userAgent: web.userAgent,
            host: "https://youtubei.googleapis.com"
        )
        /// youtube.com itself, for searching all videos and not just the music ones
        static let plainWeb = Client(
            name: "WEB", id: "1", version: "2.20251208.01.00",
            userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            host: "https://www.youtube.com"
        )
        static let ios = Client(
            name: "IOS", id: "5", version: "20.10.4",
            userAgent: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
            host: "https://www.youtube.com",
            extra: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.3.2.22D82"]
        )
        static let vr = Client(
            name: "ANDROID_VR", id: "28", version: "1.65.10",
            userAgent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
            host: "https://www.youtube.com",
            extra: ["deviceMake": "Oculus", "deviceModel": "Quest 3", "androidSdkVersion": 32, "osName": "Android", "osVersion": "12L"]
        )
        /// visionOS 0.1, what the Mochy apps (Android and the official iPhone build) use first:
        /// with a visitor id it hands out plain audio links that play all the way through
        static let visionOS = Client(
            name: "VISIONOS", id: "101", version: "0.1",
            userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15",
            host: "https://music.youtube.com",
            extra: ["deviceMake": "Apple", "deviceModel": "RealityDevice14,1", "osName": "VISION_OS", "osVersion": "1.3", "platform": "MOBILE"],
            label: "VISIONOS_0_1",
            musicOrigin: true
        )
        /// the newer visionOS app, the backup when 0.1 is turned away
        static let visionOSNew = Client(
            name: "VISIONOS", id: "101", version: "1.02",
            userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
            host: "https://music.youtube.com",
            extra: ["deviceMake": "Apple", "deviceModel": "RealityDevice17,1", "osName": "visionOS", "osVersion": "26.5.23O471"],
            musicOrigin: true
        )
        static let iosMusic = Client(
            name: "IOS_MUSIC", id: "26", version: "7.27.0",
            userAgent: "com.google.ios.youtubemusic/7.27.0 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)",
            host: "https://music.youtube.com",
            extra: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.1.0.22B83"]
        )

        /// the order playback tries them in; if one is refused the next one usually works.
        /// The VR client is last: YouTube now cuts its links off after the first few seconds.
        static let playback: [Client] = [.visionOS, .visionOSNew, .ios, .iosMusic, .vr]
    }

    /// YouTube's filter for "songs only" in search
    private static let songsFilter = "EgWKAQIIAWoKEAkQBRAKEAMQBA=="
    /// the same, and everything, searched as it's spelled ("Search instead for …")
    private static let songsAsTyped = "EgWKAQIIAUICCAFqDBAOEAoQAxAEEAkQBQ=="
    private static let allAsTyped = "EhGKAQ4IARABGAEgASgAOAFAAUICCAE="
    private static let typeWords: Set<String> = ["Song", "Video", "Episode", "Podcast", "Single", "EP", "Album", "Playlist", "Artist", "Profile"]

    private var connection: URLSession
    private var connectionStamp: String
    private var visitorData: String?

    init() {
        connection = YouTube.makeSession()
        connectionStamp = AppProxy.stamp
    }

    /// through Settings → Proxy when it's on; rebuilt when the proxy changes, no restart needed
    private static func makeSession() -> URLSession {
        let config = AppProxy.configuration()
        config.timeoutIntervalForRequest = 15
        config.httpAdditionalHeaders = ["Accept-Language": "en-US,en;q=0.9"]
        return URLSession(configuration: config)
    }

    private var session: URLSession {
        let stamp = AppProxy.stamp
        if stamp != connectionStamp {
            connection.finishTasksAndInvalidate()
            connection = YouTube.makeSession()
            connectionStamp = stamp
            // the visitor id belongs to the old address
            visitorData = nil
        }
        return connection
    }

    /// Settings → Playback → Music region: the country YouTube picks songs, charts and Home for. Auto is the phone's
    static let regionKey = "rp.musicRegion"
    /// Settings → Playback → Results language: English (what the app always asked for) or the phone's own
    static let languageKey = "rp.musicLanguage"

    static var phoneRegion: String {
        let code = Locale.current.region?.identifier ?? "US"
        return code.count == 2 ? code : "US"
    }

    private var region: String {
        let picked = UserDefaults.standard.string(forKey: YouTube.regionKey) ?? ""
        return picked.count == 2 ? picked.uppercased() : YouTube.phoneRegion
    }

    private var language: String {
        guard UserDefaults.standard.string(forKey: YouTube.languageKey) == "phone",
              let code = Locale.current.language.languageCode?.identifier, !code.isEmpty else { return "en" }
        return code
    }

    /// the client that last gave a working link: tried first next time, so a song doesn't wait through clients that
    /// keep failing where you are
    private var lastGoodClient: String?

    /// Proxy → "Only for blocked songs": a second connection through the proxy, for those songs alone
    private var standbyConnection: URLSession?
    private var standbyStamp = ""

    private var standbySession: URLSession? {
        guard let config = AppProxy.standby else { return nil }
        let stamp = AppProxy.stamp
        if standbyConnection == nil || stamp != standbyStamp {
            standbyConnection?.finishTasksAndInvalidate()
            let setup = AppProxy.configuration(config)
            setup.timeoutIntervalForRequest = 15
            standbyConnection = URLSession(configuration: setup)
            standbyStamp = stamp
        }
        return standbyConnection
    }

    // MARK: - requests

    /// what Smart proxy mode sends through the proxy: searching, and the result pages behind it
    static let proxiedEndpoints: Set<String> = ["search"]

    private func post(_ endpoint: String, client: Client, body: [String: Any], signed: Bool = false, viaProxy: Bool = false, stranger: Bool = false, again: Bool = false) async throws -> J {
        let asked = viaProxy
        var context: [String: Any] = [
            "clientName": client.name,
            "clientVersion": client.version,
            "hl": language,
            "gl": region,
        ]
        for (key, value) in client.extra { context[key] = value }
        // Proxy → Search + blocked songs: searches ask from the proxy's country so nothing is missing; songs stay direct
        let viaProxy = viaProxy || (!signed && AppProxy.searchToo && YouTube.proxiedEndpoints.contains(endpoint))
        // the visitor id belongs to this phone's own address, not the proxy's
        let visitorData = viaProxy || stranger ? nil : self.visitorData
        if let visitorData { context["visitorData"] = visitorData }
        var payload = body
        payload["context"] = ["client": context]

        guard let url = URL(string: "\(client.host)/youtubei/v1/\(endpoint)?prettyPrint=false") else { throw YouTubeError.http(0) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(client.id, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        if client.name == "WEB_REMIX" || client.musicOrigin {
            request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
            request.setValue("https://music.youtube.com", forHTTPHeaderField: "X-Origin")
            request.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        }
        if let visitorData { request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        // signed in to YouTube Music: only on music.youtube.com, where the cookies belong
        if signed, client.host == "https://music.youtube.com", let saved = YouTubeKeychain.read(),
           let sapisid = YouTubeAuth.sapisid(in: saved.cookie) {
            request.setValue(saved.cookie, forHTTPHeaderField: "Cookie")
            request.setValue(YouTubeAuth.header(sapisid: sapisid, origin: "https://music.youtube.com"), forHTTPHeaderField: "Authorization")
            request.setValue(saved.authUser ?? "0", forHTTPHeaderField: "X-Goog-AuthUser")
            request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
            request.setValue("https://music.youtube.com", forHTTPHeaderField: "X-Origin")
        }

        let connection: URLSession
        if viaProxy, let standby = standbySession { connection = standby } else { connection = session }
        let proxied = viaProxy || AppProxy.isOn
        let data: Data, response: URLResponse
        do {
            (data, response) = try await connection.data(for: request)
        } catch let error as URLError where proxied && !again && error.code != .cancelled {
            // the proxy may have died: when a backup takes over (or it goes straight out), the same thing is asked once more
            guard await ProxyHub.shared.trouble() else { throw error }
            return try await post(endpoint, client: client, body: body, signed: signed, viaProxy: asked, stranger: stranger, again: true)
        }
        if proxied { ProxyMeter.add(data.count) }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw YouTubeError.http(code) }
        let json = J(data: data)
        if !signed, !viaProxy, self.visitorData == nil, let visitor = json["responseContext"]["visitorData"].string, !visitor.isEmpty {
            self.visitorData = visitor
        }
        return json
    }

    // MARK: - search, home, radio

    /// `exact`: as it's spelled, without YouTube fixing it
    func search(_ query: String, exact: Bool = false) async throws -> [Song] {
        let filtered = try await post("search", client: .web,
                                      body: ["query": query, "params": exact ? YouTube.songsAsTyped : YouTube.songsFilter])
        var songs = YouTube.songs(in: filtered)
        if songs.isEmpty {
            let everything = try await post("search", client: .web, body: ["query": query])
            songs = YouTube.songs(in: everything)
        }
        return SongTakes.originalsFirst(YouTube.unique(songs), typed: query)
    }

    enum SearchPlace { case songs, videos, everything }

    /// one search and no more, for imports, which count every one. An answer without a results page isn't "no such song",
    /// it's YouTube turning the phone away politely
    func search(_ query: String, in place: SearchPlace, by way: ImportWay = .music) async throws -> [Song] {
        var body: [String: Any] = ["query": query]
        switch place {
        case .songs: body["params"] = YouTube.songsFilter
        case .videos: body["params"] = YouTube.videosFilter
        case .everything: break
        }
        // the second address gets no visitor id: being asked too much can stick to the id and not just the phone
        let json = try await post("search", client: way == .music ? .web : .webSecond, body: body, stranger: way != .music)
        guard json["contents"].exists else { throw YouTubeError.http(204) }
        return YouTube.unique(YouTube.songs(in: json))
    }

    /// what YouTube Music would finish the words with, and the artists it already has in mind (the same answer has both)
    func suggestions(_ text: String) async -> [String]? {
        guard let json = try? await post("music/get_search_suggestions", client: .web, body: ["input": text]) else { return nil }
        let words = json.findAll("searchSuggestionRenderer").map { $0["suggestion"].runsText }
        return Array(words.filter { !$0.isEmpty }.prefix(6))
    }

    func home() async throws -> [Shelf] {
        let json = try await post("browse", client: .web, body: ["browseId": "FEmusic_home"])
        return YouTube.shelves(in: json)
    }

    /// songs that go well after this one, YouTube Music's own radio
    func radio(after videoId: String) async throws -> [Song] {
        let json = try await post("next", client: .web, body: [
            "videoId": videoId,
            "playlistId": "RDAMVM\(videoId)",
            "isAudioOnly": true,
            "enablePersistentPlaylistPanel": true,
            "tunerSettingValue": "AUTOMIX_SETTING_NORMAL",
        ])
        let songs = json.findAll("playlistPanelVideoRenderer").compactMap { YouTube.panelSong($0) }
        return YouTube.unique(songs)
    }

    /// the songs of an album or playlist from the home page
    func songs(of list: MusicList) async throws -> [Song] {
        let json = try await post("browse", client: .web, body: ["browseId": list.id])
        let fallbackArtist = list.subtitle
            .components(separatedBy: " • ")
            .first { !YouTube.typeWords.contains($0.trimmingCharacters(in: .whitespaces)) } ?? ""
        return YouTube.unique(YouTube.songs(in: json)).map { song in
            var s = song
            if s.artist.isEmpty { s.artist = fallbackArtist }
            if s.artwork == nil { s.artwork = list.artwork }
            if s.album == nil { s.album = list.title }
            return s
        }
    }

    // MARK: - artists and albums

    /// YouTube Music's own search filter for artists
    private static let artistsFilter = "EgWKAQIgAWoKEAkQBRAKEAMQBA=="

    private var artistPages: [String: (page: ArtistPage, at: Date)] = [:]
    private var albumPages: [String: (page: AlbumPage, at: Date)] = [:]

    /// an album's whole page (header, songs, other versions); kept for 30 minutes like artists
    func albumPage(_ list: MusicList) async throws -> AlbumPage {
        if let kept = albumPages[list.id], Date().timeIntervalSince(kept.at) < 1800 { return kept.page }
        let json = try await post("browse", client: .web, body: ["browseId": list.id])
        let page = AlbumParse.page(id: list.id, json, fallback: list)
        guard !page.songs.isEmpty else { throw YouTubeError.noStream("This album has no songs YouTube will play") }
        albumPages[list.id] = (page, Date())
        return page
    }

    /// the songs (filtered search) plus the artists and albums (unfiltered search), side by side
    func searchAll(_ query: String, exact: Bool = false, sure: Bool = true) async throws -> (songs: [Song], finds: SearchFinds) {
        let key = "\(query.lowercased())|\(exact)|\(region)|\(UserDefaults.standard.string(forKey: YouTube.languageKey) ?? "")|\(AppProxy.stamp)"
        let task: Task<FoundAll, Error>
        // searched a moment ago, or on its way since you stopped typing: that answer counts
        if let kept = searches[key], Date().timeIntervalSince(kept.at) < 600 {
            task = kept.task
        } else {
            task = Task { try await self.askAll(query, exact: exact) }
            if searches.count >= 30, let oldest = searches.min(by: { $0.value.at < $1.value.at })?.key { searches[oldest] = nil }
            searches[key] = (task, Date())
        }
        do {
            let found = try await task.value
            // only half of it came, so the next time asks again
            if !found.complete, searches[key]?.task == task { searches[key] = nil }
            return (found.songs, ArtistParse.ranked(found.finds, typed: query, songs: found.songs, sure: sure))
        } catch {
            if searches[key]?.task == task { searches[key] = nil }
            throw error
        }
    }

    private struct FoundAll {
        let songs: [Song]
        let finds: SearchFinds
        let complete: Bool
    }

    private var searches: [String: (task: Task<FoundAll, Error>, at: Date)] = [:]

    private func askAll(_ query: String, exact: Bool) async throws -> FoundAll {
        async let filtered = search(query, exact: exact)
        var body: [String: Any] = ["query": query]
        if exact { body["params"] = YouTube.allAsTyped }
        let everything = try await post("search", client: .web, body: body)
        let only = try? await filtered
        let songs = only ?? SongTakes.originalsFirst(YouTube.unique(YouTube.songs(in: everything)), typed: query)
        return FoundAll(songs: songs, finds: ArtistParse.finds(in: everything), complete: only != nil)
    }

    /// what an artist's Shuffle plays: YouTube Music's own shuffle of everything, or all their songs, not just the top five
    func artistSongs(_ page: ArtistPage) async -> [Song] {
        if let id = page.shuffleId, let songs = try? await mix(id), songs.count > page.topSongs.count { return songs }
        if let all = page.allSongs, let songs = try? await self.songs(of: all), songs.count > page.topSongs.count { return songs }
        return page.topSongs
    }

    /// an artist's page; kept for 30 minutes so going back and forth is instant
    func artist(_ id: String) async throws -> ArtistPage {
        if let kept = artistPages[id], Date().timeIntervalSince(kept.at) < 1800 { return kept.page }
        let json = try await post("browse", client: .web, body: ["browseId": id])
        guard let page = ArtistParse.page(id: id, json) else { throw YouTubeError.noStream("That artist page didn't load") }
        artistPages[id] = (page, Date())
        return page
    }

    /// the artist behind a name, for tapping the artist in the player
    func findArtist(named name: String) async -> ArtistRef? {
        let lead = ArtistParse.leadArtist(name)
        guard !lead.isEmpty,
              let json = try? await post("search", client: .web, body: ["query": lead, "params": YouTube.artistsFilter]) else { return nil }
        let finds = ArtistParse.finds(in: json)
        let all = [finds.top].compactMap { $0 } + finds.artists
        return all.first { $0.name.caseInsensitiveCompare(lead) == .orderedSame } ?? all.first
    }

    /// a YouTube Music mix by its playlist id (an artist's radio or shuffle)
    func mix(_ playlistId: String) async throws -> [Song] {
        let json = try await post("next", client: .web, body: [
            "playlistId": playlistId,
            "isAudioOnly": true,
            "enablePersistentPlaylistPanel": true,
        ])
        return YouTube.unique(json.findAll("playlistPanelVideoRenderer").compactMap { YouTube.panelSong($0) })
    }

    // MARK: - explore (charts, new releases, moods & genres)

    private var moodSections: (sections: [MoodSection], at: Date)?

    /// the Moods & genres tiles; kept for a day, they hardly change
    func moods() async throws -> [MoodSection] {
        if let kept = moodSections, Date().timeIntervalSince(kept.at) < 86_400, !kept.sections.isEmpty { return kept.sections }
        let json = try await post("browse", client: .web, body: ["browseId": "FEmusic_moods_and_genres"])
        let sections = ExploreParse.sections(json)
        moodSections = (sections, Date())
        return sections
    }

    private var browsed: [BrowseTarget: (result: BrowseResult, at: Date)] = [:]

    /// the shelves (and rows of artists) behind a Browse tile; kept for 30 minutes
    func browse(_ target: BrowseTarget) async throws -> BrowseResult {
        if let kept = browsed[target], Date().timeIntervalSince(kept.at) < 1800 { return kept.result }
        var body: [String: Any] = ["browseId": target.browseId]
        if let params = target.params { body["params"] = params }
        let json = try await post("browse", client: .web, body: body)
        let result = BrowseResult(shelves: ExploreParse.shelves(json), artists: ExploreParse.artistShelves(json))
        if !result.isEmpty { browsed[target] = (result, Date()) }
        return result
    }

    // MARK: - podcasts (YouTube Music's podcast pages; only the web client answers with them)

    /// youtube music's own search filter for podcast shows
    private static let podcastFilter = "EgWKAQJQAWoKEAkQBRAKEAMQBA=="

    func podcastSearch(_ query: String) async throws -> [PodcastShow] {
        let json = try await post("search", client: .web, body: ["query": query, "params": YouTube.podcastFilter])
        return PodcastParse.shows(in: json)
    }

    func podcastShow(_ id: String) async throws -> PodcastShowPage {
        let json = try await post("browse", client: .web, body: ["browseId": id])
        guard let page = PodcastParse.showPage(id: id, json) else { throw YouTubeError.noStream("That isn't a podcast page") }
        return page
    }

    func podcastEpisodes(after continuation: String, show: PodcastShow) async throws -> (episodes: [PodcastEpisode], next: String?) {
        let json = try await post("browse", client: .web, body: ["continuation": continuation])
        return (PodcastParse.episodes(in: json, show: show), PodcastParse.continuation(in: json))
    }

    // MARK: - playlists and songs by link (the import sheet)

    /// A public or unlisted YouTube / YouTube Music playlist by its id (the part after list=), with its name, owner and
    /// cover. Follows YouTube's "more" pages up to an import's limit; `more` says there were still songs left after that.
    /// `signed`: read as the signed-in YouTube Music account, for its private playlists and Liked Music
    func publicPlaylist(_ id: String, signed: Bool = false) async throws -> (name: String, by: String?, cover: String?, songs: [Song], more: Bool) {
        let browseId = id.hasPrefix("VL") ? id : "VL\(id)"
        var json = try await post("browse", client: .web, body: ["browseId": browseId], signed: signed)
        var header = json.first("musicResponsiveHeaderRenderer")
        if !header.exists { header = json.first("musicDetailHeaderRenderer") }
        let name = header["title"].runsText.trimmingCharacters(in: .whitespacesAndNewlines)
        let by = header["straplineTextOne"].runsText.trimmingCharacters(in: .whitespacesAndNewlines)
        let cover = header["thumbnail"].first("thumbnails").array.last?["url"].string

        var songs = YouTube.songs(in: json)
        let shelf = json.first("musicPlaylistShelfRenderer")
        var token = YouTube.nextPage(in: shelf.exists ? shelf : json)
        var pages = 0
        while let next = token, pages < 110, songs.count < LinkReader.most {
            json = try await post("browse", client: .web, body: ["continuation": next], signed: signed)
            let more = YouTube.songs(in: json)
            if more.isEmpty {
                token = nil
                break
            }
            songs += more
            token = YouTube.nextPage(in: json)
            pages += 1
        }
        let owner: String? = by.isEmpty ? nil : by
        return (name, owner, cover, YouTube.unique(songs), token != nil)
    }

    /// the signed-in account's playlists (Library → Playlists on YouTube Music), Liked Music first
    func libraryPlaylists() async throws -> [MusicList] {
        let json = try await post("browse", client: .web, body: ["browseId": "FEmusic_liked_playlists"], signed: true)
        var lists: [MusicList] = []
        for item in json.findAll("musicTwoRowItemRenderer") {
            guard case .list(let list)? = YouTube.twoRow(item), list.id.hasPrefix("VL"),
                  !lists.contains(where: { $0.id == list.id }) else { continue }
            lists.append(list)
        }
        // Liked Music is always there, even when the page leaves it out
        if let liked = lists.firstIndex(where: { $0.id == "VLLM" }) {
            lists.insert(lists.remove(at: liked), at: 0)
        } else {
            lists.insert(MusicList(id: "VLLM", title: "Liked Music", subtitle: "Your likes", artwork: nil), at: 0)
        }
        return lists
    }

    /// one song or video by its id, the way YouTube Music lists it in its queue
    func song(_ videoId: String) async throws -> Song? {
        let json = try await post("next", client: .web, body: [
            "videoId": videoId,
            "playlistId": "RDAMVM\(videoId)",
            "isAudioOnly": true,
        ])
        return json.findAll("playlistPanelVideoRenderer").compactMap { YouTube.panelSong($0) }.first { $0.id == videoId }
    }

    /// the token for a list's next page, in either of the two ways YouTube writes it
    static func nextPage(in json: J) -> String? {
        if let token = json.findAll("continuationCommand").lazy.compactMap({ $0["token"].string }).first { return token }
        return json.findAll("nextContinuationData").lazy.compactMap { $0["continuation"].string }.first
    }

    // MARK: - music videos (the player's Video switch)

    /// YouTube Music's own search filter for videos
    /// YouTube Music's own search filter for its ready-made playlists
    private static let featuredFilter = "EgeKAQQoADgBagwQDhAKEAMQBRAJEAQ%3D"

    /// YouTube Music's own playlists for a search, for Search's Playlists
    func searchPlaylists(_ query: String) async throws -> [MusicList] {
        let json = try await post("search", client: .web, body: ["query": query, "params": YouTube.featuredFilter])
        return ArtistParse.finds(in: json).playlists
    }

    /// the songs of the ready-made playlist that fits a search best ("90s hits"), for Guess the Song
    func featuredSongs(_ query: String) async -> [Song] {
        guard let json = try? await post("search", client: .web, body: ["query": query, "params": YouTube.featuredFilter]) else { return [] }
        let ids = json.findAll("musicResponsiveListItemRenderer")
            .compactMap { $0["navigationEndpoint"]["browseEndpoint"]["browseId"].string }
            .filter { $0.hasPrefix("VL") }
        for id in ids.prefix(2) {
            if let songs = try? await publicPlaylist(id).songs, songs.count >= 8 { return songs }
        }
        return []
    }

    private static let videosFilter = "EgWKAQIQAWoKEAkQBRAKEAMQBA=="

    /// the plain lyrics on a song's Lyrics tab in YouTube Music, no timing; nil when it has none
    func lyricsText(for videoId: String) async -> String? {
        guard let next = try? await post("next", client: .web, body: ["videoId": videoId, "isAudioOnly": true]) else { return nil }
        // the Lyrics tab opens a page whose id starts with MPLYt
        guard let browseId = next.findAll("browseId").compactMap(\.string).first(where: { $0.hasPrefix("MPLYt") }),
              let page = try? await post("browse", client: .web, body: ["browseId": browseId]) else { return nil }
        let text = page.first("musicDescriptionShelfRenderer")["description"].runsText
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }

    /// videos only, for the import's last try and for picking a song's video yourself
    func searchVideos(_ query: String) async throws -> [Song] {
        let json = try await post("search", client: .web, body: ["query": query, "params": YouTube.videosFilter])
        return YouTube.unique(YouTube.songs(in: json))
    }

    /// Videos for the canvas and clip finders. Asks youtube.com and YouTube Music at the same time, since one often answers
    /// when the other doesn't, and once more a second later. Only throws when both stayed silent twice.
    func searchClips(_ query: String) async throws -> [Song] {
        var trouble: Error = YouTubeError.http(0)
        for attempt in 0..<2 {
            if attempt > 0 { try await Task.sleep(nanoseconds: 1_200_000_000) }
            async let plain = attemptClips(query, plain: true)
            async let music = attemptClips(query, plain: false)
            var found: [Song] = []
            var answered = false
            for result in [await plain, await music] {
                switch result {
                case .success(let songs):
                    answered = true
                    found += songs
                case .failure(let error):
                    trouble = error
                    await AppLog.note("clip search failed: \(error.localizedDescription)")
                }
            }
            try Task.checkCancellation()
            if answered { return YouTube.unique(found) }
        }
        throw trouble
    }

    private func attemptClips(_ query: String, plain: Bool) async -> Result<[Song], Error> {
        do {
            if plain { return .success(try await plainVideos(query)) }
            return .success(try await searchVideos(query))
        } catch {
            return .failure(error)
        }
    }

    /// youtube.com's own search, videos only
    private func plainVideos(_ query: String) async throws -> [Song] {
        let json = try await post("search", client: .plainWeb, body: ["query": query, "params": "EgIQAQ=="])
        return json.findAll("videoRenderer").compactMap { row in
            guard let id = row["videoId"].string, id.count == 11 else { return nil }
            let title = row["title"].runsText
            guard !title.isEmpty else { return nil }
            var artist = row["ownerText"].runsText
            if artist.isEmpty { artist = row["longBylineText"].runsText }
            // no length means it's live right now
            guard let length = Song.seconds(row["lengthText"].runsText) else { return nil }
            return Song(id: id, title: title, artist: artist, duration: length)
        }
    }

    /// a video's picture as one plain file (no sound) that can be saved to the phone, for cutting a canvas out of it
    func clipLink(for videoId: String, skipping: Set<String> = []) async throws -> DownloadLink {
        var reason = "This video can't be saved right now. Try another one"
        let biggest: Int64 = 80 * 1024 * 1024
        for client in [Client.visionOS, .visionOSNew, .iosMusic, .vr] where !skipping.contains(client.tag) {
            if client.musicOrigin { await ensureVisitorId() }
            do {
                let json = try await post("player", client: client, body: [
                    "videoId": videoId,
                    "contentCheckOk": true,
                    "racyCheckOk": true,
                ])
                let status = json["playabilityStatus"]["status"].string ?? ""
                guard status == "OK" else {
                    reason = json["playabilityStatus"]["reason"].string ?? reason
                    continue
                }
                func bytes(_ format: J) -> Int64 { format["contentLength"].string.flatMap { Int64($0) } ?? 0 }
                func lines(_ format: J) -> Int { min(format["width"].int ?? 0, format["height"].int ?? 0) }
                let pictures = json["streamingData"]["adaptiveFormats"].array.filter { format in
                    let kind = format["mimeType"].string ?? ""
                    return kind.hasPrefix("video/mp4") && kind.contains("avc1") && format["url"].string != nil && bytes(format) > 0
                }
                guard pictures.isEmpty || pictures.contains(where: { bytes($0) <= biggest }) else {
                    throw YouTubeError.noStream("This video is too long to save. Pick a shorter one")
                }
                // the sharpest one that isn't a huge download, else the small file with sound
                let best = pictures.filter { bytes($0) <= biggest && lines($0) <= 1080 }.max { lines($0) < lines($1) }
                    ?? json["streamingData"]["formats"].array.first { $0["url"].string != nil }
                if let link = best?["url"].string, let url = URL(string: YouTube.withPlaybackNonce(link)) {
                    let size = best?["contentLength"].string.flatMap { Int64($0) }
                    return DownloadLink(url: url, userAgent: client.userAgent, client: client.tag, size: size)
                }
            } catch {
                reason = error.localizedDescription
            }
        }
        throw YouTubeError.noStream(reason)
    }

    /// The music video that goes with a song: the song itself when it already is a video, the official video YouTube
    /// Music pairs with it (what its own Song/Video switch flips to), or else a search among videos by name.
    func musicVideo(for song: Song) async -> String? {
        if let json = try? await post("next", client: .web, body: ["videoId": song.id, "isAudioOnly": true]) {
            for wrapper in json.findAll("playlistPanelVideoWrapperRenderer") {
                guard wrapper["primaryRenderer"]["playlistPanelVideoRenderer"]["videoId"].string == song.id else { continue }
                for other in wrapper["counterpart"].array {
                    let panel = other["counterpartRenderer"]["playlistPanelVideoRenderer"]
                    if let id = panel["videoId"].string, YouTube.isRealVideo(panel) { return id }
                }
            }
            if let own = json.findAll("playlistPanelVideoRenderer").first(where: { $0["videoId"].string == song.id }),
               YouTube.isRealVideo(own) {
                return song.id
            }
        }
        // nothing paired: look for it by name, score every result and only take a clear winner
        let lead = ArtistParse.leadArtist(song.artist)
        guard !YouTube.plain(song.title).isEmpty,
              let json = try? await post("search", client: .web, body: ["query": "\(song.title) \(lead) official video",
                                                                       "params": YouTube.videosFilter]) else { return nil }
        let ranked = YouTube.songs(in: json).prefix(12)
            .map { ($0, YouTube.videoScore($0, for: song)) }
            .filter { $0.1 >= 60 }
            .sorted { $0.1 > $1.1 }
        return ranked.first?.0.id
    }

    /// how well a search result fits as a song's music video, 0 to about 130: the title and artist must line up,
    /// "official" and the artist's own channel count up, covers, live takes, lyric videos and edits count down
    static func videoScore(_ candidate: Song, for song: Song) -> Int {
        let wanted = plain(song.title)
        let title = plain(candidate.title)
        let channel = plain(candidate.artist)
        let artist = plain(ArtistParse.leadArtist(song.artist))
        guard !wanted.isEmpty, !title.isEmpty else { return 0 }
        var score = 0
        if title == wanted || title == "\(artist) \(wanted)" || title == "\(wanted) \(artist)" {
            score += 60
        } else if title.contains(wanted) {
            score += 45
        } else {
            // most of the song's words are there
            let words = Set(wanted.split(separator: " "))
            let have = Set(title.split(separator: " "))
            let share = Double(words.intersection(have).count) / Double(max(words.count, 1))
            if share < 0.75 { return 0 }
            score += Int(share * 35)
        }
        if !artist.isEmpty {
            if channel.contains(artist) || artist.contains(channel) && !channel.isEmpty { score += 35 }
            else if title.contains(artist) { score += 25 }
            else { score -= 30 }
        }
        let raw = candidate.title.lowercased()
        let rawChannel = candidate.artist.lowercased()
        if raw.contains("official video") || raw.contains("official music video") { score += 20 }
        else if raw.contains("official") { score += 8 }
        if rawChannel.hasSuffix("vevo") { score += 15 }
        // the kinds of uploads that are the wrong video, unless the song itself is one of them
        let own = song.title.lowercased()
        for bad in ["cover", "live", "lyric", "lyrics", "karaoke", "reaction", "remix", "sped up", "slowed", "nightcore",
                    "8d", "instrumental", "visualizer", "visualiser", "audio", "fan made", "fanmade", "tutorial", "edit",
                    "extended", "1 hour", "loop", "shorts"] where raw.contains(bad) && !own.contains(bad) {
            score -= bad == "audio" || bad == "visualizer" || bad == "visualiser" ? 15 : 40
        }
        // a music video runs a little longer than the song, rarely shorter or minutes off
        if song.duration > 0, candidate.duration > 0 {
            let diff = candidate.duration - song.duration
            if diff < -20 || diff > 150 { score -= 25 } else if abs(diff) <= 30 { score += 10 }
        }
        return score
    }

    /// a real video, not a song's still picture ("ATV" is YouTube Music's name for a plain audio track)
    private static func isRealVideo(_ panel: J) -> Bool {
        guard let type = panel.first("musicVideoType").string else { return false }
        return type != "MUSIC_VIDEO_TYPE_ATV" && type != "MUSIC_VIDEO_TYPE_PODCAST_EPISODE"
    }

    /// lowercased, without brackets like "(Official Video)" and without punctuation, for comparing names
    static func plain(_ text: String) -> String {
        var out = text.lowercased()
        for (open, close) in [("(", ")"), ("[", "]")] {
            while let start = out.range(of: open), let end = out.range(of: close, range: start.upperBound..<out.endIndex) {
                out.removeSubrange(start.lowerBound..<end.upperBound)
            }
        }
        out = String(out.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == " " })
        return out.split(separator: " ").joined(separator: " ")
    }

    /// a link to the whole video, picture and sound, for the Video switch
    func videoStream(for videoId: String) async throws -> Stream {
        var reason = "This video can't be played right now"
        // the iPhone client's HLS link picks the size that suits the connection by itself
        for client in [Client.ios, .visionOS, .visionOSNew, .iosMusic] {
            if client.musicOrigin { await ensureVisitorId() }
            do {
                let json = try await post("player", client: client, body: [
                    "videoId": videoId,
                    "contentCheckOk": true,
                    "racyCheckOk": true,
                ])
                let status = json["playabilityStatus"]["status"].string ?? ""
                guard status == "OK" else {
                    reason = json["playabilityStatus"]["reason"].string ?? reason
                    continue
                }
                if let hls = json["streamingData"]["hlsManifestUrl"].string.flatMap({ URL(string: $0) }) {
                    return Stream(url: hls, userAgent: client.userAgent, client: client.tag, isHLS: true)
                }
                // otherwise a single file with picture and sound together: 720p when there is one, else 360p
                let both = json["streamingData"]["formats"].array.filter { $0["url"].string != nil }
                let best = both.first { $0["itag"].int == 22 } ?? both.first { $0["itag"].int == 18 } ?? both.first
                if let link = best?["url"].string, let url = URL(string: YouTube.withPlaybackNonce(link)) {
                    return Stream(url: url, userAgent: client.userAgent, client: client.tag)
                }
            } catch {
                reason = error.localizedDescription
            }
        }
        throw YouTubeError.noStream(reason)
    }

    // MARK: - playable link

    /// Settings → Playback → Best quality: the highest bitrate YouTube offers, and your YouTube Music sign-in first when
    /// you have one (Premium accounts get 256k instead of 128k)
    static let bestQualityKey = "rp.bestQuality"
    static var bestQuality: Bool { tier == .best }

    /// Settings → Playback → On mobile data: the same as on Wi-Fi, or a lighter one so songs use less data
    static let mobileQualityKey = "rp.mobileQuality"

    enum Tier: String {
        /// the highest bitrate there is, the usual 128k, and the small 48k one
        case best, usual, light
    }

    /// what songs are asked for in right now, on the network the phone is on
    static var tier: Tier {
        let defaults = UserDefaults.standard
        if NetworkNow.onMobileData, let picked = Tier(rawValue: defaults.string(forKey: mobileQualityKey) ?? "") { return picked }
        return defaults.object(forKey: bestQualityKey) as? Bool ?? true ? .best : .usual
    }

    /// `borrowProxy`: false leaves the proxy out of it, for when another upload is tried first (StandIns)
    func stream(for videoId: String, skipping: Set<String> = [], borrowProxy: Bool = true) async throws -> Stream {
        do {
            return try await streamDirect(for: videoId, skipping: skipping)
        } catch YouTubeError.noStream(let reason) where borrowProxy && YouTube.isRegionBlock(reason) && AppProxy.standby != nil {
            // blocked where you are: this one song goes through your proxy (Proxy → Only for blocked songs)
            await AppLog.note("blocked in this country, asking through the proxy")
            var proxied = try await streamOnce(for: videoId, skipping: [], viaProxy: true)
            proxied.proxied = true
            return proxied
        }
    }

    /// "The uploader has not made this video available in your country" and friends
    static func isRegionBlock(_ reason: String) -> Bool {
        let text = reason.lowercased()
        return text.contains("country") || text.contains("your region") || text.contains("not available in your")
            || text.contains("isn't available in") || text.contains("is not available in")
    }

    private func streamDirect(for videoId: String, skipping: Set<String>) async throws -> Stream {
        if YouTube.bestQuality, YouTubeKeychain.read() != nil,
           let stream = await quickly(4, { try? await self.streamOnce(for: videoId, skipping: skipping, signed: true) }) {
            return stream
        }
        do {
            return try await hedged(for: videoId, skipping: skipping)
        } catch YouTubeError.noStream(let reason) where YouTube.isBotCheck(reason) {
            // signed in to YouTube Music: ask again as that account, which YouTube doesn't bot-check
            if YouTubeKeychain.read() != nil {
                await AppLog.note("bot check hit, trying signed in")
                if let stream = try? await streamOnce(for: videoId, skipping: skipping, signed: true) { return stream }
            }
            // YouTube flagged our visitor id: drop it, get a fresh one, wait a moment and try once more
            await AppLog.note("bot check hit, getting a fresh visitor id")
            visitorData = nil
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await ensureVisitorId()
            return try await streamOnce(for: videoId, skipping: skipping)
        }
    }

    /// the answer when it comes within so many seconds, else nil
    private func quickly<T: Sendable>(_ seconds: Double, _ ask: @escaping @Sendable () async -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group -> T? in
            group.addTask { await ask() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// Asks the usual first player, and when it hasn't answered after a moment, the next one too, then takes whichever
    /// link comes first. One slow or stuck answer used to hold a song on "Loading" for up to 15 seconds.
    private func hedged(for videoId: String, skipping: Set<String>) async throws -> Stream {
        let lead = lastGoodClient.flatMap { skipping.contains($0) ? nil : $0 }
            ?? Client.playback.first(where: { !skipping.contains($0.tag) })?.tag
        guard let lead else { return try await streamOnce(for: videoId, skipping: skipping) }
        let results = await withTaskGroup(of: (Bool, Result<Stream, Error>).self) { group -> [(Bool, Result<Stream, Error>)] in
            group.addTask {
                do { return (true, .success(try await self.streamOnce(for: videoId, skipping: skipping))) }
                catch { return (true, .failure(error)) }
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if Task.isCancelled { return (false, .failure(CancellationError())) }
                do { return (false, .success(try await self.streamOnce(for: videoId, skipping: skipping.union([lead])))) }
                catch { return (false, .failure(error)) }
            }
            var seen: [(Bool, Result<Stream, Error>)] = []
            for await answer in group {
                seen.append(answer)
                if case .success = answer.1 {
                    group.cancelAll()
                    break
                }
            }
            return seen
        }
        for answer in results {
            if case .success(let stream) = answer.1 { return stream }
        }
        // both failed: the first one's reason, it tried every player
        if let first = results.first(where: { $0.0 }), case .failure(let error) = first.1 { throw error }
        if let any = results.first, case .failure(let error) = any.1 { throw error }
        throw YouTubeError.noStream("This song can't be played right now")
    }

    /// "Sign in to confirm you're not a bot" and friends
    static func isBotCheck(_ reason: String) -> Bool {
        let text = reason.lowercased()
        return text.contains("not a bot") || text.contains("confirm you")
    }

    private func streamOnce(for videoId: String, skipping: Set<String>, signed: Bool = false, viaProxy: Bool = false) async throws -> Stream {
        var reason = "This song can't be played right now"
        var sawBotCheck = false
        var sawRegionBlock = false
        // the client that worked last time goes first
        var order = Client.playback
        if let good = lastGoodClient, let i = order.firstIndex(where: { $0.tag == good }), i > 0 {
            order.insert(order.remove(at: i), at: 0)
        }
        for client in order where !skipping.contains(client.tag) {
            // the sign-in cookies only belong on music.youtube.com
            if signed && !client.musicOrigin { continue }
            if client.musicOrigin { await ensureVisitorId() }
            do {
                let json = try await post("player", client: client, body: [
                    "videoId": videoId,
                    "contentCheckOk": true,
                    "racyCheckOk": true,
                ], signed: signed, viaProxy: viaProxy)
                let status = json["playabilityStatus"]["status"].string ?? ""
                guard status == "OK" else {
                    reason = json["playabilityStatus"]["reason"].string ?? reason
                    if YouTube.isBotCheck(reason) { sawBotCheck = true }
                    if YouTube.isRegionBlock(reason) { sawRegionBlock = true }
                    await AppLog.note("\(client.tag) said \(status): \(reason)")
                    continue
                }
                let formats = json["streamingData"]["adaptiveFormats"].array
                // AAC in mp4 is what iPhones play natively; 140 is the usual 128k one
                let audio = formats.filter { ($0["mimeType"].string ?? "").hasPrefix("audio/mp4") && $0["url"].string != nil }
                let highest = audio.max { ($0["bitrate"].int ?? 0) < ($1["bitrate"].int ?? 0) }
                let tier = YouTube.tier
                let usual = audio.first { $0["itag"].int == 140 } ?? highest
                let lightest = audio.min { ($0["bitrate"].int ?? 0) < ($1["bitrate"].int ?? 0) }
                let best = tier == .best ? highest : tier == .usual ? usual : lightest
                let hls = json["streamingData"]["hlsManifestUrl"].string.flatMap { URL(string: $0) }
                let length = YouTube.realLength(of: best, in: json)
                // the iPhone client's direct links can be refused without extra tokens; its HLS ones play fine
                // with a proxy on, a one-file song is wanted: only those can be sent through it
                if client.name == "IOS", let hls, !AppProxy.isOn, !viaProxy {
                    let audioOnly = await audioPlaylist(in: hls, userAgent: client.userAgent)
                    lastGoodClient = client.tag
                    return Stream(url: audioOnly ?? hls, userAgent: client.userAgent, client: client.tag, isHLS: true, length: length,
                                  quality: "AAC")
                }
                if let link = best?["url"].string, let url = URL(string: YouTube.withPlaybackNonce(link)) {
                    if !viaProxy { lastGoodClient = client.tag }
                    return Stream(url: url, userAgent: client.userAgent, client: client.tag, length: length,
                                  quality: YouTube.qualityLabel(of: best))
                }
                if let hls {
                    let audioOnly = await audioPlaylist(in: hls, userAgent: client.userAgent)
                    return Stream(url: audioOnly ?? hls, userAgent: client.userAgent, client: client.tag, isHLS: true, length: length,
                                  quality: "AAC")
                }
                await AppLog.note("\(client.tag) gave no playable audio")
            } catch {
                reason = error.localizedDescription
                await AppLog.note("\(client.tag) failed: \(reason)")
            }
        }
        if sawBotCheck && !YouTube.isBotCheck(reason) { reason = "Sign in to confirm you’re not a bot" }
        // one client saying "not in your country" is the real reason, even when a later one just failed
        if sawRegionBlock && !YouTube.isRegionBlock(reason) { reason = "This song isn't available in your country" }
        throw YouTubeError.noStream(reason)
    }

    /// the real bitrate YouTube reports for the file, e.g. "AAC 129k"; just "AAC" when it doesn't say
    static func qualityLabel(of format: J?) -> String {
        guard let bits = format?["averageBitrate"].int ?? format?["bitrate"].int, bits > 0 else { return "AAC" }
        return "AAC \(Int((Double(bits) / 1000).rounded()))k"
    }

    /// How long a song's audio really is, from the numbers YouTube sends with it: the audio file's own length, else
    /// the video's. The phone works the length out from the file itself and that guess can run long, which left songs
    /// sitting in silence at the end waiting for a finish that never came.
    static func realLength(of format: J?, in json: J) -> Double? {
        let audio = json["streamingData"]["adaptiveFormats"].array.first(where: { ($0["mimeType"].string ?? "").hasPrefix("audio/") })
        if let ms = format?["approxDurationMs"].double ?? audio?["approxDurationMs"].double, ms > 1000 {
            return ms / 1000
        }
        if let seconds = json["videoDetails"]["lengthSeconds"].double, seconds > 1 {
            return seconds
        }
        return nil
    }

    /// a plain audio file link (not HLS) that can be saved to the phone in pieces
    struct DownloadLink: Sendable {
        var url: URL
        var userAgent: String
        var client: String
        var size: Int64?
        /// asked for through the proxy, so the file has to come through it too
        var proxied = false
    }

    func downloadLink(for videoId: String, skipping: Set<String> = [], viaProxy: Bool = false) async throws -> DownloadLink {
        var reason = "This song can't be downloaded right now"
        var sawRegionBlock = false
        // the visionOS clients hand out plain links that work without extra tokens; VR links stop after a few seconds now
        for client in [Client.visionOS, .visionOSNew, .iosMusic, .vr] where !skipping.contains(client.tag) {
            if client.musicOrigin { await ensureVisitorId() }
            do {
                let json = try await post("player", client: client, body: [
                    "videoId": videoId,
                    "contentCheckOk": true,
                    "racyCheckOk": true,
                ], viaProxy: viaProxy)
                let status = json["playabilityStatus"]["status"].string ?? ""
                guard status == "OK" else {
                    reason = json["playabilityStatus"]["reason"].string ?? reason
                    if YouTube.isRegionBlock(reason) { sawRegionBlock = true }
                    continue
                }
                let audio = json["streamingData"]["adaptiveFormats"].array
                    .filter { ($0["mimeType"].string ?? "").hasPrefix("audio/mp4") && $0["url"].string != nil }
                let best = audio.first { $0["itag"].int == 140 }
                    ?? audio.max { ($0["bitrate"].int ?? 0) < ($1["bitrate"].int ?? 0) }
                if let link = best?["url"].string, let url = URL(string: YouTube.withPlaybackNonce(link)) {
                    let size = best?["contentLength"].string.flatMap { Int64($0) }
                    return DownloadLink(url: url, userAgent: client.userAgent, client: client.tag, size: size, proxied: viaProxy)
                }
            } catch {
                reason = error.localizedDescription
            }
        }
        if sawRegionBlock && !YouTube.isRegionBlock(reason) { reason = "This song isn't available in your country" }
        throw YouTubeError.noStream(reason)
    }

    /// the signed-in account's name, for the Settings row
    func accountName() async -> String? {
        guard let json = try? await post("account/account_menu", client: .web, body: [:], signed: true) else { return nil }
        let header = json["actions"][0]["openPopupAction"]["popup"]["multiPageMenuRenderer"]["header"]["activeAccountHeaderRenderer"]
        return header["accountName"]["runs"][0]["text"].string
    }

    /// the visionOS clients only answer with plain links once YouTube knows this app as a visitor;
    /// any small YouTube Music request hands one out, so ask for one before the first song
    private func ensureVisitorId() async {
        guard visitorData == nil else { return }
        _ = try? await post("music/get_search_suggestions", client: .web, body: ["input": "a"])
        await AppLog.note(visitorData == nil ? "no visitor id from YouTube" : "got a visitor id")
    }

    /// a random "playback nonce" on the link, the way YouTube's own players mark each playback
    static func withPlaybackNonce(_ link: String) -> String {
        guard !link.contains("cpn="), link.contains("googlevideo.com") else { return link }
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        let nonce = String((0..<16).map { _ in alphabet.randomElement()! })
        return link + (link.contains("?") ? "&" : "?") + "cpn=" + nonce
    }

    /// YouTube's HLS lists video and audio separately; this finds the best audio-only one so no video is downloaded
    private func audioPlaylist(in master: URL, userAgent: String) async -> URL? {
        var request = URLRequest(url: master)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let result = try? await session.data(for: request), let text = String(data: result.0, encoding: .utf8) else { return nil }
        return YouTube.bestAudio(inManifest: text, relativeTo: master)
    }

    /// One picture size of a video in its HLS link: its quality tier (the 1080 in "1080p"), the kind of video it is,
    /// how heavy it is, and its own link.
    struct VideoVariant: Sendable, Equatable {
        enum Codec: String, Sendable {
            case avc, hevc, av1, vp9, other
        }

        let tier: Int
        let codec: Codec
        let bandwidth: Int
        let url: URL
    }

    /// every picture size in a video's HLS link
    func videoVariants(in master: URL, userAgent: String) async -> [VideoVariant] {
        var request = URLRequest(url: master)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let result = try? await session.data(for: request), let text = String(data: result.0, encoding: .utf8) else { return [] }
        return YouTube.videoVariants(inManifest: text, relativeTo: master)
    }

    static let qualityTiers = [144, 240, 360, 480, 720, 1080, 1440, 2160, 4320]

    /// YouTube's name for a picture size: a wide film at 1920 x 800 is still 1080p, and an upright video goes by its width
    static func tier(width: Int, height: Int) -> Int {
        let size = max(min(width, height), max(width, height) * 9 / 16)
        return qualityTiers.min { abs($0 - size) < abs($1 - size) } ?? size
    }

    static func videoVariants(inManifest text: String, relativeTo master: URL) -> [VideoVariant] {
        func attribute(_ name: String, in line: String) -> String? {
            // after a ":" or ",", so BANDWIDTH doesn't find AVERAGE-BANDWIDTH
            guard let match = line.range(of: "(?:^|[:,])\(name)=(\"[^\"]*\"|[^,]*)", options: .regularExpression) else { return nil }
            let value = line[match].drop { $0 != "=" }.dropFirst()
            return value.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        let lines = text.components(separatedBy: .newlines)
        var variants: [VideoVariant] = []
        for (i, line) in lines.enumerated() where line.hasPrefix("#EXT-X-STREAM-INF:") {
            guard let size = attribute("RESOLUTION", in: line)?.split(separator: "x").compactMap({ Int($0) }), size.count == 2,
                  let link = lines[(i + 1)...].first(where: { !$0.isEmpty && !$0.hasPrefix("#") }),
                  let url = URL(string: link, relativeTo: master)?.absoluteURL else { continue }
            let codecs = (attribute("CODECS", in: line) ?? "").lowercased()
            let codec: VideoVariant.Codec
            if codecs.contains("avc1") || codecs.contains("avc3") {
                codec = .avc
            } else if ["hvc1", "hev1", "dvh1", "dvhe"].contains(where: { codecs.contains($0) }) {
                codec = .hevc
            } else if codecs.contains("av01") {
                codec = .av1
            } else if codecs.contains("vp09") || codecs.contains("vp9") {
                codec = .vp9
            } else {
                codec = .other
            }
            let bandwidth = Int(attribute("BANDWIDTH", in: line) ?? "") ?? 0
            variants.append(VideoVariant(tier: tier(width: size[0], height: size[1]), codec: codec, bandwidth: bandwidth, url: url))
        }
        return variants
    }

    static func bestAudio(inManifest text: String, relativeTo master: URL) -> URL? {
        let lines = text.components(separatedBy: .newlines).filter { $0.hasPrefix("#EXT-X-MEDIA:") && $0.contains("TYPE=AUDIO") }
        func uri(_ line: String) -> URL? {
            guard let start = line.range(of: "URI=\"") else { return nil }
            let rest = line[start.upperBound...]
            guard let end = rest.firstIndex(of: "\"") else { return nil }
            return URL(string: String(rest[..<end]), relativeTo: master)?.absoluteURL
        }
        // 234 is the 128k AAC track, 233 the 48k one
        let light = tier == .light ? lines.first { $0.contains("GROUP-ID=\"233\"") } : nil
        let preferred = light ?? lines.first { $0.contains("GROUP-ID=\"234\"") && $0.contains("DEFAULT=YES") }
            ?? lines.first { $0.contains("GROUP-ID=\"234\"") }
            ?? lines.last
        return preferred.flatMap { uri($0) }
    }

    // MARK: - reading YouTube's answers

    static func songs(in json: J) -> [Song] {
        json.findAll("musicResponsiveListItemRenderer").compactMap { listSong($0) }
    }

    static func unique(_ songs: [Song]) -> [Song] {
        var seen = Set<String>()
        return songs.filter { seen.insert($0.id).inserted }
    }

    private static func thumbnail(_ node: J) -> String? {
        node.first("thumbnails").array.last?["url"].string
    }

    /// a row in search results, albums and playlists
    static func listSong(_ r: J) -> Song? {
        let columns = r["flexColumns"].array.map { $0["musicResponsiveListItemFlexColumnRenderer"]["text"] }
        guard let titleColumn = columns.first else { return nil }
        let videoId = r["playlistItemData"]["videoId"].string
            ?? titleColumn.runs.first?["navigationEndpoint"]["watchEndpoint"]["videoId"].string
            ?? r["overlay"].first("watchEndpoint")["videoId"].string
        guard let id = videoId, !id.isEmpty else { return nil }
        let title = titleColumn.runsText
        guard !title.isEmpty else { return nil }

        var runs: [J] = []
        for column in columns.dropFirst() {
            if !runs.isEmpty { runs.append(J(["text": " • "])) }
            runs.append(contentsOf: column.runs)
        }
        var info = meta(runs)
        if info.duration == 0 {
            let fixed = r["fixedColumns"][0]["musicResponsiveListItemFixedColumnRenderer"]["text"].runsText
            info.duration = Song.seconds(fixed) ?? 0
        }
        return Song(id: id, title: title, artist: info.artist, album: info.album,
                    artwork: thumbnail(r["thumbnail"]), duration: info.duration)
    }

    /// a row in the radio queue
    static func panelSong(_ r: J) -> Song? {
        guard let id = r["videoId"].string, !id.isEmpty else { return nil }
        let title = r["title"].runsText
        guard !title.isEmpty else { return nil }
        var info = meta(r["longBylineText"].runs)
        if info.artist.isEmpty { info.artist = r["shortBylineText"].runsText }
        let length = Song.seconds(r["lengthText"].runsText) ?? info.duration
        return Song(id: id, title: title, artist: info.artist, album: info.album,
                    artwork: thumbnail(r["thumbnail"]), duration: length)
    }

    /// pulls the artist, album and length out of a "Song • Artist • Album • 3:20" line
    static func meta(_ runs: [J]) -> (artist: String, album: String?, duration: Int) {
        var segments: [[J]] = [[]]
        for run in runs {
            let text = run["text"].string ?? ""
            if text.trimmingCharacters(in: .whitespaces) == "•" {
                segments.append([])
            } else {
                segments[segments.count - 1].append(run)
            }
        }
        var artist = ""
        var album: String?
        var duration = 0
        for (index, segment) in segments.enumerated() where !segment.isEmpty {
            let text = segment.compactMap { $0["text"].string }.joined().trimmingCharacters(in: .whitespaces)
            if text.isEmpty { continue }
            let page = segment.compactMap {
                $0["navigationEndpoint"]["browseEndpoint"]["browseEndpointContextSupportedConfigs"]["browseEndpointContextMusicConfig"]["pageType"].string
            }.first
            if let seconds = Song.seconds(text) { duration = seconds; continue }
            if page == "MUSIC_PAGE_TYPE_ALBUM" { album = text; continue }
            if index == 0 && typeWords.contains(text) { continue }
            if page == "MUSIC_PAGE_TYPE_ARTIST" || page == "MUSIC_PAGE_TYPE_USER_CHANNEL" {
                if artist.isEmpty { artist = text }
                continue
            }
            let lower = text.lowercased()
            if lower.hasSuffix("views") || lower.hasSuffix("plays") || lower.contains("monthly") || lower.hasSuffix("listeners") { continue }
            // upload dates ("9h ago", "Apr 28, 2023") aren't names
            if lower.hasSuffix(" ago") || (text.contains(",") && text.last?.isNumber == true) { continue }
            if artist.isEmpty { artist = text }
        }
        return (artist, album, duration)
    }

    static func shelves(in json: J) -> [Shelf] {
        json.findAll("musicCarouselShelfRenderer").compactMap { shelf in
            let title = shelf["header"]["musicCarouselShelfBasicHeaderRenderer"]["title"].runsText
            let items: [ShelfItem] = shelf["contents"].array.compactMap { item in
                if item["musicResponsiveListItemRenderer"].exists {
                    return listSong(item["musicResponsiveListItemRenderer"]).map { ShelfItem.song($0) }
                }
                if item["musicTwoRowItemRenderer"].exists {
                    return twoRow(item["musicTwoRowItemRenderer"])
                }
                return nil
            }
            guard !title.isEmpty, !items.isEmpty else { return nil }
            return Shelf(title: title, items: items)
        }
    }

    /// a square card on the home page: a song, an album or a playlist
    static func twoRow(_ r: J) -> ShelfItem? {
        let title = r["title"].runsText
        guard !title.isEmpty else { return nil }
        let subtitleRuns = r["subtitle"].runs
        let art = thumbnail(r["thumbnailRenderer"])
        let nav = r["navigationEndpoint"]
        if let videoId = nav["watchEndpoint"]["videoId"].string {
            let info = meta(subtitleRuns)
            return .song(Song(id: videoId, title: title, artist: info.artist, album: info.album, artwork: art, duration: info.duration))
        }
        guard let browseId = nav["browseEndpoint"]["browseId"].string else { return nil }
        let page = nav["browseEndpoint"]["browseEndpointContextSupportedConfigs"]["browseEndpointContextMusicConfig"]["pageType"].string ?? ""
        let isList = page == "MUSIC_PAGE_TYPE_ALBUM" || page == "MUSIC_PAGE_TYPE_PLAYLIST" || browseId.hasPrefix("VL") || browseId.hasPrefix("MPRE")
        guard isList else { return nil }
        var subtitle = subtitleRuns.compactMap { $0["text"].string }.joined()
        // "Album • Artist" reads better as just "Artist"
        for kind in ["Album", "Single", "EP", "Playlist"] where subtitle.hasPrefix(kind + " • ") {
            subtitle = String(subtitle.dropFirst(kind.count + 3))
        }
        return .list(MusicList(id: browseId, title: title, subtitle: subtitle, artwork: art))
    }
}
