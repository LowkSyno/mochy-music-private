import SwiftUI
import UIKit

// A playlist, an album or a list of songs in the Simple look: the cover filling most of the screen and melting into the
// page's colour, its name and buttons low down on it, then plain rows. Its back and more buttons sit in the bars.

/// a list page's colours, all from its cover
struct SimpleListTones: Equatable {
    var page = Color(uiColor: UIColor(red: 0x2E / 255, green: 0x1D / 255, blue: 0x4E / 255, alpha: 1))
    /// the writing and the play button
    var ink = Color.white
    /// the triangle on the play button
    var onInk = Color(uiColor: UIColor(red: 0x2E / 255, green: 0x1D / 255, blue: 0x4E / 255, alpha: 1))

    static func of(_ url: URL?) async -> SimpleListTones? {
        guard let url, let image = await ArtCache.shared.image(for: url) else { return nil }
        let hex = await Task.detached(priority: .userInitiated) { Covers.ambient(of: image)?.page }.value
        guard let hex else { return nil }
        let color = UIColor(Color(hexString: hex))
        return SimpleListTones(page: Color(uiColor: color.calm { s, b in (min(s * 1.15, 0.7), min(max(b * 1.5, 0.2), 0.42)) }),
                               // a grey cover gets white writing, a coloured one a very light wash of itself
                               ink: Color(uiColor: color.calm { s, _ in (s < 0.1 ? 0 : 0.16, 1) }),
                               onInk: Color(uiColor: color.calm { s, _ in (s < 0.1 ? s : 0.65, 0.34) }))
    }
}

struct SimpleListPage<MenuItems: View>: View {
    let title: String
    /// who it's by, or what it is
    var by = ""
    var openBy: (() -> Void)?
    let art: URL?
    let songs: [Song]
    var loading = false
    var problem: String?
    var empty = "No songs in here yet."
    /// the button that keeps it, for a list that isn't yours yet
    var save: (() -> Void)?
    @ViewBuilder let menu: () -> MenuItems

    @State private var tones = SimpleListTones()
    @State private var height: CGFloat = 820
    @State private var searching = false
    @State private var query = ""
    @State private var past = false
    @FocusState private var typing: Bool

    private var player: Player { Player.shared }
    private let side: CGFloat = 20

    private var shown: [Song] {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard searching, !words.isEmpty else { return songs }
        return songs.filter { $0.title.localizedCaseInsensitiveContains(words) || $0.artist.localizedCaseInsensitiveContains(words) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                top
                if searching { field }
                Rectangle()
                    .fill(tones.ink.opacity(0.16))
                    .frame(height: 1)
                    .padding(.horizontal, side)
                    .padding(.top, 16)
                    .padding(.bottom, 8)
                if loading {
                    ProgressView().tint(tones.ink).frame(maxWidth: .infinity).padding(.top, 24)
                } else if let problem {
                    note(problem)
                } else if songs.isEmpty {
                    note(empty)
                } else if shown.isEmpty {
                    note("No songs match")
                }
                ForEach(shown) { song in
                    SimpleTrackRow(song: song, ink: tones.ink) { player.play(song, in: shown) }
                }
            }
        }
        .coordinateSpace(name: "simpleList")
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .barRoom(24)
        .background(tones.page.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            // once the cover is gone the songs slide under a fade instead of under the clock
            LinearGradient(colors: [tones.page, tones.page.opacity(0.85), tones.page.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 40)
                .ignoresSafeArea(edges: .top)
                .opacity(past ? 1 : 0)
                .animation(.easeOut(duration: 0.25), value: past)
                .allowsHitTesting(false)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = max($0, 500) }
        .simpleBarButtons(ink: tones.ink, key: "\(title)\(songs.count)", menu: menu)
        .task(id: art) {
            guard let found = await SimpleListTones.of(art), !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.35)) { tones = found }
        }
    }

    // MARK: - the cover, with everything about the list on its foot

    private var top: some View {
        let band = height * 0.76
        return Color.clear
            .frame(height: band)
            .overlay {
                Artwork(url: art, corner: 0)
                    .overlay {
                        LinearGradient(stops: [.init(color: tones.page.opacity(0), location: 0.4), .init(color: tones.page.opacity(0.55), location: 0.66),
                                               .init(color: tones.page.opacity(0.92), location: 0.86), .init(color: tones.page, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                    // pulled down, the cover stretches with your finger instead of leaving a gap
                    .visualEffect { content, proxy in
                        let pull = max(proxy.frame(in: .named("simpleList")).minY, 0)
                        return content.scaleEffect(1 + pull / max(proxy.size.height, 1), anchor: .bottom)
                    }
            }
            .overlay(alignment: .bottomLeading) { words }
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .named("simpleList")).maxY < 120
            } action: { past = $0 }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.inter(33, .bold))
                .tracking(-0.5)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if !by.isEmpty {
                Text(by)
                    .font(.inter(14, .semibold))
                    .opacity(0.85)
                    .lineLimit(2)
                    .padding(.top, 6)
                    .contentShape(Rectangle())
                    .onTapGesture { openBy?() }
            }
            if !songs.isEmpty {
                Text(stats)
                    .font(.inter(12, .medium))
                    .opacity(0.6)
                    .padding(.top, 8)
            }
            buttons.padding(.top, 16)
        }
        .foregroundStyle(tones.ink)
        .padding(.horizontal, side)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stats: String {
        let count = songs.count == 1 ? "1 song" : "\(songs.count) songs"
        let minutes = songs.reduce(0) { $0 + $1.duration } / 60
        guard minutes > 0 else { return count }
        return minutes >= 60 ? "\(count), \(minutes / 60) hr \(minutes % 60) min" : "\(count), \(minutes) min"
    }

    private var buttons: some View {
        HStack(spacing: 9) {
            if let save {
                circle("plus", "Save to your library", action: save)
            }
            circle("arrow.down", "Download all") {
                Haptics.tap()
                Downloads.shared.download(songs)
            }
            Rectangle().fill(tones.ink.opacity(0.22)).frame(width: 1, height: 18)
            circle("magnifyingglass", "Search in this list") {
                withAnimation(.easeOut(duration: 0.2)) { searching.toggle() }
                query = ""
                typing = searching
            }
            Spacer(minLength: 0)
            Button { player.playAll(songs, shuffle: true) } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Shuffle")
            Button { player.playAll(songs) } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(tones.onInk)
                    .offset(x: 1)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(tones.ink))
            }
            .accessibilityLabel("Play")
        }
        .buttonStyle(Pressable(scale: 0.9))
        .disabled(songs.isEmpty)
    }

    private func circle(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.black.opacity(0.2)))
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
    }

    private var field: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).opacity(0.6)
            TextField("", text: $query, prompt: Text("Search in \(title)").foregroundStyle(tones.ink.opacity(0.5)))
                .font(.inter(15, .medium))
                .autocorrectionDisabled()
                .focused($typing)
        }
        .foregroundStyle(tones.ink)
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(Capsule().fill(Color.black.opacity(0.2)))
        .padding(.horizontal, side)
        .padding(.top, 14)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.inter(14, .medium))
            .foregroundStyle(tones.ink.opacity(0.65))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 32)
            .padding(.top, 24)
    }
}

/// one song: its cover, its name and who it's by, and its menu behind three dots
private struct SimpleTrackRow: View {
    let song: Song
    let ink: Color
    let play: () -> Void

    private var player: Player { Player.shared }

    var body: some View {
        let on = player.current?.id == song.id
        HStack(spacing: 12) {
            Artwork(url: song.artworkSmall, corner: 7)
                .frame(width: 48, height: 48)
                .overlay {
                    if on {
                        ZStack {
                            Color.black.opacity(0.45)
                            EqualizerBars(color: .white, animating: player.isPlaying)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).font(.inter(14.5, .semibold)).lineLimit(1)
                HStack(spacing: 5) {
                    DownloadBadge(id: song.id)
                    Text(song.artist).font(.inter(12.5, .medium)).opacity(0.62).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Menu {
                SongMenuItems(song: song)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .rotationEffect(.degrees(90))
                    .opacity(0.75)
                    .frame(width: 36, height: 48)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More for \(song.title)")
        }
        .foregroundStyle(ink)
        .padding(.leading, 20)
        .padding(.trailing, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: play)
        // hold and drag onto the Library tab to save it
        .draggable(song) { SongDragPreview(song: song) }
        .contextMenu { SongMenuItems(song: song) }
        .songSwipe(song)
    }
}

/// one of Home's made-for-you mixes
struct SimpleMixPage: View {
    let title: String
    let row: ForYou.Row

    var body: some View {
        SimpleListPage(title: title, by: row.seed.map { "Because you played \($0.title)" } ?? "Made for you",
                       art: (row.seed ?? row.songs.first)?.artworkLarge, songs: row.songs, save: keep) {
            Button(action: keep) { Label("Save as a playlist", systemImage: "square.and.arrow.down") }
            AddToPlaylistMenu(songs: row.songs, title: "Add all to a playlist")
            DownloadAllButton(songs: row.songs)
        }
    }

    private func keep() { SimpleKeep.save(title, row.songs) }
}

@MainActor
enum SimpleKeep {
    static func save(_ name: String, _ songs: [Song]) {
        Haptics.success()
        Library.shared.createPlaylist(name, with: songs)
        Toaster.shared.show("Saved to your library", detail: name, icon: "checkmark.circle.fill")
    }
}
