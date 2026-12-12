import SwiftUI
import UIKit

/// The full screen player: the cover over a slowly moving blur of itself, like Re:Play's immersive player.
struct PlayerView: View {
    /// "LISTENING TOGETHER · ABC123" while you're in a room
    private var roomLabel: String? {
        guard let session = ListenTogether.shared.session else { return nil }
        if session.hosting {
            return session.listeners > 0 ? "HOSTING · \(session.listeners) LISTENING" : "HOSTING ROOM \(session.code)"
        }
        return session.hostName.isEmpty ? "ROOM \(session.code)" : "WITH \(session.hostName.uppercased())"
    }

    @Environment(\.dismiss) private var dismiss
    @State private var showLyrics = UserDefaults.standard.bool(forKey: "rpLyrics")
    @State private var showQueue = false
    @State private var lyricCard: LyricShareRequest?
    @State private var wallpaper: Song?
    @State private var artistLookup: ArtistLookup?
    @State private var scrubbing: Double?
    @State private var drift = false

    private var player: Player { Player.shared }
    private var library: Library { Library.shared }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 16)
                if let song = player.current {
                    if showLyrics {
                        LyricsPanel(song: song, onShare: { line in
                            lyricCard = LyricShareRequest(song: song, line: line)
                        })
                        .transition(.opacity)
                    } else {
                        cover(song)
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
                Spacer(minLength: 16)
                titleRow
                scrubber
                    .padding(.top, 18)
                controls
                    .padding(.top, 14)
                bottomBar
                    .padding(.top, 20)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
        }
        .foregroundStyle(.white)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .sheet(isPresented: $showQueue) {
            QueueView()
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $lyricCard) { request in
            LyricShareSheet(song: request.song, firstLine: request.line)
        }
        .sheet(item: $wallpaper) { song in
            WallpaperSheet(song: song)
        }
        .sheet(item: $artistLookup) { lookup in
            ArtistSheet(name: lookup.name)
        }
        .newPlaylistPrompt(host: "player")
        .overlay(alignment: .top) {
            DJCaptionView()
                .padding(.top, 60)
                .animation(.spring(duration: 0.35), value: DJ.shared.caption == nil)
        }
        .onAppear { drift = true }
    }

    private var background: some View {
        ZStack {
            Theme.background
            if let cover = player.cover {
                Rectangle()
                    .fill(Color.clear)
                    .overlay {
                        Image(uiImage: cover)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 60)
                            .scaleEffect(drift ? 1.6 : 1.3)
                            .rotationEffect(.degrees(drift ? 8 : -8))
                            .opacity(0.9)
                            .animation(.easeInOut(duration: 14).repeatForever(autoreverses: true), value: drift)
                    }
                    .clipped()
                    .transition(.opacity)
            }
            LinearGradient(colors: [Color.black.opacity(0.1), Color.black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
        }
        .animation(.easeInOut(duration: 0.6), value: player.current?.id)
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.inter(.headline)).frame(width: 40, height: 40)
            }
            Spacer()
            VStack(spacing: 1) {
                Text(roomLabel ?? "NOW PLAYING").font(.inter(.caption2, .bold)).foregroundStyle(roomLabel == nil ? Theme.muted : Theme.accent)
                if let album = player.current?.album {
                    Text(album).font(.inter(.caption, .semibold)).lineLimit(1)
                }
            }
            Spacer()
            Menu {
                if let song = player.current {
                    SongMenuItems(song: song)
                }
            } label: {
                Image(systemName: "ellipsis").font(.inter(.headline)).frame(width: 40, height: 40)
            }
        }
        .padding(.top, 14)
    }

    private func cover(_ song: Song) -> some View {
        Artwork(url: song.artworkLarge, corner: 24)
            .aspectRatio(1, contentMode: .fit)
            .scaleEffect(player.isPlaying || player.isLoading ? 1 : 0.86)
            .shadow(color: .black.opacity(0.55), radius: 30, y: 18)
            .animation(.spring(response: 0.5, dampingFraction: 0.68), value: player.isPlaying)
            .gesture(
                DragGesture(minimumDistance: 30).onEnded { drag in
                    if drag.translation.width < -70 {
                        Haptics.tap()
                        player.next()
                    } else if drag.translation.width > 70 {
                        Haptics.tap()
                        player.previous()
                    }
                }
            )
            .id(song.id)
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(player.current?.title ?? "")
                    .font(.inter(.title2, .bold))
                    .lineLimit(1)
                Text(player.current?.artist ?? "")
                    .font(.inter(.body))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    // tap the artist to open their page
                    .onTapGesture {
                        guard let song = player.current, !player.isPodcast, !song.artist.isEmpty else { return }
                        artistLookup = ArtistLookup(name: song.artist)
                    }
            }
            Spacer()
            if let song = player.current {
                let liked = library.isLiked(song)
                Button { library.toggleLike(song) } label: {
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .font(.inter(.title2))
                        .foregroundStyle(liked ? Theme.accent : Color.white)
                        .symbolEffect(.bounce, value: liked)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(Pressable(scale: 0.8))
            }
        }
    }

    private var scrubber: some View {
        let total = max(player.duration, 1)
        let shown = scrubbing ?? player.position
        return VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.18))
                    Capsule().fill(Color.white)
                        .frame(width: max(0, min(1, shown / total)) * geo.size.width)
                }
                .frame(height: scrubbing == nil ? 5 : 10)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            scrubbing = min(max(0, drag.location.x / max(geo.size.width, 1)), 1) * total
                        }
                        .onEnded { _ in
                            if let target = scrubbing { player.seek(to: target) }
                            scrubbing = nil
                        }
                )
            }
            .frame(height: 24)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: scrubbing == nil)
            HStack {
                Text(Song.clock(shown))
                Spacer()
                Text("-" + Song.clock(max(0, total - shown)))
            }
            .font(.inter(.caption).monospacedDigit())
            .foregroundStyle(Theme.muted)
        }
    }

    private var controls: some View {
        HStack {
            if player.isPodcast {
                // talk speed: 1× → 1.25× → 1.5× → 2× → 0.8×
                Button { Podcasts.shared.nextSpeed() } label: {
                    Text(Self.speedLabel(Podcasts.shared.speed))
                        .font(.inter(.subheadline, .heavy).monospacedDigit())
                        .foregroundStyle(Podcasts.shared.speed == 1 ? Color.white.opacity(0.7) : Theme.accent)
                        .frame(width: 44, height: 44)
                }
            } else {
                Button { player.toggleShuffle() } label: {
                    Image(systemName: "shuffle")
                        .font(.inter(.title3))
                        .foregroundStyle(player.shuffled ? Theme.accent : Color.white.opacity(0.7))
                        .frame(width: 44, height: 44)
                }
            }
            Spacer()
            if player.isPodcast {
                Button { player.skip(by: -15) } label: {
                    Image(systemName: "gobackward.15").font(.inter(28, .semibold)).frame(width: 56, height: 56)
                }
            } else {
                Button { player.previous() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 30)).frame(width: 56, height: 56)
                }
            }
            Spacer()
            Button { player.toggle() } label: {
                ZStack {
                    Circle().fill(Color.white).frame(width: 78, height: 78)
                    if player.isLoading {
                        ProgressView().tint(.black)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.inter(32, .bold))
                            .foregroundStyle(.black)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
            }
            Spacer()
            if player.isPodcast {
                Button { player.skip(by: 30) } label: {
                    Image(systemName: "goforward.30").font(.inter(28, .semibold)).frame(width: 56, height: 56)
                }
            } else {
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 30)).frame(width: 56, height: 56)
                }
            }
            Spacer()
            if player.isPodcast {
                // the next episode in the list
                Button { player.next() } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.inter(.title3))
                        .foregroundStyle(Color.white.opacity(player.upNext.isEmpty ? 0.3 : 0.7))
                        .frame(width: 44, height: 44)
                }
                .disabled(player.upNext.isEmpty)
            } else {
                Button { player.cycleRepeat() } label: {
                    Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                        .font(.inter(.title3))
                        .foregroundStyle(player.repeatMode == .off ? Color.white.opacity(0.7) : Theme.accent)
                        .frame(width: 44, height: 44)
                }
            }
        }
        .buttonStyle(Pressable(scale: 0.86))
    }

    private var sleeping: Bool { player.sleepAt != nil || player.sleepAtEnd }

    static func speedLabel(_ speed: Double) -> String {
        speed == speed.rounded() ? "\(Int(speed))×" : String(format: "%g×", speed)
    }

    private var bottomBar: some View {
        HStack {
            Button {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { showLyrics.toggle() }
            } label: {
                Image(systemName: showLyrics ? "quote.bubble.fill" : "quote.bubble")
                    .foregroundStyle(showLyrics ? Theme.accent : Color.white)
                    .frame(width: 44, height: 44)
            }
            Spacer()
            AirPlayButton().frame(width: 44, height: 44)
            Spacer()
            Menu {
                if sleeping {
                    Button("Turn off sleep timer") { player.sleep(after: nil) }
                }
                Button(player.isPodcast ? "When this episode ends" : "When this song ends") { player.sleepAtEndOfSong() }
                ForEach([10, 20, 30, 45, 60, 90], id: \.self) { minutes in
                    Button("\(minutes) minutes") { player.sleep(after: minutes) }
                }
            } label: {
                Image(systemName: sleeping ? "moon.zzz.fill" : "moon.zzz")
                    .foregroundStyle(sleeping ? Theme.accent : Color.white)
                    .frame(width: 44, height: 44)
            }
            Spacer()
            if let song = player.current {
                Menu {
                    if let url = song.shareURL {
                        ShareLink(item: url, message: Text("\(song.title) · \(song.artist)")) {
                            Label(player.isPodcast ? "Share episode" : "Share song", systemImage: "link")
                        }
                    }
                    if !player.isPodcast {
                        Button { lyricCard = LyricShareRequest(song: song, line: nil) } label: {
                            Label("Lyrics card", systemImage: "quote.bubble")
                        }
                    }
                    Button { wallpaper = song } label: {
                        Label("Make wallpaper", systemImage: "photo.on.rectangle.angled")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
                }
            }
            Spacer()
            Button { showQueue = true } label: {
                Image(systemName: "list.bullet").frame(width: 44, height: 44)
            }
        }
        .font(.inter(.title3))
        .buttonStyle(Pressable(scale: 0.86))
    }
}

/// Lyrics that follow the song; tap a line to jump there, hold it to share it.
struct LyricsPanel: View {
    let song: Song
    /// hold a line → "Share as a card"
    var onShare: ((Int) -> Void)? = nil
    @State private var lines: [LyricLine] = []
    @State private var loading = true

    private var player: Player { Player.shared }

    private var active: Int? {
        guard lines.first?.time != nil else { return nil }
        let now = player.position + 0.35
        return lines.last(where: { ($0.time ?? 0) <= now })?.id
    }

    var body: some View {
        Group {
            if loading {
                ProgressView().tint(.white)
            } else if lines.isEmpty {
                VStack(spacing: 8) {
                    Text("🥀").font(.inter(.largeTitle))
                    Text("No lyrics for this one").foregroundStyle(Theme.muted)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(lines) { line in
                                Text(line.text.isEmpty ? "♪" : line.text)
                                    .font(.inter(26, .bold))
                                    .foregroundStyle(line.id == active || active == nil ? Color.white : Color.white.opacity(0.32))
                                    .scaleEffect(line.id == active ? 1.0 : 0.97, anchor: .leading)
                                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: active)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(line.id)
                                    .onTapGesture {
                                        if let time = line.time { player.seek(to: time) }
                                    }
                                    .contextMenu {
                                        if !line.text.isEmpty {
                                            Button { onShare?(line.id) } label: {
                                                Label("Share as a card", systemImage: "quote.bubble")
                                            }
                                            Button { UIPasteboard.general.string = line.text } label: {
                                                Label("Copy line", systemImage: "doc.on.doc")
                                            }
                                        }
                                    }
                            }
                        }
                        .padding(.vertical, 140)
                    }
                    .onChange(of: active) { _, id in
                        guard let id else { return }
                        withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
                .mask(
                    LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .top, endPoint: .bottom)
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: song.id) {
            loading = true
            lines = await Lyrics.shared.lines(for: song)
            loading = false
        }
    }
}

struct QueueView: View {
    private var player: Player { Player.shared }

    var body: some View {
        NavigationStack {
            List {
                if let current = player.current {
                    Section("Now playing") {
                        SongRow(song: current) { player.toggle() }
                    }
                }
                Section(player.upNext.isEmpty ? "Nothing up next" : "Up next") {
                    ForEach(player.upNext) { song in
                        SongRow(song: song) { player.jump(to: song) }
                    }
                    .onDelete { offsets in
                        let doomed = offsets.compactMap { player.upNext[safe: $0] }
                        for song in doomed { player.remove(song) }
                    }
                    .onMove { source, destination in
                        player.moveUpNext(from: source, to: destination)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        AddToPlaylistMenu(songs: player.queue, title: "Save queue to a playlist")
                    } label: {
                        Image(systemName: "text.badge.plus")
                    }
                    .disabled(player.queue.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
        }
        .newPlaylistPrompt(host: "queue")
    }
}
