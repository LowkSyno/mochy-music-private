import Foundation
import Observation
import UIKit

/// Someone's friends profile: the name friends search for and the code they share.
struct Profile: Hashable, Identifiable {
    let id: String
    var username: String
    var displayName: String = ""
    var friendCode: String
    var avatarAt: String? = nil
    var badge: String? = nil

    var name: String { displayName.isEmpty ? username : displayName }
    var isOwner: Bool { badge == "owner" }
    /// the link inside your QR code; the Android app opens the same link
    var addLink: String { "replay://add/\(friendCode)" }
    var inviteText: String { "Add me on Re:Play 🎧 my code is \(friendCode)\n\(addLink)" }
}

extension Profile {
    init?(_ json: J) {
        guard let id = json["id"].string, let username = json["username"].string, let code = json["friend_code"].string else { return nil }
        self.init(id: id, username: username, displayName: json["display_name"].string ?? "", friendCode: code,
                  avatarAt: json["avatar_at"].string, badge: json["badge"].string)
    }
}

/// What a friend is up to right now, as the server last heard it.
struct Presence: Hashable {
    var userId: String
    var status: String
    var songId: String?
    var songTitle: String?
    var songArtist: String?
    var songArtwork: String?
    /// the listen together room they're hosting, if any
    var jamCode: String?
    var updatedAt: Date?

    init?(_ json: J) {
        guard let id = json["user_id"].string else { return nil }
        userId = id
        status = json["status"].string ?? "offline"
        songId = json["song_id"].string
        songTitle = json["song_title"].string
        songArtist = json["song_artist"].string
        songArtwork = json["song_artwork"].string
        jamCode = json["jam_code"].string.flatMap { $0.isEmpty ? nil : $0 }
        updatedAt = Presence.date(json["updated_at"].string)
    }

    /// server times look like 2026-12-11T05:32:10.123456+00:00; the fraction is dropped so any length parses
    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let plain = text.replacingOccurrences(of: "\\.[0-9]+", with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: plain)
    }
}

struct Friend: Identifiable, Hashable {
    var profile: Profile
    var presence: Presence?
    /// when you two became friends (when the request was sent)
    var since: Date?

    var id: String { profile.id }

    /// someone whose app stopped checking in a while ago reads as offline, whatever they last said
    var shownStatus: String {
        guard let presence, let seen = presence.updatedAt else { return "offline" }
        return Date().timeIntervalSince(seen) > 6 * 60 ? "offline" : presence.status
    }

    var listening: Song? {
        guard shownStatus != "offline", let p = presence, let id = p.songId, let title = p.songTitle else { return nil }
        return Song(id: id, title: title, artist: p.songArtist ?? "", artwork: p.songArtwork)
    }

    /// "seen 5m ago" for friends whose app went quiet; nil when they chose to look offline
    var lastSeen: String? {
        guard shownStatus == "offline", let p = presence, p.status != "offline", let seen = p.updatedAt else { return nil }
        let minutes = Int(Date().timeIntervalSince(seen) / 60)
        if minutes < 60 { return "seen \(max(minutes, 1))m ago" }
        if minutes < 60 * 24 { return "seen \(minutes / 60)h ago" }
        return "seen \(minutes / (60 * 24))d ago"
    }
}

struct FriendRequest: Identifiable, Hashable {
    var profile: Profile
    var incoming: Bool
    var id: String { profile.id }
}

struct IncomingReaction: Identifiable, Equatable {
    let id = UUID()
    var friendId: String
    var name: String
    var emoji: String
    var song: String?
}

struct BoardEntry: Identifiable, Hashable {
    var userId: String
    var name: String
    var minutes: Int
    var rank: Int
    var lastRank: Int?
    var isMe: Bool
    var owner: Bool
    var id: String { userId }
}

enum FriendsState: Equatable {
    /// this build has no server keys
    case off
    case connecting
    case needsProfile
    case ready
    case failed(String)
}

/// Friends, made to match the Android app exactly: same accounts, same friend codes, same statuses,
/// same reactions, so iPhone and Android friends see each other.
@MainActor
@Observable
final class Social {
    static let shared = Social()

    static let reactions = ["🔥", "😭", "🥹", "🙏", "💀", "🎧"]
    struct StatusOption: Hashable {
        let wire: String
        let label: String
    }
    static let statuses: [StatusOption] = [
        StatusOption(wire: "online", label: "Online"),
        StatusOption(wire: "idle", label: "Idle"),
        StatusOption(wire: "dnd", label: "Do not disturb"),
        StatusOption(wire: "offline", label: "Appear offline"),
    ]
    static func label(for status: String) -> String {
        statuses.first { $0.wire == status }?.label ?? "Offline"
    }
    private static let profileColumns = "id,username,display_name,friend_code,avatar_at,badge"
    private static let codeLetters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    private(set) var state: FriendsState = .connecting
    private(set) var me: Profile?
    private(set) var friends: [Friend] = []
    private(set) var requests: [FriendRequest] = []
    /// profile pictures as small jpegs, by user id
    private(set) var avatars: [String: Data] = [:]
    /// friends' card looks by their id, as CardLook.from(wire:) reads them; missing until they pick one
    private(set) var cards: [String: String] = [:]
    /// friends' profile showcases (favorites, profile song, badges, name style), the same "showcase" column Android uses
    private(set) var showcases: [String: Showcase] = [:]
    private(set) var board: [BoardEntry] = []
    private(set) var lastReaction: IncomingReaction?
    private(set) var status: String = UserDefaults.standard.string(forKey: "rp.status") ?? "online"
    private(set) var shareListening: Bool = UserDefaults.standard.object(forKey: "rp.shareListening") as? Bool ?? true

    @ObservationIgnored private var api: Supabase?
    @ObservationIgnored private var live: Realtime?
    @ObservationIgnored private var liveToken: String?
    @ObservationIgnored private var heartbeat: Task<Void, Never>?
    /// re-reads friends' statuses every so often, so a dropped live connection can't leave one stuck on an old song
    @ObservationIgnored private var statusWatch: Task<Void, Never>?
    /// one status send at a time: two at once could land out of order and leave friends seeing the older song
    @ObservationIgnored private var sending = false
    @ObservationIgnored private var sendAgain = false
    @ObservationIgnored private var sendAgainForced = false
    @ObservationIgnored private var refreshSoon: Task<Void, Never>?
    @ObservationIgnored private var playing: Song?
    @ObservationIgnored private var lastPlayingAt = Date()
    @ObservationIgnored private var lastSent: String?
    @ObservationIgnored private var loadedOnce = false
    @ObservationIgnored private var starting = false
    @ObservationIgnored private var avatarVersions: [String: String] = [:]
    @ObservationIgnored private var reactionSentAt: [String: Date] = [:]
    @ObservationIgnored private var songSentAt: [String: Date] = [:]
    @ObservationIgnored private var bannerSend: Task<Void, Never>?
    @ObservationIgnored private var cardSend: Task<Void, Never>?
    @ObservationIgnored private var showcaseSend: Task<Void, Never>?

    private init() {}

    var pendingIncoming: [FriendRequest] { requests.filter(\.incoming) }
    var online: [Friend] { friends.filter { $0.shownStatus != "offline" } }
    var listeningNow: [Friend] { friends.filter { $0.listening != nil } }

    // MARK: - connecting

    #if DEBUG && targetEnvironment(simulator)
    /// made-up friends for the build's screenshots; never on a phone, and nothing goes to the server
    private func demo() async {
        let songs = (try? await YouTube.shared.search("the weeknd")) ?? []
        let more = (try? await YouTube.shared.search("sza")) ?? []
        guard songs.count > 5, more.count > 3 else { return }
        func person(_ id: String, _ name: String) -> Profile { Profile(id: id, username: name.lowercased(), displayName: name, friendCode: "RP-\(id.uppercased())1234") }
        func up(_ id: String, _ song: Song?) -> Presence? {
            var json: [String: Any] = ["user_id": id, "status": "online", "updated_at": ISO8601DateFormatter().string(from: Date())]
            if let song { json["song_id"] = song.id; json["song_title"] = song.title; json["song_artist"] = song.artist; json["song_artwork"] = song.artworkSmall?.absoluteString }
            guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
            return Presence(J(data: data))
        }
        var one = Showcase()
        one.favorites = (songs.prefix(3) + more.prefix(2)).map(ShowcaseSong.init)
        one.nameStyle = "AURORA"
        one.badges = ["first_hour", "day_one", "explorer", "heart_eyes", "squad"]
        one.pinned = ["day_one"]
        one.bio = "Late nights and loud headphones"
        one.banner = "xmas:NorthernLights"
        me = person("me", "Demo")
        friends = [Friend(profile: person("aa", "Nova"), presence: up("aa", songs[0]), since: Date().addingTimeInterval(-47 * 86_400)),
                   Friend(profile: person("bb", "Kai"), presence: up("bb", more[0]), since: Date().addingTimeInterval(-9 * 86_400)),
                   Friend(profile: person("cc", "Remy"), presence: up("cc", nil), since: Date())]
        showcases = ["aa": one]
        board = [BoardEntry(userId: "aa", name: "Nova", minutes: 412, rank: 1, lastRank: 1, isMe: false, owner: false),
                 BoardEntry(userId: "me", name: "Demo", minutes: 377, rank: 2, lastRank: 3, isMe: true, owner: false),
                 BoardEntry(userId: "bb", name: "Kai", minutes: 120, rank: 3, lastRank: 2, isMe: false, owner: false)]
        func taste(_ list: [Song]) -> [TasteSong] { list.map { TasteSong(id: $0.id, title: $0.title, artist: $0.artist, art: $0.artworkSmall?.absoluteString) } }
        demoTastes = ["aa": taste(songs + more), "bb": taste(Array(more + songs.prefix(2)))]
        for song in songs.prefix(6) where !Library.shared.isLiked(song) { Library.shared.toggleLike(song) }
        if Library.shared.playlists.isEmpty { Library.shared.createPlaylist("Night drive", with: Array((songs + more).prefix(12))) }
        state = .ready
    }

    @ObservationIgnored private var demoTastes: [String: [TasteSong]] = [:]
    #endif

    func start() async {
        #if DEBUG && targetEnvironment(simulator)
        if ShotPlan.demoFriends {
            await demo()
            return
        }
        #endif
        guard let config = SupabaseConfig.current else {
            state = .off
            return
        }
        guard !starting, state != .ready else { return }
        starting = true
        defer { starting = false }
        state = .connecting
        let api = self.api ?? Supabase(config: config)
        self.api = api
        do {
            let session = try await api.signIn()
            let rows = try await api.rest("GET", "profiles", ["select": Social.profileColumns, "id": "eq.\(session.userId)"])
            if let mine = Profile(rows[0]) {
                me = mine
                state = .ready
                await afterReady()
            } else {
                state = .needsProfile
            }
        } catch {
            state = .failed(Social.explain(error))
        }
    }

    /// back from the background: catch up, and reconnect if the line dropped
    func appBecameActive() async {
        switch state {
        case .ready:
            await refreshFriends()
            await publish(force: true)
            if live?.isConnected != true { live?.connect() }
        case .failed, .connecting:
            await start()
        default:
            break
        }
    }

    private static func explain(_ error: Error) -> String {
        if error is URLError { return "No internet connection" }
        let text = error.localizedDescription
        if text.lowercased().contains("anonymous") {
            return "Anonymous sign-ins are off on the server. In Supabase: Authentication → Sign In / Providers → turn on \"Allow anonymous sign-ins\"."
        }
        if text.contains("permission denied") {
            return "The server is missing table access. Run the grant lines at the end of backend/supabase/schema.sql."
        }
        return text
    }

    private func afterReady() async {
        if let mine = me { await fetchAvatars(for: [mine]) }
        await refreshFriends()
        await connectLive()
        startHeartbeat()
        startStatusWatch()
        await publish(force: true)
        // your card's finish, if it changed since it was last sent
        await sendCard()
        // your banner, if it changed or never got there
        await sendBanner()
        await sendShowcase()
        await uploadWeeks()
    }

    // MARK: - your profile

    func createProfile(username: String, displayName: String) async -> String? {
        guard let api, let uid = await api.userId else { return "Not connected" }
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.range(of: "^[A-Za-z0-9_.]{3,24}$", options: .regularExpression) != nil else {
            return "3 to 24 letters, numbers, _ or ."
        }
        let display = String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        for _ in 0..<4 {
            let code = Social.newFriendCode()
            do {
                try await api.rest("POST", "profiles", body: ["id": uid, "username": name, "display_name": display, "friend_code": code], prefer: "return=minimal")
                me = Profile(id: uid, username: name, displayName: display, friendCode: code)
                state = .ready
                Haptics.success()
                await afterReady()
                return nil
            } catch {
                let message = error.localizedDescription
                // a taken name won't free itself, a taken code just tries another
                if message.contains("username") { return "That username is taken" }
                if !message.contains("friend_code") { return message }
            }
        }
        return "Couldn't save, try again"
    }

    func setDisplayName(_ name: String) async -> String? {
        guard let api, let mine = me else { return "Not connected" }
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        do {
            try await api.rest("PATCH", "profiles", ["id": "eq.\(mine.id)"], body: ["display_name": clean], prefer: "return=minimal")
            me?.displayName = clean
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// sends a small jpeg of your new profile picture
    func uploadAvatar(_ jpeg: Data) async -> String? {
        guard let api, let mine = me else { return "Not connected" }
        let stamp = ISO8601DateFormatter().string(from: Date())
        do {
            try await api.rest("PATCH", "profiles", ["id": "eq.\(mine.id)"],
                               body: ["avatar": jpeg.base64EncodedString(), "avatar_at": stamp], prefer: "return=minimal")
            avatars[mine.id] = jpeg
            avatarVersions[mine.id] = stamp
            me?.avatarAt = stamp
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private static func newFriendCode() -> String {
        "RP-" + String((0..<5).map { _ in codeLetters.randomElement() ?? "A" })
    }

    // MARK: - friends

    /// sends a request to the person with this code, username or invite link; nil when it worked
    func addFriend(_ input: String) async -> String? {
        guard let api, let mine = me else { return "Friends aren't connected yet" }
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let slash = text.lastIndex(of: "/") { text = String(text[text.index(after: slash)...]) }
        if text.hasPrefix("@") { text.removeFirst() }
        guard !text.isEmpty else { return "Type a code or username" }
        let target: Profile
        do {
            let byCode = try await api.rest("GET", "profiles", ["select": Social.profileColumns, "friend_code": "eq.\(text.uppercased())"])
            if let found = Profile(byCode[0]) {
                target = found
            } else {
                let byName = try await api.rest("GET", "profiles", ["select": Social.profileColumns, "username": "eq.\(text)"])
                guard let found = Profile(byName[0]) else { return "Nobody with that code or name" }
                target = found
            }
        } catch {
            return "Couldn't reach the server"
        }
        if target.id == mine.id { return "That's you 😭" }
        if friends.contains(where: { $0.id == target.id }) { return "You're already friends" }
        // they already asked you: saying hi back accepts it
        if requests.contains(where: { $0.incoming && $0.profile.id == target.id }) { return await accept(target.id) }
        do {
            try await api.rest("POST", "friendships", body: ["requester": mine.id, "addressee": target.id, "status": "pending"], prefer: "return=minimal")
            await refreshFriends()
            return nil
        } catch {
            return "Already sent or already friends"
        }
    }

    func accept(_ fromId: String) async -> String? {
        guard let api, let mine = me else { return "Not connected" }
        do {
            try await api.rest("PATCH", "friendships", ["requester": "eq.\(fromId)", "addressee": "eq.\(mine.id)"],
                               body: ["status": "accepted"], prefer: "return=minimal")
            Haptics.success()
            await refreshFriends()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// unfriends, declines a request, or takes back one you sent
    func remove(_ otherId: String) async {
        guard let api, let mine = me else { return }
        let both = "(and(requester.eq.\(mine.id),addressee.eq.\(otherId)),and(requester.eq.\(otherId),addressee.eq.\(mine.id)))"
        _ = try? await api.rest("DELETE", "friendships", ["or": both], prefer: "return=minimal")
        await refreshFriends()
    }

    func refreshFriends() async {
        guard let api, let mine = me else { return }
        do {
            let links = try await api.rest("GET", "friendships", ["select": "requester,addressee,status,created_at"]).array
            func other(_ link: J) -> String? {
                guard let requester = link["requester"].string, let addressee = link["addressee"].string else { return nil }
                return requester == mine.id ? addressee : requester
            }
            let otherIds = Array(Set(links.compactMap { other($0) }))
            var byId: [String: Profile] = [:]
            if !otherIds.isEmpty {
                let rows = try await api.rest("GET", "profiles", ["select": Social.profileColumns, "id": "in.(\(otherIds.joined(separator: ",")))"]).array
                for row in rows {
                    if let p = Profile(row) { byId[p.id] = p }
                }
            }
            let accepted = links.filter { $0["status"].string == "accepted" }.compactMap { other($0) }.compactMap { byId[$0] }
            var presenceById: [String: Presence] = [:]
            if !accepted.isEmpty {
                let rows = try await api.rest("GET", "presence", ["user_id": "in.(\(accepted.map(\.id).joined(separator: ",")))"]).array
                for row in rows {
                    if let p = Presence(row) { presenceById[p.userId] = p }
                }
            }
            let fresh: [FriendRequest] = links.filter { $0["status"].string == "pending" }.compactMap { link in
                let incoming = link["addressee"].string == mine.id
                guard let id = other(link), let p = byId[id] else { return nil }
                return FriendRequest(profile: p, incoming: incoming)
            }
            // a heads up when someone asks or says yes, but not for what was already there at launch
            if loadedOnce {
                let oldIncoming = Set(requests.filter(\.incoming).map(\.profile.id))
                for request in fresh where request.incoming && !oldIncoming.contains(request.profile.id) {
                    Toaster.shared.show("\(request.profile.name) wants to be friends", icon: "person.crop.circle.badge.plus")
                }
                let oldFriends = Set(friends.map(\.id))
                let oldOutgoing = Set(requests.filter { !$0.incoming }.map(\.profile.id))
                for p in accepted where !oldFriends.contains(p.id) && oldOutgoing.contains(p.id) {
                    Toaster.shared.show("\(p.name) accepted your request", emoji: "🤝")
                }
            }
            loadedOnce = true
            var since: [String: Date] = [:]
            for link in links { if let id = other(link) { since[id] = Presence.date(link["created_at"].string) } }
            friends = Social.sorted(accepted.map { Friend(profile: $0, presence: presenceById[$0.id], since: since[$0.id]) })
            Banners.keepOnly(accepted.map(\.id))
            requests = fresh
            await fetchAvatars(for: Array(byId.values))
            await fetchCards(for: accepted.map(\.id))
            await fetchShowcases(for: accepted.map(\.id))
        } catch {
            AppLog.note("friends refresh failed: \(error.localizedDescription)")
        }
    }

    // listening first, then online, then everyone else, each by name
    private static func sorted(_ list: [Friend]) -> [Friend] {
        func rank(_ f: Friend) -> Int { f.listening != nil ? 0 : (f.shownStatus != "offline" ? 1 : 2) }
        return list.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            return a.profile.username.lowercased() < b.profile.username.lowercased()
        }
    }

    private func scheduleRefresh() {
        refreshSoon?.cancel()
        refreshSoon = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            await self?.refreshFriends()
        }
    }

    // MARK: - card looks, the same "card" column the Android app uses

    /// friends' card finishes; an older server without the column just means plain cards
    private func fetchCards(for ids: [String]) async {
        guard let api, !ids.isEmpty else { return }
        guard let rows = try? await api.rest("GET", "profiles", ["select": "id,card", "id": "in.(\(ids.joined(separator: ",")))"]).array else { return }
        var next: [String: String] = [:]
        for row in rows {
            if let id = row["id"].string, let card = row["card"].string, !card.isEmpty { next[id] = card }
        }
        cards = next
    }

    // MARK: - showcases

    /// friends' showcases; an older server without the column just means none
    private func fetchShowcases(for ids: [String]) async {
        guard let api, !ids.isEmpty else { return }
        guard let rows = try? await api.rest("GET", "profiles", ["select": "id,showcase", "id": "in.(\(ids.joined(separator: ",")))"]).array else { return }
        var next: [String: Showcase] = [:]
        for row in rows {
            guard let id = row["id"].string, let raw = row["showcase"].raw, JSONSerialization.isValidJSONObject(raw),
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let showcase = try? JSONDecoder().decode(Showcase.self, from: data) else { continue }
            next[id] = showcase
        }
        showcases = next
    }

    /// your showcase changed in the editor: sent a moment after you stop changing it
    func showcaseChanged() {
        showcaseSend?.cancel()
        showcaseSend = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await self?.sendShowcase()
        }
    }

    private func sendShowcase() async {
        guard let api, me != nil, let mine = me else { return }
        guard let wire = ShowcaseStore.wire(), wire.count <= 7_500,
              wire != UserDefaults.standard.string(forKey: ShowcaseStore.sentKey),
              let data = wire.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else { return }
        do {
            try await api.rest("PATCH", "profiles", ["id": "eq.\(mine.id)"], body: ["showcase": object], prefer: "return=minimal")
            UserDefaults.standard.set(wire, forKey: ShowcaseStore.sentKey)
        } catch {
            AppLog.note("showcase not sent")
        }
    }

    /// you picked another finish: sent a moment after you stop picking, so trying a few isn't a send each
    func cardChanged() {
        cardSend?.cancel()
        cardSend = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await self?.sendCard()
        }
    }

    private func sendCard() async {
        guard let api, let mine = me else { return }
        let wire = String(CardLook.mine.wire.prefix(40))
        guard wire != UserDefaults.standard.string(forKey: "rp.cardSent") else { return }
        do {
            try await api.rest("PATCH", "profiles", ["id": "eq.\(mine.id)"], body: ["card": wire], prefer: "return=minimal")
            UserDefaults.standard.set(wire, forKey: "rp.cardSent")
        } catch {
            AppLog.note("card look not sent")
        }
    }

    // MARK: - banners

    /// you put another banner on: sent a moment after you stop picking, then friends are told through your showcase
    func bannerChanged() {
        bannerSend?.cancel()
        bannerSend = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await self?.sendBanner()
        }
    }

    private func sendBanner() async {
        guard let api, let mine = me else { return }
        let media = ProfileMedia.shared
        let wire = media.wire ?? ""
        let sent = UserDefaults.standard.string(forKey: ShowcaseStore.bannerSentKey) ?? ""
        guard wire != sent else { return }
        do {
            if BannerWire.isOwn(wire) {
                guard let data = media.banner, data.count <= Banners.maxBytes, let kind = BannerWire.kind(of: data) else { return }
                try await api.putFile("banners/\(mine.id)/banner", data, type: BannerWire.type(of: kind))
            } else if BannerWire.isOwn(sent) {
                try await api.removeFile("banners/\(mine.id)/banner")
            }
            UserDefaults.standard.set(wire, forKey: ShowcaseStore.bannerSentKey)
            await sendShowcase()
        } catch {
            // tried again the next time the app connects
            AppLog.note("banner not sent")
        }
    }

    func loadBanner(of friendId: String, version: String) async -> Data? {
        guard let api, friends.contains(where: { $0.id == friendId }) else { return nil }
        do {
            return try await api.file("banners/\(friendId)/banner", version: version)
        } catch {
            AppLog.note("a friend's banner didn't load")
            return nil
        }
    }

    private func fetchAvatars(for people: [Profile]) async {
        guard let api else { return }
        let stale = people.filter { $0.avatarAt != nil && avatarVersions[$0.id] != $0.avatarAt }
        guard !stale.isEmpty else { return }
        guard let rows = try? await api.rest("GET", "profiles", ["select": "id,avatar", "id": "in.(\(stale.map(\.id).joined(separator: ",")))"]).array else { return }
        var next = avatars
        for row in rows {
            guard let id = row["id"].string else { continue }
            if let encoded = row["avatar"].string, let data = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters) {
                next[id] = data
            } else {
                next[id] = nil
            }
        }
        for p in stale { avatarVersions[p.id] = p.avatarAt }
        avatars = next
    }

    // MARK: - live updates

    private func connectLive() async {
        guard let api, let mine = me, live == nil else { return }
        guard let token = try? await api.accessToken() else { return }
        liveToken = token
        let socket = Realtime(config: api.config, channel: "social-\(mine.id)", token: token) { [weak self] message in
            self?.handle(message)
        }
        live = socket
        socket.connect()
    }

    private func refreshLiveToken() async {
        guard let api, let live, let token = try? await api.accessToken(), token != liveToken else { return }
        liveToken = token
        live.update(token: token)
    }

    private func handle(_ message: J) {
        switch message["event"].string {
        case "broadcast":
            let body = message["payload"]
            if body["event"].string == "react" { received(body["payload"]) }
            if body["event"].string == "song" { receivedSong(body["payload"]) }
        case "postgres_changes":
            let data = message["payload"]["data"]
            switch data["table"].string {
            case "presence":
                guard let row = Presence(data["record"]), friends.contains(where: { $0.id == row.userId }) else { return }
                friends = Social.sorted(friends.map { $0.id == row.userId ? Friend(profile: $0.profile, presence: row, since: $0.since) : $0 })
            case "friendships":
                scheduleRefresh()
            default:
                break
            }
        default:
            break
        }
    }

    private func received(_ body: J) {
        guard let from = body["from"].string, let emoji = body["emoji"].string, Social.reactions.contains(emoji),
              let friend = friends.first(where: { $0.id == from }) else { return }
        let song = body["song"].string.map { String($0.prefix(80)) }
        lastReaction = IncomingReaction(friendId: from, name: friend.profile.name, emoji: emoji, song: song)
        Haptics.thud()
        let title = song.map { "\(friend.profile.name) reacted \(emoji) to \($0)" } ?? "\(friend.profile.name) sent you \(emoji)"
        Toaster.shared.show(title, emoji: emoji, seconds: 3.5)
    }

    /// sends an emoji to a friend; false when it was too soon after the last one or didn't go through
    func react(to friend: Friend, emoji: String) async -> Bool {
        guard let api, let mine = me, Social.reactions.contains(emoji) else { return false }
        if let last = reactionSentAt[friend.id], Date().timeIntervalSince(last) < 2.5 { return false }
        reactionSentAt[friend.id] = Date()
        var payload: [String: Any] = ["from": mine.id, "emoji": emoji]
        if friend.shownStatus != "offline", let song = friend.presence?.songTitle { payload["song"] = song }
        do {
            try await api.broadcast(topic: "social-\(friend.id)", event: "react", payload: payload)
            return true
        } catch {
            AppLog.note("reaction failed: \(error.localizedDescription)")
            return false
        }
    }

    /// a song a friend sent: only from friends, and only real song ids and https pictures
    private func receivedSong(_ body: J) {
        guard let from = body["from"].string, let id = body["id"].string, SongMail.canSend(id),
              let title = body["title"].string, !title.isEmpty,
              let friend = friends.first(where: { $0.id == from }) else { return }
        let art = body["art"].string.flatMap { $0.hasPrefix("https://") && $0.count < 600 ? $0 : nil }
        SongMail.shared.keep(SentSong(from: from, songId: id, title: String(title.prefix(120)),
                                      artist: String((body["artist"].string ?? "").prefix(120)), art: art, at: Date()))
        guard status != "dnd" else { return }
        Haptics.thud()
        Toaster.shared.show("\(friend.profile.name) sent you a song", detail: String(title.prefix(120)), icon: "paperplane.fill",
                            picture: art.flatMap(URL.init(string:)), seconds: 4)
    }

    /// sends a song to a friend whose app is open; false when it was too soon after the last one or didn't go through
    func send(_ song: Song, to friend: Friend) async -> Bool {
        guard let api, let mine = me, SongMail.canSend(song.id) else { return false }
        if let last = songSentAt[friend.id], Date().timeIntervalSince(last) < 4 { return false }
        songSentAt[friend.id] = Date()
        var payload: [String: Any] = ["from": mine.id, "id": song.id, "title": String(song.title.prefix(120)), "artist": String(song.artist.prefix(120))]
        if let art = song.artworkSmall?.absoluteString, art.hasPrefix("https://"), art.count < 600 { payload["art"] = art }
        do {
            try await api.broadcast(topic: "social-\(friend.id)", event: "song", payload: payload)
            return true
        } catch {
            AppLog.note("song not sent: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - listen together

    /// a live channel for a listen together room; nil when friends isn't connected
    func openRoom(_ name: String, onMessage: @escaping @MainActor (J) -> Void) async -> Realtime? {
        guard let api, me != nil, let token = try? await api.accessToken() else { return nil }
        let socket = Realtime(config: api.config, channel: name, token: token, watchesTables: false, onMessage: onMessage)
        socket.connect()
        return socket
    }

    /// a current sign-in token, for a room that lasts longer than an hour
    func freshToken() async -> String? {
        try? await api?.accessToken()
    }

    // MARK: - blend

    /// stores your taste for friends' Blends; false when it didn't go through
    func saveTaste(_ songs: [TasteSong]) async -> Bool {
        guard let api, let mine = me,
              let data = try? JSONEncoder().encode(songs),
              let list = try? JSONSerialization.jsonObject(with: data) else { return false }
        let row: [String: Any] = [
            "user_id": mine.id,
            "songs": list,
            "updated_at": ISO8601DateFormatter().string(from: Date()),
        ]
        do {
            try await api.rest("POST", "tastes", ["on_conflict": "user_id"], body: row, prefer: "resolution=merge-duplicates,return=minimal")
            return true
        } catch {
            AppLog.note("taste not sent: \(error.localizedDescription)")
            return false
        }
    }

    /// friends' tastes by their id; someone without one yet is just missing; nil when it couldn't be read
    func tastes(of ids: [String]) async -> [String: [TasteSong]]? {
        #if DEBUG && targetEnvironment(simulator)
        if ShotPlan.demoFriends { return demoTastes.filter { ids.contains($0.key) } }
        #endif
        guard let api else { return nil }
        guard !ids.isEmpty else { return [:] }
        do {
            let rows = try await api.rest("GET", "tastes", ["select": "user_id,songs", "user_id": "in.(\(ids.joined(separator: ",")))"]).array
            var out: [String: [TasteSong]] = [:]
            for row in rows {
                guard let id = row["user_id"].string, let raw = row["songs"].raw, JSONSerialization.isValidJSONObject(raw),
                      let data = try? JSONSerialization.data(withJSONObject: raw),
                      let songs = try? JSONDecoder().decode([TasteSong].self, from: data), !songs.isEmpty else { continue }
                out[id] = songs
            }
            return out
        } catch {
            AppLog.note("tastes not read: \(error.localizedDescription)")
            return nil
        }
    }

    /// sends your status again now (a room started or ended)
    func republish() {
        Task { await publish(force: true) }
    }

    // MARK: - your status

    func setStatus(_ value: String) {
        status = value
        UserDefaults.standard.set(value, forKey: "rp.status")
        Task { await publish(force: true) }
    }

    func setShareListening(_ on: Bool) {
        shareListening = on
        UserDefaults.standard.set(on, forKey: "rp.shareListening")
        Task { await publish(force: true) }
    }

    /// the player says what's on; nothing is sent when it's the same as last time
    func nowPlaying(_ song: Song?) {
        playing = song
        if song != nil { lastPlayingAt = Date() }
        guard state == .ready else { return }
        Task { await publish() }
    }

    /// sends your status; a send asked for while one is on its way goes right after it, with what's playing by then
    private func publish(force: Bool = false) async {
        if sending {
            sendAgain = true
            sendAgainForced = sendAgainForced || force
            return
        }
        sending = true
        defer { sending = false }
        var forced = force
        repeat {
            sendAgain = false
            await sendStatus(force: forced)
            forced = sendAgainForced
            sendAgainForced = false
        } while sendAgain
    }

    private func sendStatus(force: Bool) async {
        guard let api, let mine = me else { return }
        let quiet = playing == nil && Date().timeIntervalSince(lastPlayingAt) > 10 * 60
        let shown = (status == "online" && quiet) ? "idle" : status
        let song = (shareListening && shown != "offline") ? playing : nil
        // a room you host shows on your friends' screens, unless you're hiding
        let room = shown == "offline" ? nil : ListenTogether.shared.hostingCode
        let fingerprint = [shown, song?.id ?? "", song?.title ?? "", room ?? ""].joined(separator: "|")
        if !force, fingerprint == lastSent { return }
        let row: [String: Any] = [
            "user_id": mine.id,
            "status": shown,
            // your own files (Library → My files) only exist on this phone: friends see the name, not a link to play it
            "song_id": Social.orNull(MyFiles.isFile(song?.id) ? nil : song?.id),
            "song_title": Social.orNull(song?.title),
            "song_artist": Social.orNull(song?.artist),
            "song_artwork": Social.orNull(MyFiles.isFile(song?.id) ? nil : song?.artworkSmall?.absoluteString),
            "jam_code": Social.orNull(room),
            "updated_at": ISO8601DateFormatter().string(from: Date()),
        ]
        do {
            try await api.rest("POST", "presence", ["on_conflict": "user_id"], body: row, prefer: "resolution=merge-duplicates,return=minimal")
            lastSent = fingerprint
        } catch {
            AppLog.note("status not sent: \(error.localizedDescription)")
        }
    }

    private static func orNull(_ value: String?) -> Any {
        if let value { return value }
        return NSNull()
    }

    /// every 30 seconds while the app is on screen, friends' statuses are read again
    private func startStatusWatch() {
        guard statusWatch == nil else { return }
        statusWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                guard !Task.isCancelled, let self else { return }
                guard UIApplication.shared.applicationState == .active, self.state == .ready else { continue }
                await self.refreshStatuses()
            }
        }
    }

    private func refreshStatuses() async {
        guard let api, !friends.isEmpty else { return }
        let ids = friends.map(\.id)
        guard let rows = try? await api.rest("GET", "presence", ["user_id": "in.(\(ids.joined(separator: ",")))"]).array else { return }
        var byId: [String: Presence] = [:]
        for row in rows {
            if let p = Presence(row) { byId[p.userId] = p }
        }
        let updated = friends.map { friend in
            guard let fresh = byId[friend.id], fresh != friend.presence else { return friend }
            return Friend(profile: friend.profile, presence: fresh, since: friend.since)
        }
        // set even when nothing changed: someone whose last check-in got too old now shows as offline
        friends = Social.sorted(updated)
    }

    private func startHeartbeat() {
        guard heartbeat == nil else { return }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 120_000_000_000)
                guard !Task.isCancelled, let self else { return }
                await self.refreshLiveToken()
                await self.publish(force: true)
                await self.uploadWeeks()
            }
        }
    }

    // MARK: - weekly leaderboard

    func uploadWeeks() async {
        guard let api, let mine = me, shareListening else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        let rows: [[String: Any]] = [0, 1].map { ago in
            ["user_id": mine.id, "week_start": Library.weekStart(weeksAgo: ago),
             "minutes": min(Library.shared.minutes(weeksAgo: ago), 10080), "updated_at": stamp]
        }
        _ = try? await api.rest("POST", "listening_weeks", ["on_conflict": "user_id,week_start"], body: rows,
                                prefer: "resolution=merge-duplicates,return=minimal")
    }

    func refreshBoard() async {
        guard let api, let mine = me else { return }
        let thisWeek = Library.weekStart(), lastWeek = Library.weekStart(weeksAgo: 1)
        let ids = ([mine.id] + friends.map(\.id)).joined(separator: ",")
        guard let rows = try? await api.rest("GET", "listening_weeks", [
            "select": "user_id,week_start,minutes",
            "user_id": "in.(\(ids))",
            "week_start": "in.(\(thisWeek),\(lastWeek))",
        ]).array else { return }
        func ranked(_ week: String) -> [J] {
            rows.filter { $0["week_start"].string == week && ($0["minutes"].int ?? 0) > 0 }
                .sorted { ($0["minutes"].int ?? 0) > ($1["minutes"].int ?? 0) }
        }
        var before: [String: Int] = [:]
        for (i, row) in ranked(lastWeek).enumerated() {
            if let id = row["user_id"].string { before[id] = i + 1 }
        }
        board = ranked(thisWeek).enumerated().compactMap { i, row in
            guard let id = row["user_id"].string else { return nil }
            guard let profile = id == mine.id ? mine : friends.first(where: { $0.id == id })?.profile else { return nil }
            return BoardEntry(userId: id, name: profile.name, minutes: row["minutes"].int ?? 0, rank: i + 1,
                              lastRank: before[id], isMe: id == mine.id, owner: profile.isOwner)
        }
    }

    // MARK: - bug reports

    func sendBugReport(_ message: String, device: String?, version: String?) async -> String? {
        guard let config = SupabaseConfig.current else { return "This build can't send reports" }
        let api = self.api ?? Supabase(config: config)
        self.api = api
        var body: [String: Any] = ["message": String(message.prefix(2000))]
        if let device { body["device"] = String(device.prefix(300)) }
        if let version {
            body["app_version"] = String(version.prefix(80))
            body["log"] = String(AppLog.text.suffix(60_000))
        }
        do {
            try await api.rest("POST", "bug_reports", body: body, prefer: "return=minimal")
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
