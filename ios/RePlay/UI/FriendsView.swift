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
    @State private var showBlendPicker = false

    private var social: Social { Social.shared }

    var body: some View {
        NavigationStack {
            Group {
                switch social.state {
                case .off:
                    message(icon: "person.2.slash", title: "Friends are off in this build",
                            text: "This copy of Re:Play was built without the friends server, so it can't sign in. Everything else works.")
                case .connecting:
                    ProgressView("Connecting…").frame(maxWidth: .infinity, maxHeight: .infinity)
                case .failed(let why):
                    VStack(spacing: 16) {
                        message(icon: "wifi.exclamationmark", title: "Friends couldn't connect", text: why)
                        Button("Try again") { Task { await social.start() } }
                            .buttonStyle(.borderedProminent)
                    }
                case .needsProfile:
                    CreateProfileView()
                case .ready:
                    ready
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Friends")
        }
        .sheet(item: $opened) { friend in
            FriendSheet(friendId: friend.id)
        }
        .sheet(isPresented: $showAdd) {
            AddFriendSheet()
        }
        .sheet(isPresented: $showBlendPicker) {
            BlendPickerSheet()
        }
    }

    private func message(icon: String, title: String, text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 42)).foregroundStyle(Theme.gradient)
            Text(title).font(.inter(.headline))
            Text(text).font(.inter(.subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var ready: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let me = social.me {
                    IDCard(me: me, avatar: social.avatars[me.id])
                        .padding(.horizontal, 20)
                    Text("Tap your card for your QR code")
                        .font(.inter(.caption))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, -14)
                    actions(me)
                    ListenTogetherCard()
                }
                if !social.requests.isEmpty {
                    requests
                }
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(title: "Your friends", subtitle: summary)
                    if social.friends.isEmpty {
                        VStack(spacing: 8) {
                            Text("No friends yet 👀").font(.inter(.headline))
                            Text("Share your code or QR and they'll show up here with what they're playing.")
                                .font(.inter(.subheadline))
                                .foregroundStyle(Theme.muted)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(22)
                        .card()
                    } else {
                        ForEach(social.friends) { friend in
                            FriendRowView(friend: friend, avatar: social.avatars[friend.id]) {
                                opened = OpenFriend(id: friend.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                WeekBoardView(entries: social.board)
                    .padding(.horizontal, 20)
            }
            .padding(.vertical, 10)
        }
        .contentMargins(.bottom, 20, for: .scrollContent)
        .refreshable {
            await social.refreshFriends()
            await social.refreshBoard()
        }
        .task {
            await social.refreshBoard()
        }
    }

    private var summary: String {
        let online = social.online.count
        let total = social.friends.count
        if total == 0 { return "Add people with their code" }
        return "\(online) online · \(total) total"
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
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Requests")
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
                            .background(Theme.surfaceStrong, in: Circle())
                    }
                }
                .buttonStyle(Pressable())
                .padding(12)
                .card(18)
            }
        }
        .padding(.horizontal, 20)
    }
}

/// Your friend card: name and code on the front, a QR code friends can scan on the back.
struct IDCard: View {
    let me: Profile
    let avatar: Data?
    @State private var flipped = false

    var body: some View {
        let angle: Double = flipped ? 180 : 0
        ZStack {
            front
                .modifier(FlipFace(angle: angle, isFront: true))
            back
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .modifier(FlipFace(angle: angle, isFront: false))
        }
        .frame(height: 220)
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .shadow(color: Theme.accent.opacity(0.25), radius: 26, y: 12)
        .onTapGesture {
            Haptics.tap()
            withAnimation(.spring(response: 0.65, dampingFraction: 0.72)) { flipped.toggle() }
        }
    }

    private var front: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [Theme.accent.opacity(0.95), Theme.accent2.opacity(0.9), Color(red: 0.12, green: 0.1, blue: 0.2)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.25), .clear], startPoint: .top, endPoint: .center))
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("RE:PLAY").font(.inter(.caption, .heavy)).kerning(2)
                    Spacer()
                    Text("FRIEND CARD").font(.inter(.caption2, .bold)).kerning(1.5).opacity(0.8)
                }
                Spacer()
                HStack(alignment: .bottom, spacing: 14) {
                    Avatar(name: me.name, data: avatar, size: 64)
                        .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 2))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(me.name).font(.inter(.title2, .bold)).lineLimit(1)
                            if me.isOwner {
                                Image(systemName: "checkmark.seal.fill").font(.inter(.headline))
                            }
                        }
                        Text("@\(me.username)").font(.inter(.subheadline, .medium)).opacity(0.85)
                    }
                    Spacer()
                }
                Text(me.friendCode)
                    .font(.system(.headline, design: .monospaced).weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.25), in: Capsule())
                    .padding(.top, 14)
            }
            .padding(20)
        }
        .foregroundStyle(.white)
    }

    private var back: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color(red: 0.1, green: 0.09, blue: 0.14))
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Theme.gradient, lineWidth: 2)
            HStack(spacing: 18) {
                if let qr = QRCode.image(for: me.addLink) {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(10)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .frame(width: 150, height: 150)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("SCAN TO ADD ME").font(.inter(.caption, .heavy)).kerning(1.5).foregroundStyle(Theme.accent)
                    Text("@\(me.username)").font(.inter(.headline))
                    Text(me.friendCode).font(.system(.subheadline, design: .monospaced))
                    HStack(spacing: 8) {
                        Button {
                            UIPasteboard.general.string = me.addLink
                            Haptics.success()
                            Toaster.shared.show("Link copied", detail: me.addLink, icon: "link")
                        } label: {
                            Image(systemName: "link").frame(width: 38, height: 38).background(Theme.surfaceStrong, in: Circle())
                        }
                        ShareLink(item: me.inviteText) {
                            Image(systemName: "square.and.arrow.up").frame(width: 38, height: 38).background(Theme.surfaceStrong, in: Circle())
                        }
                    }
                    .buttonStyle(Pressable(scale: 0.85))
                    .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(18)
        }
        .foregroundStyle(.white)
    }
}

/// shows the front for the first half of a flip and the back for the second half
private struct FlipFace: ViewModifier, Animatable {
    var angle: Double
    let isFront: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content
            .opacity((angle < 90) == isFront ? 1 : 0)
            .allowsHitTesting((angle < 90) == isFront)
    }
}

struct FriendRowView: View {
    let friend: Friend
    let avatar: Data?
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: friend.profile.name, data: avatar, size: 48, status: friend.shownStatus)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(friend.profile.name).font(.inter(.body, .semibold)).lineLimit(1)
                    if friend.profile.isOwner {
                        Image(systemName: "checkmark.seal.fill").font(.inter(.caption)).foregroundStyle(Theme.accent)
                    }
                }
                if let song = friend.listening {
                    HStack(spacing: 6) {
                        EqualizerBars()
                        Text("\(song.title) · \(song.artist)").lineLimit(1)
                    }
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.accent)
                } else {
                    Text(friend.lastSeen ?? Social.label(for: friend.shownStatus))
                        .font(.inter(.subheadline))
                        .foregroundStyle(Theme.muted)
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
                                .background(Theme.accent, in: Circle())
                                .foregroundStyle(.black)
                                .offset(x: 4, y: 4)
                        }
                }
                .buttonStyle(Pressable(scale: 0.88))
            }
        }
        .padding(12)
        .card(18)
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

/// A friend up close: what they're playing, play along, and emoji reactions.
struct FriendSheet: View {
    let friendId: String
    @Environment(\.dismiss) private var dismiss
    @State private var bursts: [Burst] = []
    @State private var confirmRemove = false
    @State private var showBlend = false

    private var social: Social { Social.shared }
    private var friend: Friend? { social.friends.first { $0.id == friendId } }

    var body: some View {
        VStack(spacing: 18) {
            if let friend {
                Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 96, status: friend.shownStatus)
                    .padding(.top, 28)
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Text(friend.profile.name).font(.inter(.title2, .bold))
                        if friend.profile.isOwner {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.accent)
                        }
                    }
                    Text("@\(friend.profile.username) · \(friend.lastSeen ?? Social.label(for: friend.shownStatus))")
                        .font(.inter(.subheadline))
                        .foregroundStyle(Theme.muted)
                }
                if let song = friend.listening {
                    HStack(spacing: 12) {
                        Artwork(url: song.artworkSmall, corner: 12).frame(width: 58, height: 58)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                EqualizerBars()
                                Text("LISTENING NOW").font(.inter(.caption2, .heavy)).foregroundStyle(Theme.accent)
                            }
                            Text(song.title).font(.inter(.headline)).lineLimit(1)
                            Text(song.artist).font(.inter(.subheadline)).foregroundStyle(Theme.muted).lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .card(18)
                    Button {
                        FriendsActions.playAlong(friend)
                        dismiss()
                    } label: {
                        Pill(title: "Play along", icon: "headphones", iconColor: .black, filled: true)
                    }
                    .buttonStyle(Pressable())
                }
                HStack(spacing: 10) {
                    Button { showBlend = true } label: {
                        Pill(title: "Blend with \(friend.profile.name)", icon: "circle.hexagongrid.fill")
                    }
                    if let room = friend.presence?.jamCode, friend.shownStatus != "offline" {
                        JoinRoomButton(code: room)
                    }
                }
                .buttonStyle(Pressable())
                VStack(spacing: 10) {
                    Text("Send a reaction").font(.inter(.caption, .semibold)).foregroundStyle(Theme.muted)
                    HStack(spacing: 10) {
                        ForEach(Social.reactions, id: \.self) { emoji in
                            Button {
                                send(emoji, to: friend)
                            } label: {
                                Text(emoji)
                                    .font(.system(size: 28))
                                    .frame(width: 48, height: 48)
                                    .background(Theme.surfaceStrong, in: Circle())
                            }
                            .buttonStyle(Pressable(scale: 0.8))
                        }
                    }
                }
                Spacer()
                Button(role: .destructive) {
                    confirmRemove = true
                } label: {
                    Text("Remove friend").font(.inter(.subheadline))
                }
                .padding(.bottom, 12)
                .confirmationDialog("Remove \(friend.profile.name)?", isPresented: $confirmRemove, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) {
                        Task {
                            await social.remove(friend.id)
                            dismiss()
                        }
                    }
                }
            } else {
                Spacer()
                Text("Not friends anymore").foregroundStyle(Theme.muted)
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .center) {
            ZStack {
                ForEach(bursts) { burst in
                    FloatingEmoji(emoji: burst.emoji, x: burst.x)
                }
            }
            .allowsHitTesting(false)
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showBlend) {
            BlendView(friendIds: [friendId])
        }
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

struct CreateProfileView: View {
    @State private var username = ""
    @State private var displayName = ""
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 54))
                    .foregroundStyle(Theme.gradient)
                    .padding(.top, 40)
                Text("Pick your username").font(.inter(.title2, .bold))
                Text("Friends find you by this, on iPhone and Android. 3 to 24 letters, numbers, _ or .")
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                VStack(spacing: 12) {
                    TextField("username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .card(14)
                    TextField("Display name (optional)", text: $displayName)
                        .padding(14)
                        .card(14)
                }
                if let problem {
                    Text(problem).font(.inter(.subheadline)).foregroundStyle(.red)
                }
                Button {
                    Task {
                        saving = true
                        problem = await Social.shared.createProfile(username: username, displayName: displayName)
                        saving = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        if saving { ProgressView().tint(.black) }
                        Text("Let's go").fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.gradient, in: Capsule())
                    .foregroundStyle(.black)
                }
                .buttonStyle(Pressable(scale: 0.97))
                .disabled(username.count < 3 || saving)
            }
            .padding(24)
        }
    }
}

struct WeekBoardView: View {
    let entries: [BoardEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "This week", subtitle: "Minutes listened, you and your friends")
            if entries.isEmpty {
                Text("Nobody's on the board yet this week 👀")
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(18)
                    .card(18)
            } else {
                ForEach(entries) { entry in
                    HStack(spacing: 12) {
                        Text(entry.rank == 1 ? "👑" : "#\(entry.rank)")
                            .font(.inter(.headline).monospacedDigit())
                            .frame(width: 36)
                        Text(entry.name + (entry.isMe ? " (you)" : ""))
                            .font(.body.weight(entry.isMe ? .bold : .medium))
                            .lineLimit(1)
                        if entry.owner {
                            Image(systemName: "checkmark.seal.fill").font(.inter(.caption)).foregroundStyle(Theme.accent)
                        }
                        Spacer()
                        if let last = entry.lastRank, last != entry.rank {
                            Image(systemName: last > entry.rank ? "arrow.up" : "arrow.down")
                                .font(.inter(.caption, .bold))
                                .foregroundStyle(last > entry.rank ? Color.green : Color.orange)
                        }
                        Text("\(entry.minutes) min")
                            .font(.inter(.subheadline).monospacedDigit())
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(12)
                    .background(entry.isMe ? Theme.accent.opacity(0.16) : Theme.surface,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }
}
