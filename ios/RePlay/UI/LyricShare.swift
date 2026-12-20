import SwiftUI
import UIKit

/// what the lyrics card sheet opens with: the song, and the line you held (nil: the one playing now)
struct LyricShareRequest: Identifiable {
    let id = UUID()
    let song: Song
    let line: Int?
}

/// Pick a few lines of a song and send them as a picture in the cover's colours: to a chat, your story, anywhere.
struct LyricShareSheet: View {
    let song: Song
    let firstLine: Int?

    @Environment(\.dismiss) private var dismiss
    @State private var lines: [LyricLine] = []
    @State private var loading = true
    @State private var picked: Set<Int> = []
    @State private var look: LyricCard.Look = .cover
    @State private var story = false
    @State private var cover: UIImage?
    @State private var palette = Covers.Palette.plain
    @State private var image: UIImage?

    private let maxLines = 6

    private var usable: [LyricLine] {
        lines.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private var chosen: [String] {
        usable.filter { picked.contains($0.id) }.map(\.text)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    preview
                    if !usable.isEmpty {
                        Picker("Look", selection: $look) {
                            ForEach(LyricCard.Look.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Picker("Size", selection: $story) {
                            Text("Card").tag(false)
                            Text("Story").tag(true)
                        }
                        .pickerStyle(.segmented)
                        Text("Tap lines to put them on the card (up to \(maxLines))")
                            .font(.inter(.footnote))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        LazyVStack(spacing: 4) {
                            ForEach(usable) { line in
                                lineRow(line)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Lyrics card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { shareButton }
        }
        .task { await load() }
        .onChange(of: picked) { render() }
        .onChange(of: look) { render() }
        .onChange(of: story) { render() }
    }

    @ViewBuilder private var preview: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: story ? 440 : 380)
                .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
                .frame(maxWidth: .infinity)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: story)
        } else if loading {
            ProgressView().frame(height: 220)
        } else if usable.isEmpty {
            VStack(spacing: 8) {
                ReGlyph(systemName: "text.quote", colors: [Color(red: 1, green: 0.42, blue: 0.55), Color(red: 0.55, green: 0.42, blue: 1)])
                Text("No lyrics for this one").foregroundStyle(Theme.muted)
            }
            .frame(height: 220)
        } else {
            Text("Pick a line below")
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 160)
                .card()
        }
    }

    @ViewBuilder private var shareButton: some View {
        if let image {
            let picture = Image(uiImage: image)
            ShareLink(item: picture, preview: SharePreview("\(song.title) · lyrics", image: picture)) {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.inter(.headline))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Capsule().fill(Theme.gradient))
            }
            .buttonStyle(Pressable())
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    private func lineRow(_ line: LyricLine) -> some View {
        let on = picked.contains(line.id)
        return Button { toggle(line.id) } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? Theme.accent : Theme.muted)
                Text(line.text)
                    .font(.body.weight(on ? .semibold : .regular))
                    .foregroundStyle(on ? Color.white : Color.white.opacity(0.75))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(on ? Theme.accent.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggle(_ id: Int) {
        if picked.contains(id) {
            picked.remove(id)
        } else if picked.count < maxLines {
            picked.insert(id)
        } else {
            Haptics.tap()
        }
    }

    @MainActor private func load() async {
        let player = Player.shared
        if player.current?.id == song.id, let art = player.cover {
            cover = art
            palette = Covers.palette(of: art)
        }
        lines = await Lyrics.shared.lines(for: song)
        loading = false
        // start with the line you held, or the one being sung right now
        let start: LyricLine?
        if let firstLine {
            start = usable.first { $0.id >= firstLine }
        } else if usable.first?.time != nil, player.current?.id == song.id {
            start = usable.last { ($0.time ?? 0) <= player.position + 0.35 } ?? usable.first
        } else {
            start = usable.first
        }
        if let start { picked = [start.id] }
        render()
    }

    @MainActor private func render() {
        guard !chosen.isEmpty else {
            image = nil
            return
        }
        let card = LyricCard(song: song, lines: chosen, cover: cover, palette: palette, look: look, width: story ? 300 : 340)
        let content: AnyView = story ? AnyView(LyricStory(card: card, cover: cover, palette: palette)) : AnyView(card)
        let renderer = ImageRenderer(content: content.environment(\.colorScheme, .dark))
        // 3× makes a story exactly 1080 × 1920
        renderer.scale = 3
        image = renderer.uiImage
    }
}

/// the card itself: the cover, the song, your lines and a small Re:Play mark
struct LyricCard: View {
    enum Look: String, CaseIterable, Identifiable {
        case cover = "Cover", dark = "Dark", light = "Light"
        var id: String { rawValue }
    }

    let song: Song
    let lines: [String]
    let cover: UIImage?
    let palette: Covers.Palette
    let look: Look
    var width: CGFloat = 340

    private var ink: Color { look == .light ? Color(red: 0.09, green: 0.06, blue: 0.11) : .white }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                thumb
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.inter(16, .bold)).lineLimit(1)
                    Text(song.artist).font(.inter(14, .medium)).opacity(0.7).lineLimit(1)
                }
            }
            Text(lines.joined(separator: "\n"))
                .font(.inter(lines.count > 4 ? 22 : 26, .heavy))
                .lineSpacing(5)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 5) {
                Image(systemName: "waveform").font(.inter(12, .bold))
                Text("Re:Play").font(.inter(13, .heavy))
            }
            .opacity(0.6)
        }
        .foregroundStyle(ink)
        .padding(26)
        .frame(width: width, alignment: .leading)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    @ViewBuilder private var thumb: some View {
        if let cover {
            Image(uiImage: cover).resizable().scaledToFill()
        } else {
            ZStack {
                Color.white.opacity(0.15)
                Image(systemName: "music.note").foregroundStyle(ink)
            }
        }
    }

    @ViewBuilder private var background: some View {
        switch look {
        case .cover:
            LinearGradient(colors: [Color(hexString: palette.tint), Color(hexString: palette.deep)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dark:
            ZStack {
                Color(red: 0.06, green: 0.05, blue: 0.08)
                RadialGradient(colors: [Color(hexString: palette.glow).opacity(0.35), .clear],
                               center: .topTrailing, startRadius: 0, endRadius: 340)
            }
        case .light:
            ZStack {
                Color(hexString: palette.glow)
                Color.white.opacity(0.35)
            }
        }
    }
}

/// the card on a blurred cover, sized for a story (9:16)
struct LyricStory: View {
    let card: LyricCard
    let cover: UIImage?
    let palette: Covers.Palette

    var body: some View {
        ZStack {
            Color(hexString: palette.deep)
            if let cover {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 360, height: 640)
                    .blur(radius: 36)
                    .opacity(0.85)
            }
            Color.black.opacity(0.22)
            card.shadow(color: .black.opacity(0.35), radius: 24, y: 12)
        }
        .frame(width: 360, height: 640)
        .clipped()
    }
}
