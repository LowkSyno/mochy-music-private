import SwiftUI

// The Friends tab's bigger pieces, like Android's: whoever's listening right now with one full-size cover each to swipe
// through, songs friends sent you, what's hot with them, and rooms that are open.

struct FriendsStage: View {
    let friends: [Friend]
    let open: (Friend) -> Void
    @State private var shown: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(friends) { friend in
                        FriendStageCard(friend: friend) { open(friend) }
                            .containerRelativeFrame(.horizontal)
                            .id(friend.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $shown)
            .contentMargins(.horizontal, 12, for: .scrollContent)
            .frame(height: 440)
            if friends.count > 1 { faces }
        }
    }

    /// everyone who's listening, as small faces: the lit one is who you're looking at
    private var faces: some View {
        let now = friends.contains { $0.id == shown } ? shown : friends.first?.id
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(friends) { friend in
                    let on = friend.id == now
                    Button {
                        Haptics.tick()
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { shown = friend.id }
                    } label: {
                        Avatar(name: friend.profile.name, data: Social.shared.avatars[friend.id], size: 28)
                            .opacity(on ? 1 : 0.5)
                            .padding(4)
                            .overlay(Circle().strokeBorder(.white.opacity(on ? 1 : 0), lineWidth: 2))
                    }
                    .buttonStyle(Pressable(scale: 0.88))
                    .accessibilityLabel("Show \(friend.profile.name)")
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

private struct FriendStageCard: View {
    let friend: Friend
    let open: () -> Void
    @State private var reacting = false
    @State private var flying: [StageEmoji] = []

    private var social: Social { Social.shared }

    var body: some View {
        let song = friend.listening
        Color(hexString: "111114")
            .overlay {
                Artwork(url: song?.artworkLarge ?? song?.artworkSmall, corner: 0)
                    .allowsHitTesting(false)
            }
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .black.opacity(0.05), location: 0.3), .init(color: .black.opacity(0.9), location: 0.92)],
                               startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) { words(song) }
            .overlay {
                ZStack {
                    ForEach(flying) { StageFlight(item: $0) }
                }
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .onTapGesture(perform: open)
            .foregroundStyle(.white)
    }

    private func words(_ song: Song?) -> some View {
        let room = friend.presence?.jamCode
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 40)
                    .padding(4)
                    .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 2))
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        StyledName(text: friend.profile.name, style: social.showcases[friend.id]?.style ?? .CLASSIC, size: 17)
                        if friend.profile.isOwner {
                            Image(systemName: "checkmark.seal.fill").font(.system(size: 14)).foregroundStyle(OwnerTag.gold)
                        }
                    }
                    HStack(spacing: 6) {
                        EqualizerBars(color: .white)
                        Text(room == nil ? "Listening now" : "Room open").font(.inter(13, .medium)).opacity(0.75)
                    }
                }
            }
            Text(song?.title ?? "")
                .font(.inter(30, .black))
                .tracking(-1.1)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.top, 14)
            Text(song?.artist ?? "")
                .font(.inter(16, .medium))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
                .padding(.top, 3)
            buttons(room)
                .padding(.top, 16)
        }
        .padding(20)
    }

    private func buttons(_ room: String?) -> some View {
        HStack(spacing: 10) {
            if reacting {
                ForEach(Social.reactions, id: \.self) { emoji in
                    Button { react(emoji) } label: {
                        Text(emoji)
                            .font(.system(size: 22))
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                    }
                    .buttonStyle(Pressable(scale: 0.8))
                    .accessibilityLabel("Send \(emoji)")
                }
            } else {
                if let room, ListenTogether.shared.session?.code != room {
                    JoinRoomButton(code: room)
                } else {
                    Button { FriendsActions.playAlong(friend) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill").font(.system(size: 15, weight: .bold))
                            Text("Play along").font(.inter(15, .bold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 22)
                        .frame(height: 48)
                        .background(.white, in: Capsule())
                    }
                    .buttonStyle(Pressable(scale: 0.93))
                }
            }
            Button {
                Haptics.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { reacting.toggle() }
            } label: {
                Image(systemName: reacting ? "xmark" : "face.smiling")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 48, height: 48)
                    .glassBubble(Circle(), fallback: Color.white.opacity(0.18))
            }
            .buttonStyle(Pressable(scale: 0.88))
            .accessibilityLabel(reacting ? "Close" : "React")
        }
    }

    private func react(_ emoji: String) {
        let item = StageEmoji(emoji: emoji, x: CGFloat.random(in: -90...90))
        flying.append(item)
        Haptics.tap()
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            flying.removeAll { $0.id == item.id }
            withAnimation(.easeOut(duration: 0.2)) { reacting = false }
        }
        Task {
            if await social.react(to: friend, emoji: emoji) {
                Toaster.shared.show("Sent \(emoji) to \(friend.profile.name)", emoji: emoji)
            }
        }
    }
}

private struct StageEmoji: Identifiable {
    let id = UUID()
    let emoji: String
    let x: CGFloat
}

private struct StageFlight: View {
    let item: StageEmoji
    @State private var up = false

    var body: some View {
        Text(item.emoji)
            .font(.system(size: 44))
            .scaleEffect(up ? 1.5 : 0.6)
            .offset(x: item.x, y: up ? -150 : 130)
            .opacity(up ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 1.1)) { up = true } }
    }
}

/// a few friends' faces, each tucked a little under the one before it
struct FriendFaceStack: View {
    let friends: [Friend]
    var size: CGFloat = 28

    var body: some View {
        HStack(spacing: -size * 0.28) {
            ForEach(friends.prefix(3)) { friend in
                Avatar(name: friend.profile.name, data: Social.shared.avatars[friend.id], size: size)
                    .padding(2)
                    .background(.black.opacity(0.55), in: Circle())
            }
        }
    }
}

private struct FriendsShelfHeading: View {
    let title: String
    var action: String?
    var perform: () -> Void = {}

    var body: some View {
        HStack {
            Text(title).font(.inter(20, .bold)).tracking(-0.6).foregroundStyle(.white)
            Spacer()
            if let action {
                Button(action: perform) {
                    Text(action)
                        .font(.inter(13, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(.white.opacity(0.11), in: Capsule())
                }
                .buttonStyle(Pressable())
            }
        }
        .padding(.horizontal, 20)
    }
}

/// the songs your friends play most, the ones several of them share first
struct FriendsHotShelf: View {
    private var social: Social { Social.shared }

    var body: some View {
        let byId = Dictionary(social.friends.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // someone you removed since it was loaded doesn't stay on the row
        let shown = FriendsHot.shared.songs.filter { hot in hot.fans.contains { byId[$0] != nil } }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                FriendsShelfHeading(title: "Hot with your friends", action: "Play all") { play(shown, 0) }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(shown.indices, id: \.self) { i in
                            Button { play(shown, i) } label: { cell(shown[i], fans: shown[i].fans.compactMap { byId[$0] }) }
                                .buttonStyle(Pressable(scale: 0.95))
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.bottom, 8)
        }
    }

    private func cell(_ hot: HotSong, fans: [Friend]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Artwork(url: hot.song.song.artworkLarge, corner: 22)
                .frame(width: 156, height: 156)
                .overlay(alignment: .bottomLeading) { FriendFaceStack(friends: fans).padding(8) }
            Text(hot.song.title).font(.inter(15, .semibold)).foregroundStyle(.white).lineLimit(1).padding(.top, 7)
            Text(HotMix.line(fans.map(\.firstName))).font(.inter(13, .medium)).foregroundStyle(FriendsLook.muted).lineLimit(1)
        }
        .frame(width: 156, alignment: .leading)
    }

    private func play(_ songs: [HotSong], _ start: Int) {
        let list = songs.map(\.song.song)
        guard let song = list[safe: start] else { return }
        Haptics.tap()
        Player.shared.play(song, in: list)
    }
}

/// songs friends sent you, newest first
struct FriendsSentShelf: View {
    private var social: Social { Social.shared }

    var body: some View {
        let byId = Dictionary(social.friends.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let sent = SongMail.shared.inbox.filter { byId[$0.from] != nil }
        if !sent.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                FriendsShelfHeading(title: "Sent to you")
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(sent) { mail in
                            Button {
                                Haptics.tap()
                                Player.shared.play(mail.song)
                            } label: { cell(mail, from: byId[mail.from]) }
                                .buttonStyle(Pressable(scale: 0.96))
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.bottom, 26)
        }
    }

    private func cell(_ mail: SentSong, from friend: Friend?) -> some View {
        HStack(spacing: 12) {
            Artwork(url: mail.song.artworkSmall, corner: 14).frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 2) {
                Text(mail.title).font(.inter(15, .semibold)).foregroundStyle(.white).lineLimit(1)
                Text(mail.artist).font(.inter(13, .medium)).foregroundStyle(FriendsLook.muted).lineLimit(1)
                Text("From \(friend?.firstName ?? "a friend")").font(.inter(12, .semibold)).foregroundStyle(FriendsLook.faint).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 250)
        .background(FriendsLook.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// friends who have a room open right now, one tap from being in it
struct FriendsOpenRooms: View {
    let friends: [Friend]

    var body: some View {
        let open = friends.filter { $0.presence?.jamCode != nil && $0.presence?.jamCode != ListenTogether.shared.session?.code }
        if !open.isEmpty {
            VStack(spacing: 10) {
                ForEach(open) { friend in
                    HStack(spacing: 12) {
                        Avatar(name: friend.profile.name, data: Social.shared.avatars[friend.id], size: 46)
                            .padding(4)
                            .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 2))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(friend.firstName)'s room").font(.inter(17, .bold)).foregroundStyle(.white).lineLimit(1)
                            Text(friend.listening?.title ?? "Open now").font(.inter(14, .medium)).foregroundStyle(FriendsLook.muted).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        if let code = friend.presence?.jamCode { JoinRoomButton(code: code) }
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 92)
                    .background {
                        ZStack {
                            FriendsLook.surface
                            if let song = friend.listening { RowGlow(cover: song.artworkSmall) }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
    }
}
