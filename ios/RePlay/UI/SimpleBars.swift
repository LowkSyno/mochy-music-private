import SwiftUI

// The bottom of the app in the Simple look: a flat mini player in one plain colour from the cover, sitting right on a row
// of tabs with their names, docked to the edge. Nothing folds away and nothing is see-through.

struct SimpleBars: View {
    @Binding var tab: AppTab
    var friendsBadge = 0

    static let tabsHeight: CGFloat = 52
    static let miniHeight: CGFloat = 58

    /// the room a page leaves under its last row
    static func room(playing: Bool) -> CGFloat { playing ? tabsHeight + miniHeight + 12 : tabsHeight + 4 }

    var body: some View {
        VStack(spacing: 6) {
            if Player.shared.current != nil {
                SimpleMiniPlayer()
                    .padding(.horizontal, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.self) { item in
                    SimpleTab(item: item, lit: item == tab, badge: item == .friends && friendsBadge > 0) { pick(item) }
                }
            }
            .frame(height: Self.tabsHeight)
        }
        .frame(maxWidth: .infinity)
        .background {
            // black under the tabs, thinning out over the page above them
            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0), .init(color: .black.opacity(0.88), location: 0.45),
                                   .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
                .padding(.top, -26)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.25), value: Player.shared.current == nil)
    }

    private func pick(_ item: AppTab) {
        guard item != tab else { return }
        Haptics.tap()
        tab = item
    }
}

private struct SimpleTab: View {
    let item: AppTab
    let lit: Bool
    let badge: Bool
    let action: () -> Void
    /// a song being carried over the Library tab
    @State private var dropOver = false

    /// the last tab is your profile; its own title is "Settings"
    private var name: String { item == .settings ? "Profile" : item.title }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(lit ? item.litIcon : item.icon)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .overlay(alignment: .topTrailing) {
                        if badge { Circle().fill(Color.white).frame(width: 8, height: 8).offset(x: 5, y: -3) }
                    }
                Text(item == .library && dropOver ? "Save" : name)
                    .font(.inter(10, .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.white.opacity(lit || dropOver ? 1 : 0.62))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressable(scale: 0.92))
        .dropDestination(for: Song.self) { songs, _ in
            guard item == .library else { return false }
            Haptics.tap()
            return DragToLibrary.save(songs)
        } isTargeted: { over in
            guard item == .library else { return }
            dropOver = over
        }
        .accessibilityLabel(name)
        .accessibilityAddTraits(lit ? .isSelected : [])
    }
}

struct SimpleMiniPlayer: View {
    private var player: Player { Player.shared }
    @State private var tone = Color(white: 0.2)
    /// how far it's been pulled down; far enough closes the song
    @State private var pull: CGFloat = 0

    var body: some View {
        if let song = player.current {
            row(song)
                .foregroundStyle(.white)
                .padding(.leading, 8)
                .padding(.trailing, 6)
                .frame(height: SimpleBars.miniHeight)
                .background(tone)
                .overlay(alignment: .bottom) { SimpleMiniProgress().padding(.horizontal, 8) }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
                // keeps the music video going once the full player is swiped away
                .background {
                    if VideoMode.shared.isOn && !player.isPodcast { VideoWatcher() }
                }
                .offset(y: pull)
                .opacity(1 - Double(min(pull / 140, 0.6)))
                .onTapGesture { player.showFullPlayer = true }
                .gesture(swipe)
                .onAppear { recolour() }
                .onChange(of: player.cover) { recolour() }
                .accessibilityAction(named: "Open the player") { player.showFullPlayer = true }
                .accessibilityAction(named: "Close the song") { player.close() }
        }
    }

    private func row(_ song: Song) -> some View {
        HStack(spacing: 10) {
            Artwork(url: song.artworkSmall, corner: 5)
                .frame(width: 42, height: 42)
                .overlay {
                    if VideoMode.shared.isOn && VideoMode.shared.look == .playing && !player.isPodcast {
                        VideoSurface()
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .allowsHitTesting(false)
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title).font(.inter(14, .semibold)).lineLimit(1)
                Text(song.artist).font(.inter(12, .medium)).foregroundStyle(Color.white.opacity(0.72)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { player.toggle() } label: {
                ZStack {
                    if player.isLoading {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 20, weight: .bold))
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Button { player.next() } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Next")
        }
        .buttonStyle(Pressable(scale: 0.85))
    }

    /// up opens the player, sideways skips and a long pull down closes the song, the same as the glass one
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { drag in
                let down = drag.translation.height
                pull = down > 0 && abs(down) > abs(drag.translation.width) * 2 ? down : 0
            }
            .onEnded { drag in
                let down = drag.translation.height
                if down > 70, abs(down) > abs(drag.translation.width) * 2 {
                    Haptics.thud()
                    withAnimation(.easeIn(duration: 0.2)) { pull = 160 }
                    Task {
                        try? await Task.sleep(for: .milliseconds(200))
                        player.close()
                        pull = 0
                    }
                    return
                }
                withAnimation(.easeOut(duration: 0.2)) { pull = 0 }
                if drag.translation.width < -60 {
                    player.next()
                } else if drag.translation.width > 60 {
                    player.previous()
                } else if down < -30 {
                    player.showFullPlayer = true
                }
            }
    }

    private func recolour() {
        let palette = player.cover.map { Covers.palette(of: $0) } ?? .plain
        withAnimation(.easeOut(duration: 0.4)) { tone = Color(hexString: palette.tint) }
    }
}

/// on its own so only this redraws as the song plays
private struct SimpleMiniProgress: View {
    private var player: Player { Player.shared }

    var body: some View {
        let done = player.duration > 0 ? min(max(player.position / player.duration, 0), 1) : 0
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25))
                Capsule().fill(Color.white).frame(width: geo.size.width * CGFloat(done))
            }
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}
