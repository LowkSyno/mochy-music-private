// Re:Play Act 3 on iPhone: animated names, achievement medals, the profile song and the showcase editor.
// Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
import AVFoundation
import SwiftUI

// MARK: - names

/// a name painted with a slowly moving gradient
struct StyledName: View {
    let text: String
    let style: NameStyle
    var size: CGFloat = 30
    var fallback: [Color]? = nil

    var body: some View {
        let colors = style == .CLASSIC ? (fallback ?? style.colors) : style.colors
        if style.speed > 0 {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                Text(text)
                    .font(.inter(size, .black))
                    .tracking(-size * 0.03)
                    .lineLimit(1)
                    .foregroundStyle(StyledName.gradient(colors, phase: StyledName.phase(context.date, speed: style.speed)))
            }
        } else {
            Text(text)
                .font(.inter(size, .black))
                .tracking(-size * 0.03)
                .lineLimit(1)
                .foregroundStyle(StyledName.gradient(colors, phase: 0))
        }
    }

    static func phase(_ date: Date, speed: Double) -> Double {
        let t = date.timeIntervalSinceReferenceDate
        return t.truncatingRemainder(dividingBy: speed) / speed
    }

    /// the gradient is twice as wide as the name and slides one width per sweep, so it loops without a jump
    static func gradient(_ colors: [Color], phase: Double) -> LinearGradient {
        let loop = colors + colors + [colors[0]]
        let x = -phase
        return LinearGradient(colors: loop, startPoint: UnitPoint(x: x, y: 0.3), endPoint: UnitPoint(x: x + 2, y: 0.7))
    }
}

// MARK: - medals

struct HexShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        for i in 0..<6 {
            let a = Double.pi / 3 * Double(i) - Double.pi / 2
            let p = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// a hexagon medal in its tier's metal with the icon stamped in, grey and locked until it's earned
struct Medallion: View {
    let achievement: Achievement
    let unlocked: Bool
    var size: CGFloat = 56

    private var metal: [Color] {
        unlocked ? achievement.tier.colors : [Color(hexString: "5A5A66"), Color(hexString: "3A3A44"), Color(hexString: "26262E")]
    }

    var body: some View {
        let m = metal
        ZStack {
            HexShape().fill(LinearGradient(colors: m, startPoint: .topLeading, endPoint: .bottomTrailing))
            HexShape()
                .fill(RadialGradient(colors: [m[1], m[2]], center: .center, startRadius: 0, endRadius: size * 0.5))
                .frame(width: size * 0.8, height: size * 0.8)
            HexShape()
                .stroke(Color.white.opacity(0.35), lineWidth: max(size * 0.025, 1))
                .frame(width: size * 0.8, height: size * 0.8)
            if unlocked { shine }
            Image(systemName: unlocked ? achievement.icon : "lock.fill")
                .font(.system(size: size * 0.32, weight: .bold))
                .foregroundStyle(.white.opacity(unlocked ? 1 : 0.45))
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
        .shadow(color: unlocked ? m[1].opacity(0.45) : .clear, radius: size * 0.12)
        .accessibilityLabel(achievement.title)
    }

    /// a soft light sweeping across the metal every few seconds
    private var shine: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let p = StyledName.phase(context.date, speed: 3.2) * 3 - 1
            Rectangle()
                .fill(LinearGradient(colors: [.clear, .white.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.45, height: size * 1.4)
                .rotationEffect(.degrees(25))
                .offset(x: size * CGFloat(p - 0.5))
        }
        .frame(width: size, height: size)
        .clipShape(HexShape())
        .allowsHitTesting(false)
    }
}

/// medals in rows of four, earned ones shining, the rest locked with a little progress bar
struct AchievementGrid: View {
    let earned: Set<String>
    var stats: ProfileStats? = nil
    var only: [String]? = nil
    var size: CGFloat = 58

    private var list: [Achievement] {
        if let only { return only.compactMap(Achievements.byId) }
        return Achievements.all
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 14) {
            ForEach(list) { a in
                cell(a)
            }
        }
    }

    private func cell(_ a: Achievement) -> some View {
        let got = earned.contains(a.id)
        return VStack(spacing: 4) {
            Medallion(achievement: a, unlocked: got, size: size)
            Text(a.title)
                .font(.inter(11, .semibold))
                .foregroundStyle(got ? Color.white : Color.white.opacity(0.55))
                .lineLimit(1)
            if !got, let stats {
                Capsule()
                    .fill(Color.white.opacity(0.1))
                    .frame(width: 44, height: 3)
                    .overlay(alignment: .leading) {
                        Capsule().fill(a.tier.colors[1]).frame(width: 44 * a.progress(stats), height: 3)
                    }
            } else {
                Text(a.tier.label).font(.inter(10, .semibold)).foregroundStyle(a.tier.colors[1])
            }
        }
    }
}

/// the small chip under a name: the achievement someone picked as their title
struct TitleChip: View {
    let achievement: Achievement

    var body: some View {
        HStack(spacing: 5) {
            Medallion(achievement: achievement, unlocked: true, size: 16)
            Text(achievement.title.uppercased())
                .font(.inter(10, .heavy))
                .tracking(1.1)
                .foregroundStyle(achievement.tier.colors[0])
        }
        .padding(.leading, 4)
        .padding(.trailing, 9)
        .padding(.vertical, 3)
        .background(Capsule().fill(achievement.tier.colors[1].opacity(0.18)))
        .overlay(Capsule().stroke(achievement.tier.colors[1].opacity(0.4), lineWidth: 1))
    }
}

// MARK: - the profile song

/// plays a short clip of someone's profile song; the main player rests and picks up after
@MainActor
final class ProfileClip {
    private var player: AVPlayer?
    private var task: Task<Void, Never>?
    private var resumeMain = false
    var onDone: (() -> Void)?

    func play(_ song: ShowcaseSong, start: Int, length: Int) {
        stop()
        if Player.shared.isPlaying {
            resumeMain = true
            Player.shared.pause()
        }
        task = Task { [weak self] in
            guard let stream = try? await YouTube.shared.stream(for: song.id), !Task.isCancelled, let self else { return }
            let item = AVPlayerItem(asset: AppProxy.asset(for: stream))
            let fresh = AVPlayer(playerItem: item)
            fresh.volume = 0
            self.player = fresh
            for _ in 0..<60 where item.status != .readyToPlay {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
            }
            let total = stream.length ?? 0
            let from = total > 0 ? min(Double(start), max(total - Double(length), 0)) : Double(start)
            if from > 0 { _ = await fresh.seek(to: CMTime(seconds: from, preferredTimescale: 600)) }
            guard !Task.isCancelled else { return }
            fresh.play()
            for step in 1...12 {
                fresh.volume = Float(step) / 12
                try? await Task.sleep(nanoseconds: 70_000_000)
                if Task.isCancelled { return }
            }
            try? await Task.sleep(nanoseconds: UInt64(max(length - 2, 1)) * 1_000_000_000)
            if Task.isCancelled { return }
            for step in stride(from: 12, through: 0, by: -1) {
                fresh.volume = Float(step) / 12
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
            }
            self.finish()
        }
    }

    private func finish() {
        player?.pause()
        player = nil
        if resumeMain {
            resumeMain = false
            Player.shared.toggle()
        }
        onDone?()
    }

    func stop() {
        task?.cancel()
        task = nil
        if player != nil || resumeMain { finish() }
    }
}

/// the pill on a profile that plays its song; tap to stop or play it again
struct AnthemPill: View {
    let showcase: Showcase
    var autoPlay = true

    @State private var clip = ProfileClip()
    @State private var playing = false

    var body: some View {
        if let anthem = showcase.anthem {
            Button {
                Haptics.tap()
                playing ? stop() : start(anthem)
            } label: {
                HStack(spacing: 8) {
                    Artwork(url: anthem.artURL, corner: 14)
                        .frame(width: 28, height: 28)
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 0) {
                        Text("PROFILE SONG").font(.inter(9, .heavy)).tracking(1.2).foregroundStyle(.white.opacity(0.55))
                        Text(anthem.title).font(.inter(13, .semibold)).lineLimit(1)
                    }
                    if playing { EqualizerBars() }
                    Image(systemName: playing ? "speaker.wave.2.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.leading, 5)
                .padding(.trailing, 14)
                .padding(.vertical, 5)
                .glassBubble(Capsule(), fallback: Color.white.opacity(0.12))
            }
            .buttonStyle(Pressable())
            .onAppear {
                clip.onDone = { playing = false }
                if autoPlay { start(anthem) }
            }
            .onDisappear { stop() }
        }
    }

    private func start(_ anthem: ShowcaseSong) {
        playing = true
        clip.play(anthem, start: showcase.anthemStart, length: showcase.anthemLength)
    }

    private func stop() {
        playing = false
        clip.stop()
    }
}

// MARK: - a friend's showcase

/// the back of a friend's card: their best badges, title and bio
struct ShowcaseCardBack: View {
    let showcase: Showcase?
    let first: String

    var body: some View {
        let badges = (showcase?.badges ?? []).compactMap(Achievements.byId).sorted { $0.tier.rawValue > $1.tier.rawValue }.prefix(4)
        ZStack {
            LinearGradient(colors: [Color(hexString: "22222C"), Color(hexString: "0E0E14")], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 12) {
                if badges.isEmpty {
                    Text("\(first) hasn't earned badges yet").font(.inter(14, .medium)).foregroundStyle(.white.opacity(0.6))
                } else {
                    HStack(spacing: 10) {
                        ForEach(Array(badges)) { Medallion(achievement: $0, unlocked: true, size: 50) }
                    }
                }
                if let title = showcase?.title { TitleChip(achievement: title) }
                if let bio = showcase?.bio {
                    Text(bio).font(.inter(13, .medium)).multilineTextAlignment(.center).lineLimit(3).foregroundStyle(.white)
                }
                Text("Tap to flip back").font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
            }
            .padding(18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// a row with a song's cover, title and artist, and a button on the end
struct ShowcaseSongRow: View {
    let song: ShowcaseSong
    var trailing: String? = nil
    var index: Int? = nil
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 11) {
                if let index {
                    Text("\(index)").font(.inter(13, .bold)).foregroundStyle(.white.opacity(0.4)).frame(width: 18)
                }
                Artwork(url: song.artURL, corner: 9).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.inter(14, .semibold)).foregroundStyle(.white).lineLimit(1)
                    if !song.artist.isEmpty {
                        Text(song.artist).font(.inter(12)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if let trailing {
                    Image(systemName: trailing).font(.system(size: 14, weight: .bold)).foregroundStyle(.white).frame(width: 30, height: 30)
                }
            }
            .padding(8)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.98))
    }
}

// MARK: - the editor, the Showcase tab in Edit profile

struct ShowcaseEditor: View {
    @State private var showcase = ShowcaseStore.load()
    @State private var top: [ShowcaseSong] = []
    @State private var start: Double = 30
    @State private var previewing = false
    @State private var clip = ProfileClip()

    private var curated: Bool { showcase.favorites.count >= 5 && showcase.anthem != nil }
    private var stats: ProfileStats { ProfileStats.current(curated: curated) }

    var body: some View {
        let s = stats
        let earned = Achievements.earned(s)
        VStack(alignment: .leading, spacing: 22) {
            section("ACHIEVEMENTS · \(earned.count)/\(Achievements.all.count)") {
                AchievementGrid(earned: Set(earned), stats: s)
            }
            section("TITLE", note: "Shows under your name. Pick any achievement you've earned") {
                titlePicker(earned)
            }
            section("NAME STYLE") {
                VStack(spacing: 8) {
                    ForEach(NameStyle.allCases) { styleRow($0, earned: earned) }
                }
            }
            section("PROFILE SONG", note: "Plays a short clip when friends open your profile") {
                anthemEditor
            }
            section("FAVORITES · \(showcase.favorites.count)/\(Showcase.maxFavorites)") {
                VStack(spacing: 6) {
                    if showcase.favorites.isEmpty {
                        Text("Add some from your top songs below 👇").font(.inter(13)).foregroundStyle(.white.opacity(0.55))
                    }
                    ForEach(showcase.favorites) { song in
                        ShowcaseSongRow(song: song, trailing: "xmark") {
                            update { $0.favorites.removeAll { $0.id == song.id } }
                        }
                    }
                }
            }
            section("BIO") {
                TextField("A line about you", text: Binding(
                    get: { showcase.bio ?? "" },
                    set: { text in update { $0.bio = String(text.prefix(120)) } }
                ))
                .font(.inter(15, .medium))
                .foregroundStyle(.white)
                .padding(14)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if !top.isEmpty {
                section("YOUR TOP SONGS", note: "＋ adds a favorite, ♪ makes it your profile song") {
                    VStack(spacing: 6) {
                        ForEach(top) { pickRow($0) }
                    }
                }
            }
        }
        .onAppear {
            start = Double(showcase.anthemStart)
            top = Tastes.mine().prefix(40).map { ShowcaseSong(id: $0.id, title: $0.title, artist: $0.artist, art: $0.art) }
            clip.onDone = { previewing = false }
            // badges stay current so friends see new ones without you touching anything
            if showcase.badges != earned { update { $0.badges = earned } }
        }
        .onDisappear { clip.stop() }
    }

    private func update(_ change: (inout Showcase) -> Void) {
        var next = showcase
        change(&next)
        next.badges = Achievements.earned(ProfileStats.current(curated: next.favorites.count >= 5 && next.anthem != nil))
        showcase = next
        ShowcaseStore.save(next)
    }

    private func section<Content: View>(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.inter(11, .bold)).tracking(1.4).foregroundStyle(.white.opacity(0.55))
                if let note { Text(note).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.4)) }
            }
            .padding(.horizontal, 4)
            content()
        }
    }

    private func titlePicker(_ earned: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("None", on: showcase.pinned.isEmpty) { update { $0.pinned = [] } }
                ForEach(earned.compactMap(Achievements.byId)) { a in
                    Button {
                        Haptics.tap()
                        update { $0.pinned = [a.id] }
                    } label: {
                        TitleChip(achievement: a)
                            .opacity(showcase.pinned.first == a.id ? 1 : 0.6)
                            .scaleEffect(showcase.pinned.first == a.id ? 1.05 : 1)
                    }
                    .buttonStyle(.plain)
                }
                if earned.isEmpty {
                    Text("Earn an achievement to unlock titles").font(.inter(12)).foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func styleRow(_ style: NameStyle, earned: [String]) -> some View {
        let open = style.unlocked(earned)
        let picked = showcase.style == style
        return Button {
            guard open else { return }
            Haptics.tap()
            update { $0.nameStyle = style.rawValue }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    StyledName(text: Social.shared.me?.name ?? style.label, style: open ? style : .CLASSIC, size: 20)
                    Text(open ? style.label : "Unlock: \(style.unlock.flatMap(Achievements.byId)?.how ?? "?")")
                        .font(.inter(12, .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
                Image(systemName: !open ? "lock.fill" : (picked ? "checkmark.circle.fill" : "circle"))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(open ? Color.white : Color.white.opacity(0.4))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(picked ? 0.7 : 0), lineWidth: 1.5))
        }
        .buttonStyle(Pressable(scale: 0.98))
    }

    @ViewBuilder private var anthemEditor: some View {
        if let anthem = showcase.anthem {
            VStack(alignment: .leading, spacing: 10) {
                ShowcaseSongRow(song: anthem, trailing: "xmark") {
                    clip.stop()
                    update { $0.anthem = nil }
                }
                Text("Starts at \(Int(start) / 60):\(String(format: "%02d", Int(start) % 60))")
                    .font(.inter(13, .semibold))
                    .padding(.horizontal, 4)
                Slider(value: $start, in: 0...240, step: 1, onEditingChanged: { editing in
                    if !editing { update { $0.anthemStart = Int(start) } }
                })
                .tint(.white)
                HStack(spacing: 8) {
                    ForEach([10, 15, 20, 30], id: \.self) { len in
                        chip("\(len)s", on: showcase.anthemLength == len) { update { $0.anthemLength = len } }
                    }
                    Spacer()
                    chip(previewing ? "Stop" : "Preview", on: previewing) {
                        if previewing {
                            clip.stop()
                            previewing = false
                        } else {
                            previewing = true
                            clip.play(anthem, start: showcase.anthemStart, length: showcase.anthemLength)
                        }
                    }
                }
            }
        } else {
            Text("Pick one with ♪ from your top songs below").font(.inter(13)).foregroundStyle(.white.opacity(0.55)).padding(.horizontal, 4)
        }
    }

    private func pickRow(_ song: ShowcaseSong) -> some View {
        let fav = showcase.favorites.contains { $0.id == song.id }
        let isAnthem = showcase.anthem?.id == song.id
        return HStack(spacing: 6) {
            ShowcaseSongRow(song: song, trailing: fav ? "checkmark" : "plus") {
                Haptics.tap()
                update { s in
                    if fav { s.favorites.removeAll { $0.id == song.id } }
                    else if s.favorites.count < Showcase.maxFavorites { s.favorites.append(song) }
                }
            }
            Button {
                Haptics.tap()
                update { $0.anthem = song }
            } label: {
                Image(systemName: "music.note")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isAnthem ? Color.black : Color.white)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(isAnthem ? Color.white : Color.white.opacity(0.08)))
            }
            .buttonStyle(Pressable(scale: 0.9))
            .accessibilityLabel("Set as profile song")
        }
    }

    private func chip(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Text(text)
                .font(.inter(13, .semibold))
                .foregroundStyle(on ? Color.black : Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }
}

/// your showcase at a glance on the Friends page: title, medals, and a way into the editor
struct MyShowcaseStrip: View {
    let onEdit: () -> Void

    var body: some View {
        let showcase = ShowcaseStore.load()
        let stats = ProfileStats.current(curated: showcase.favorites.count >= 5 && showcase.anthem != nil)
        let earned = Achievements.earned(stats).compactMap(Achievements.byId).sorted { $0.tier.rawValue > $1.tier.rawValue }
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("YOUR SHOWCASE").font(.inter(11, .heavy)).tracking(1.4).foregroundStyle(.white.opacity(0.55))
                        Text("\(earned.count) of \(Achievements.all.count) achievements").font(.inter(16, .bold)).foregroundStyle(.white)
                    }
                    Spacer()
                    if let title = showcase.title { TitleChip(achievement: title) }
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                }
                if earned.isEmpty {
                    Text("Listen, like songs and add friends to earn your first medal").font(.inter(13)).foregroundStyle(.white.opacity(0.5))
                } else {
                    HStack(spacing: -8) {
                        ForEach(earned.prefix(7)) { Medallion(achievement: $0, unlocked: true, size: 40) }
                    }
                }
                Capsule()
                    .fill(Color.white.opacity(0.1))
                    .frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Capsule()
                                .fill(LinearGradient(colors: Tier.holo.colors, startPoint: .leading, endPoint: .trailing))
                                .frame(width: geo.size.width * CGFloat(earned.count) / CGFloat(Achievements.all.count))
                        }
                    }
            }
            .padding(16)
            .background(FriendsLook.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.98))
    }
}
