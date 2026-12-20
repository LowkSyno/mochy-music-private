import Charts
import SwiftUI
import UIKit

/// Library → This week: your listening in numbers, what's on repeat, your top artists, and a card to share.
struct StatsView: View {
    @State private var selected: String?
    @State private var shareImage: UIImage?
    @State private var making = false

    private var library: Library { Library.shared }
    private var player: Player { Player.shared }

    struct Week: Identifiable {
        let id: String
        let label: String
        let minutes: Int
        let current: Bool
    }

    struct ArtistCount: Identifiable {
        var id: String { name }
        let name: String
        let plays: Int
        let cover: Song
    }

    private var weeks: [Week] {
        (0..<6).reversed().map { ago in
            let key = Library.weekStart(weeksAgo: ago)
            return Week(id: key, label: ago == 0 ? "Now" : StatsView.shortDate(key), minutes: library.minutes(weeksAgo: ago), current: ago == 0)
        }
    }

    /// what you play most lately (heat halves every week)
    private var onRepeat: [Song] {
        let now = Date()
        return library.plays.values
            .map { ($0.song, $0.heat(at: now)) }
            .filter { $0.1 > 0.5 }
            .sorted { $0.1 > $1.1 }
            .prefix(10)
            .map { $0.0 }
    }

    private var mostPlayed: [PlayStat] {
        Array(library.plays.values.sorted { $0.count > $1.count }.prefix(10))
    }

    private var topArtists: [ArtistCount] {
        var totals: [String: (plays: Int, best: PlayStat)] = [:]
        for stat in library.plays.values {
            let name = ArtistParse.leadArtist(stat.song.artist)
            guard !name.isEmpty else { continue }
            if let had = totals[name] {
                totals[name] = (had.plays + stat.count, stat.count > had.best.count ? stat : had.best)
            } else {
                totals[name] = (stat.count, stat)
            }
        }
        return totals.map { ArtistCount(name: $0.key, plays: $0.value.plays, cover: $0.value.best.song) }
            .sorted { $0.plays > $1.plays }
            .prefix(5)
            .map { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                headline
                WrappedBanner()
                chart
                if library.plays.isEmpty {
                    VStack(spacing: 8) {
                        ReGlyph(systemName: "headphones", colors: [Color(red: 0.48, green: 0.36, blue: 1), Color(red: 0, green: 0.72, blue: 1)])
                        Text("Play some music").font(.inter(.headline))
                        Text("Songs count once you've listened for 30 seconds. Your top songs and artists show up here.")
                            .font(.inter(.subheadline))
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(22)
                    .card()
                } else {
                    if !onRepeat.isEmpty { repeatSection }
                    if !topArtists.isEmpty { artistsSection }
                    mostPlayedSection
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .barRoom(20)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Your listening")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let shareImage {
                    let picture = Image(uiImage: shareImage)
                    ShareLink(item: picture, preview: SharePreview("My week on Re:Play", image: picture)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                } else if making {
                    ProgressView()
                }
            }
        }
        .task { await makeShareCard() }
    }

    private var headline: some View {
        let now = library.minutes()
        let before = library.minutes(weeksAgo: 1)
        let total = weeks.reduce(0) { $0 + $1.minutes }
        return VStack(alignment: .leading, spacing: 6) {
            Text("This week").font(.inter(.subheadline, .medium)).foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(now)").font(.inter(56, .heavy)).foregroundStyle(Theme.gradient)
                Text("min").font(.inter(.title3, .semibold)).foregroundStyle(Theme.muted)
            }
            HStack(spacing: 10) {
                if before > 0 {
                    let change = Int((Double(now - before) / Double(before) * 100).rounded())
                    Label(change >= 0 ? "\(change)% more than last week" : "\(-change)% less than last week",
                          systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.inter(.footnote, .semibold))
                        .foregroundStyle(change >= 0 ? Color.green : Color.orange)
                }
                Text("\(total / 60) hr \(total % 60) min in 6 weeks").font(.inter(.footnote)).foregroundStyle(Theme.muted)
            }
        }
    }

    private var chart: some View {
        Chart(weeks) { week in
            BarMark(x: .value("Week", week.label), y: .value("Minutes", week.minutes), width: .ratio(0.5))
                .foregroundStyle(week.current ? Theme.accent : Theme.accent.opacity(0.38))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 4))
                .annotation(position: .top, spacing: 4) {
                    if week.current || week.label == selected {
                        Text("\(week.minutes) min")
                            .font(.inter(.caption2, .semibold))
                            .foregroundStyle(.white)
                    }
                }
        }
        .chartXSelection(value: $selected)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Color.white.opacity(0.08))
                AxisValueLabel().foregroundStyle(Theme.muted)
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().foregroundStyle(Theme.muted)
            }
        }
        .frame(height: 170)
        .padding(16)
        .card(22)
        .accessibilityLabel("Minutes listened in each of the last 6 weeks")
    }

    private var repeatSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(title: "On repeat", subtitle: "What you play most lately")
                Button { player.playAll(onRepeat) } label: {
                    Image(systemName: "play.fill")
                        .font(.inter(.subheadline, .bold))
                        .foregroundStyle(.black)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Theme.gradient))
                }
                .buttonStyle(Pressable())
            }
            let songs = onRepeat
            ForEach(songs.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    Text("\(i + 1)")
                        .font(.inter(.subheadline, .bold).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                        .frame(width: 22)
                    SongRow(song: songs[i]) { player.play(songs[i], in: songs) }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var artistsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Top artists", subtitle: "By plays, all time")
            ForEach(topArtists) { artist in
                Button { ArtistPresenter.show(named: artist.name) } label: {
                    HStack(spacing: 12) {
                        Artwork(url: artist.cover.artworkSmall, corner: 0)
                            .frame(width: 48, height: 48)
                            .clipShape(Circle())
                        Text(artist.name).font(.inter(.body, .semibold)).foregroundStyle(.white).lineLimit(1)
                        Spacer()
                        Text("\(artist.plays) plays").font(.inter(.subheadline).monospacedDigit()).foregroundStyle(Theme.muted)
                        Image(systemName: "chevron.right").font(.inter(.footnote, .bold)).foregroundStyle(Theme.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(Pressable(scale: 0.98))
            }
        }
    }

    private var mostPlayedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Most played", subtitle: "Since you started counting")
            let stats = mostPlayed
            let songs = stats.map(\.song)
            ForEach(stats, id: \.song.id) { stat in
                HStack(spacing: 8) {
                    SongRow(song: stat.song) { player.play(stat.song, in: songs) }
                    Text("\(stat.count)×")
                        .font(.inter(.subheadline, .semibold).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - the card to share

    @MainActor private func makeShareCard() async {
        guard shareImage == nil, !library.plays.isEmpty else { return }
        making = true
        defer { making = false }
        let songs = Array(onRepeat.prefix(3))
        var covers: [String: UIImage] = [:]
        for song in songs {
            guard let url = song.artworkSmall, let loaded = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: loaded.0) else { continue }
            covers[song.id] = image
        }
        let card = WeekShareCard(minutes: library.minutes(), songs: songs, covers: covers, topArtist: topArtists.first?.name)
        // drawn the dark way whatever the app is set to, like the card on screen
        let renderer = ImageRenderer(content: card.environment(\.colorScheme, .dark))
        // 3× makes it 1080 × 1920, a story
        renderer.scale = 3
        shareImage = renderer.uiImage
    }

    static func shortDate(_ key: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: key) else { return key }
        let out = DateFormatter()
        out.setLocalizedDateFormatFromTemplate("MMM d")
        return out.string(from: date)
    }
}

/// "My week on Re:Play": minutes, what's on repeat and the top artist, sized for a story
struct WeekShareCard: View {
    let minutes: Int
    let songs: [Song]
    let covers: [String: UIImage]
    let topArtist: String?

    var body: some View {
        ZStack {
            // fixed colours: this card is made into a picture, which is always drawn the dark way
            LinearGradient(colors: [Color.white, Color(white: 0.78), Color(red: 0.08, green: 0.05, blue: 0.12)],
                           startPoint: .topLeading, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform").font(.inter(14, .bold))
                    Text("My week on Re:Play").font(.inter(16, .heavy))
                }
                .opacity(0.9)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(minutes)").font(.inter(92, .heavy))
                    Text("minutes listened").font(.inter(20, .bold)).opacity(0.85)
                }
                if !songs.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("ON REPEAT").font(.inter(13, .heavy)).opacity(0.7)
                        ForEach(songs) { song in
                            HStack(spacing: 12) {
                                Group {
                                    if let cover = covers[song.id] {
                                        Image(uiImage: cover).resizable().scaledToFill()
                                    } else {
                                        Color.white.opacity(0.2)
                                    }
                                }
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).font(.inter(17, .bold)).lineLimit(1)
                                    Text(song.artist).font(.inter(14, .medium)).opacity(0.75).lineLimit(1)
                                }
                            }
                        }
                    }
                }
                if let topArtist {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TOP ARTIST").font(.inter(13, .heavy)).opacity(0.7)
                        Text(topArtist).font(.inter(28, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(30)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 360, height: 640)
    }
}
