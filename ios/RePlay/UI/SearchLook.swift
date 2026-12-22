import SwiftUI
import UIKit

// The pieces Search is drawn with: the title that folds away under the field, the ring that runs round the field while
// it's looking, the big cards, the picture chips and the shimmer. What they do lives in SearchView.

/// How far the page under Search's title has scrolled, on its own so only the top redraws while you scroll.
@MainActor @Observable
final class SearchScroll {
    var gone: CGFloat = 0
}

/// Search's top: the big title slides away as you scroll or start typing, and the field stays, floating over the page.
struct SearchTopBar<Tools: View>: View {
    static var titleHeight: CGFloat { 56 }

    let scroll: SearchScroll
    /// typing, or looking at results: no title
    let folded: Bool
    /// the chips are showing under the field
    let chips: Bool
    /// your past searches, from the Simple look's round button
    let history: () -> Void
    let tools: Tools

    init(scroll: SearchScroll, folded: Bool, chips: Bool, history: @escaping () -> Void, @ViewBuilder tools: () -> Tools) {
        self.scroll = scroll
        self.folded = folded
        self.chips = chips
        self.history = history
        self.tools = tools()
    }

    var body: some View {
        let full: CGFloat = Self.titleHeight
        let gone: CGFloat = folded ? full : min(max(scroll.gone, 0), full)
        let part: CGFloat = gone / full
        let simple = AppStyle.shared.isSimple(.search)
        VStack(spacing: 0) {
            Group {
                if simple { SimpleSearchHeader(history: history) } else { MochyPageHeader(title: "Search") }
            }
                .padding(.horizontal, simple ? 21 : 24)
                .frame(height: full)
                .scaleEffect(1 - part * 0.08, anchor: .leading)
                .blur(radius: part * 5)
                .opacity(Double(max(1 - part * 1.5, 0)))
                .allowsHitTesting(part < 0.4)
                .accessibilityHidden(part > 0.6)
            tools
        }
        .offset(y: -gone)
        .frame(maxWidth: .infinity, alignment: .top)
        .background(alignment: .top) {
            // the page's own colour behind the field once something scrolls under it, up past the clock
            Group {
                if simple {
                    SoftEdge(edge: .top)
                } else {
                    LinearGradient(stops: [.init(color: Theme.background.opacity(0.97), location: 0),
                                           .init(color: Theme.background.opacity(0.88), location: 0.72),
                                           .init(color: Theme.background.opacity(0), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
                .frame(height: chips ? 210 : 164)
                .padding(.top, -80)
                .opacity(Double(min(max(scroll.gone / 40, 0), 1)))
                .allowsHitTesting(false)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: folded)
    }
}

/// the edge of the search field: lit while you type, light running round it while it's looking
struct SearchRing: View {
    let focused: Bool
    let busy: Bool
    @AppStorage(SmoothMode.key) private var smooth = false

    var body: some View {
        ZStack {
            Capsule()
                .strokeBorder(Theme.gradient, lineWidth: 1.5)
                .opacity(busy && !smooth ? 0.15 : (focused || busy ? 0.9 : 0))
            if busy && !smooth {
                TimelineView(.animation) { context in
                    let lap = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2
                    Capsule()
                        .strokeBorder(AngularGradient(colors: [.clear, .clear, Theme.accent.opacity(0.7), Theme.ink, .clear],
                                                      center: .center, angle: .degrees(lap * 360)),
                                      lineWidth: 2)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: focused)
        .animation(.easeOut(duration: 0.2), value: busy)
        .allowsHitTesting(false)
    }
}

/// Songs, Videos, Artists…: the pill slides to the one you pick
struct SearchChips: View {
    @Binding var filter: SearchFilter
    @Namespace private var pill

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SearchFilter.allCases) { chip in
                        let on = filter == chip
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { filter = chip }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: chip.icon).font(.system(size: 12, weight: .bold))
                                Text(chip.rawValue).font(.inter(14, .semibold)).tracking(-0.3)
                            }
                            .foregroundStyle(on ? Theme.onInk : Theme.ink)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background {
                                ZStack {
                                    Capsule().fill(Theme.surface)
                                    if on {
                                        Capsule().fill(Theme.ink)
                                            .matchedGeometryEffect(id: "pill", in: pill)
                                    }
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(Pressable(scale: 0.94))
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(chip)
                    }
                }
                .padding(.horizontal, SearchSide.now)
            }
            .onChange(of: filter) { _, picked in
                withAnimation(.easeOut(duration: 0.25)) { reader.scrollTo(picked, anchor: .center) }
            }
        }
    }
}

/// a section's name, with "See all" when there's more behind it
struct SearchHeading: View {
    let title: String
    var note: String?
    var action = "See all"
    var more: (() -> Void)?

    private var simple: Bool { AppStyle.shared.isSimple(.search) }

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.inter(simple ? 20 : 22, simple ? .semibold : .bold))
                    .tracking(simple ? -0.2 : -0.9)
                    .foregroundStyle(Theme.ink)
                if let note {
                    Text(note).font(.inter(13, .medium)).foregroundStyle(Theme.muted)
                }
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let more {
                Button(action: more) {
                    Text(action)
                        .font(.inter(13, .semibold))
                        .foregroundStyle(Theme.muted)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, simple ? 21 : 24)
        .padding(.bottom, simple ? 11 : 14)
    }
}

/// one of What's hot's songs as a wide card in its cover's colour, the cover melting into it
struct SearchSpotlight: View {
    let pick: WhatsHot.Pick
    let play: () -> Void
    @State private var tint = Color(white: 0.3)

    private static let height: CGFloat = 184

    private var icon: String {
        switch pick.kind {
        case .fresh: return "sparkles"
        case .chart: return "chart.line.uptrend.xyaxis"
        case .top: return "flame.fill"
        }
    }

    var body: some View {
        Button(action: play) {
            ZStack(alignment: .leading) {
                Rectangle().fill(tint)
                Color.black.opacity(0.5)
                Artwork(url: pick.song.artworkLarge ?? pick.song.artworkSmall, corner: 0)
                    .frame(width: Self.height, height: Self.height)
                    .mask(LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: UnitPoint(x: 0.65, y: 0.5)))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                words
            }
            .frame(height: Self.height)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
        }
        .buttonStyle(Pressable(scale: 0.97))
        .contextMenu { SongMenuItems(song: pick.song) }
        .task(id: pick.id) {
            if let found = await CoverTint.of(pick.song.artworkSmall) {
                withAnimation(.easeOut(duration: 0.4)) { tint = found }
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(pick.why, systemImage: icon)
                .font(.inter(12, .bold))
                .lineLimit(1)
                .opacity(0.85)
            Spacer(minLength: 0)
            Text(pick.song.title)
                .font(.inter(23, .black))
                .tracking(-0.9)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.leading)
            Text(pick.song.artist)
                .font(.inter(13, .medium))
                .lineLimit(1)
                .opacity(0.8)
            Image(systemName: "play.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 36, height: 36)
                .background(.white, in: Circle())
                .padding(.top, 6)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 6)
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .leading)
        .padding(.trailing, 96)
    }
}

/// an artist with a ring in the colour of their cover
struct SearchArtist: View {
    let name: String
    let cover: URL?
    var size: CGFloat = 84
    @State private var tint: Color?

    var body: some View {
        VStack(spacing: 8) {
            Artwork(url: cover, corner: 0)
                .frame(width: size, height: size)
                .clipShape(Circle())
                .padding(4)
                .overlay {
                    Circle().strokeBorder(LinearGradient(colors: [tint ?? Theme.stroke, (tint ?? Theme.stroke).opacity(0.25)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2.5)
                }
            Text(name)
                .font(.inter(13, .semibold))
                .tracking(-0.3)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
        .frame(width: size + 8)
        .task(id: cover) {
            let found = await CoverTint.of(cover)
            withAnimation(.easeOut(duration: 0.4)) { tint = found }
        }
    }
}

/// a past search: its picture when it's somebody or something you play, a clock when it isn't
struct RecentChip: View {
    let text: String
    let cover: URL?
    let open: () -> Void
    let forget: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: 9) {
                    if let cover {
                        Artwork(url: cover, corner: 0).frame(width: 32, height: 32).clipShape(Circle())
                    } else {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 32, height: 32)
                            .background(Theme.surface, in: Circle())
                    }
                    Text(text)
                        .font(.inter(14, .semibold))
                        .tracking(-0.3)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: forget) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 32, height: 42)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Forget \(text)")
        }
        .padding(.leading, 5)
        .frame(height: 42)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.stroke))
    }
}

/// chips side by side, moving on to the next line when one is full
struct WrapLines: Layout {
    var spacing: CGFloat = 8

    private func places(_ subviews: Subviews, width: CGFloat) -> (spots: [CGRect], height: CGFloat) {
        var spots: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var line: CGFloat = 0
        for view in subviews {
            let ideal: CGSize = view.sizeThatFits(.unspecified)
            let size = CGSize(width: min(ideal.width, width), height: ideal.height)
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            spots.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            line = max(line, size.height)
        }
        return (spots, y + line)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width: CGFloat = proposal.width ?? 320
        return CGSize(width: width, height: places(subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let spots = places(subviews, width: bounds.width).spots
        for (index, view) in subviews.enumerated() {
            let spot = spots[index]
            view.place(at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY),
                       proposal: ProposedViewSize(spot.size))
        }
    }
}

/// what the big Top result card is about
struct SearchHero {
    var url: URL?
    var title: String
    var kind: String
    var detail: String
    var artist: ArtistRef?
    var song: Song?
}

/// The Top result: its cover's light behind it, play buttons, and an artist's biggest songs right there in the card.
struct TopResultCard: View {
    let hero: SearchHero
    /// an artist's biggest songs, once they're loaded
    let songs: [Song]
    let open: () -> Void
    let play: () -> Void
    /// shuffle for an artist, play next for a song
    let second: () -> Void
    let playSong: (Song) -> Void

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 30, style: .continuous) }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: open) { who }
                .buttonStyle(Pressable(scale: 0.98))
            buttons
                .padding(.top, 16)
            if !songs.isEmpty {
                biggest
                    .padding(.top, 14)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background {
            ZStack {
                Color.black
                Artwork(url: hero.url, corner: 0)
                    .scaleEffect(1.6)
                    .blur(radius: 40)
                    .opacity(0.85)
                LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.12)))
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: songs.count)
    }

    private var who: some View {
        HStack(spacing: 16) {
            Artwork(url: hero.url, corner: 0)
                .frame(width: 112, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: hero.artist == nil ? 20 : 56, style: .continuous))
                .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
            VStack(alignment: .leading, spacing: 7) {
                Text(hero.kind)
                    .font(.inter(11, .bold))
                    .textCase(.uppercase)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.2), in: Capsule())
                Text(hero.title)
                    .font(.inter(27, .black))
                    .tracking(-1.1)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                    .multilineTextAlignment(.leading)
                if !hero.detail.isEmpty {
                    Text(hero.detail).font(.inter(13, .medium)).opacity(0.8).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if hero.artist != nil {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).opacity(0.6)
            }
        }
        .contentShape(Rectangle())
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Button(action: play) {
                Label("Play", systemImage: "play.fill")
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(.white, in: Capsule())
            }
            Button(action: second) {
                Label(hero.artist == nil ? "Play next" : "Shuffle",
                      systemImage: hero.artist == nil ? "text.line.first.and.arrowtriangle.forward" : "shuffle")
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(.white.opacity(0.18), in: Capsule())
            }
        }
        .font(.inter(15, .bold))
        .lineLimit(1)
        .buttonStyle(Pressable(scale: 0.95))
    }

    private var biggest: some View {
        VStack(spacing: 0) {
            ForEach(Array(songs.prefix(3).enumerated()), id: \.element.id) { index, song in
                Button { playSong(song) } label: {
                    HStack(spacing: 12) {
                        Text("\(index + 1)")
                            .font(.inter(13, .bold))
                            .opacity(0.55)
                            .frame(width: 14)
                        Artwork(url: song.artworkSmall, corner: 8).frame(width: 38, height: 38)
                        Text(song.title).font(.inter(14, .semibold)).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(song.durationText).font(.inter(12, .medium)).opacity(0.6)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Pressable(scale: 0.98))
            }
        }
        .padding(.vertical, 4)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// grey shapes where the results will be, with light passing over them
struct SearchSkeleton: View {
    /// with the big card's shape on top
    var big = false
    @AppStorage(SmoothMode.key) private var smooth = false

    var body: some View {
        ZStack {
            Theme.ink.opacity(0.08)
            if !smooth {
                GeometryReader { geo in
                    TimelineView(.animation) { context in
                        let part = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
                        LinearGradient(colors: [.clear, Theme.ink.opacity(0.13), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.6)
                            .offset(x: geo.size.width * (CGFloat(part) * 1.8 - 0.7))
                    }
                }
            }
        }
        .mask(shapes)
        .frame(height: big ? 510 : 320)
        .padding(.horizontal, 20)
        .transition(.opacity)
        .accessibilityLabel("Searching")
    }

    private var shapes: some View {
        VStack(spacing: 14) {
            if big { RoundedRectangle(cornerRadius: 30, style: .continuous).frame(height: 190) }
            ForEach(0..<5, id: \.self) { index in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).frame(width: 50, height: 50)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().frame(width: index % 2 == 0 ? 190 : 150, height: 11)
                        Capsule().frame(width: index % 2 == 0 ? 110 : 130, height: 9)
                    }
                    Spacer()
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Re:Play's slow drifting glow behind the Search title; holds still in smooth mode
struct SearchAura: View {
    @AppStorage(SmoothMode.key) private var smooth = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: smooth)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle().fill(Theme.accent.opacity(0.3))
                    .frame(width: 220, height: 220)
                    .offset(x: CGFloat(cos(t / 3)) * 40 - 60, y: CGFloat(sin(t / 4)) * 20 - 40)
                Circle().fill(Color.purple.opacity(0.28))
                    .frame(width: 200, height: 200)
                    .offset(x: CGFloat(sin(t / 5)) * 60 + 90, y: CGFloat(cos(t / 3)) * 18 - 50)
            }
            .blur(radius: 60)
        }
        .frame(height: 160)
        .allowsHitTesting(false)
    }
}
