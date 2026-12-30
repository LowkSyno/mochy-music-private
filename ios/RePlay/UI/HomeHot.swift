import SwiftUI

// Home on iPhone, the glow-up: What's hot (built from what you play), your numbers under the greeting, your artists in a
// lit-up row, and a little grid of things to do. Android doesn't have these; the shelves under them are the same as ever.

/// a cover's colour as light, remembered so scrolling back never works it out again
@MainActor
enum CoverTint {
    private static var known: [URL: Color] = [:]

    static func of(_ url: URL?) async -> Color? {
        guard let url else { return nil }
        if let hit = known[url] { return hit }
        guard let image = await ArtCache.shared.image(for: url) else { return nil }
        let hex = await Task.detached(priority: .utility) { Covers.light(of: image) }.value
        let color = hex.map { Color(hexString: $0) } ?? Color(white: 0.75)
        if known.count > 200 { known.removeAll() }
        known[url] = color
        return color
    }
}

extension View {
    /// cards in a sideways row lean and shrink a little as they leave the screen
    func leansAway() -> some View {
        scrollTransition(.interactive, axis: .horizontal) { content, phase in
            content
                .scaleEffect(1 - abs(phase.value) * 0.1)
                .rotation3DEffect(.degrees(phase.value * -14), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .opacity(1 - abs(phase.value) * 0.3)
        }
    }
}

// MARK: - your numbers

/// three small glass pills under the greeting: minutes this week, songs this month, who's on repeat
struct HomePulse: View {
    private var library: Library { Library.shared }

    var body: some View {
        let minutes = library.minutes()
        let before = library.minutes(weeksAgo: 1)
        let songs = library.months[MonthLog.key(for: Date())]?.counts.count ?? 0
        if minutes > 0 || songs > 0 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if minutes > 0 {
                        pill(icon: "headphones", value: minutes >= 120 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes) min", label: "this week",
                             up: before > 0 && minutes > before)
                    }
                    if songs > 0 { pill(icon: "music.note", value: "\(songs)", label: songs == 1 ? "song this month" : "songs this month") }
                    if let star = WhatsHot.shared.stars.first, WhatsHot.shared.personal {
                        pill(icon: "repeat", value: star.artist.name, label: "on repeat")
                    }
                }
                .padding(.horizontal, Theme.inset - 12)
            }
        }
    }

    private func pill(icon: String, value: String, label: String, up: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted)
            Text(value).font(.inter(13, .bold)).foregroundStyle(Theme.ink)
            Text(label).font(.inter(13, .medium)).foregroundStyle(Theme.muted)
            if up {
                Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .heavy)).foregroundStyle(Color.green)
                    .accessibilityLabel("more than last week")
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.stroke))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - what's hot

struct WhatsHotSection: View {
    static let flame = [Color(red: 1, green: 0.27, blue: 0.27), Color(red: 1, green: 0.6, blue: 0.2)]

    private var hot: WhatsHot { WhatsHot.shared }
    private var player: Player { Player.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: Self.flame, startPoint: .top, endPoint: .bottom))
                    .shadow(color: Self.flame[1].opacity(0.6), radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text("What's hot")
                        .font(.inter(24, .black))
                        .tracking(-0.9)
                        .foregroundStyle(Theme.ink)
                    Text(hot.personal || hot.picks.isEmpty ? "Your artists, and ones like them" : "Today's charts, until it knows your taste")
                        .font(.inter(13, .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if !hot.picks.isEmpty {
                    Button {
                        Haptics.tap()
                        player.playAll(hot.picks.map(\.song))
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.onInk)
                            .frame(width: 44, height: 44)
                            .background(Theme.ink, in: Circle())
                    }
                    .buttonStyle(Pressable(scale: 0.88))
                    .accessibilityLabel("Play everything that's hot")
                }
            }
            .padding(.horizontal, Theme.inset - 12)
            if hot.picks.isEmpty {
                HStack(spacing: 14) {
                    ForEach(0..<2, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Theme.surface).frame(width: 236, height: 306)
                    }
                }
                .padding(.horizontal, Theme.inset - 16)
                // the two of them are wider than a phone. minWidth 0 is what lets this be cut off at the edge: without
                // it the row took all it wanted, and pushed the whole of Home out over both sides of the screen
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .clipped()
                .accessibilityLabel("Finding what's hot")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 14) {
                        ForEach(Array(hot.picks.enumerated()), id: \.element.id) { index, pick in
                            HotCard(rank: index + 1, pick: pick) {
                                player.playOne(pick.song, from: hot.picks.map(\.song))
                            }
                            .leansAway()
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, Theme.inset - 16)
                    .padding(.vertical, 6)
                }
                .scrollTargetBehavior(.viewAligned)
                .frame(height: 318)
            }
        }
    }
}

/// one hot song: the cover filling the card, its place as a huge number, and why it's there
private struct HotCard: View {
    let rank: Int
    let pick: WhatsHot.Pick
    let onTap: () -> Void

    @State private var tint = Color(white: 0.4)
    private var player: Player { Player.shared }

    private var icon: String {
        switch pick.kind {
        case .fresh: return "sparkles"
        case .chart: return "chart.line.uptrend.xyaxis"
        case .top: return "star.fill"
        }
    }

    var body: some View {
        let playing = player.current?.id == pick.song.id
        Button {
            Haptics.tap()
            if playing { player.toggle() } else { onTap() }
        } label: {
            ZStack(alignment: .bottomLeading) {
                Artwork(url: pick.song.artworkLarge, corner: 0)
                    .frame(width: 236, height: 306)
                LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.3),
                                       .init(color: .black.opacity(0.35), location: 0.55), .init(color: .black.opacity(0.9), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [tint.opacity(0.5), .clear], startPoint: .bottom, endPoint: .center)
                    .blendMode(.plusLighter)
                    .opacity(0.5)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 5) {
                        Image(systemName: icon).font(.system(size: 10, weight: .bold))
                        Text(pick.why).font(.inter(12, .bold)).lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(.ultraThinMaterial, in: Capsule())
                    .environment(\.colorScheme, .dark)
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom, spacing: 8) {
                        Text("\(rank)")
                            .font(.inter(84, .black))
                            .tracking(-7)
                            .foregroundStyle(LinearGradient(colors: [.white, tint], startPoint: .top, endPoint: .bottom))
                            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                            .fixedSize()
                        Spacer(minLength: 0)
                        ZStack {
                            Circle().fill(.white)
                            if playing && player.isPlaying {
                                EqualizerBars(color: .black)
                            } else {
                                Image(systemName: "play.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(.black)
                            }
                        }
                        .frame(width: 42, height: 42)
                        .padding(.bottom, 14)
                    }
                    Text(pick.song.title).font(.inter(18, .heavy)).tracking(-0.5).lineLimit(1)
                    Text(pick.song.artist).font(.inter(13, .medium)).opacity(0.75).lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(16)
            }
            .frame(width: 236, height: 306)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom))
            }
        }
        .buttonStyle(Pressable(scale: 0.96))
        .contextMenu { SongMenuItems(song: pick.song) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Number \(rank): \(pick.song.title) by \(pick.song.artist). \(pick.why)")
        .accessibilityAddTraits(.isButton)
        .task(id: pick.id) {
            guard let found = await CoverTint.of(pick.song.artworkSmall) else { return }
            withAnimation(.easeOut(duration: 0.4)) { tint = found }
        }
    }
}

// MARK: - your artists

/// the artists you play most, each in a ring; it's lit when they have something new out
struct HomeArtistsRow: View {
    private var hot: WhatsHot { WhatsHot.shared }

    var body: some View {
        if hot.stars.count >= 3 {
            VStack(alignment: .leading, spacing: 14) {
                HomeSectionHeader(title: "Your artists")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(hot.stars) { star in
                            NavigationLink(value: star.artist) { bubble(star) }
                                .buttonStyle(Pressable(scale: 0.94))
                        }
                    }
                    .padding(.horizontal, Theme.inset)
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func bubble(_ star: WhatsHot.Star) -> some View {
        VStack(spacing: 8) {
            Artwork(url: star.artist.artworkURL, corner: 0)
                .frame(width: 82, height: 82)
                .clipShape(Circle())
                .padding(5)
                .overlay {
                    if star.fresh {
                        Circle().strokeBorder(LinearGradient(colors: WhatsHotSection.flame, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2.5)
                    } else {
                        Circle().strokeBorder(Theme.stroke, lineWidth: 1.5)
                    }
                }
            Text(star.artist.name).font(.inter(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            Text(star.fresh ? "New music" : " ")
                .font(.inter(11, .medium))
                .foregroundStyle(Theme.muted)
                .padding(.top, -5)
        }
        .frame(width: 94)
    }
}

// MARK: - things to do

/// your likes on a tall tile of your own covers, with the game and Catch a song beside it
struct HomeBento: View {
    private var library: Library { Library.shared }
    private var player: Player { Player.shared }

    var body: some View {
        HStack(spacing: 10) {
            likes
            VStack(spacing: 10) {
                tile(title: "Guess the Song", detail: "Solo or with friends", icon: "waveform.badge.magnifyingglass",
                     colors: [Color(red: 0.48, green: 0.36, blue: 1), Color(red: 1, green: 0.3, blue: 0.55)]) {
                    GuessGame.shared.presented = true
                }
                tile(title: "Catch a song", detail: "From a friend nearby", icon: "iphone.radiowaves.left.and.right",
                     colors: [Color(red: 0, green: 0.6, blue: 0.9), Color(red: 0, green: 0.78, blue: 0.6)]) {
                    TapShare.shared.catchSong()
                }
            }
        }
        .frame(height: 196)
        .padding(.horizontal, Theme.inset - 16)
    }

    private var likes: some View {
        let empty = library.liked.isEmpty
        let songs = empty ? WhatsHot.shared.picks.map(\.song) : library.liked
        return Button {
            Haptics.tap()
            guard !songs.isEmpty else { return }
            player.playAll(songs, shuffle: true)
        } label: {
            ZStack(alignment: .bottomLeading) {
                Color(white: 0.12)
                GeometryReader { geo in
                    let side = geo.size.width / 2
                    LazyVGrid(columns: [GridItem(.fixed(side), spacing: 0), GridItem(.fixed(side), spacing: 0)], spacing: 0) {
                        ForEach(Array(songs.prefix(6))) { song in
                            Artwork(url: song.artworkSmall, corner: 0).frame(width: side, height: side)
                        }
                    }
                }
                LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 38, height: 38)
                        .background(.white, in: Circle())
                        .padding(.bottom, 8)
                    Text(empty ? "Surprise me" : "Shuffle your likes").font(.inter(16, .heavy)).tracking(-0.4)
                    Text(empty ? "What's hot, shuffled" : "\(library.liked.count) \(library.liked.count == 1 ? "song" : "songs")")
                        .font(.inter(12, .medium)).opacity(0.7)
                }
                .foregroundStyle(.white)
                .padding(14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    private func tile(title: String, detail: String, icon: String, colors: [Color], action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: icon)
                    .font(.system(size: 58, weight: .bold))
                    .foregroundStyle(.white.opacity(0.2))
                    .rotationEffect(.degrees(-12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .offset(x: 10, y: -6)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.inter(16, .heavy)).tracking(-0.4)
                    Text(detail).font(.inter(12, .medium)).opacity(0.85)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.white)
                .padding(14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.96))
    }
}
