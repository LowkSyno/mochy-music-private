// PlayerMenuSheet.swift
// the player's menu as a sheet, like Android's: a glowing now playing card in the cover's colours, four quick tiles
// (shuffle, repeat, sleep timer, play on), then everything else as rows. Podcasts keep their own short menu.

import SwiftUI

/// the menu's actions that open another page; the player runs them once the menu has closed
enum PlayerMenuAction {
    case about, lyricsCard, wallpaper, karaoke, wrongVideo, fullVideo, artist, wakeUp, tapShare, canvas, cover, looks, streamInfo
}

struct PlayerMenuSheet: View {
    let song: Song
    /// closes the menu, then runs the action
    let run: (PlayerMenuAction) -> Void

    @State private var glow: (Color, Color)?
    @State private var askOutput = 0
    @AppStorage(MeltPrefs.lyricKey) private var meltLyric = false
    @AppStorage(MeltPrefs.volumeKey) private var meltVolume = false
    @AppStorage(MeltPrefs.friendsKey) private var meltFriends = true
    @AppStorage(MeltPrefs.restKey) private var meltRest = true
    @Environment(\.dismiss) private var dismiss
    private var player: Player { Player.shared }
    private var library: Library { Library.shared }

    private var accent: Color { glow?.0 ?? HeroGlow.fallback.0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                hero
                tiles
                if let why = player.pickedAfter {
                    group {
                        Button {
                            player.notThisVibe()
                            dismiss()
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Not this vibe")
                                    Text(why).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                                }
                            } icon: {
                                Image(systemName: "waveform.slash")
                            }
                        }
                    }
                }
                group {
                    AddToPlaylistMenu(songs: [song])
                    DownloadMenuItem(song: song)
                    row("Tap to share", "iphone.radiowaves.left.and.right", closes: .tapShare)
                    row("Play next", "text.line.first.and.arrowtriangle.forward") { player.playNext(song) }
                    row("Add to queue", "text.append") { player.addToQueue(song) }
                    row("Start radio", "dot.radiowaves.left.and.right") { player.play(song) }
                }
                group {
                    if !song.artist.isEmpty {
                        row("Go to artist", "music.mic", closes: .artist)
                    }
                    if !MyFiles.isFile(song.id) {
                        BlockSongButton(song: song)
                        if !song.artist.isEmpty { BlockArtistButton(name: ArtistParse.leadArtist(song.artist)) }
                    }
                    row("About this song", "info.circle", closes: .about)
                    row("Stream info", "waveform", closes: .streamInfo)
                    row("Karaoke", "music.quarternote.3", closes: .karaoke)
                    eightD
                }
                group {
                    if VideoMode.shared.isOn {
                        row("Full screen video", "rectangle.landscape.rotate", closes: .fullVideo)
                    }
                    row("Find a canvas", "sparkles.rectangle.stack", closes: .canvas)
                    row("Wrong video?", "film.stack", closes: .wrongVideo)
                    if VideoMode.shared.isOn {
                        HStack(spacing: 0) {
                            Label("Video quality", systemImage: "slider.horizontal.3")
                            Picker("Video quality", selection: Binding(get: { VideoMode.shared.shownQuality },
                                                                       set: { VideoMode.shared.setQuality($0) })) {
                                ForEach(VideoMode.shared.qualityChoices) { quality in
                                    Text(VideoMode.shared.label(for: quality)).tag(quality)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .tint(.white.opacity(0.7))
                        }
                    }
                }
                group {
                    row("Lyrics card", "quote.bubble", closes: .lyricsCard)
                    row("Save or use cover", "square.and.arrow.down", closes: .cover)
                    row("Make wallpaper", "photo.on.rectangle.angled", closes: .wallpaper)
                    if WakeAlarms.supported {
                        row("Wake me up with this", "alarm", closes: .wakeUp)
                    }
                }
                group {
                    row("Switch player", "rectangle.on.rectangle", closes: .looks)
                    if PlayerLooks.shared.now == .melt {
                        toggle("Lyric line", "text.quote", $meltLyric)
                        toggle("Volume bar", "speaker.wave.2", $meltVolume)
                        toggle("Friends on this song", "person.2", $meltFriends)
                        toggle("Hide buttons over a canvas", "rectangle.expand.vertical", $meltRest)
                    }
                    if !OutputNow.shared.onPhone {
                        Menu { OutputIconMenu() } label: {
                            Label("Icon for \(OutputNow.shared.title)", systemImage: OutputIcon.symbol(OutputNow.shared.look))
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .labelStyle(MenuRowLabel())
        .menuStyle(.button)
        .buttonStyle(Pressable(scale: 0.98))
        .foregroundStyle(.white)
        .tint(.white)
        .background(Color(red: 0x0B / 255, green: 0x0B / 255, blue: 0x0E / 255).ignoresSafeArea())
        .background {
            HiddenRoutePicker(ask: askOutput)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .newPlaylistPrompt(host: "playerMenu")
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .darkSheet()
        .animation(.easeInOut(duration: 0.6), value: glow?.0)
        .task(id: song.id) { glow = await HeroGlow.colors(of: song.artworkSmall) }
    }

    // MARK: the card

    private var hero: some View {
        HStack(spacing: 14) {
            Artwork(url: song.artworkSmall, corner: 16)
                .frame(width: 76, height: 76)
                .shadow(color: accent.opacity(0.55), radius: 18, y: 6)
            VStack(alignment: .leading, spacing: 3) {
                Text(player.isPlaying ? "NOW PLAYING" : "PAUSED")
                    .font(.inter(10, .black))
                    .tracking(1.6)
                    .foregroundStyle(accent)
                Text(song.title)
                    .font(.inter(19, .bold))
                    .tracking(-0.5)
                    .lineLimit(2)
                Text(song.artist)
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(spacing: 8) {
                circle(library.isLiked(song) ? "heart.fill" : "heart", lit: library.isLiked(song),
                       label: library.isLiked(song) ? "Unlike" : "Like") { library.toggleLike(song) }
                if let url = song.shareURL {
                    ShareLink(item: url, message: Text("\(song.title) · \(song.artist)")) {
                        circleFace("square.and.arrow.up", lit: false)
                    }
                    .accessibilityLabel("Share")
                }
            }
        }
        .padding(16)
        .background {
            ZStack {
                Color(red: 0x0E / 255, green: 0x0D / 255, blue: 0x12 / 255)
                Artwork(url: song.artworkSmall, corner: 0)
                    .blur(radius: 40)
                    .opacity(0.35)
                RadialGradient(colors: [accent.opacity(0.55), .clear], center: .topLeading, startRadius: 0, endRadius: 280)
                RadialGradient(colors: [(glow?.1 ?? HeroGlow.fallback.1).opacity(0.4), .clear],
                               center: .bottomTrailing, startRadius: 0, endRadius: 240)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04), .white.opacity(0.18)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        )
    }

    private func circle(_ icon: String, lit: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            circleFace(icon, lit: lit)
        }
        .accessibilityLabel(label)
    }

    private func circleFace(_ icon: String, lit: Bool) -> some View {
        Image(systemName: icon)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(lit ? Color.black : .white)
            .frame(width: 38, height: 38)
            .background(Circle().fill(lit ? accent : Color.white.opacity(0.12)))
    }

    // MARK: quick tiles

    private var sleeping: Bool { player.sleepAt != nil || player.sleepAtEnd }

    private var sleepText: String {
        if player.sleepAtEnd { return player.isPodcast ? "End of episode" : "End of song" }
        if let at = player.sleepAt { return "\(max(1, Int((at.timeIntervalSinceNow / 60).rounded(.up)))) min left" }
        return "Off"
    }

    private var repeatText: String {
        switch player.repeatMode {
        case .off: return "Off"
        case .all: return "All"
        case .one: return "This song"
        }
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            Button { player.toggleShuffle() } label: {
                QuickTile(icon: player.shuffled && player.smartShuffle ? "sparkles" : "shuffle", title: "Shuffle",
                          value: player.shuffled ? (player.smartShuffle ? "Smart" : "On") : "Off", lit: player.shuffled, accent: accent)
            }
            Button { player.cycleRepeat() } label: {
                QuickTile(icon: player.repeatMode == .one ? "repeat.1" : "repeat", title: "Repeat", value: repeatText,
                          lit: player.repeatMode != .off, accent: accent)
            }
            Menu {
                if sleeping {
                    Button("Turn off sleep timer") { player.sleep(after: nil) }
                }
                Button(player.isPodcast ? "When this episode ends" : "When this song ends") { player.sleepAtEndOfSong() }
                ForEach([10, 20, 30, 45, 60, 90], id: \.self) { minutes in
                    Button("\(minutes) minutes") { player.sleep(after: minutes) }
                }
            } label: {
                QuickTile(icon: sleeping ? "moon.zzz.fill" : "moon.zzz", title: "Sleep timer", value: sleepText, lit: sleeping, accent: accent)
            }
            Button { askOutput += 1 } label: {
                QuickTile(icon: "airplayaudio", title: "Play on", value: "AirPlay & Bluetooth", lit: false, accent: accent)
            }
        }
    }

    // MARK: rows

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) { content() }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    /// a row that does its thing right here
    private func row(_ text: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Label(text, systemImage: icon)
        }
    }

    /// a row that opens another page, after the menu closes
    private func row(_ text: String, _ icon: String, closes action: PlayerMenuAction) -> some View {
        Button { run(action) } label: {
            Label(text, systemImage: icon)
        }
    }

    private func toggle(_ text: String, _ icon: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { Label(text, systemImage: icon) }
            .tint(accent)
            .padding(.trailing, 10)
    }

    private var eightD: some View {
        Toggle(isOn: Binding(get: { EightD.shared.isOn }, set: { EightD.shared.setOn($0) })) {
            Label(EightD.shared.isOn && !EightD.shared.reachesSong ? "8D audio (not on this song)" : "8D audio",
                  systemImage: "arrow.triangle.2.circlepath")
        }
        .tint(accent)
        .padding(.trailing, 10)
    }
}

/// a quick tile: an icon in a circle, a name and how it's set; lit tiles take the cover's colour
private struct QuickTile: View {
    let icon: String
    let title: String
    let value: String
    let lit: Bool
    let accent: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(lit ? Color.black : .white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(lit ? accent : Color.white.opacity(0.1)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.inter(14, .bold)).foregroundStyle(.white).lineLimit(1)
                Text(value).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(lit ? accent.opacity(0.22) : Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(lit ? accent.opacity(0.5) : Color.white.opacity(0.06), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .animation(.easeInOut(duration: 0.25), value: lit)
    }
}

/// the rows' look: an icon in a soft circle, then the words, full width
private struct MenuRowLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(0.08)))
            configuration.title
                .font(.inter(15, .semibold))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
