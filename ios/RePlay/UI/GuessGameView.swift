import SwiftUI

// Guess the Song 3.0's screens: the door (alone, with friends, or a code), the lobby, the round with its spinning
// record, the answer with its music video, and the podium. The game itself is in Core/GuessGame.swift.

/// each category's two colours and icon, the same ones Android gives it
struct GuessLook: Equatable {
    var icon: String
    /// its 3D picture, in the app's assets
    var art = "game_hero"
    var a: Color
    var b: Color
    var colors: [Color] { [a, b] }
    var gradient: LinearGradient { LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing) }

    init(_ icon: String, _ a: UInt32, _ b: UInt32, art: String = "game_hero") {
        self.icon = icon
        self.art = art
        self.a = Self.color(a)
        self.b = Self.color(b)
    }

    static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static let game = GuessLook("music.note", 0x7B5CFF, 0xFF4D8D)
    static let artist = GuessLook("music.mic", 0x6A5CFF, 0xFF4D8D, art: "game_artist")

    static func of(_ category: GuessCategory) -> GuessLook {
        switch category {
        case .likes: return GuessLook("heart.fill", 0xFF4D8D, 0xB57BFF, art: "game_likes")
        case .mostPlayed: return GuessLook("repeat", 0x7B5CFF, 0x00B8FF, art: "game_most_played")
        case .hits: return GuessLook("flame.fill", 0xFF5A36, 0xFFB03C, art: "game_hits")
        case .pop: return GuessLook("sparkle", 0xFF5CC8, 0xFF9A3C, art: "game_pop")
        case .hipHop: return GuessLook("headphones", 0xFFC94D, 0xFF6A3D, art: "game_hiphop")
        case .rnb: return GuessLook("moon.stars.fill", 0x9D4DFF, 0xFF4D8D, art: "game_rnb")
        case .throwbacks: return GuessLook("clock.arrow.circlepath", 0x00C2A8, 0x7B5CFF, art: "game_throwbacks")
        case .twoThousands: return GuessLook("opticaldisc.fill", 0x00B8FF, 0xB57BFF, art: "game_y2000s")
        case .twentyTens: return GuessLook("iphone", 0x3AA0FF, 0x00D39A, art: "game_y2010s")
        case .nineties: return GuessLook("radio.fill", 0xFF9A3C, 0xFF4D8D, art: "game_y90s")
        case .rock: return GuessLook("bolt.fill", 0xFF3B3B, 0x8E2DE2, art: "game_rock")
        case .latin: return GuessLook("party.popper.fill", 0xFF6A3D, 0xFFC94D, art: "game_latin")
        case .kpop: return GuessLook("sparkles", 0xFF7AD9, 0x6AD8FF, art: "game_kpop")
        case .viral: return GuessLook("chart.line.uptrend.xyaxis", 0x00E08A, 0x00B8FF, art: "game_viral")
        case .anime: return GuessLook("camera.macro", 0xFF8FB1, 0x8A7CFF, art: "game_anime")
        }
    }

    /// a running game only knows its category by name
    static func named(_ label: String) -> GuessLook {
        label.isEmpty ? game : GuessCategory(rawValue: label).map(of) ?? artist
    }
}

private enum GuessInk {
    static let right = GuessLook.color(0x23D17A)
    static let wrong = GuessLook.color(0xFF4D5E)
    static let gold = GuessLook.color(0xFFC94D)
    static let soft = Color.white.opacity(0.65)
    static let options = [GuessLook("a.circle.fill", 0xFF4D8D, 0xFF7A59), GuessLook("b.circle.fill", 0x7B5CFF, 0x3AA0FF),
                          GuessLook("c.circle.fill", 0x00C2A8, 0x00D36B), GuessLook("d.circle.fill", 0xFFB03C, 0xFF6A3D)]
}

private extension Int {
    var seconds: String { String(format: "%.1fs", Double(self) / 1000) }
}

struct GuessGameView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var setup = GuessSetup()
    @State private var asking = false

    private var game: GuessGame { GuessGame.shared }

    private var look: GuessLook {
        guard let s = game.session else { return .game }
        if s.snap.phase == GuessPhase.lobby { return s.hosting ? (setup.artist.isEmpty ? .of(setup.category) : .artist) : .game }
        return .named(s.snap.category)
    }

    /// changes exactly when the page should: a new phase or a new round
    private var pageKey: String {
        guard let s = game.session else { return "door" }
        if s.ended { return "ended" }
        return "\(s.snap.phase)-\(s.snap.round)-\(s.snap.songId == nil)"
    }

    var body: some View {
        ZStack {
            GuessBackdrop(look: look, art: game.session?.snap.phase == GuessPhase.reveal ? game.session?.snap.reveal?.song.song.artworkSmall : nil)
            VStack(spacing: 0) {
                topBar
                ZStack { page }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(pageKey)
                    .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .scale(scale: 1.04).combined(with: .opacity)))
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.86), value: pageKey)
            GuessEmojiRain(thrown: game.thrown)
        }
        .overlay(alignment: .top) { ToastView() }
        .foregroundStyle(.white)
        .onDisappear { game.leave() }
        .confirmationDialog("Leave the game?", isPresented: $asking, titleVisibility: .visible) {
            Button(game.session?.hosting == true && game.session?.code != nil ? "End it for everyone" : "Leave", role: .destructive) { dismiss() }
        }
        // the screen stays on while you're listening hard
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = ImportStayUp.shared.importing }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                let phase = game.session?.snap.phase
                if game.session?.ended == false, phase != GuessPhase.done, phase != nil { asking = true } else { dismiss() }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 40, height: 40)
                    .glassBubble(Circle())
            }
            .buttonStyle(Pressable(scale: 0.88))
            .accessibilityLabel("Close")
            Spacer(minLength: 0)
            if let s = game.session, s.snap.round > 0, s.snap.phase != GuessPhase.done, s.snap.phase != GuessPhase.lobby {
                rounds(s.snap)
                Spacer(minLength: 0)
                Text("\(s.me?.score ?? 0)")
                    .font(.inter(16, .heavy).monospacedDigit())
                    .contentTransition(.numericText(value: Double(s.me?.score ?? 0)))
                    .animation(.spring, value: s.me?.score)
                    .frame(minWidth: 40, minHeight: 40)
                    .padding(.horizontal, 6)
                    .glassBubble(Capsule())
                    .accessibilityLabel("Your score: \(s.me?.score ?? 0)")
            } else {
                Color.clear.frame(width: 40, height: 40)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    /// one bar per round: got it, missed it, this one, still to come
    private func rounds(_ snap: GuessSnapshot) -> some View {
        VStack(spacing: 6) {
            Text(snap.double ? "Last round · double points" : "Round \(snap.round) of \(snap.rounds)")
                .font(.inter(13, .bold))
                .foregroundStyle(snap.double ? GuessInk.gold : .white)
            HStack(spacing: 3) {
                ForEach(1...max(snap.rounds, 1), id: \.self) { round in
                    Capsule()
                        .fill(Color.white.opacity(round == snap.round ? 1 : round < snap.round ? 0.55 : 0.18))
                        .frame(maxWidth: round == snap.round ? 22 : 10)
                        .frame(height: 4)
                }
            }
            .frame(maxWidth: 170)
        }
    }

    @ViewBuilder private var page: some View {
        if let s = game.session {
            if s.ended {
                GuessEnded(never: s.snap.hostId.isEmpty) { game.leave() }
            } else {
                switch s.snap.phase {
                case GuessPhase.lobby:
                    if s.hosting { GuessLobby(setup: $setup, session: s) } else { GuessWaiting(session: s) }
                case GuessPhase.countdown:
                    GuessCountdown(session: s, look: look)
                case GuessPhase.playing:
                    GuessRoundPage(session: s, look: look)
                case GuessPhase.reveal:
                    GuessRevealPage(session: s, look: look)
                default:
                    GuessPodium(session: s) { dismiss() }
                }
            }
        } else {
            GuessDoor()
        }
    }
}

// MARK: - behind it all

/// the category's colours drifting in the dark, and the answer's cover blooming through when it's shown
private struct GuessBackdrop: View {
    let look: GuessLook
    let art: URL?
    @AppStorage(SmoothMode.key) private var smooth = false

    var body: some View {
        ZStack {
            Color.black
            TimelineView(.animation(minimumInterval: 1 / 20, paused: smooth)) { context in
                let t = CGFloat(context.date.timeIntervalSinceReferenceDate)
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    blob(look.a, 0.55, size: w * 1.3).position(x: w * (0.2 + 0.18 * sin(t / 5)), y: h * (0.12 + 0.06 * cos(t / 4)))
                    blob(look.b, 0.45, size: w * 1.4).position(x: w * (0.85 + 0.15 * cos(t / 6)), y: h * (0.45 + 0.1 * sin(t / 7)))
                    blob(look.a, 0.3, size: w * 1.2).position(x: w * (0.3 + 0.2 * cos(t / 8)), y: h * (0.95 + 0.05 * sin(t / 5)))
                }
            }
            .animation(.easeInOut(duration: 0.8), value: look)
            if let art {
                Color.clear
                    .overlay { Artwork(url: art, corner: 0).scaleEffect(1.4).blur(radius: 60).opacity(0.75) }
                    .clipped()
                    .transition(.opacity)
            }
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
        }
        .animation(.easeInOut(duration: 0.6), value: art)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func blob(_ color: Color, _ strength: Double, size: CGFloat) -> some View {
        RadialGradient(colors: [color.opacity(strength), color.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2)
            .frame(width: size, height: size)
    }
}

private struct GuessEmojiRain: View {
    let thrown: [GuessGame.Thrown]

    var body: some View {
        GeometryReader { geo in
            ForEach(thrown) { item in
                FloatUp(item: item, height: geo.size.height)
                    .position(x: geo.size.width * item.x, y: geo.size.height * 0.82)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct FloatUp: View {
        let item: GuessGame.Thrown
        let height: CGFloat
        @State private var up = false

        var body: some View {
            VStack(spacing: 2) {
                Text(item.emoji).font(.system(size: 42))
                if !item.name.isEmpty { Text(item.name).font(.inter(11, .bold)).foregroundStyle(.white.opacity(0.8)) }
            }
            .scaleEffect(up ? 1.25 : 0.5)
            .offset(y: up ? -height * 0.6 : 0)
            .opacity(up ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 2.2)) { up = true } }
        }
    }
}

// MARK: - shared pieces

/// one of the game's 3D pictures, the same ones Android has, all modelled and rendered for Re:Play
struct GameArt: View {
    let name: String

    init(_ name: String) { self.name = name }

    var body: some View {
        Image(name).resizable().scaledToFit().accessibilityHidden(true)
    }
}

/// the game's own picture: it pops in and floats, or just sits there in smooth mode
struct GuessHero: View {
    @State private var shown = false
    @State private var floating = false

    var body: some View {
        GameArt("game_hero")
            .scaleEffect(shown ? 1 : 0.7)
            .offset(y: floating ? -6 : 4)
            .rotationEffect(.degrees(floating ? 2 : -2))
            .onAppear {
                guard !SmoothMode.on else {
                    shown = true
                    return
                }
                withAnimation(.spring(response: 0.6, dampingFraction: 0.5)) { shown = true }
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { floating = true }
            }
    }
}

/// a vinyl with the category's colours on its label; it spins while the clip plays
private struct GuessRecordArt: View {
    let look: GuessLook
    var spinning = true
    @AppStorage(SmoothMode.key) private var smooth = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !spinning || smooth)) { context in
            let angle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4 * 360
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                ZStack {
                    Circle().fill(Color(white: 0.06))
                    ForEach(1..<7, id: \.self) { ring in
                        Circle().strokeBorder(Color.white.opacity(0.05), lineWidth: 1).padding(side * 0.045 * CGFloat(ring))
                    }
                    // the light the grooves catch, turning with it
                    Circle().fill(AngularGradient(colors: [.white.opacity(0.16), .clear, .white.opacity(0.1), .clear, .white.opacity(0.16)], center: .center))
                    Circle().fill(look.gradient).frame(width: side * 0.4, height: side * 0.4)
                    Image(systemName: look.icon).font(.system(size: side * 0.13, weight: .bold))
                    Circle().fill(.black).frame(width: side * 0.03, height: side * 0.03).offset(y: -side * 0.15)
                }
                .rotationEffect(.degrees(spinning && !smooth ? angle : 0))
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct GuessGlass<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.1)))
    }
}

private struct GuessMainButton: View {
    let title: String
    var icon: String?
    var look: GuessLook = .game
    var busy = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.thud()
            action()
        } label: {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(.white) } else if let icon { Image(systemName: icon).font(.system(size: 16, weight: .bold)) }
                Text(title).font(.inter(17, .heavy)).tracking(-0.3)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(look.gradient, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.25)))
            .shadow(color: look.a.opacity(0.5), radius: 18, y: 6)
        }
        .buttonStyle(Pressable(scale: 0.96))
        .disabled(busy)
    }
}

// MARK: - the door

private struct GuessDoor: View {
    @State private var code = ""
    @FocusState private var typing: Bool
    private var game: GuessGame { GuessGame.shared }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                GuessHero()
                    .frame(width: 250, height: 250)
                    .padding(.top, -6)
                Text("Guess the Song").font(.inter(38, .black)).tracking(-1.6)
                Text("A few seconds of music. Name it before the clock does.")
                    .font(.inter(15, .medium))
                    .foregroundStyle(GuessInk.soft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
                    .padding(.bottom, 8)
                if game.record.games > 0 { stats }
                door(art: "game_solo", title: "Play solo", detail: "Beat your own best score", look: GuessLook("", 0x7B5CFF, 0x3AA0FF)) {
                    Task { await game.host(withFriends: false) }
                }
                door(art: "game_friends", title: "Play with friends", detail: "iPhone and Android, all in one room", look: GuessLook("", 0xFF4D8D, 0xFF7A59)) {
                    guard game.canPlayWithFriends else {
                        Toaster.shared.show("Sign in on the Friends tab first", icon: "person.2.slash")
                        return
                    }
                    Task {
                        if !(await game.host(withFriends: true)) {
                            Toaster.shared.show("Couldn't start a room", detail: "Friends isn't connected yet", icon: "person.2.slash")
                        }
                    }
                }
                join
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .disabled(game.busy)
    }

    private var stats: some View {
        let record = game.record
        return HStack(spacing: 8) {
            stat("\(record.bestScore)", "best score")
            stat(record.rounds > 0 ? "\(record.right * 100 / record.rounds)%" : "–", "got right")
            stat("\(record.bestStreak)", "best streak")
            stat(record.fastestMs?.seconds ?? "–", "fastest")
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.inter(18, .heavy).monospacedDigit())
            Text(label).font(.inter(11, .medium)).foregroundStyle(GuessInk.soft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func door(art: String, title: String, detail: String, look: GuessLook, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 14) {
                GameArt(art).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.inter(18, .heavy)).tracking(-0.4)
                    Text(detail).font(.inter(13, .medium)).foregroundStyle(GuessInk.soft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(.white.opacity(0.4))
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(LinearGradient(colors: [look.a.opacity(0.42), look.b.opacity(0.16)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.1)))
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    private var join: some View {
        HStack(spacing: 10) {
            TextField("", text: $code, prompt: Text("Got a code?").foregroundColor(.white.opacity(0.45)))
                .font(.inter(17, .bold))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.join)
                .focused($typing)
                .onSubmit(go)
            Button("Join", action: go)
                .font(.inter(15, .heavy))
                .foregroundStyle(.black)
                .padding(.horizontal, 20)
                .frame(height: 42)
                .background(.white.opacity(code.count >= 4 ? 1 : 0.35), in: Capsule())
                .disabled(code.count < 4)
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(height: 58)
        .background(.white.opacity(0.08), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(typing ? 0.4 : 0.1)))
    }

    private func go() {
        typing = false
        Task {
            if let problem = await game.join(code) { Toaster.shared.show("Couldn't join", detail: problem, icon: "exclamationmark.circle") }
        }
    }
}

// MARK: - the lobby

private struct GuessLobby: View {
    @Binding var setup: GuessSetup
    let session: GuessGame.Session
    @State private var byArtist = false
    @FocusState private var typing: Bool

    private var look: GuessLook { byArtist ? .artist : .of(setup.category) }
    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let code = session.code { room(code) }
                VStack(alignment: .leading, spacing: 10) {
                    Text("What are we playing?").font(.inter(22, .heavy)).tracking(-0.7)
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(GuessCategory.allCases) { category in
                            tile(category.rawValue, .of(category), on: !byArtist && setup.category == category) {
                                byArtist = false
                                setup.artist = ""
                                setup.category = category
                            }
                        }
                        tile("An artist", .artist, on: byArtist) {
                            byArtist = true
                            typing = true
                        }
                    }
                    if byArtist {
                        TextField("", text: $setup.artist, prompt: Text("Whose songs?").foregroundColor(.white.opacity(0.45)))
                            .font(.inter(16, .bold))
                            .autocorrectionDisabled()
                            .focused($typing)
                            .padding(.horizontal, 18)
                            .frame(height: 52)
                            .background(.white.opacity(0.1), in: Capsule())
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                GuessGlass {
                    choice("How you answer", [("Pick one of four", false), ("Type it", true)], $setup.typed)
                    choice("Rounds", [("5", 5), ("10", 10), ("15", 15)], $setup.rounds)
                    choice("Clip", [("10 sec", 10), ("20 sec", 20), ("30 sec", 30)], $setup.clipSeconds)
                    if !setup.typed {
                        Toggle(isOn: $setup.tricky) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Tricky answers").font(.inter(15, .bold))
                                Text("Wrong ones by the same artist when it can").font(.inter(12, .medium)).foregroundStyle(GuessInk.soft)
                            }
                        }
                        .tint(look.a)
                    } else {
                        Text("Typos are fine. The right artist alone is worth 150.").font(.inter(12, .medium)).foregroundStyle(GuessInk.soft)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: byArtist)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: setup.typed)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onAppear { byArtist = !setup.artist.isEmpty }
        .overlay(alignment: .bottom) {
            GuessMainButton(title: session.snap.players.count > 1 ? "Start with \(session.snap.players.count) players" : "Start", icon: "play.fill", look: look) {
                typing = false
                if byArtist, setup.artist.trimmingCharacters(in: .whitespaces).isEmpty {
                    Toaster.shared.show("Type an artist first", icon: "music.mic")
                    return
                }
                GuessGame.shared.start(setup) { Toaster.shared.show($0, icon: "music.note") }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
    }

    private func room(_ code: String) -> some View {
        GuessGlass {
            HStack(spacing: 7) {
                ForEach(Array(code.enumerated()), id: \.offset) { _, letter in
                    Text(String(letter))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                ShareLink(item: "Guess the Song with me on Re:Play 🎧 code \(code)\nreplay://guess/\(code)") {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 50, height: 50)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(Pressable(scale: 0.9))
                .accessibilityLabel("Send the code to a friend")
            }
            .accessibilityElement(children: .contain)
            GuessPeople(session: session)
        }
    }

    private func tile(_ title: String, _ look: GuessLook, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tick()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { action() }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                GameArt(look.art).frame(width: 46, height: 46)
                Text(title).font(.inter(13, .bold)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(look.gradient).opacity(on ? 1 : 0.3)
            }
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(on ? 0.9 : 0.08), lineWidth: on ? 2 : 1))
        }
        .buttonStyle(Pressable(scale: 0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func choice<Value: Hashable>(_ title: String, _ options: [(String, Value)], _ picked: Binding<Value>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.inter(13, .bold)).foregroundStyle(GuessInk.soft)
            HStack(spacing: 6) {
                ForEach(options, id: \.1) { option in
                    let on = option.1 == picked.wrappedValue
                    Button {
                        Haptics.tick()
                        picked.wrappedValue = option.1
                    } label: {
                        Text(option.0)
                            .font(.inter(14, .bold))
                            .foregroundStyle(on ? Color.black : .white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(on ? Color.white : Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(Pressable(scale: 0.95))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}

/// everyone in the room, as they arrive
private struct GuessPeople: View {
    let session: GuessGame.Session
    private var social: Social { Social.shared }

    var body: some View {
        let players = session.snap.players
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(players) { player in
                        VStack(spacing: 5) {
                            Avatar(name: player.name, data: social.avatars[player.id], size: 46)
                            Text(player.id == session.myId ? "You" : player.name).font(.inter(11, .bold)).lineLimit(1)
                        }
                        .frame(width: 58)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.65), value: players.count)
            if players.count == 1 {
                Text("Waiting for friends. Send them the code.").font(.inter(13, .medium)).foregroundStyle(GuessInk.soft)
            }
        }
    }
}

private struct GuessWaiting: View {
    let session: GuessGame.Session

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            GuessRecordArt(look: .game).frame(width: 180)
            Text(session.snap.hostId.isEmpty ? "Finding the room…" : "You're in")
                .font(.inter(30, .black))
                .tracking(-1)
            Text(session.snap.hostId.isEmpty ? "Code \(session.code ?? "")" : "\(session.snap.hostName) is picking the songs")
                .font(.inter(15, .medium))
                .foregroundStyle(GuessInk.soft)
            if !session.snap.players.isEmpty { GuessGlass { GuessPeople(session: session) } }
            Spacer()
            GuessReactionBar()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }
}

private struct GuessEnded: View {
    let never: Bool
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: never ? "questionmark.circle.fill" : "door.left.hand.open").font(.system(size: 54, weight: .bold))
            Text(never ? "Nobody's there" : "The host left").font(.inter(28, .black)).tracking(-1)
            Text(never ? "Check the code, or ask for a new one." : "That's the end of this game.")
                .font(.inter(15, .medium))
                .foregroundStyle(GuessInk.soft)
            Spacer()
            GuessMainButton(title: "Back", action: onBack)
        }
        .padding(20)
    }
}

// MARK: - a round

private struct GuessCountdown: View {
    let session: GuessGame.Session
    let look: GuessLook
    @State private var shown = 3

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            if session.snap.songId == nil {
                GuessRecordArt(look: look).frame(width: 190)
                Text("Picking the songs").font(.inter(26, .black)).tracking(-0.8)
                Text(session.snap.category).font(.inter(16, .bold)).foregroundStyle(GuessInk.soft)
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    let left = max(session.phaseEnds.timeIntervalSince(context.date), 0)
                    let number = Int(left.rounded(.up))
                    let part = left - left.rounded(.down)
                    ZStack {
                        Circle().stroke(.white.opacity(0.12), lineWidth: 10)
                        Circle()
                            .trim(from: 0, to: CGFloat(number > 0 ? part : 0))
                            .stroke(look.gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        GameArt(number >= 3 ? "game_three" : number == 2 ? "game_two" : number == 1 ? "game_one" : "game_bars")
                            .frame(width: 170, height: 170)
                            .accessibilityLabel(number > 0 ? "\(number)" : "Now")
                            .scaleEffect(CGFloat(number > 0 ? 0.8 + 0.3 * part : 1))
                    }
                    .onChange(of: number) { _, now in
                        if now > 0 { Haptics.tick() }
                    }
                }
                .frame(width: 230, height: 230)
                Text(session.snap.double ? "Double points" : session.snap.round == 1 ? "Ears ready" : "Next one")
                    .font(.inter(26, .black))
                    .tracking(-0.8)
                    .foregroundStyle(session.snap.double ? GuessInk.gold : .white)
                Text(session.snap.typed ? "Type the name when you know it" : "Tap the right one, fast")
                    .font(.inter(15, .medium))
                    .foregroundStyle(GuessInk.soft)
            }
            Spacer()
        }
        .padding(20)
    }
}

private struct GuessRoundPage: View {
    let session: GuessGame.Session
    let look: GuessLook
    @State private var mine: String?

    private var game: GuessGame { GuessGame.shared }
    private var snap: GuessSnapshot { session.snap }
    private var locked: Bool { snap.answered.contains(session.myId) }

    var body: some View {
        VStack(spacing: 12) {
            clock
            if let streak = session.me?.streak, streak >= 2 {
                Label("\(streak) in a row", systemImage: "flame.fill").font(.inter(14, .heavy)).foregroundStyle(GuessInk.gold)
            }
            if snap.typed {
                hints
                GuessTyping(session: session, look: look)
            } else {
                options
            }
            if snap.players.count > 1 { GuessStrip(session: session) }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private func worth(after ms: Int) -> Int {
        var points = GuessCheck.points(ms: ms, clipMs: snap.clipMs, streak: (session.me?.streak ?? 0) + 1)
        if snap.cuts[session.myId] != nil { points = points * 6 / 10 }
        if snap.double { points *= 2 }
        return points / 10 * 10
    }

    /// the record with the time running out round it, and what an answer is worth right now
    private var clock: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let total = max(Double(snap.clipMs) / 1000, 1)
            let left = min(max(session.phaseEnds.timeIntervalSince(context.date), 0), total)
            let part = left / total
            let points = worth(after: Int((total - left) * 1000))
            VStack(spacing: 14) {
                ZStack {
                    GuessRecordArt(look: look).padding(16)
                    Circle().stroke(.white.opacity(0.12), lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: CGFloat(part))
                        .stroke(left < 5 ? AnyShapeStyle(GuessInk.wrong) : AnyShapeStyle(look.gradient), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(maxWidth: 270, maxHeight: 270)
                HStack(spacing: 14) {
                    Label("\(Int(left.rounded(.up)))s", systemImage: "timer").foregroundStyle(left < 5 ? GuessInk.wrong : .white)
                    Label("\(points)", systemImage: "star.fill").foregroundStyle(GuessInk.gold)
                }
                .font(.inter(17, .heavy).monospacedDigit())
            }
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The clip is playing")
    }

    @ViewBuilder private var hints: some View {
        if !snap.hints.isEmpty {
            VStack(spacing: 6) {
                ForEach(snap.hints, id: \.self) { hint in
                    HStack(spacing: 7) {
                        GameArt("game_bulb").frame(width: 22, height: 22)
                        Text(hint).lineLimit(1).minimumScaleFactor(0.5)
                    }
                    .font(.inter(14, .bold))
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(.white.opacity(0.1), in: Capsule())
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: snap.hints.count)
        }
    }

    private var options: some View {
        let cut = snap.cuts[session.myId] ?? []
        return VStack(spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Array(snap.options.enumerated()), id: \.element.id) { index, option in
                    let gone = cut.contains(option.id)
                    let picked = mine == option.id
                    Button {
                        guard !locked, !gone else { return }
                        Haptics.thud()
                        mine = option.id
                        game.pick(option.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(option.title).font(.inter(15, .heavy)).tracking(-0.3).lineLimit(2).multilineTextAlignment(.leading)
                            Text(option.artist).font(.inter(12, .medium)).opacity(0.8).lineLimit(1)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
                        .background(GuessInk.options[index % 4].gradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(picked ? 1 : 0.15), lineWidth: picked ? 3 : 1))
                    }
                    .buttonStyle(Pressable(scale: 0.94))
                    .opacity(gone ? 0.12 : locked && !picked ? 0.35 : 1)
                    .scaleEffect(picked ? 1.03 : 1)
                    .disabled(gone || locked)
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: locked)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: cut)
            if locked {
                Text(snap.players.count > 1 ? "Locked in. Waiting for the others" : "Locked in").font(.inter(14, .bold)).foregroundStyle(GuessInk.soft).frame(height: 40)
            } else {
                let used = session.me?.fiftyUsed == true
                Button {
                    Haptics.thud()
                    game.fifty()
                } label: {
                    Label(used ? (cut.isEmpty ? "50/50 used" : "Two gone, worth 60%") : "50/50", systemImage: "scissors")
                        .font(.inter(14, .bold))
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(.white.opacity(used ? 0.05 : 0.14), in: Capsule())
                        .opacity(used ? 0.6 : 1)
                }
                .buttonStyle(Pressable(scale: 0.93))
                .disabled(used)
            }
        }
    }
}

/// Typing an answer. Songs that fit what you've typed come up as you go, your own library first, so you never have to
/// spell a whole title.
private struct GuessTyping: View {
    let session: GuessGame.Session
    let look: GuessLook
    @State private var text = ""
    @State private var found: [Song] = []
    @State private var shake: CGFloat = 0
    @FocusState private var typing: Bool

    private var solved: Bool { session.extra.solved.contains(session.myId) }
    private var misses: Int { session.snap.misses[session.myId] ?? 0 }
    private var close: Int { session.extra.close[session.myId] ?? 0 }
    private var artist: Bool { session.extra.artist.contains(session.myId) }
    /// what the last guess was told
    @State private var said = ""

    var body: some View {
        VStack(spacing: 10) {
            if solved {
                Label("You got it! Waiting for the others", systemImage: "checkmark.circle.fill")
                    .font(.inter(16, .heavy))
                    .foregroundStyle(GuessInk.right)
                    .frame(height: 56)
            } else {
                if !found.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(found) { song in
                                Button { send(song.title) } label: {
                                    HStack(spacing: 8) {
                                        Artwork(url: song.artworkSmall, corner: 8).frame(width: 34, height: 34)
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(song.title).font(.inter(13, .bold)).lineLimit(1)
                                            Text(song.artist).font(.inter(11, .medium)).foregroundStyle(GuessInk.soft).lineLimit(1)
                                        }
                                    }
                                    .frame(maxWidth: 200)
                                    .padding(6)
                                    .padding(.trailing, 8)
                                    .background(.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .buttonStyle(Pressable(scale: 0.95))
                            }
                        }
                    }
                }
                HStack(spacing: 8) {
                    TextField("", text: $text, prompt: Text("Name that song").foregroundColor(.white.opacity(0.45)))
                        .font(.inter(17, .bold))
                        .autocorrectionDisabled()
                        .submitLabel(.send)
                        .focused($typing)
                        .onSubmit { send(text) }
                    Button { send(text) } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 17, weight: .heavy))
                            .frame(width: 44, height: 44)
                            .background(look.gradient, in: Circle())
                    }
                    .buttonStyle(Pressable(scale: 0.88))
                    .accessibilityLabel("Guess")
                }
                .padding(.leading, 20)
                .padding(.trailing, 6)
                .frame(height: 56)
                .background(.white.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.2)))
                .offset(x: shake)
                Text(said.isEmpty ? "Typos are fine" : said)
                    .font(.inter(13, .bold))
                    .foregroundStyle(said.isEmpty ? GuessInk.soft : said.hasPrefix("Not") ? GuessInk.wrong : GuessInk.gold)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: found)
        .task {
            // the keyboard comes up once the page has settled
            try? await Task.sleep(for: .milliseconds(350))
            typing = true
        }
        .onChange(of: misses) { _, now in
            guard now > 0 else { return }
            // the "close" count arrives beside it, a moment before
            said = "Not it, try again"
            Haptics.thud()
            Task {
                for x in [14, -11, 8, -5, 0] as [CGFloat] {
                    withAnimation(.linear(duration: 0.05)) { shake = x }
                    try? await Task.sleep(for: .milliseconds(50))
                }
                if close > lastClose { said = "So close!" }
                lastClose = close
            }
        }
        .onChange(of: artist) { _, now in
            if now {
                said = "Right artist! Which song?"
                Haptics.success()
            }
        }
        .onChange(of: solved) { _, now in if now { Haptics.success() } }
        .task(id: text) { await search() }
    }

    @State private var lastClose = 0

    private func send(_ guess: String) {
        let clean = guess.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        GuessGame.shared.type(clean)
        text = ""
        found = []
        typing = true
    }

    private func search() async {
        let typed = GuessCheck.plain(text)
        guard typed.count >= 2 else {
            found = []
            return
        }
        let library = Library.shared
        let own = (library.liked + library.recent).filter { GuessCheck.plain($0.title).contains(typed) }
        found = one(of: own)
        // a pause in the typing before YouTube Music is asked
        try? await Task.sleep(for: .milliseconds(320))
        guard !Task.isCancelled, typed.count >= 3, let more = try? await YouTube.shared.search(text), !Task.isCancelled else { return }
        found = one(of: own + more)
    }

    /// one of each title, at most eight
    private func one(of songs: [Song]) -> [Song] {
        var titles = Set<String>()
        return Array(songs.filter { titles.insert(GuessCheck.plain($0.title)).inserted }.prefix(8))
    }
}

/// everyone in the game in a row, a tick on whoever's done
private struct GuessStrip: View {
    let session: GuessGame.Session

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(session.snap.players.sorted { $0.score > $1.score }) { player in
                    let done = session.snap.answered.contains(player.id)
                    HStack(spacing: 6) {
                        Avatar(name: player.name, data: Social.shared.avatars[player.id], size: 26)
                            .overlay(alignment: .bottomTrailing) {
                                if done {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.white, GuessInk.right)
                                        .offset(x: 4, y: 3)
                                }
                            }
                        Text("\(player.score)").font(.inter(13, .heavy).monospacedDigit())
                    }
                    .padding(.leading, 5)
                    .padding(.trailing, 12)
                    .frame(height: 36)
                    .background(.white.opacity(player.id == session.myId ? 0.2 : 0.08), in: Capsule())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(player.name), \(player.score) points\(done ? ", done" : "")")
                }
            }
        }
    }
}

private struct GuessReactionBar: View {
    var body: some View {
        HStack(spacing: 8) {
            ForEach(GuessGame.reactions, id: \.self) { emoji in
                Button {
                    Haptics.tap()
                    GuessGame.shared.throwEmoji(emoji)
                } label: {
                    Text(emoji)
                        .font(.system(size: 22))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(Pressable(scale: 0.8))
            }
        }
    }
}

// MARK: - the answer

private struct GuessRevealPage: View {
    let session: GuessGame.Session
    let look: GuessLook
    @State private var landed = false

    var body: some View {
        if let reveal = session.snap.reveal {
            let mine = session.extra.gained[session.myId] ?? (reveal.winnerId == session.myId ? reveal.points : 0)
            let gotIt = reveal.winnerId == session.myId || session.extra.solved.contains(session.myId)
                || reveal.picks[session.myId] == reveal.song.id
            VStack(spacing: 14) {
                GuessAnswerArt(song: reveal.song, videoId: reveal.videoId ?? session.snap.videoId, startAt: Double(session.snap.clipStartMs) / 1000)
                    .frame(maxWidth: 300, maxHeight: 300)
                    .scaleEffect(landed ? 1 : 0.7)
                    .rotation3DEffect(.degrees(landed ? 0 : 70), axis: (x: 0, y: 1, z: 0))
                VStack(spacing: 3) {
                    Text(reveal.song.title).font(.inter(25, .black)).tracking(-0.9).lineLimit(2).multilineTextAlignment(.center)
                    Text(reveal.song.artist).font(.inter(15, .medium)).foregroundStyle(GuessInk.soft).lineLimit(1)
                }
                HStack(spacing: 8) {
                    Text(gotIt ? "+\(mine)" : mine > 0 ? "+\(mine) for the artist" : "Missed it")
                        .font(.inter(20, .black).monospacedDigit())
                        .foregroundStyle(gotIt ? GuessInk.right : mine > 0 ? GuessInk.gold : GuessInk.wrong)
                        .scaleEffect(landed ? 1 : 0.3)
                    GuessHeart(song: reveal.song)
                }
                .padding(.leading, 18)
                .padding(.trailing, 6)
                .frame(height: 50)
                .background(.white.opacity(0.12), in: Capsule())
                if let line = firstLine(reveal) { Text(line).font(.inter(14, .bold)).foregroundStyle(GuessInk.soft) }
                if session.snap.players.count > 1 { board(reveal) }
                Spacer(minLength: 0)
                if session.code != nil { GuessReactionBar() }
                if session.hosting {
                    Button { GuessGame.shared.next() } label: {
                        Text(session.snap.round == session.snap.rounds ? "See the results" : "Next song")
                            .font(.inter(15, .heavy))
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(Pressable(scale: 0.96))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.65)) { landed = true }
                if gotIt { Haptics.success() } else { Haptics.thud() }
            }
        }
    }

    private func firstLine(_ reveal: GuessReveal) -> String? {
        guard let id = reveal.winnerId, let ms = reveal.winnerMs else {
            return session.snap.players.count > 1 ? "Nobody got this one" : nil
        }
        if id == session.myId { return session.snap.players.count > 1 ? "You were first, in \(ms.seconds)" : "In \(ms.seconds)" }
        return "\(reveal.winnerName ?? "Someone") was first, in \(ms.seconds)"
    }

    private func board(_ reveal: GuessReveal) -> some View {
        GuessGlass(padding: 12) {
            VStack(spacing: 8) {
                ForEach(Array(session.snap.players.sorted { $0.score > $1.score }.prefix(4).enumerated()), id: \.element.id) { index, player in
                    HStack(spacing: 10) {
                        Text("\(index + 1)").font(.inter(13, .heavy)).foregroundStyle(GuessInk.soft).frame(width: 16)
                        Avatar(name: player.name, data: Social.shared.avatars[player.id], size: 28)
                        Text(player.id == session.myId ? "You" : player.name).font(.inter(14, .bold)).lineLimit(1)
                        if player.streak >= 2 { Label("\(player.streak)", systemImage: "flame.fill").font(.inter(12, .heavy)).foregroundStyle(GuessInk.gold) }
                        Spacer(minLength: 4)
                        if let gained = session.extra.gained[player.id] ?? (player.id == reveal.winnerId ? reveal.points : nil), gained > 0 {
                            Text("+\(gained)").font(.inter(13, .heavy)).foregroundStyle(GuessInk.right)
                        }
                        Text("\(player.score)").font(.inter(14, .heavy).monospacedDigit())
                    }
                }
            }
        }
    }
}

private struct GuessHeart: View {
    let song: GuessSong

    var body: some View {
        let liked = Library.shared.isLiked(song.song)
        Button {
            Haptics.tap()
            Library.shared.toggleLike(song.song)
        } label: {
            Image(systemName: liked ? "heart.fill" : "heart")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(liked ? GuessInk.wrong : .white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.12), in: Circle())
        }
        .buttonStyle(Pressable(scale: 0.8))
        .accessibilityLabel(liked ? "Unlike \(song.title)" : "Like \(song.title)")
    }
}

/// the answer's cover, its music video fading in over it when there is one
private struct GuessAnswerArt: View {
    let song: GuessSong
    let videoId: String?
    let startAt: Double
    @State private var video: URL?
    @State private var moving = false

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { Artwork(url: song.song.artworkLarge, corner: 0) }
            .overlay {
                if let video {
                    LoopingVideo(url: video, startAt: startAt, onReady: { withAnimation(.easeOut(duration: 0.4)) { moving = true } },
                                 onFail: { moving = false })
                        .opacity(moving ? 1 : 0)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.25)))
            .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
            .task(id: videoId) {
                guard let videoId, let stream = try? await YouTube.shared.videoStream(for: videoId) else { return }
                video = stream.url
            }
            .accessibilityHidden(true)
    }
}

// MARK: - the end

private struct GuessPodium: View {
    let session: GuessGame.Session
    let onLeave: () -> Void
    @State private var up = false
    @State private var saved = false

    private var ranked: [GuessPlayer] { session.snap.players.sorted { $0.score > $1.score } }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if ranked.count > 1 { podium } else { solo }
                GuessGlass {
                    HStack {
                        Text("Setlist").font(.inter(18, .heavy))
                        Spacer()
                        Button {
                            saved = true
                            Library.shared.createPlaylist("Guess the Song · \(session.snap.category)", with: session.snap.history.map(\.song.song))
                        } label: {
                            Label(saved ? "Saved" : "Save as playlist", systemImage: saved ? "checkmark" : "plus")
                                .font(.inter(13, .bold))
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(.white.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(Pressable(scale: 0.93))
                        .disabled(saved)
                    }
                    ForEach(Array(session.snap.history.enumerated()), id: \.offset) { _, round in row(round) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
        .scrollIndicators(.hidden)
        .background { if (ranked.first?.score ?? 0) > 0 { GuessConfetti() } }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if session.code != nil { GuessReactionBar() }
                GuessMainButton(title: session.hosting ? "Play again" : "Done", icon: session.hosting ? "arrow.counterclockwise" : "checkmark",
                                look: .named(session.snap.category)) {
                    if session.hosting { GuessGame.shared.again() } else { onLeave() }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
        .onAppear {
            Haptics.success()
            withAnimation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.15)) { up = true }
        }
    }

    private var solo: some View {
        let me = session.me
        let rounds = max(session.snap.history.count, 1)
        let best = (me?.score ?? 0) > 0 && (me?.score ?? 0) >= GuessGame.shared.record.bestScore
        return VStack(spacing: 6) {
            GameArt(best ? "game_trophy" : "game_solo").frame(width: 120, height: 120).scaleEffect(up ? 1 : 0.6)
            Text(best ? "New best score" : "Final score").font(.inter(16, .bold)).foregroundStyle(best ? GuessInk.gold : GuessInk.soft)
            Text("\(up ? me?.score ?? 0 : 0)")
                .font(.inter(76, .black).monospacedDigit())
                .tracking(-3)
                .contentTransition(.numericText(value: Double(up ? me?.score ?? 0 : 0)))
            HStack(spacing: 16) {
                Label("\(me?.wins ?? 0) of \(rounds)", systemImage: "checkmark.circle.fill")
                Label("\(me?.bestStreak ?? 0) in a row", systemImage: "flame.fill")
                if let ms = me?.fastestMs { Label(ms.seconds, systemImage: "bolt.fill") }
            }
            .font(.inter(14, .bold))
            .foregroundStyle(GuessInk.soft)
        }
        .padding(.vertical, 24)
    }

    private var podium: some View {
        let order = [1, 0, 2].compactMap { place in ranked[safe: place].map { (place, $0) } }
        return VStack(spacing: 16) {
            Text(ranked.first?.id == session.myId ? "You won!" : "\(ranked.first?.name ?? "Someone") wins").font(.inter(32, .black)).tracking(-1.2)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(order, id: \.1.id) { place, player in
                    VStack(spacing: 7) {
                        if place == 0 { GameArt("game_crown").frame(width: 46, height: 46) }
                        Avatar(name: player.name, data: Social.shared.avatars[player.id], size: place == 0 ? 74 : 56)
                        Text(player.id == session.myId ? "You" : player.name).font(.inter(14, .bold)).lineLimit(1)
                        Text("\(player.score)").font(.inter(13, .heavy).monospacedDigit()).foregroundStyle(GuessInk.soft)
                        UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 8, bottomTrailingRadius: 8, topTrailingRadius: 20, style: .continuous)
                            .fill(GuessLook.named(session.snap.category).gradient)
                            .opacity(place == 0 ? 1 : 0.55)
                            .overlay(alignment: .top) { Text("\(place + 1)").font(.inter(28, .black)).padding(.top, 10).opacity(up ? 1 : 0) }
                            .frame(height: up ? [118, 86, 62][place] : 4)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if ranked.count > 3 {
                GuessGlass {
                    ForEach(Array(ranked.dropFirst(3).enumerated()), id: \.element.id) { index, player in
                        HStack {
                            Text("\(index + 4)").foregroundStyle(GuessInk.soft).frame(width: 22, alignment: .leading)
                            Text(player.id == session.myId ? "You" : player.name)
                            Spacer()
                            Text("\(player.score)").monospacedDigit()
                        }
                        .font(.inter(15, .bold))
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    private func who(_ round: GuessRound) -> String {
        guard let id = round.winnerId else { return "Nobody got it" }
        let name = id == session.myId ? "You" : round.winnerName ?? "Someone"
        guard let ms = round.winnerMs else { return name }
        return name + " · " + ms.seconds
    }

    private func row(_ round: GuessRound) -> some View {
        HStack(spacing: 10) {
            Button {
                Haptics.tap()
                GuessGame.shared.playForReal(round.song)
            } label: {
                HStack(spacing: 10) {
                    Artwork(url: round.song.song.artworkSmall, corner: 10).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(round.song.title).font(.inter(14, .bold)).lineLimit(1)
                        Text(who(round))
                            .font(.inter(12, .medium))
                            .foregroundStyle(round.winnerId == session.myId ? GuessInk.right : GuessInk.soft)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Pressable(scale: 0.97))
            GuessHeart(song: round.song)
        }
    }
}

/// a few seconds of confetti falling behind the results
private struct GuessConfetti: View {
    @AppStorage(SmoothMode.key) private var smooth = false
    @State private var began = Date()
    private static let colors: [Color] = [GuessLook.color(0xFF4D8D), GuessLook.color(0x3AA0FF), GuessLook.color(0xFFC94D), GuessLook.color(0x23D17A), .white]

    var body: some View {
        if !smooth {
            TimelineView(.animation(minimumInterval: 1 / 40)) { context in
                let t = context.date.timeIntervalSince(began)
                Canvas { canvas, size in
                    guard t < 6 else { return }
                    for i in 0..<70 {
                        // each piece's own numbers, always the same for the same piece
                        let a = Double((i * 73) % 100) / 100, b = Double((i * 37) % 100) / 100
                        let y = (t - b * 1.4) * (150 + a * 190) - 40
                        guard y > -40, y < Double(size.height) + 20 else { continue }
                        let sway = sin(t * (1.5 + b) + Double(i)) * 24
                        let x = a * Double(size.width) + sway
                        var piece = canvas
                        piece.opacity = min(max(6 - t, 0), 1)
                        piece.translateBy(x: x, y: y)
                        piece.rotate(by: .radians(t * (2 + b * 4)))
                        let tall = 14 * abs(cos(t * 3 + Double(i)))
                        piece.fill(Path(CGRect(x: -4, y: -7, width: 8, height: tall)), with: .color(Self.colors[i % Self.colors.count]))
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
