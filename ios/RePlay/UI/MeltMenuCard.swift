// MeltMenuCard.swift
// Melt's menu: one frosted card by the ⋯, with the everyday buttons on top, the song's own rows in short groups, and the
// player's switches a page further in. The same card as Android's MeltMenu.
// Its look and its rows are ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord

import SwiftUI

struct MeltMenuCard: View {
    let song: Song
    /// closes the card, then opens one of the player's other pages
    let run: (PlayerMenuAction) -> Void
    /// closes the card and opens the long menu with everything in it
    let tools: () -> Void
    let close: () -> Void

    @State private var options = false
    @AppStorage(MeltPrefs.lyricKey) private var meltLyric = false
    @AppStorage(MeltPrefs.volumeKey) private var meltVolume = false
    @AppStorage(MeltPrefs.friendsKey) private var meltFriends = true
    @AppStorage(MeltPrefs.restKey) private var meltRest = true

    private var player: Player { Player.shared }
    private var library: Library { Library.shared }

    var body: some View {
        // only as tall as its rows; a small iPhone scrolls it
        ViewThatFits(in: .vertical) {
            rows
            ScrollView { rows }.scrollIndicators(.hidden)
        }
        .labelStyle(MeltCardLabel())
        .menuStyle(.button)
        .buttonStyle(MeltCardPress())
        .foregroundStyle(.white.opacity(0.9))
        .background(Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255).opacity(0.5))
        .background(.ultraThinMaterial)
        .environment(\.colorScheme, .dark)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.3), radius: 24, y: 8)
        .accessibilityAction(.escape) { close() }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            if options { optionRows } else { songRows }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
    }

    // MARK: the song

    @ViewBuilder private var songRows: some View {
        firstTiles
        secondTiles
        line
        AddToPlaylistMenu(songs: [song])
        line
        row("Start radio", "dot.radiowaves.left.and.right") { player.play(song) }
        row("Play next", "text.line.first.and.arrowtriangle.forward") { player.playNext(song) }
        row("Add to queue", "text.append") { player.addToQueue(song) }
        DownloadMenuItem(song: song)
        line
        if !song.artist.isEmpty {
            Button { run(.artist) } label: {
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Open artist")
                        Text(song.artist).font(.inter(13, .regular)).foregroundStyle(.white.opacity(0.58)).lineLimit(1)
                    }
                } icon: {
                    Image(systemName: "music.mic")
                }
            }
        }
        opens("About this song", "info.circle", .about)
        opens("Karaoke", "music.quarternote.3", .karaoke)
        line
        Button { turn(true) } label: {
            HStack(spacing: 0) {
                Label("Player options", systemImage: "slider.horizontal.3")
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).opacity(0.5).padding(.trailing, 12)
            }
        }
        Button {
            Haptics.tap()
            tools()
        } label: {
            Label("More song tools", systemImage: "ellipsis")
        }
    }

    private var firstTiles: some View {
        let liked = library.isLiked(song)
        return HStack(spacing: 4) {
            Button { library.toggleLike(song) } label: {
                MeltCardTile(icon: liked ? "star.fill" : "star", text: "Like", lit: liked)
            }
            Button {
                close()
                player.notThisVibe()
            } label: {
                MeltCardTile(icon: "heart.slash", text: "Not this vibe", lit: false)
            }
            // only a song autoplay picked can be sent back, not one you chose yourself
            .disabled(player.pickedAfter == nil)
            .opacity(player.pickedAfter == nil ? 0.4 : 1)
            if let url = song.shareURL {
                ShareLink(item: url, message: Text("\(song.title) · \(song.artist)")) {
                    MeltCardTile(icon: "square.and.arrow.up", text: "Share", lit: false)
                }
            }
        }
    }

    private var secondTiles: some View {
        HStack(spacing: 4) {
            Button { player.toggleShuffle() } label: {
                MeltCardTile(icon: player.shuffled && player.smartShuffle ? "sparkles" : "shuffle",
                             text: player.shuffled && player.smartShuffle ? "Smart" : "Shuffle", lit: player.shuffled)
            }
            Button { player.cycleRepeat() } label: {
                MeltCardTile(icon: player.repeatMode == .one ? "repeat.1" : "repeat",
                             text: player.repeatMode == .one ? "Repeat one" : "Repeat", lit: player.repeatMode != .off)
            }
            Menu {
                if sleeping {
                    Button("Turn off sleep timer") { player.sleep(after: nil) }
                }
                Button("When this song ends") { player.sleepAtEndOfSong() }
                ForEach([10, 20, 30, 45, 60, 90], id: \.self) { minutes in
                    Button("\(minutes) minutes") { player.sleep(after: minutes) }
                }
            } label: {
                MeltCardTile(icon: sleeping ? "moon.fill" : "moon", text: "Sleep", lit: sleeping)
            }
            .accessibilityLabel("Sleep timer")
        }
    }

    private var sleeping: Bool { player.sleepAt != nil || player.sleepAtEnd }

    // MARK: the player's own switches

    @ViewBuilder private var optionRows: some View {
        Button { turn(false) } label: {
            Label {
                Text("Player options").font(.inter(16, .semibold))
            } icon: {
                Image(systemName: "chevron.left")
            }
        }
        .accessibilityHint("Goes back to the menu")
        line
        toggle("Lyric line", "text.quote", $meltLyric)
        toggle("Volume bar", "speaker.wave.2", $meltVolume)
        toggle("Friends on this song", "person.2", $meltFriends)
        toggle("Hide buttons over a canvas", "rectangle.expand.vertical", $meltRest)
        line
        opens("Stream info", "waveform", .streamInfo)
        opens("Find a canvas", "sparkles.rectangle.stack", .canvas)
        opens("Save or use cover", "square.and.arrow.down", .cover)
        opens("Switch player", "rectangle.on.rectangle", .looks)
    }

    // MARK: parts

    private func turn(_ on: Bool) {
        Haptics.tap()
        withAnimation(.easeInOut(duration: 0.22)) { options = on }
    }

    private var line: some View {
        Rectangle()
            .fill(Color.white.opacity(0.1))
            .frame(height: 1)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .accessibilityHidden(true)
    }

    private func row(_ text: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            close()
            action()
        } label: {
            Label(text, systemImage: icon)
        }
    }

    private func opens(_ text: String, _ icon: String, _ action: PlayerMenuAction) -> some View {
        Button { run(action) } label: { Label(text, systemImage: icon) }
    }

    private func toggle(_ text: String, _ icon: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { Label(text, systemImage: icon) }
            .tint(.white.opacity(0.45))
            .padding(.trailing, 12)
    }
}

/// a button on top of the card: the icon over a short word, lit while it's on
private struct MeltCardTile: View {
    let icon: String
    let text: String
    let lit: Bool

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .frame(height: 24)
            Text(text)
                .font(.inter(12, .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(lit ? 0.14 : 0)))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(lit ? .isSelected : [])
    }
}

private struct MeltCardLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon
                .font(.system(size: 17, weight: .medium))
                .frame(width: 28)
            configuration.title
                .font(.inter(16, .regular))
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.leading, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// a soft fill under the finger
private struct MeltCardPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(configuration.isPressed ? 0.1 : 0)))
    }
}
