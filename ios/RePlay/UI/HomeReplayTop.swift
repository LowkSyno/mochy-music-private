import SwiftUI

// Act 2 on iPhone, like Android's HomeReplayTop.kt and HomeVibes.kt: under the hero, a big greeting by the time of
// day, the song you were on as a glowing "jump back in" card, a tidy grid of quick picks, and a row of glowing mood
// chips that open the same mood pages Search does.

struct HomeReplayTop: View {
    @State private var moods: [MoodTile] = []

    private var player: Player { Player.shared }
    private var library: Library { Library.shared }

    var body: some View {
        let jump = player.current ?? library.recent.first
        let picks = quickPicks(skipping: jump?.id)
        VStack(alignment: .leading, spacing: 0) {
            ReplayGreeting()
                .padding(.horizontal, Theme.inset - 12)
            HomePulse()
                .padding(.top, 14)
            if let jump {
                JumpBackInCard(song: jump)
                    .padding(.horizontal, Theme.inset - 16)
                    .padding(.top, 16)
            }
            WhatsHotSection()
                .padding(.top, 30)
            HomeBento()
                .padding(.top, 26)
            if !picks.isEmpty {
                QuickPicksGrid(songs: picks)
                    .padding(.horizontal, Theme.inset - 16)
                    .padding(.top, 28)
            }
            if !moods.isEmpty {
                MoodChipRow(moods: moods)
                    .padding(.top, 28)
            }
        }
        .task {
            guard moods.isEmpty, let sections = try? await YouTube.shared.moods() else { return }
            // the first handful, one from each section first so it isn't all one kind
            var out: [MoodTile] = []
            let lists = sections.map(\.tiles)
            var i = 0
            while out.count < 10 && lists.contains(where: { $0.count > i }) {
                for list in lists where list.count > i && out.count < 10 {
                    if !out.contains(list[i]) { out.append(list[i]) }
                }
                i += 1
            }
            withAnimation(.easeOut(duration: 0.3)) { moods = out }
        }
    }

    /// up to six of your songs: what you played lately, then what you like, never the one on the big card again
    private func quickPicks(skipping id: String?) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for song in library.recent + library.liked where song.id != id && !seen.contains(song.id) {
            seen.insert(song.id)
            out.append(song)
            if out.count == 6 { break }
        }
        return out
    }
}

/// "Good evening, name" big and bold, with the day under it
struct ReplayGreeting: View {
    static func greeting(_ hour: Int) -> String {
        switch hour {
        case 5...11: return "Good morning"
        case 12...17: return "Good afternoon"
        case 18...22: return "Good evening"
        default: return "Up late"
        }
    }

    private var social: Social { Social.shared }

    var body: some View {
        let now = Date()
        let hour = Calendar.current.component(.hour, from: now)
        let name = social.me?.name.split(separator: " ").first.map(String.init)
        VStack(alignment: .leading, spacing: 4) {
            Text(now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)).uppercased())
                .font(.inter(11, .bold))
                .tracking(1.4)
                .foregroundStyle(Theme.muted)
            Text(name.map { "\(Self.greeting(hour)), \($0)" } ?? Self.greeting(hour))
                .font(.inter(30, .black))
                .tracking(-1)
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// the song you were on, big: its cover blurred into the card, the cover itself on the left and a play button.
/// Tap it to carry on where you left off, or pause it when it's the one playing
struct JumpBackInCard: View {
    let song: Song

    @State private var accent = Color(red: 0.56, green: 0.56, blue: 1)
    private var player: Player { Player.shared }

    var body: some View {
        let isCurrent = player.current?.id == song.id
        let playing = isCurrent && player.isPlaying
        Button {
            Haptics.tap()
            if isCurrent { player.toggle() } else { player.playOne(song, from: Library.shared.recent) }
        } label: {
            ZStack {
                Color(red: 0x16 / 255, green: 0x15 / 255, blue: 0x1A / 255)
                // in an overlay, so a wide video still can't make the card wider than the screen
                Color.clear
                    .overlay {
                        AsyncImage(url: song.artworkSmall) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Color.clear }
                    }
                    .scaleEffect(1.6)
                    .blur(radius: 40)
                LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.62)], startPoint: .leading, endPoint: .trailing)
                RadialGradient(colors: [accent.opacity(0.45), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 260)
                HStack(spacing: 14) {
                    AsyncImage(url: song.artworkLarge) { image in
                        image.resizable().scaledToFill()
                    } placeholder: { Color.white.opacity(0.08) }
                    .frame(width: 144, height: 144)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(isCurrent ? (playing ? "NOW PLAYING" : "PAUSED") : "JUMP BACK IN")
                            .font(.inter(10, .bold))
                            .tracking(1.6)
                            .foregroundStyle(accent)
                        Text(song.title)
                            .font(.inter(19, .black))
                            .tracking(-0.4)
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(.top, 4)
                        Text(song.artist)
                            .font(.inter(13, .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.white))
                            .padding(.top, 12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            .frame(height: 176)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.97))
        .accessibilityLabel("\(isCurrent ? (playing ? "Now playing" : "Paused") : "Jump back in"): \(song.title) by \(song.artist)")
        .task(id: song.id) { await pickAccent() }
    }

    /// the card's light comes from the cover, like the ambient light does
    private func pickAccent() async {
        guard let url = song.artworkSmall, let fetched = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: fetched.0) else { return }
        let hex = await Task.detached(priority: .utility) { Covers.light(of: image) }.value
        guard let hex else { return }
        withAnimation(.easeInOut(duration: 0.6)) { accent = Color(hexString: hex) }
    }
}

/// six of your songs in two columns, each a small cover and its title
struct QuickPicksGrid: View {
    let songs: [Song]

    private var player: Player { Player.shared }
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick picks")
                .font(.inter(20, .bold))
                .tracking(-0.5)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 4)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(songs) { song in
                    Button {
                        Haptics.tap()
                        player.playOne(song, from: songs)
                    } label: {
                        HStack(spacing: 10) {
                            AsyncImage(url: song.artworkSmall) { image in
                                image.resizable().scaledToFill()
                            } placeholder: { Theme.surfaceStrong }
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .font(.inter(13, .semibold))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(song.artist)
                                    .font(.inter(11, .medium))
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Pressable(scale: 0.96))
                }
            }
        }
    }
}

/// glowing mood chips in each mood's own colour, with a cover tipped into the corner; they open the mood's page
struct MoodChipRow: View {
    let moods: [MoodTile]

    private var covers: MoodCovers { MoodCovers.shared }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(moods) { mood in
                    NavigationLink(value: BrowseTarget.mood(mood)) {
                        chip(mood)
                    }
                    .buttonStyle(Pressable(scale: 0.95))
                }
            }
            .padding(.horizontal, Theme.inset - 16)
            .padding(.vertical, 8)
        }
        .task(id: moods.count) { await covers.load(moods.map { BrowseTarget.mood($0) }) }
    }

    private func chip(_ mood: MoodTile) -> some View {
        let tint = MoodTileView.RGB.moodTint(mood.color).color
        return Text(mood.title)
            .font(.inter(14, .bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.leading, 14)
            .padding(.trailing, 42)
            .frame(height: 46)
            .background {
                ZStack(alignment: .bottomTrailing) {
                    LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    if let cover = covers.covers[.mood(mood)]?.first {
                        AsyncImage(url: cover) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Color.clear }
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .rotationEffect(.degrees(18))
                        .offset(x: 6, y: 12)
                        .shadow(color: .black.opacity(0.4), radius: 6)
                    }
                }
            }
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.5), lineWidth: 1))
            .shadow(color: tint.opacity(0.45), radius: 10)
    }
}
