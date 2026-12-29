import SwiftUI

// A friend's profile, like Android's: their own banner (moving when it moves), their name in their colours, numbers,
// what you two have in common and how far you've come, their favorites, trophies, on repeat and their card.

/// what the page is painted with: the colours of their name when they picked some, else violet
private struct FriendInk {
    let colors: [Color]
    let page: Color

    init(_ style: NameStyle) {
        colors = style == .CLASSIC ? [Color(hexString: "6E5BFF"), Color(hexString: "FF5FA2")] : Array(style.colors.prefix(3))
        page = Color(hexString: "0B0B0D")
    }
}

private enum FriendLayout {
    static let banner: CGFloat = 270
    static let face: CGFloat = 116
    static let edge: CGFloat = 20
    static let dim = Color.white.opacity(0.62)
    static let glass = Color.white.opacity(0.07)
}

struct FriendSheet: View {
    let friendId: String
    @Environment(\.dismiss) private var dismiss
    /// their most played songs; nil until they've been asked for
    @State private var theirs: [TasteSong]?
    @State private var mine: [TasteSong] = []
    @State private var bursts: [EmojiBurst] = []
    @State private var reacting = false
    @State private var showBlend = false
    @State private var flipped = false
    @State private var confirmRemove = false
    @State private var nameGone = false

    private var social: Social { Social.shared }
    private var friend: Friend? { social.friends.first { $0.id == friendId } }

    var body: some View {
        ZStack(alignment: .top) {
            Color(hexString: "0B0B0D").ignoresSafeArea()
            if let friend {
                page(friend)
                topBar(friend)
            } else {
                Text("Not friends anymore")
                    .font(.inter(16, .medium))
                    .foregroundStyle(FriendLayout.dim)
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(.white)
        .overlay {
            ZStack {
                ForEach(bursts) { EmojiFlight(burst: $0) }
            }
            .allowsHitTesting(false)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showBlend) { BlendView(friendIds: [friendId]) }
        .task(id: friendId) {
            mine = Tastes.mine()
            theirs = await Tastes.of([friendId])?[friendId] ?? []
        }
    }

    // MARK: the page

    private func page(_ friend: Friend) -> some View {
        let showcase = social.showcases[friend.id]
        let ink = FriendInk(showcase?.style ?? .CLASSIC)
        return ScrollView {
            VStack(spacing: 0) {
                FriendBanner(friendId: friend.id, wire: showcase?.banner, covers: covers(showcase), ink: ink.colors, page: ink.page)
                    .frame(height: FriendLayout.banner)
                VStack(alignment: .leading, spacing: 0) {
                    FriendFace(friend: friend, avatar: social.avatars[friend.id], ink: ink.colors)
                    FriendIdentity(friend: friend, showcase: showcase)
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .named("friendPage")).minY < 30 } action: { gone in
                            withAnimation(.easeOut(duration: 0.2)) { nameGone = gone }
                        }
                    whatYouShare(friend, showcase: showcase)
                    whoTheyAre(friend, showcase: showcase)
                }
                .padding(.horizontal, FriendLayout.edge)
                .padding(.top, -FriendLayout.face * 0.62)
                .padding(.bottom, 30)
                .frame(maxWidth: 640, alignment: .leading)
            }
        }
        .scrollIndicators(.hidden)
        .coordinateSpace(.named("friendPage"))
        .ignoresSafeArea(edges: .top)
        .confirmationDialog("Remove \(friend.profile.name)?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                Task {
                    await social.remove(friend.id)
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder private func whatYouShare(_ friend: Friend, showcase: Showcase?) -> some View {
        let first = friend.firstName
        let repeats = theirs ?? []
        let match = repeats.isEmpty || mine.isEmpty ? nil : Blend.match(mine, repeats)
        let songs = Friendship.songs(mine, repeats)
        let artists = Friendship.artists(mine, repeats)
        let sent = SongMail.shared.from(friend.id)
        let steps = Friendship.steps(first: first, artists: artists.count, songs: songs.count, sentToYou: sent.count, days: friend.days, match: match)

        FriendNumbers(match: match, asked: theirs != nil, week: social.board.first { $0.userId == friend.id }, days: friend.days)
            .padding(.top, 18)
        actions(friend)
            .padding(.top, 16)
        if let song = friend.listening {
            FriendNowCard(song: song) { playAlong(friend) }
                .padding(.top, 16)
        }
        if let showcase, showcase.anthem != nil {
            AnthemPill(showcase: showcase)
                .padding(.top, 14)
        }
        FriendHeading("You and \(first)")
        FriendTogetherPanel(first: first, name: friend.profile.name, theirPicture: social.avatars[friend.id], match: match,
                            asked: theirs != nil, theyShare: !repeats.isEmpty, steps: steps)
        if !songs.isEmpty {
            FriendHeading(songs.count == 1 ? "The song you both play" : "\(songs.count) songs you both play", action: "Play all") { play(songs) }
            FriendSongShelf(songs: Array(songs.prefix(12)), width: 138, both: (friend.profile.name, social.avatars[friend.id])) { play(songs, at: $0) }
        }
        if !artists.isEmpty {
            FriendHeading(artists.count == 1 ? "The artist you share" : "Artists you share")
            FriendArtistShelf(artists: artists) { play($0.songs) }
        }
        if !sent.isEmpty {
            let list = sent.map { TasteSong(id: $0.songId, title: $0.title, artist: $0.artist, art: $0.art) }
            FriendHeading("Songs \(first) sent you")
            FriendSongShelf(songs: list, width: 124) { play(list, at: $0) }
        }
    }

    @ViewBuilder private func whoTheyAre(_ friend: Friend, showcase: Showcase?) -> some View {
        let first = friend.firstName
        let favorites = showcase?.favorites ?? []
        let badges = (showcase?.badges ?? []).filter { Achievements.byId($0) != nil }
        if !favorites.isEmpty {
            let list = favorites.map { TasteSong(id: $0.id, title: $0.title, artist: $0.artist, art: $0.art) }
            FriendHeading("\(first)'s favorites", action: favorites.count > 1 ? "Play all" : nil) { play(list) }
            FriendFavorites(songs: list) { play(list, at: $0) }
        }
        if !badges.isEmpty {
            FriendHeading("Trophies", note: "\(badges.count) of \(Achievements.all.count)")
            AchievementGrid(earned: Set(badges), only: badges, size: 58)
                .padding(16)
                .background(FriendLayout.glass, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        if let theirs, !theirs.isEmpty {
            FriendHeading("On repeat", action: "Play all") { play(theirs) }
            FriendSongShelf(songs: Array(theirs.prefix(12)), width: 124) { play(theirs, at: $0) }
        }
        FriendHeading("\(first)'s card", note: "Tap to flip")
        card(friend, showcase: showcase)
        Button {
            confirmRemove = true
        } label: {
            Text("Remove friend")
                .font(.inter(15, .semibold))
                .foregroundStyle(Color(hexString: "FF6B6E"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .padding(.top, 22)
    }

    private func card(_ friend: Friend, showcase: Showcase?) -> some View {
        LeaningCard(flipped: flipped, hasBack: true, onTap: {
            Haptics.tap()
            flipped.toggle()
        }) { moment in
            MochyCardFace(name: friend.profile.name, avatar: social.avatars[friend.id],
                          number: friend.profile.friendCode.replacingOccurrences(of: "RP-", with: ""),
                          caption: "@\(friend.profile.username)", owner: friend.profile.isOwner,
                          pressed: moment.pressed, sheen: moment.sheen, marquee: moment.marquee,
                          look: CardLook.from(wire: social.cards[friend.id]) ?? .plain)
        } back: {
            ShowcaseCardBack(showcase: showcase, first: friend.profile.name)
        }
        .frame(maxWidth: 380)
        .frame(maxWidth: .infinity)
    }

    // MARK: what you can do

    private func actions(_ friend: Friend) -> some View {
        let away = friend.shownStatus == "offline"
        return VStack(spacing: 14) {
            HStack(spacing: 10) {
                mainButton(friend)
                FriendRoundButton(icon: "face.smiling", label: "React", size: 52) {
                    if away {
                        Toaster.shared.show("Reactions reach \(friend.firstName) while their app is open", icon: "face.smiling")
                    } else {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { reacting.toggle() }
                    }
                }
                FriendRoundButton(icon: "paperplane.fill", label: "Send what you're playing", size: 52) { sendSong(to: friend) }
            }
            if reacting, !away {
                HStack {
                    ForEach(Social.reactions, id: \.self) { emoji in
                        Button { react(emoji, to: friend) } label: {
                            Text(emoji)
                                .font(.system(size: 26))
                                .frame(width: 48, height: 48)
                                .glassBubble(Circle(), fallback: Color.white.opacity(0.1))
                        }
                        .buttonStyle(Pressable(scale: 0.8))
                        .frame(maxWidth: .infinity)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if friend.listening != nil {
                // without music on, the big button is already the Blend
                Button { showBlend = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "circle.hexagongrid.fill").font(.system(size: 16, weight: .bold))
                        Text("Play your Blend").font(.inter(15, .semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).opacity(0.5)
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 52)
                    .background(FriendLayout.glass, in: Capsule())
                }
                .buttonStyle(Pressable(scale: 0.97))
            }
        }
    }

    @ViewBuilder private func mainButton(_ friend: Friend) -> some View {
        if let room = friend.presence?.jamCode, friend.shownStatus != "offline", ListenTogether.shared.session?.code != room {
            FriendMainButton(title: "Join room", icon: "person.2.fill") {
                Task {
                    if let problem = await ListenTogether.shared.join(room) {
                        Toaster.shared.show("Couldn't join", detail: problem, icon: "person.2.slash")
                    }
                }
            }
        } else if friend.listening != nil {
            FriendMainButton(title: "Play along", icon: "play.fill") { playAlong(friend) }
        } else {
            FriendMainButton(title: "Play your Blend", icon: "circle.hexagongrid.fill") { showBlend = true }
        }
    }

    private func topBar(_ friend: Friend) -> some View {
        HStack(spacing: 10) {
            FriendRoundButton(icon: "chevron.down", label: "Close", size: 40) { dismiss() }
            HStack(spacing: 10) {
                Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 30)
                Text(friend.profile.name).font(.inter(16, .bold)).lineLimit(1)
            }
            .opacity(nameGone ? 1 : 0)
            .offset(y: nameGone ? 0 : 8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 16)
        .padding(.bottom, 10)
        .background(Color(hexString: "0B0B0D").opacity(nameGone ? 0.94 : 0).ignoresSafeArea(edges: .top))
    }

    private func covers(_ showcase: Showcase?) -> [URL] {
        var seen = Set<String>()
        let all = (showcase?.favorites ?? []).compactMap(\.art) + (theirs ?? []).compactMap(\.art)
        return all.filter { seen.insert($0).inserted }.prefix(12).compactMap(URL.init(string:))
    }

    private func play(_ songs: [TasteSong], at start: Int = 0) {
        guard songs.indices.contains(start) else { return }
        Haptics.tap()
        let list = songs.map(\.song)
        Player.shared.play(list[start], in: list)
    }

    private func playAlong(_ friend: Friend) {
        FriendsActions.playAlong(friend)
        dismiss()
    }

    private func sendSong(to friend: Friend) {
        let first = friend.firstName
        guard let song = Player.shared.current, SongMail.canSend(song.id) else {
            Toaster.shared.show("Play a song first, then send it to \(first)", icon: "paperplane")
            return
        }
        guard friend.shownStatus != "offline" else {
            Toaster.shared.show("Songs reach \(first) while their app is open", icon: "paperplane")
            return
        }
        Haptics.tap()
        Task {
            if await social.send(song, to: friend) {
                Toaster.shared.show("Sent \(song.title) to \(first)", icon: "paperplane.fill", picture: song.artworkSmall)
            } else {
                Toaster.shared.show("Not sent", detail: "Wait a moment and try again", icon: "paperplane")
            }
        }
    }

    private func react(_ emoji: String, to friend: Friend) {
        let burst = EmojiBurst(emoji: emoji, x: CGFloat.random(in: -90...90))
        bursts.append(burst)
        Haptics.tap()
        Task {
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            bursts.removeAll { $0.id == burst.id }
        }
        Task {
            if await social.react(to: friend, emoji: emoji) {
                Toaster.shared.show("Sent \(emoji) to \(friend.profile.name)", emoji: emoji)
            }
        }
    }
}

extension Friend {
    var firstName: String { profile.name.split(separator: " ").first.map(String.init) ?? profile.name }
    /// how many days you've been friends
    var days: Int { since.map { max(0, Int(Date().timeIntervalSince($0) / 86_400)) } ?? 0 }
}

// MARK: - the top

/// their own banner; a drifting wall of the covers they love until it's in, or when they have none
private struct FriendBanner: View {
    let friendId: String
    let wire: String?
    let covers: [URL]
    let ink: [Color]
    let page: Color
    @State private var picture: Data?
    @State private var asked = false

    var body: some View {
        Color.clear
            .overlay {
                ZStack {
                    LinearGradient(colors: ink, startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.6)
                    if asked, picture == nil, covers.count >= 3 { FriendCoverWall(covers: covers, ink: ink) }
                    if let picture {
                        AnimatedPicture(data: picture, key: "\(friendId)-\(wire ?? "")")
                            .transition(.opacity)
                    }
                }
                // it falls behind a little as the page moves up, and stretches when the page is pulled down
                .visualEffect { content, geo in
                    let y = geo.frame(in: .scrollView).minY
                    return content
                        .scaleEffect(y > 0 ? 1 + y / 270 : 1, anchor: .bottom)
                        .offset(y: y > 0 ? 0 : -y * 0.42)
                }
            }
            .overlay {
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.4), location: 0), .init(color: .clear, location: 0.3), .init(color: .clear, location: 0.55),
                    .init(color: page.opacity(0.72), location: 0.85), .init(color: page, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .accessibilityHidden(true)
            .task(id: wire ?? "") {
                let found = await Banners.of(friendId, wire: wire)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.45)) {
                    picture = found
                    asked = true
                }
            }
    }
}

private struct FriendCoverWall: View {
    let covers: [URL]
    let ink: [Color]
    @State private var drifted = false

    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(0..<8, id: \.self) { i in
                            Artwork(url: covers[(i * 5 + row * 3) % covers.count], corner: 16)
                                .frame(width: 104, height: 104)
                        }
                    }
                    .offset(x: (row % 2 == 0 ? -1 : 1) * (drifted ? 90 : -40))
                }
            }
            .fixedSize()
            .rotationEffect(.degrees(-11))
            LinearGradient(colors: [(ink.first ?? .black).opacity(0.32), .black.opacity(0.3), (ink.last ?? .black).opacity(0.32)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .onAppear {
            guard !SmoothMode.on else { return }
            withAnimation(.easeInOut(duration: 26)) { drifted = true }
        }
    }
}

/// their picture in a ring: the colours go round it while they listen, else it's the colour of their status
private struct FriendFace: View {
    let friend: Friend
    let avatar: Data?
    let ink: [Color]
    @State private var entered = false
    @State private var turned = false

    var body: some View {
        let listening = friend.listening != nil
        let away = friend.shownStatus == "offline"
        let grey = Color(hexString: "4A4A50")
        let live = [Color(hexString: "7CF5E1"), Color(hexString: "6E5BFF"), Color(hexString: "FF5FA2"), Color(hexString: "7CF5E1")]
        let ring = listening ? live : (away ? [grey, grey] : ink + [ink.first ?? grey])
        Avatar(name: friend.profile.name, data: avatar, size: FriendLayout.face - 16, status: friend.shownStatus)
            .padding(8)
            .background(Color.black.opacity(0.55), in: Circle())
            .overlay {
                Circle()
                    .strokeBorder(AngularGradient(colors: ring, center: .center), lineWidth: 4)
                    .rotationEffect(.degrees(turned ? 360 : 0))
            }
            .scaleEffect(entered ? 1 : 0.7)
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { entered = true }
                if listening, !SmoothMode.on {
                    withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { turned = true }
                }
            }
    }
}

private struct FriendIdentity: View {
    let friend: Friend
    let showcase: Showcase?

    private var statusText: String {
        if friend.listening != nil { return "Listening now" }
        return friend.lastSeen ?? Social.label(for: friend.shownStatus)
    }

    var body: some View {
        let name = friend.profile.name
        let status = friend.shownStatus
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                StyledName(text: name, style: showcase?.style ?? .CLASSIC, size: name.count > 16 ? 26 : (name.count > 11 ? 32 : 38))
                if friend.profile.isOwner {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 21)).foregroundStyle(OwnerTag.gold)
                }
            }
            HStack(spacing: 0) {
                Text("@\(friend.profile.username)").foregroundStyle(FriendLayout.dim)
                Text("  ·  \(statusText)").foregroundStyle(status == "offline" ? FriendLayout.dim : Theme.statusColor(status))
            }
            .font(.inter(15, .medium))
            .lineLimit(1)
            .padding(.top, 2)
            if let bio = showcase?.bio {
                Text(bio)
                    .font(.inter(16, .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
            if showcase?.title != nil || friend.profile.isOwner {
                HStack(spacing: 8) {
                    if friend.profile.isOwner { OwnerTag() }
                    if let title = showcase?.title { TitleChip(achievement: title) }
                }
                .padding(.top, 12)
            }
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// the numbers under their name, like any profile has
private struct FriendNumbers: View {
    let match: Int?
    let asked: Bool
    let week: BoardEntry?
    let days: Int

    var body: some View {
        let minutes = week?.minutes ?? 0
        HStack(spacing: 0) {
            number(match.map { "\($0)%" } ?? (asked ? "–" : "…"), "match")
            number(Friendship.time(minutes), minutes > 0 ? "this week, #\(week?.rank ?? 0)" : "this week")
            number(Friendship.length(days), days < 1 ? "new friends" : "of friendship")
        }
        .padding(.vertical, 14)
        .background(FriendLayout.glass, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func number(_ value: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.inter(19, .heavy)).tracking(-0.4)
            Text(label).font(.inter(12, .medium)).foregroundStyle(FriendLayout.dim)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
    }
}

private struct FriendMainButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 15, weight: .bold))
                Text(title).font(.inter(16, .bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(.white, in: Capsule())
        }
        .buttonStyle(Pressable(scale: 0.96))
    }
}

private struct FriendRoundButton: View {
    let icon: String
    let label: String
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .glassBubble(Circle(), fallback: Color.black.opacity(0.4))
        }
        .buttonStyle(Pressable(scale: 0.88))
        .accessibilityLabel(label)
    }
}

private struct FriendNowCard: View {
    let song: Song
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Artwork(url: song.artworkLarge ?? song.artworkSmall, corner: 16).frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        EqualizerBars(color: .white)
                        Text("Playing now").font(.inter(12, .semibold)).foregroundStyle(FriendLayout.dim)
                    }
                    Text(song.title).font(.inter(17, .bold)).lineLimit(1)
                    Text(song.artist).font(.inter(14, .medium)).foregroundStyle(FriendLayout.dim).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background {
                ZStack {
                    FriendLayout.glass
                    RowGlow(cover: song.artworkSmall)
                }
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
        }
        .buttonStyle(Pressable(scale: 0.97))
    }
}

// MARK: - the two of you

/// both your pictures: the more your music matches, the closer they slide together; and what you've reached so far
private struct FriendTogetherPanel: View {
    let first: String
    let name: String
    let theirPicture: Data?
    let match: Int?
    let asked: Bool
    let theyShare: Bool
    let steps: [FriendStep]
    @State private var close: CGFloat = 0
    @State private var lit = false

    private var social: Social { Social.shared }
    /// how far each picture is from the middle: apart at nothing in common, half over each other at 100%
    private var gap: CGFloat { 104 - 78 * close }

    private var title: String {
        if let match { return "\(match)% in sync" }
        return asked ? Friendship.level(steps) : "Comparing your music…"
    }

    private var detail: String {
        guard let match else {
            if !asked { return "One second" }
            return theyShare ? "Play a few more songs to see your match" : "\(first) hasn't got enough plays to compare yet"
        }
        switch match {
        case 80...: return "Basically music twins"
        case 60..<80: return "Your taste lines up a lot"
        case 35..<60: return "Some overlap, lots to swap"
        default: return "Total opposites, so show each other something new"
        }
    }

    var body: some View {
        let done = steps.filter(\.done)
        VStack(spacing: 0) {
            faces
            Text(title).font(.inter(29, .black)).tracking(-1).multilineTextAlignment(.center).padding(.top, 14)
            Text(detail).font(.inter(15, .medium)).foregroundStyle(.white.opacity(0.78)).multilineTextAlignment(.center).padding(.top, 3)
            HStack(spacing: 5) {
                ForEach(steps.indices, id: \.self) { i in
                    Capsule()
                        .fill(.white.opacity(lit && i < done.count ? 1 : 0.16))
                        .frame(height: 7)
                        .animation(.easeOut(duration: 0.4).delay(0.3 + Double(i) * 0.11), value: lit)
                }
            }
            .padding(.top, 20)
            HStack {
                Text(Friendship.level(steps)).font(.inter(16, .bold))
                Spacer()
                Text("\(done.count) of \(steps.count)").font(.inter(14, .medium)).foregroundStyle(.white.opacity(0.78))
            }
            .padding(.top, 10)
            if let next = steps.first(where: { !$0.done }) {
                Text("Next: \(next.next)")
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
            }
            if !done.isEmpty { reached(done).padding(.top, 14) }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 22)
        .background(LinearGradient(colors: [Color(hexString: "7B4DFF").opacity(0.42), Color(hexString: "2F8CFF").opacity(0.2), Color(hexString: "14C2A3").opacity(0.16)],
                                   startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .onAppear { lit = true }
        .task(id: match) {
            let to = CGFloat(match ?? 0) / 100
            if SmoothMode.on { close = to; return }
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.6)) { close = to }
        }
    }

    private var faces: some View {
        ZStack {
            // a line between you that gets shorter as you get closer
            LinearGradient(colors: [Color(hexString: "B57BFF"), Color(hexString: "14C2A3")], startPoint: .leading, endPoint: .trailing)
                .frame(width: max(0, gap * 2), height: 3)
            face(Avatar(name: name, data: theirPicture, size: 80)).offset(x: gap)
            face(MyPicture(name: social.me?.name ?? "You", still: social.me.flatMap { social.avatars[$0.id] }, size: 80)).offset(x: -gap)
        }
        .frame(height: 92)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func face(_ picture: some View) -> some View {
        picture.padding(4).background(Color(hexString: "1B1A2B"), in: Circle())
    }

    private func reached(_ done: [FriendStep]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(done) { step in
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                        Text(step.title).font(.inter(13, .semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.white.opacity(0.14), in: Capsule())
                }
            }
        }
        .scrollClipDisabled()
    }
}

// MARK: - shelves

private struct FriendHeading: View {
    let text: String
    var note: String?
    var action: String?
    var perform: () -> Void

    init(_ text: String, note: String? = nil, action: String? = nil, perform: @escaping () -> Void = {}) {
        self.text = text
        self.note = note
        self.action = action
        self.perform = perform
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.inter(22, .heavy)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            if let note { Text(note).font(.inter(13, .medium)).foregroundStyle(FriendLayout.dim) }
            if let action {
                Button(action: perform) {
                    Text(action)
                        .font(.inter(13, .bold))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(.white.opacity(0.11), in: Capsule())
                }
                .buttonStyle(Pressable())
            }
        }
        .padding(.top, 32)
        .padding(.bottom, 12)
    }
}

/// a sideways row of covers; `both` puts your picture and theirs on the corner of each one
private struct FriendSongShelf: View {
    let songs: [TasteSong]
    let width: CGFloat
    var both: (name: String, picture: Data?)?
    let play: (Int) -> Void

    private var social: Social { Social.shared }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(songs.indices, id: \.self) { i in
                    Button { play(i) } label: { cell(songs[i]) }
                        .accessibilityLabel("Play \(songs[i].title)")
                }
            }
            .buttonStyle(Pressable(scale: 0.95))
        }
        .scrollClipDisabled()
    }

    private func cell(_ song: TasteSong) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Artwork(url: song.song.artworkLarge, corner: 24)
                .frame(width: width, height: width)
                .overlay(alignment: .bottomTrailing) {
                    if let both {
                        HStack(spacing: -9) {
                            ringed(MyPicture(name: social.me?.name ?? "You", still: social.me.flatMap { social.avatars[$0.id] }, size: 26))
                            ringed(Avatar(name: both.name, data: both.picture, size: 26))
                        }
                        .padding(8)
                    }
                }
            Text(song.title).font(.inter(15, .semibold)).lineLimit(1).padding(.top, 7)
            Text(song.artist).font(.inter(13, .medium)).foregroundStyle(FriendLayout.dim).lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
    }

    private func ringed(_ picture: some View) -> some View {
        picture.padding(2).background(.black, in: Circle())
    }
}

private struct FriendArtistShelf: View {
    let artists: [SharedArtist]
    let play: (SharedArtist) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(artists) { artist in
                    Button { play(artist) } label: {
                        VStack(spacing: 2) {
                            Artwork(url: artist.art.flatMap(URL.init(string:)), corner: 44)
                                .frame(width: 88, height: 88)
                                .clipShape(Circle())
                            Text(artist.name).font(.inter(14, .semibold)).lineLimit(1).padding(.top, 6)
                            Text(artist.songs.count == 1 ? "1 song" : "\(artist.songs.count) songs")
                                .font(.inter(12, .medium)).foregroundStyle(FriendLayout.dim)
                        }
                        .frame(width: 92)
                    }
                    .accessibilityLabel("Play \(artist.name)")
                }
            }
            .buttonStyle(Pressable(scale: 0.93))
        }
        .scrollClipDisabled()
    }
}

/// number one gets the whole width, the rest follow on a shelf with their place standing behind the cover
private struct FriendFavorites: View {
    let songs: [TasteSong]
    let play: (Int) -> Void

    var body: some View {
        VStack(spacing: 16) {
            if let best = songs.first {
                Button { play(0) } label: { winner(best) }
                    .buttonStyle(Pressable(scale: 0.98))
                    .accessibilityLabel("Play \(best.title)")
            }
            if songs.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 6) {
                        ForEach(1..<songs.count, id: \.self) { i in
                            Button { play(i) } label: { place(i + 1, songs[i]) }
                                .accessibilityLabel("Number \(i + 1), play \(songs[i].title)")
                        }
                    }
                    .buttonStyle(Pressable(scale: 0.95))
                }
                .scrollClipDisabled()
            }
        }
    }

    private func winner(_ song: TasteSong) -> some View {
        Color(hexString: "26262C")
            .aspectRatio(1.06, contentMode: .fit)
            .overlay { Artwork(url: song.song.artworkLarge, corner: 0).scaledToFill() }
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.2), location: 0), .init(color: .clear, location: 0.45), .init(color: .black.opacity(0.88), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .topLeading) {
                HStack(spacing: 7) {
                    Image(systemName: "crown.fill").font(.system(size: 13, weight: .bold))
                    Text("All-time number one").font(.inter(13, .bold))
                }
                .foregroundStyle(Color(hexString: "4A3200"))
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(LinearGradient(colors: [Color(hexString: "FFE9A6"), OwnerTag.gold], startPoint: .leading, endPoint: .trailing), in: Capsule())
                .padding(16)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title).font(.inter(28, .black)).tracking(-1).lineLimit(2).multilineTextAlignment(.leading)
                        Text(song.artist).font(.inter(16, .medium)).foregroundStyle(.white.opacity(0.78)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 54, height: 54)
                        .background(.white, in: Circle())
                }
                .padding(20)
            }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
    }

    private func place(_ rank: Int, _ song: TasteSong) -> some View {
        let metal = rank == 2 ? Tier.silver.colors[0] : (rank == 3 ? Tier.bronze.colors[0] : Color.white.opacity(0.5))
        return ZStack(alignment: .topTrailing) {
            Text("\(rank)")
                .font(.inter(112, .black))
                .tracking(-8)
                .foregroundStyle(LinearGradient(colors: [metal, metal.opacity(0.3)], startPoint: .top, endPoint: .bottom))
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
                .offset(y: -8)
            VStack(alignment: .leading, spacing: 2) {
                Artwork(url: song.song.artworkLarge, corner: 22).frame(width: 112, height: 112)
                Text(song.title).font(.inter(14, .semibold)).lineLimit(1).padding(.top, 6)
                Text(song.artist).font(.inter(12, .medium)).foregroundStyle(FriendLayout.dim).lineLimit(1)
            }
            .frame(width: 112, alignment: .leading)
        }
        .frame(width: rank >= 10 ? 188 : 160)
    }
}

// MARK: - reactions flying up

private struct EmojiBurst: Identifiable {
    let id = UUID()
    let emoji: String
    let x: CGFloat
}

private struct EmojiFlight: View {
    let burst: EmojiBurst
    @State private var up = false

    var body: some View {
        Text(burst.emoji)
            .font(.system(size: 44))
            .scaleEffect(up ? 1.5 : 0.5)
            .offset(x: burst.x, y: up ? -280 : 0)
            .opacity(up ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 1.2)) { up = true } }
    }
}
