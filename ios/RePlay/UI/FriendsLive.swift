import SwiftUI

/// Friends → "Listening now": a big card for every friend playing something right now, with their cover glowing behind,
/// play along and quick reactions right on the card.
struct FriendsLiveCarousel: View {
    let friends: [Friend]
    let open: (Friend) -> Void

    private var social: Social { Social.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(Color.green).frame(width: 8, height: 8)
                    .shadow(color: .green, radius: 4)
                Text("Listening now")
                    .font(.inter(20, .bold))
                    .tracking(-0.6)
                    .foregroundStyle(.white)
                Spacer()
                Text("\(friends.count)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(FriendsLook.faint)
            }
            .padding(.horizontal, 24)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(friends) { friend in
                        FriendLiveCard(friend: friend, avatar: social.avatars[friend.id]) { open(friend) }
                            .leansAway()
                    }
                }
                .padding(.horizontal, 20)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }
}

private struct FriendLiveCard: View {
    let friend: Friend
    let avatar: Data?
    let open: () -> Void
    @State private var flying: [FlyingReaction] = []

    private static let reactions = ["🔥", "🥹", "💔"]

    var body: some View {
        let song = friend.listening
        ZStack(alignment: .bottomLeading) {
            Artwork(url: song?.artworkLarge ?? song?.artworkSmall, corner: 0)
                .frame(width: 270, height: 330)
                .scaleEffect(1.5)
                .blur(radius: 34)
                .opacity(0.9)
                .clipped()
                .allowsHitTesting(false)
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Avatar(name: friend.profile.name, data: avatar, size: 30, status: friend.shownStatus)
                    Text(friend.profile.name)
                        .font(.inter(14, .bold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    EqualizerBars(color: .white, animating: true)
                }
                Spacer(minLength: 0)
                Artwork(url: song?.artworkLarge ?? song?.artworkSmall, corner: 14)
                    .frame(width: 120, height: 120)
                    .shadow(color: .black.opacity(0.45), radius: 16, y: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song?.title ?? "")
                        .font(.inter(18, .heavy))
                        .tracking(-0.5)
                        .lineLimit(1)
                    Text(song?.artist ?? "")
                        .font(.inter(13, .medium))
                        .opacity(0.8)
                        .lineLimit(1)
                }
                HStack(spacing: 8) {
                    Button {
                        FriendsActions.playAlong(friend)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "headphones")
                            Text("Play along")
                        }
                        .font(.inter(13, .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(.white, in: Capsule())
                    }
                    .buttonStyle(Pressable(scale: 0.92))
                    Spacer(minLength: 0)
                    ForEach(Self.reactions, id: \.self) { emoji in
                        Button { react(emoji) } label: {
                            Text(emoji)
                                .font(.system(size: 18))
                                .frame(width: 36, height: 36)
                                .background(.white.opacity(0.16), in: Circle())
                        }
                        .buttonStyle(Pressable(scale: 0.8))
                        .accessibilityLabel("Send \(emoji)")
                    }
                }
            }
            .padding(14)
            ForEach(flying) { item in
                FlyUp(emoji: item.emoji, x: item.x)
            }
            .allowsHitTesting(false)
        }
        .foregroundStyle(.white)
        .frame(width: 270, height: 330)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onTapGesture(perform: open)
    }

    private func react(_ emoji: String) {
        let item = FlyingReaction(emoji: emoji, x: CGFloat.random(in: 140...240))
        flying.append(item)
        Haptics.tap()
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            flying.removeAll { $0.id == item.id }
        }
        Task {
            if await Social.shared.react(to: friend, emoji: emoji) {
                Toaster.shared.show("Sent \(emoji) to \(friend.profile.name)", emoji: emoji)
            }
        }
    }
}

private struct FlyingReaction: Identifiable {
    let id = UUID()
    let emoji: String
    let x: CGFloat
}

private struct FlyUp: View {
    let emoji: String
    let x: CGFloat
    @State private var up = false

    var body: some View {
        Text(emoji)
            .font(.system(size: 40))
            .position(x: x, y: up ? 40 : 290)
            .opacity(up ? 0 : 1)
            .scaleEffect(up ? 1.5 : 0.7)
            .onAppear { withAnimation(.easeOut(duration: 1.1)) { up = true } }
    }
}
