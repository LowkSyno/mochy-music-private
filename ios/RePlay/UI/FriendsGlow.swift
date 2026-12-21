import SwiftUI

// The Friends page's second glow-up on iPhone: light from whatever your friends have on, everyone in a row of rings at
// the top like stories, and one grid with everything you can do together.

/// the colours of the covers your friends are playing, drifting behind the top of the page
struct FriendsAura: View {
    let friends: [Friend]
    @AppStorage(SmoothMode.key) private var smooth = false
    @State private var colors: [Color] = []

    private var covers: [URL] { friends.prefix(3).compactMap { $0.listening?.artworkSmall } }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: smooth || colors.isEmpty)) { context in
            let t = CGFloat(context.date.timeIntervalSinceReferenceDate)
            GeometryReader { geo in
                let w = geo.size.width
                ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                    let i = CGFloat(index)
                    let x = w * (0.15 + 0.36 * i) + sin(t / 4 + i * 2) * 40
                    let y = 90 + cos(t / 5 + i) * 34
                    RadialGradient(colors: [color.opacity(0.5), color.opacity(0)], center: .center, startRadius: 0, endRadius: w * 0.55)
                        .frame(width: w * 1.1, height: w * 1.1)
                        .position(x: x, y: y)
                }
            }
        }
        .frame(height: 420)
        .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: covers) {
            var found: [Color] = []
            for cover in covers {
                if let tint = await CoverTint.of(cover) { found.append(tint) }
            }
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 1)) { colors = found }
        }
    }
}

/// everyone in a row: a turning ring of colour round whoever has music on, their cover tucked in the corner
struct FriendRings: View {
    let friends: [Friend]
    let add: () -> Void
    let open: (Friend) -> Void

    private var social: Social { Social.shared }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                Button(action: add) {
                    VStack(spacing: 7) {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .bold))
                            .frame(width: 66, height: 66)
                            .background(.white.opacity(0.08), in: Circle())
                            .overlay(Circle().strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                            .padding(4)
                        Text("Add").font(.inter(12, .semibold)).foregroundStyle(FriendsLook.muted)
                    }
                }
                .accessibilityLabel("Add a friend")
                ForEach(friends) { friend in
                    Button { open(friend) } label: { ring(friend) }
                }
            }
            .buttonStyle(Pressable(scale: 0.92))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
        }
    }

    private func ring(_ friend: Friend) -> some View {
        let song = friend.listening
        let away = friend.shownStatus == "offline"
        return VStack(spacing: 7) {
            Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 66, status: song == nil && !away ? friend.shownStatus : nil)
                .opacity(away ? 0.5 : 1)
                .padding(4)
                .overlay {
                    if let song { ListeningRing(cover: song.artworkSmall) } else { Circle().strokeBorder(.white.opacity(away ? 0.08 : 0.25), lineWidth: 1.5) }
                }
                .overlay(alignment: .bottomTrailing) {
                    if let song {
                        Artwork(url: song.artworkSmall, corner: 8)
                            .frame(width: 28, height: 28)
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.black, lineWidth: 2))
                    }
                }
            Text(friend.profile.name.split(separator: " ").first.map(String.init) ?? friend.profile.name)
                .font(.inter(12, .semibold))
                .foregroundStyle(away ? FriendsLook.faint : .white)
                .lineLimit(1)
        }
        .frame(width: 76)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(song.map { "\(friend.profile.name), playing \($0.title)" } ?? "\(friend.profile.name), \(Social.label(for: friend.shownStatus))")
    }
}

private struct ListeningRing: View {
    let cover: URL?
    @AppStorage(SmoothMode.key) private var smooth = false
    @State private var tint = Color.green
    @State private var turned = false

    var body: some View {
        Circle()
            .strokeBorder(AngularGradient(colors: [tint, .white, tint.opacity(0.4), tint], center: .center), lineWidth: 3)
            .rotationEffect(.degrees(turned ? 360 : 0))
            .onAppear {
                guard !smooth, !turned else { return }
                withAnimation(.linear(duration: 5).repeatForever(autoreverses: false)) { turned = true }
            }
            .task(id: cover) {
                if let found = await CoverTint.of(cover) { tint = found }
            }
    }
}

/// everything you can do together, in one grid
struct FriendsTogether: View {
    let canBlend: Bool
    let blend: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Button {
                Haptics.tap()
                GuessGame.shared.presented = true
            } label: {
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [Color(red: 0.42, green: 0.3, blue: 1), Color(red: 1, green: 0.3, blue: 0.55), Color(red: 1, green: 0.55, blue: 0.3)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    HStack(spacing: -34) {
                        ForEach(0..<3, id: \.self) { index in
                            Circle()
                                .strokeBorder(.white.opacity(0.22 - Double(index) * 0.05), lineWidth: 16)
                                .frame(width: 110, height: 110)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .offset(x: 34, y: 10)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Guess the Song").font(.inter(23, .black)).tracking(-0.9)
                        Text(GuessGame.shared.record.games > 0 ? "Your best: \(GuessGame.shared.record.bestScore)" : "Play your friends, iPhone or Android")
                            .font(.inter(13, .semibold)).opacity(0.85)
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                            Text("Play").font(.inter(14, .heavy))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(.white, in: Capsule())
                        .padding(.top, 10)
                    }
                    .padding(18)
                }
                .frame(height: 146)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            .buttonStyle(Pressable(scale: 0.97))
            HStack(spacing: 10) {
                tile("Catch a song", "Nearby, a tap or a QR", icon: "iphone.radiowaves.left.and.right", color: Color(red: 0, green: 0.75, blue: 0.75)) {
                    TapShare.shared.catchSong()
                }
                tile("Blend", canBlend ? "Your taste and theirs" : "Add a friend first", icon: "circle.hexagongrid.fill", color: Color(red: 0.7, green: 0.45, blue: 1)) {
                    if canBlend { blend() } else { Toaster.shared.show("Add a friend first", icon: "person.badge.plus") }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
    }

    private func tile(_ title: String, _ detail: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(color.opacity(0.35), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.inter(16, .heavy)).tracking(-0.4)
                    Text(detail).font(.inter(12, .medium)).foregroundStyle(FriendsLook.muted).lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    FriendsLook.surface
                    RadialGradient(colors: [color.opacity(0.3), .clear], center: .topLeading, startRadius: 0, endRadius: 170)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.96))
    }
}

/// a wash of the song's colour behind a friend's row while they're playing something
struct RowGlow: View {
    let cover: URL?
    @State private var tint = Color.clear

    var body: some View {
        LinearGradient(colors: [tint.opacity(0.32), tint.opacity(0.06)], startPoint: .leading, endPoint: .trailing)
            .task(id: cover) {
                let found = await CoverTint.of(cover) ?? .clear
                withAnimation(.easeOut(duration: 0.5)) { tint = found }
            }
    }
}
