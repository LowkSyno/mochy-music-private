import SwiftUI
import UIKit

enum FriendsActions {
    /// plays what a friend is playing, with a radio after it
    @MainActor static func playAlong(_ friend: Friend) {
        guard let song = friend.listening else { return }
        Player.shared.play(song)
        Haptics.tap()
        Toaster.shared.show("Playing what \(friend.profile.name)'s playing", detail: song.title, emoji: "🎧")
    }
}

private struct OpenFriend: Identifiable {
    let id: String
}

struct FriendsView: View {
    @State private var opened: OpenFriend?
    @State private var showAdd = false
    @State private var showStudio = false
    @State private var showShowcase = false
    @State private var showBlendPicker = false
    @State private var cardFlipped = false

    private var social: Social { Social.shared }

    var body: some View {
        NavigationStack {
            Group {
                switch social.state {
                case .off:
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            pageTitle
                            FriendsNotice(title: "Friends are off in this build",
                                          text: "This copy of Re:Play was built without the friends server, so it can't sign in. Everything else works.")
                        }
                    }
                case .connecting:
                    VStack(alignment: .leading, spacing: 0) {
                        pageTitle
                        ProgressView().tint(.white).frame(maxWidth: .infinity).padding(32)
                        Spacer()
                    }
                case .failed(let why):
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            pageTitle
                            FriendsNotice(title: "Couldn't connect", text: why) {
                                Button { Task { await social.start() } } label: {
                                    FriendsPill(title: "Try again", primary: true)
                                }
                                .buttonStyle(Pressable())
                            }
                        }
                    }
                case .needsProfile:
                    VStack(alignment: .leading, spacing: 0) {
                        pageTitle
                        CreateProfileView()
                    }
                case .ready:
                    ready
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Friends")
        }
        .sheet(item: $opened) { friend in
            FriendSheet(friendId: friend.id)
        }
        .sheet(isPresented: $showAdd) {
            AddFriendSheet()
        }
        .sheet(isPresented: $showStudio) {
            ProfileStudio()
        }
        .sheet(isPresented: $showShowcase) {
            ProfileStudio(openShowcase: true)
        }
        .sheet(isPresented: $showBlendPicker) {
            BlendPickerSheet()
        }
    }

    /// Android's "Friends": small and bold, well under the clock
    private var pageTitle: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Friends")
                    .font(.inter(34, .bold))
                    .tracking(-1.7)
                    .foregroundStyle(.white)
                if social.state == .ready, !social.friends.isEmpty {
                    Text(social.listeningNow.isEmpty
                         ? "\(social.online.count) online right now"
                         : "\(social.listeningNow.count) listening right now")
                        .font(.inter(14, .medium))
                        .foregroundStyle(FriendsLook.muted)
                }
            }
            Spacer()
            if social.state == .ready {
                Button { showAdd = true } label: {
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .glassBubble(Circle(), fallback: FriendsLook.surface)
                }
                .buttonStyle(Pressable(scale: 0.9))
                .accessibilityLabel("Add friend")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 18)
    }

    /// playing something first, then online, then everyone else
    private var sortedFriends: [Friend] {
        func rank(_ friend: Friend) -> Int {
            if friend.listening != nil { return 0 }
            return friend.shownStatus == "offline" ? 2 : 1
        }
        return social.friends.sorted { rank($0) < rank($1) }
    }

    private var ready: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                pageTitle
                if !social.listeningNow.isEmpty {
                    FriendsLiveCarousel(friends: social.listeningNow) { opened = OpenFriend(id: $0.id) }
                        .padding(.bottom, 26)
                }
                if let me = social.me {
                    IDCard(me: me, avatar: social.avatars[me.id], flipped: $cardFlipped)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20)
                    Text(cardFlipped ? "Tap to flip back" : "Tap your card for your QR code")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(FriendsLook.faint)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                        .padding(.bottom, 18)
                    actions(me)
                        .padding(.bottom, 18)
                    MyShowcaseStrip { showShowcase = true }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 14)
                    CatchSongButton()
                        .padding(.horizontal, 12)
                        .padding(.bottom, 24)
                    ListenTogetherCard()
                }
                if !social.requests.isEmpty {
                    requests
                }
                FriendsSectionLabel(text: "Friends", trailing: summary)
                if social.friends.isEmpty {
                    FriendsNotice(title: "No friends yet 👀", text: "Tap your card for your QR code, or send an invite.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(sortedFriends) { friend in
                            FriendRowView(friend: friend, avatar: social.avatars[friend.id]) {
                                opened = OpenFriend(id: friend.id)
                            }
                        }
                    }
                    .background(FriendsLook.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal, 12)
                }
                WeekBoardView(entries: social.board, avatars: social.avatars)
            }
            .padding(.bottom, 10)
        }
        .barRoom(20)
        .refreshable {
            await social.refreshFriends()
            await social.refreshBoard()
        }
        .task {
            await social.refreshBoard()
        }
    }

    private var summary: String? {
        let total = social.friends.count
        if total == 0 { return nil }
        return "\(social.online.count) ONLINE · \(total)"
    }

    private func actions(_ me: Profile) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Menu {
                    ForEach(Social.statuses, id: \.self) { option in
                        Button {
                            social.setStatus(option.wire)
                            Haptics.tap()
                        } label: {
                            if social.status == option.wire {
                                Label(option.label, systemImage: "checkmark")
                            } else {
                                Text(option.label)
                            }
                        }
                    }
                    Divider()
                    Button {
                        social.setShareListening(!social.shareListening)
                    } label: {
                        Label(social.shareListening ? "Hide what I'm playing" : "Show what I'm playing",
                              systemImage: social.shareListening ? "eye.slash" : "eye")
                    }
                } label: {
                    Pill(title: Social.label(for: social.status), icon: "circle.fill", iconColor: Theme.statusColor(social.status))
                }
                Button { showAdd = true } label: {
                    Pill(title: "Add friend", icon: "person.badge.plus", iconColor: .black, filled: true)
                }
                ShareLink(item: me.inviteText) {
                    Pill(title: "Invite", icon: "paperplane.fill")
                }
                Button { showStudio = true } label: {
                    Pill(title: "Edit profile", icon: "pencil")
                }
                if !social.friends.isEmpty {
                    Button { showBlendPicker = true } label: {
                        Pill(title: "Blend", icon: "circle.hexagongrid.fill")
                    }
                }
            }
            .buttonStyle(Pressable())
            .padding(.horizontal, 20)
        }
    }

    private var requests: some View {
        VStack(alignment: .leading, spacing: 0) {
            FriendsSectionLabel(text: "Requests", trailing: "\(social.requests.count)")
            VStack(spacing: 0) {
            ForEach(social.requests) { request in
                HStack(spacing: 12) {
                    Avatar(name: request.profile.name, data: social.avatars[request.profile.id], size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(request.profile.name).font(.inter(.body, .semibold))
                        Text(request.incoming ? "wants to be friends" : "request sent")
                            .font(.inter(.caption))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    if request.incoming {
                        Button {
                            Task {
                                if let problem = await social.accept(request.profile.id) {
                                    Toaster.shared.show("Couldn't accept", detail: problem, icon: "exclamationmark.triangle.fill")
                                }
                            }
                        } label: {
                            Pill(title: "Accept", filled: true)
                        }
                    }
                    Button {
                        Task { await social.remove(request.profile.id) }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.inter(.footnote, .bold))
                            .frame(width: 36, height: 36)
                            .background(FriendsLook.surfaceHi, in: Circle())
                    }
                }
                .buttonStyle(Pressable())
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            }
            .background(FriendsLook.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 12)
        }
    }
}

/// Your friend card: Mochy's leaning ID card with your name and @ on the front, and a QR code friends can scan on the back.
struct IDCard: View {
    let me: Profile
    let avatar: Data?
    @Binding var flipped: Bool

    @AppStorage(CardFinish.key) private var finish = CardFinish.graphite.rawValue
    @AppStorage(CardFinish.customKey) private var custom = ""

    var body: some View {
        let look = CardLook(finish: CardFinish(rawValue: finish) ?? .graphite, custom: CustomFinish.decode(custom))
        LeaningCard(flipped: flipped, hasBack: true, onTap: {
            Haptics.tap()
            flipped.toggle()
        }) { moment in
            MochyCardFace(name: me.name, avatar: avatar, number: me.friendCode, caption: "@\(me.username)",
                          owner: me.isOwner, pressed: moment.pressed, sheen: moment.sheen, marquee: moment.marquee,
                          look: look, mine: true)
        } back: {
            MochyCardBack(me: me)
        }
        .frame(maxWidth: 380)
    }
}

struct FriendRowView: View {
    let friend: Friend
    let avatar: Data?
    let onOpen: () -> Void

    private var showcase: Showcase? { Social.shared.showcases[friend.id] }

    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: friend.profile.name, data: avatar, size: 48, status: friend.shownStatus)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    StyledName(text: friend.profile.name, style: showcase?.style ?? .CLASSIC, size: 16)
                    if friend.profile.isOwner {
                        Image(systemName: "checkmark.seal.fill").font(.inter(.caption)).foregroundStyle(Theme.accent)
                    }
                }
                if let title = showcase?.title {
                    TitleChip(achievement: title)
                } else if friend.profile.isOwner {
                    OwnerTag()
                }
                if let song = friend.listening {
                    HStack(spacing: 6) {
                        EqualizerBars()
                        Text(song.title).lineLimit(1)
                    }
                    .font(.inter(13))
                    .foregroundStyle(.white.opacity(0.85))
                    if !song.artist.isEmpty {
                        Text(song.artist).font(.inter(12)).foregroundStyle(FriendsLook.faint).lineLimit(1)
                    }
                } else {
                    Text(friend.lastSeen ?? Social.label(for: friend.shownStatus))
                        .font(.inter(13))
                        .foregroundStyle(friend.shownStatus == "offline" ? FriendsLook.faint : Theme.statusColor(friend.shownStatus))
                }
            }
            Spacer(minLength: 6)
            if let room = friend.presence?.jamCode, friend.shownStatus != "offline",
               ListenTogether.shared.session?.code != room {
                JoinRoomButton(code: room)
            } else if let song = friend.listening {
                Button {
                    FriendsActions.playAlong(friend)
                } label: {
                    Artwork(url: song.artworkSmall, corner: 10)
                        .frame(width: 46, height: 46)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "play.fill")
                                .font(.inter(9, .bold))
                                .padding(5)
                                .background(.white, in: Circle())
                                .foregroundStyle(.black)
                                .offset(x: 4, y: 4)
                        }
                }
                .buttonStyle(Pressable(scale: 0.88))
            } else if let best = (showcase?.badges ?? []).compactMap(Achievements.byId).max(by: { $0.tier.rawValue < $1.tier.rawValue }) {
                Medallion(achievement: best, unlocked: true, size: 34)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }
}

private struct Burst: Identifiable {
    let id = UUID()
    let emoji: String
    let x: CGFloat
}

private struct FloatingEmoji: View {
    let emoji: String
    let x: CGFloat
    @State private var up = false

    var body: some View {
        Text(emoji)
            .font(.system(size: 44))
            .scaleEffect(up ? 1.5 : 0.5)
            .offset(x: x, y: up ? -280 : 0)
            .opacity(up ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 1.2)) { up = true }
            }
    }
}

/// A friend's profile: their real card (it leans and flips), their name in the style they unlocked, the profile song,
/// what they're playing, how alike you are, their favorites, medals and on repeat, and emoji reactions.
struct FriendSheet: View {
    let friendId: String
    @Environment(\.dismiss) private var dismiss
    @State private var bursts: [Burst] = []
    @State private var confirmRemove = false
    @State private var showBlend = false
    @State private var flipped = false
    @State private var theirs: [TasteSong]?
    @State private var glow = false

    private var social: Social { Social.shared }
    private var friend: Friend? { social.friends.first { $0.id == friendId } }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.ignoresSafeArea()
            if let friend {
                let showcase = social.showcases[friend.id]
                hero(friend, showcase: showcase)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        card(friend, showcase: showcase)
                            .padding(.top, 34)
                        header(friend, showcase: showcase)
                            .padding(.top, 18)
                        if let showcase, showcase.anthem != nil {
                            AnthemPill(showcase: showcase)
                                .padding(.top, 14)
                                .padding(.horizontal, 20)
                        }
                        if let song = friend.listening {
                            liveCard(friend, song: song)
                                .padding(.top, 18)
                        }
                        stats(friend)
                            .padding(.top, 16)
                        actions(friend)
                            .padding(.top, 12)
                        shared(friend)
                        if let showcase {
                            favorites(friend, showcase: showcase)
                            medals(friend, showcase: showcase)
                        }
                        onRepeat(friend)
                        reactions(friend)
                            .padding(.top, 26)
                        Button(role: .destructive) {
                            confirmRemove = true
                        } label: {
                            Text("Remove friend").font(.inter(14, .medium)).foregroundStyle(Color.red.opacity(0.8))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 26)
                    }
                }
                .scrollIndicators(.hidden)
                .confirmationDialog("Remove \(friend.profile.name)?", isPresented: $confirmRemove, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) {
                        Task {
                            await social.remove(friend.id)
                            dismiss()
                        }
                    }
                }
            } else {
                VStack {
                    Spacer()
                    Text("Not friends anymore").foregroundStyle(Theme.muted)
                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(.white)
        .overlay(alignment: .center) {
            ZStack {
                ForEach(bursts) { burst in
                    FloatingEmoji(emoji: burst.emoji, x: burst.x)
                }
            }
            .allowsHitTesting(false)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showBlend) {
            BlendView(friendIds: [friendId])
        }
        .task(id: friendId) {
            theirs = await Tastes.of([friendId])?[friendId] ?? []
        }
    }

    // MARK: pieces

    /// a soft glow behind the card: what they're playing, blurred, or the colours of their name
    private func hero(_ friend: Friend, showcase: Showcase?) -> some View {
        let colors = (showcase?.style ?? .CLASSIC) == .CLASSIC
            ? [Color(hexString: "6E5BFF"), Color(hexString: "FF5FA2")]
            : Array((showcase?.style ?? .CLASSIC).colors.prefix(2))
        return ZStack {
            if let song = friend.listening {
                Artwork(url: song.artworkLarge, corner: 0)
                    .blur(radius: 60)
                    .opacity(0.7)
            } else {
                RadialGradient(colors: [colors[0].opacity(0.55), .clear], center: .topLeading, startRadius: 0, endRadius: 380)
                RadialGradient(colors: [colors[colors.count - 1].opacity(0.45), .clear], center: .topTrailing, startRadius: 0, endRadius: 360)
                    .scaleEffect(glow ? 1.15 : 0.95)
                    .animation(.easeInOut(duration: 5).repeatForever(autoreverses: true), value: glow)
            }
            LinearGradient(colors: [.clear, Theme.background], startPoint: .center, endPoint: .bottom)
        }
        .frame(height: 460)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { glow = !SmoothMode.on }
    }

    private func card(_ friend: Friend, showcase: Showcase?) -> some View {
        VStack(spacing: 8) {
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
            .frame(maxWidth: 340)
            Text(flipped ? "Tap to flip back" : "Tap the card for their badges")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(FriendsLook.faint)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
    }

    private func header(_ friend: Friend, showcase: Showcase?) -> some View {
        let status = friend.shownStatus
        let statusText = friend.listening != nil ? "Listening" : (friend.lastSeen ?? Social.label(for: status))
        let statusColor = status == "offline" ? FriendsLook.faint : Theme.statusColor(status)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                StyledName(text: friend.profile.name, style: showcase?.style ?? .CLASSIC, size: 32)
                if friend.profile.isOwner {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 18)).foregroundStyle(Theme.accent)
                }
            }
            HStack(spacing: 8) {
                Text("@\(friend.profile.username)").font(.inter(14, .medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                HStack(spacing: 5) {
                    Circle().fill(statusColor).frame(width: 7, height: 7)
                    Text(statusText).font(.inter(11, .semibold)).foregroundStyle(statusColor).lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(statusColor.opacity(0.16)))
            }
            HStack(spacing: 6) {
                if let title = showcase?.title { TitleChip(achievement: title) }
                if friend.profile.isOwner { OwnerTag() }
            }
            if let bio = showcase?.bio {
                Text(bio).font(.inter(14, .medium)).foregroundStyle(.white.opacity(0.8)).padding(.top, 2)
            }
        }
        .padding(.horizontal, 24)
    }

    private func liveCard(_ friend: Friend, song: Song) -> some View {
        HStack(spacing: 12) {
            Artwork(url: song.artworkSmall, corner: 12).frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    EqualizerBars()
                    Text("LISTENING NOW").font(.inter(10, .heavy)).tracking(1.2).foregroundStyle(Theme.accent)
                }
                Text(song.title).font(.inter(15, .bold)).lineLimit(1)
                Text(song.artist).font(.inter(13)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
            Spacer(minLength: 6)
            Button {
                FriendsActions.playAlong(friend)
                dismiss()
            } label: {
                Image(systemName: "headphones")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 44, height: 44)
                    .background(.white, in: Circle())
            }
            .buttonStyle(Pressable(scale: 0.88))
            .accessibilityLabel("Play along")
        }
        .padding(12)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 16)
    }

    /// match, songs on their profile and medals, side by side
    private func stats(_ friend: Friend) -> some View {
        let mine = Tastes.mine()
        let match = (theirs?.isEmpty == false && !mine.isEmpty) ? Blend.match(mine, theirs ?? []) : nil
        let medals = social.showcases[friend.id]?.badges.count ?? 0
        return HStack(spacing: 8) {
            statTile(match.map { "\($0)%" } ?? "–", "Match", colors: [Color(hexString: "FF5FA2"), Color(hexString: "6E5BFF")])
            statTile("\(medals)", "Medals", colors: Tier.gold.colors)
            statTile(theirs.map { "\($0.count)" } ?? "–", "On repeat", colors: [Color(hexString: "3AA8FF"), Color(hexString: "7CF5E1")])
        }
        .padding(.horizontal, 16)
    }

    private func statTile(_ value: String, _ label: String, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.inter(24, .black))
                .foregroundStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            Text(label.uppercased()).font(.inter(10, .heavy)).tracking(1.1).foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func actions(_ friend: Friend) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button { showBlend = true } label: {
                    Pill(title: "Blend with \(friend.profile.name)", icon: "circle.hexagongrid.fill", iconColor: .black, filled: true)
                }
                if let room = friend.presence?.jamCode, friend.shownStatus != "offline" {
                    JoinRoomButton(code: room)
                }
            }
            .buttonStyle(Pressable())
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder private func shared(_ friend: Friend) -> some View {
        let mine = Tastes.mine()
        if let theirs, !theirs.isEmpty, !mine.isEmpty {
            let artists = Blend.sharedArtists([BlendMember(id: "me", name: "You", songs: mine),
                                               BlendMember(id: friend.id, name: friend.profile.name, songs: theirs)])
            if !artists.isEmpty {
                label("You both love")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(artists, id: \.self) { name in
                            Text(name)
                                .font(.inter(13, .semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Color.white.opacity(0.08)))
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    @ViewBuilder private func favorites(_ friend: Friend, showcase: Showcase) -> some View {
        if !showcase.favorites.isEmpty {
            label("\(friend.profile.name)'s favorites", action: "Play all") {
                Player.shared.playAll(showcase.favorites.map(\.song))
                dismiss()
            }
            VStack(spacing: 6) {
                ForEach(Array(showcase.favorites.enumerated()), id: \.element.id) { index, song in
                    ShowcaseSongRow(song: song, trailing: "play.fill", index: index + 1) {
                        Player.shared.play(song.song, in: showcase.favorites.map(\.song))
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder private func medals(_ friend: Friend, showcase: Showcase) -> some View {
        if !showcase.badges.isEmpty {
            label("Achievements · \(showcase.badges.count)/\(Achievements.all.count)")
            AchievementGrid(earned: Set(showcase.badges), only: showcase.badges, size: 54)
                .padding(.horizontal, 16)
        }
    }

    @ViewBuilder private func onRepeat(_ friend: Friend) -> some View {
        if let theirs, !theirs.isEmpty {
            let songs = theirs.prefix(8).map { Song(id: $0.id, title: $0.title, artist: $0.artist, artwork: $0.art) }
            label("\(friend.profile.name) has on repeat", action: "Play all") {
                Player.shared.playAll(theirs.map { Song(id: $0.id, title: $0.title, artist: $0.artist, artwork: $0.art) })
                dismiss()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(songs) { song in
                        Button {
                            Player.shared.play(song, in: songs)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Artwork(url: song.artworkLarge, corner: 14).frame(width: 120, height: 120)
                                Text(song.title).font(.inter(13, .semibold)).lineLimit(1)
                                Text(song.artist).font(.inter(12)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                            }
                            .frame(width: 120, alignment: .leading)
                        }
                        .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func reactions(_ friend: Friend) -> some View {
        VStack(spacing: 10) {
            Text("SEND A REACTION").font(.inter(11, .heavy)).tracking(1.4).foregroundStyle(.white.opacity(0.5))
            HStack(spacing: 10) {
                ForEach(Social.reactions, id: \.self) { emoji in
                    Button {
                        send(emoji, to: friend)
                    } label: {
                        Text(emoji)
                            .font(.system(size: 26))
                            .frame(width: 48, height: 48)
                            .glassBubble(Circle(), fallback: Color.white.opacity(0.1))
                    }
                    .buttonStyle(Pressable(scale: 0.8))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func label(_ text: String, action: String? = nil, perform: (() -> Void)? = nil) -> some View {
        HStack {
            Text(text.uppercased()).font(.inter(11, .heavy)).tracking(1.4).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            Spacer()
            if let action, let perform {
                Button(action: perform) {
                    Text(action).font(.inter(13, .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(Pressable())
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 26)
        .padding(.bottom, 10)
    }

    private func send(_ emoji: String, to friend: Friend) {
        let burst = Burst(emoji: emoji, x: CGFloat.random(in: -90...90))
        bursts.append(burst)
        Haptics.tap()
        Task {
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            bursts.removeAll { $0.id == burst.id }
        }
        Task {
            let sent = await social.react(to: friend, emoji: emoji)
            if sent {
                Toaster.shared.show("Sent \(emoji) to \(friend.profile.name)", emoji: emoji)
            }
        }
    }
}

struct AddFriendSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var sending = false
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Type their friend code (RP-…) or username, or paste their invite link.")
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                HStack {
                    TextField("RP-ABCDE or username", text: $text)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit { Task { await send() } }
                    Button("Paste") {
                        if let pasted = UIPasteboard.general.string { text = pasted }
                    }
                    .font(.inter(.subheadline, .semibold))
                }
                .padding(14)
                .card(14)
                if let problem {
                    Text(problem).font(.inter(.subheadline)).foregroundStyle(.red)
                }
                Button {
                    Task { await send() }
                } label: {
                    HStack(spacing: 8) {
                        if sending { ProgressView().tint(.black) }
                        Text("Send request").fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.gradient, in: Capsule())
                    .foregroundStyle(.black)
                }
                .buttonStyle(Pressable(scale: 0.97))
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || sending)
                Label("Or point your iPhone camera at a friend's QR code: it opens Re:Play and sends the request for you.",
                      systemImage: "qrcode.viewfinder")
                    .font(.inter(.footnote))
                    .foregroundStyle(Theme.muted)
                Spacer()
            }
            .padding(20)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Add a friend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func send() async {
        guard !sending else { return }
        sending = true
        problem = nil
        if let why = await Social.shared.addFriend(text) {
            problem = why
            sending = false
        } else {
            sending = false
            Haptics.success()
            Toaster.shared.show("Friend request sent", emoji: "👋")
            dismiss()
        }
    }
}

/// Android's "Claim your @": your card leaning up top, filling in as you type, then the @ field with Claim inside it.
struct CreateProfileView: View {
    @State private var handle = ""
    @State private var displayName = ""
    @State private var saving = false
    @State private var problem: String?
    @FocusState private var typing: Field?

    private enum Field { case handle, name }

    /// Android's do-not-disturb red, for a name that didn't work
    private static let errorRed = Color(red: 0xF2 / 255, green: 0x3F / 255, blue: 0x43 / 255)

    private var canClaim: Bool { handle.count >= 3 && !saving }

    private var cardName: String {
        let name = displayName.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { return name }
        return handle.isEmpty ? "{username}" : handle
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LeaningCard { moment in
                    MochyCardFace(name: cardName, avatar: nil, number: "RP-?????",
                                  caption: handle.isEmpty ? "pick your @" : "@\(handle)",
                                  pressed: moment.pressed, sheen: moment.sheen, marquee: moment.marquee)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)

                FriendsSectionLabel(text: "Claim your @")
                HStack(spacing: 0) {
                    Text("@")
                        .font(.inter(15))
                        .foregroundStyle(FriendsLook.faint)
                    TextField("", text: $handle, prompt: Text("username").foregroundStyle(FriendsLook.faint))
                        .font(.inter(15))
                        .foregroundStyle(.white)
                        .tint(.white)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($typing, equals: .handle)
                        .onSubmit(claim)
                    Button(action: claim) {
                        FriendsPill(title: saving ? "…" : "Claim", primary: true)
                            .opacity(canClaim || saving ? 1 : 0.6)
                    }
                    .buttonStyle(Pressable())
                    .disabled(!canClaim)
                    .padding(.leading, 8)
                }
                .padding(.leading, 20)
                .padding(.trailing, 4)
                .frame(height: 52)
                .background(FriendsLook.surfaceHi, in: Capsule())
                .contentShape(Capsule())
                .onTapGesture { typing = .handle }
                .padding(.horizontal, 12)
                .onChange(of: handle) { _, typed in
                    // the same rule as Android: letters, numbers, _ and . only, up to 24
                    let clean = String(typed.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }.prefix(24))
                    if clean != typed { handle = clean }
                    problem = nil
                }
                Text(problem ?? "Friends find you by this, on iPhone and Android. 3 to 24 letters, numbers, _ or .")
                    .font(.inter(13))
                    .foregroundStyle(problem == nil ? FriendsLook.faint : Self.errorRed)
                    .padding(.horizontal, 32)
                    .padding(.top, 10)

                FriendsSectionLabel(text: "Card name", trailing: "OPTIONAL")
                TextField("", text: $displayName, prompt: Text("Display name").foregroundStyle(FriendsLook.faint))
                    .font(.inter(15))
                    .foregroundStyle(.white)
                    .tint(.white)
                    .submitLabel(.done)
                    .focused($typing, equals: .name)
                    .padding(.horizontal, 20)
                    .frame(height: 52)
                    .background(FriendsLook.surfaceHi, in: Capsule())
                    .contentShape(Capsule())
                    .onTapGesture { typing = .name }
                    .padding(.horizontal, 12)
                Text("The big name on your card. Leave it empty and your @ goes there.")
                    .font(.inter(13))
                    .foregroundStyle(FriendsLook.faint)
                    .padding(.horizontal, 32)
                    .padding(.top, 10)
            }
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func claim() {
        guard canClaim else { return }
        typing = nil
        Task {
            saving = true
            problem = await Social.shared.createProfile(username: handle, displayName: displayName)
            saving = false
            if problem == nil { Haptics.success() }
        }
    }
}

/// This week's leaderboard: a podium for the top three (first in the middle, a step higher, with a crown), everyone
/// else in a list under it, and your own place pinned at the bottom with how far you are from the next spot up.
struct WeekBoardView: View {
    let entries: [BoardEntry]
    var avatars: [String: Data] = [:]

    @State private var shown = false

    private var podium: [BoardEntry] { Array(entries.prefix(3)) }
    private var rest: [BoardEntry] { Array(entries.dropFirst(3)) }
    private var me: BoardEntry? { entries.first(where: \.isMe) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FriendsSectionLabel(text: "This week", trailing: "MINUTES")
            if entries.isEmpty {
                FriendsNotice(title: "Nobody's on the board yet", text: "Play some music and you'll be the first one this week 👀")
            } else {
                VStack(spacing: 14) {
                    podiumView
                    if !rest.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(rest) { entry in
                                BoardRow(entry: entry, avatar: avatars[entry.userId], shown: shown)
                            }
                        }
                        .background(FriendsLook.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                    if let me, me.rank > 1 {
                        chaseCard(me)
                    }
                }
                .padding(.horizontal, 12)
            }
        }
        .onAppear {
            guard !shown else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85).delay(0.1)) { shown = true }
        }
    }

    /// second, first, third, side by side on steps of different heights
    private var podiumView: some View {
        let order = [1, 0, 2].compactMap { podium[safe: $0] }
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(order) { entry in
                PodiumColumn(entry: entry, avatar: avatars[entry.userId], shown: shown)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 18)
    }

    /// your spot, and the minutes between you and the person one place up
    private func chaseCard(_ me: BoardEntry) -> some View {
        let ahead = entries.first { $0.rank == me.rank - 1 }
        let gap = max((ahead?.minutes ?? me.minutes) - me.minutes, 0)
        return HStack(spacing: 12) {
            Text("#\(me.rank)")
                .font(.inter(20, .bold).monospacedDigit())
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 2) {
                Text("You're #\(me.rank) this week")
                    .font(.inter(15, .semibold))
                    .foregroundStyle(.white)
                Text(gap == 0 ? "Tied with \(ahead?.name ?? "the next spot") 👀" : "\(gap) min behind \(ahead?.name ?? "the next spot")")
                    .font(.inter(13))
                    .foregroundStyle(FriendsLook.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "flame.fill")
                .foregroundStyle(FriendsLook.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(FriendsLook.surfaceHi, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// one place on the podium: avatar, name, minutes and a numbered step under them
private struct PodiumColumn: View {
    let entry: BoardEntry
    let avatar: Data?
    let shown: Bool

    private var first: Bool { entry.rank == 1 }
    private var step: CGFloat { entry.rank == 1 ? 104 : entry.rank == 2 ? 78 : 60 }
    private var fill: Double { entry.rank == 1 ? 0.2 : entry.rank == 2 ? 0.13 : 0.09 }

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                Avatar(name: entry.name, data: avatar, size: first ? 76 : 58)
                    .overlay(Circle().strokeBorder(Color.white.opacity(first ? 0.9 : 0.35), lineWidth: first ? 2.5 : 1.5))
                    .padding(.top, first ? 22 : 0)
                if first {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [OwnerTag.gold, Color(red: 1, green: 0.6, blue: 0.2)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: OwnerTag.gold.opacity(0.5), radius: 6)
                        .offset(y: -2)
                }
            }
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Text(entry.isMe ? "You" : entry.name)
                        .font(.inter(first ? 15 : 14, .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if entry.owner {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 11)).foregroundStyle(.white)
                    }
                }
                Text("\(shown ? entry.minutes : 0) min")
                    .font(.inter(13, .medium).monospacedDigit())
                    .foregroundStyle(FriendsLook.muted)
                    .contentTransition(.numericText(value: Double(shown ? entry.minutes : 0)))
                BoardMove(entry: entry)
            }
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 6, bottomTrailingRadius: 6,
                                       topTrailingRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(fill + 0.06), Color.white.opacity(fill * 0.4)],
                                         startPoint: .top, endPoint: .bottom))
                Text("\(entry.rank)")
                    .font(.inter(first ? 34 : 26, .heavy))
                    .foregroundStyle(Color.white.opacity(first ? 0.95 : 0.7))
                    .padding(.top, 10)
            }
            .frame(height: shown ? step : 0, alignment: .top)
            .clipped()
        }
    }
}

/// a place from fourth down: rank, avatar, name, how they moved since last week, minutes
private struct BoardRow: View {
    let entry: BoardEntry
    let avatar: Data?
    let shown: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text("\(entry.rank)")
                .font(.inter(15, .bold).monospacedDigit())
                .foregroundStyle(FriendsLook.muted)
                .frame(width: 24)
            Avatar(name: entry.name, data: avatar, size: 36)
            HStack(spacing: 4) {
                Text(entry.isMe ? "You" : entry.name)
                    .font(.inter(15, entry.isMe ? .bold : .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if entry.owner {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 11)).foregroundStyle(.white)
                }
            }
            Spacer(minLength: 6)
            BoardMove(entry: entry)
            Text("\(shown ? entry.minutes : 0) min")
                .font(.inter(14, .medium).monospacedDigit())
                .foregroundStyle(FriendsLook.muted)
                .contentTransition(.numericText(value: Double(shown ? entry.minutes : 0)))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(entry.isMe ? Color.white.opacity(0.07) : Color.clear)
    }
}

/// "▲2" when someone climbed since last week, "▼1" when they dropped, "NEW" when they weren't on it
private struct BoardMove: View {
    let entry: BoardEntry

    var body: some View {
        Group {
            if let last = entry.lastRank {
                if last > entry.rank {
                    Label("\(last - entry.rank)", systemImage: "arrowtriangle.up.fill").foregroundStyle(Color.green)
                } else if last < entry.rank {
                    Label("\(entry.rank - last)", systemImage: "arrowtriangle.down.fill").foregroundStyle(Color.orange)
                }
            } else {
                Text("NEW").foregroundStyle(FriendsLook.faint)
            }
        }
        .labelStyle(BoardMoveStyle())
        .font(.inter(10, .bold))
    }
}

private struct BoardMoveStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) {
            configuration.icon.font(.system(size: 7))
            configuration.title
        }
    }
}

// MARK: - Android's friends look

/// the same greys Android's friends tab uses
enum FriendsLook {
    static let surface = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
    static let surfaceHi = Color(red: 0x2F / 255, green: 0x2F / 255, blue: 0x2F / 255)
    static let muted = Color(red: 0xB5 / 255, green: 0xB5 / 255, blue: 0xB5 / 255)
    static let faint = Color(red: 0x7A / 255, green: 0x7A / 255, blue: 0x7A / 255)
}

/// "FRIENDS   2 ONLINE · 5": a small monospaced label over a block
struct FriendsSectionLabel: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(text.uppercased()).foregroundStyle(FriendsLook.muted)
            Spacer()
            if let trailing { Text(trailing).foregroundStyle(FriendsLook.faint) }
        }
        .font(.system(size: 12, design: .monospaced))
        .tracking(0.6)
        .padding(.horizontal, 24)
        .padding(.top, 26)
        .padding(.bottom, 10)
    }
}

/// a rounded grey panel with a title and a line under it, and a button if there's something to do
struct FriendsNotice<Action: View>: View {
    let title: String
    let text: String
    @ViewBuilder var action: Action

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.inter(17, .semibold)).foregroundStyle(.white)
            Text(text).font(.inter(13)).foregroundStyle(FriendsLook.muted).padding(.top, 6)
            if Action.self != EmptyView.self {
                action.padding(.top, 14)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FriendsLook.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 12)
    }
}

extension FriendsNotice where Action == EmptyView {
    init(title: String, text: String) {
        self.init(title: title, text: text) { EmptyView() }
    }
}

/// Android's friends pill: white for the main thing, grey for the rest
struct FriendsPill: View {
    let title: String
    var primary = false

    var body: some View {
        Text(title)
            .font(.inter(14, .semibold))
            .foregroundStyle(primary ? Color.black : Color.white)
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(primary ? Color.white : FriendsLook.surfaceHi, in: Capsule())
    }
}


/// Friends → Catch a song: opens Tap to share ready to receive from a friend nearby, an Android or a QR code
private struct CatchSongButton: View {
    var body: some View {
        Button { TapShare.shared.catchSong() } label: {
            HStack(spacing: 12) {
                Image(systemName: "iphone.radiowaves.left.and.right")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Theme.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Catch a song").font(.inter(15, .bold)).foregroundStyle(.white)
                    Text("From a friend nearby, an Android tap or a QR code")
                        .font(.inter(12, .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(12)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.08)))
        }
        .buttonStyle(Pressable(scale: 0.97))
    }
}
