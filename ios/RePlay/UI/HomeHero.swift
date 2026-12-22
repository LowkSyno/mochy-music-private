import SwiftUI
import UIKit

// The big picture at the top of Home, the way the Android app does it: full-bleed art under the status bar,
// dark scrims top and bottom, the logo and your picture over it, and a title with a light pill at the bottom left.
// The first page is your DJ on a tilted wall of your own covers; the rest come from what YouTube Music picked for you.

struct HomeHero: View {
    @Binding var tab: AppTab
    let shelves: [Shelf]
    /// goes up with every pull to refresh, so the big pictures change too
    var turn = 0

    @State private var page = 0
    @State private var touched = Date.distantPast

    private var dj: DJ { DJ.shared }
    private var library: Library { Library.shared }

    /// up to three picks from Home's rows, each with the row it came from
    private var picks: [(label: String, item: ShelfItem)] {
        var out: [(String, ShelfItem)] = []
        for shelf in shelves {
            guard !shelf.items.isEmpty else { continue }
            let item = shelf.items[turn % shelf.items.count]
            out.append((shelf.title, item))
            if out.count == 3 { break }
        }
        return out
    }

    /// your covers for the DJ's wall: what you've played, then what you like, then whatever Home has
    private var wallCovers: [URL] {
        var seen = Set<URL>()
        var urls: [URL] = []
        let songs = library.recent + library.liked
        for song in songs {
            if let url = song.artworkLarge, seen.insert(url).inserted { urls.append(url) }
            if urls.count == 12 { break }
        }
        if urls.count < 4 {
            for shelf in shelves {
                for item in shelf.items {
                    let url: URL?
                    switch item {
                    case .song(let song): url = song.artworkLarge
                    case .list(let list): url = list.artworkURL
                    }
                    if let url, seen.insert(url).inserted { urls.append(url) }
                }
                if urls.count >= 12 { break }
            }
        }
        return urls
    }

    var body: some View {
        let count = 1 + picks.count
        TabView(selection: $page) {
            djPage.tag(0)
            ForEach(Array(picks.enumerated()), id: \.offset) { index, pick in
                pickPage(label: pick.label, item: pick.item).tag(index + 1)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        // which page you're on, as little bars
        .overlay(alignment: .bottom) {
            HStack(spacing: 5) {
                ForEach(0..<count, id: \.self) { index in
                    Capsule()
                        .fill(Color.white.opacity(index == page ? 0.95 : 0.3))
                        .frame(width: index == page ? 22 : 6, height: 5)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: page)
            .padding(.bottom, 34)
            .accessibilityHidden(true)
        }
        // the cover stays dark with white writing on a light Home too, and fades out into the paper under it
        .darkPage()
        .containerRelativeFrame(.vertical) { height, _ in height * 0.6 }
        .onChange(of: page) { touched = Date() }
        // moves on by itself every few seconds, unless you just swiped
        .task(id: count) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_500_000_000)
                guard count > 1, Date().timeIntervalSince(touched) > 5 else { continue }
                withAnimation(.easeInOut(duration: 0.8)) { page = (page + 1) % count }
            }
        }
    }

    // MARK: - pages

    private var djPage: some View {
        ZStack(alignment: .bottomLeading) {
            Color(white: 0.09)
            TiltedCoverWall(covers: wallCovers)
            HeroScrims(paper: AppLook.shared.isLight)
            SummonChevrons()
                .frame(width: 96, height: 60)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.bottom, 92)
                .offset(x: 18)
            HeroText(
                label: dj.isOn ? "Your DJ is on" : nil,
                title: dj.isOn ? (dj.current?.name ?? "Your DJ") : "Summon\nyour DJ",
                titleSize: 36,
                pill: dj.starting ? "Warming up…" : (dj.isOn ? "Switch it up" : "Summon"),
                pillIcon: nil,
                arrow: !dj.starting
            ) {
                if dj.isOn {
                    dj.switchItUp()
                } else {
                    Task {
                        if let problem = await dj.start() {
                            Toaster.shared.show(problem, icon: "headphones")
                        }
                    }
                }
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func pickPage(label: String, item: ShelfItem) -> some View {
        switch item {
        case .song(let song):
            ZStack(alignment: .bottomLeading) {
                HeroArt(url: song.artworkLarge)
                HeroScrims(paper: AppLook.shared.isLight)
                HeroText(label: label, title: song.title, pill: "Play", pillIcon: "play.fill", arrow: false) {
                    Player.shared.play(song)
                }
            }
        case .list(let list):
            ZStack(alignment: .bottomLeading) {
                HeroArt(url: list.artworkURL)
                HeroScrims(paper: AppLook.shared.isLight)
                NavigationLink(value: list) {
                    HeroText(label: label, title: list.title, pill: "View", pillIcon: nil, arrow: true, action: nil)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// How far Home's hero has scrolled away: 0 at the top, 1 once it's gone. Its own little object, so only the top bar
/// redraws while you scroll, not the whole of Home.
@MainActor @Observable
final class HomeScroll {
    var progress: CGFloat = 0
    /// how far the page is pulled down past its top, in points
    var pull: CGFloat = 0
    var refreshing = false
    /// just finished, for the little tick
    var done = false
}

/// The pull to refresh, drawn over the hero (iOS's own spinner sits hidden behind the stretched cover): a ring round
/// Re:Play's mark that closes as you pull, spins while Home is made again, and ends on a tick.
struct HomeRefreshMark: View {
    let scroll: HomeScroll
    @State private var spin = false

    var body: some View {
        let part = min(max((scroll.pull - 14) / 96, 0), 1)
        let busy = scroll.refreshing
        let shown = busy || scroll.done || part > 0
        ZStack {
            Circle().stroke(Color.white.opacity(0.2), lineWidth: 3)
            Circle()
                .trim(from: 0, to: scroll.done ? 1 : busy ? 0.28 : part)
                .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(busy && spin ? 270 : -90))
                .animation(busy ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .easeOut(duration: 0.2), value: spin)
            if scroll.done {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .heavy))
                    .transition(.scale.combined(with: .opacity))
            } else {
                Image("navLogo")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .rotationEffect(.degrees(busy ? 0 : Double(part) * 180 - 180))
            }
        }
        .foregroundStyle(.white)
        .frame(width: 38, height: 38)
        .padding(6)
        .background(Color.black.opacity(0.45), in: Circle())
        .scaleEffect(busy || scroll.done ? 1 : 0.6 + 0.4 * part)
        .opacity(busy || scroll.done ? 1 : Double(part))
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: scroll.done)
        .animation(.easeOut(duration: 0.25), value: shown)
        .padding(.top, Screen.topInset + 8)
        .onChange(of: busy) { _, now in spin = now }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Home's top bar, pinned over the page like Android's: Re:Play's mark over the hero turns into a bold "Home" once
/// the hero is half scrolled away (and back when you return to the top), with your picture on the right opening the
/// profile popup. A shade of the page's colour fades in behind it as the hero leaves, so the rows scrolling up under
/// it stay out of the way. The opening's flying mark lands exactly on the mark here.
struct HomeTopBar: View {
    @Binding var tab: AppTab
    let scroll: HomeScroll
    @State private var titled = false
    @State private var profileOpen = false
    @State private var goTo: ProfileQuickDestination?

    var body: some View {
        let p: CGFloat = titled ? 1 : 0
        // the same as a Double, for see-through-ness (Swift won't mix the two kinds of number in one sum)
        let shown: Double = titled ? 1 : 0
        HStack {
            ZStack(alignment: .leading) {
                Image("navLogo")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .foregroundStyle(.white)
                    .scaleEffect(1 - p * 0.25, anchor: .leading)
                    .blur(radius: p * 6)
                    // hidden while the opening's mark flies in, which lands right here
                    .opacity(LaunchState.shared.markFlying ? 0 : 1 - shown)
                Text("Home")
                    .font(.inter(32, .bold))
                    .tracking(-1.9)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .fixedSize()
                    .blur(radius: (1 - p) * 6)
                    .opacity(shown)
                    .accessibilityHidden(!titled)
            }
            .frame(height: 36, alignment: .leading)
            Spacer()
            Button {
                Haptics.tap()
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) { profileOpen = true }
            } label: {
                ProfileBubble(size: 36)
            }
            .accessibilityLabel("Your profile")
            .buttonStyle(Pressable())
            .scaleEffect(1 - p * 0.1, anchor: .trailing)
        }
        .padding(.horizontal, Theme.inset - 2)
        .padding(.top, Screen.topInset + 8)
        .padding(.bottom, 16)
        .background {
            // the page's own colour, strong under the clock and gone by the bar's foot
            LinearGradient(stops: [.init(color: Theme.background.opacity(0.92), location: 0),
                                   .init(color: Theme.background.opacity(0.65), location: 0.35),
                                   .init(color: Theme.background.opacity(0.3), location: 0.7),
                                   .init(color: Theme.background.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.bottom, -28)
                .opacity(Double(scroll.progress))
                .allowsHitTesting(false)
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.9), value: titled)
        .onChange(of: scroll.progress > 0.5) { _, past in titled = past }
        // the clock and battery stay white while the dark cover is under them, and go dark over a light page
        .onChange(of: titled) { _, past in AppLook.shared.setHeroUnderBar(!past) }
        .onAppear {
            titled = scroll.progress > 0.5
            AppLook.shared.setHeroUnderBar(!titled)
        }
        .onDisappear { AppLook.shared.setHeroUnderBar(false) }
        // the profile popup draws its own grow-out-of-the-picture, so the cover's slide up is switched off
        .fullScreenCover(isPresented: $profileOpen) {
            ProfileQuickPopup { to, replayPage in
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) { profileOpen = false }
                if replayPage { tab = .settings }
                goTo = to
            }
            .presentationBackground(.clear)
            .darkSheet()
        }
        .navigationDestination(item: $goTo) { destination in
            Group {
                switch destination {
                case .editProfile: SettingsGroupPage(group: .profile)
                case .customisation: SettingsGroupPage(group: .customisation)
                case .settings: SettingsView(onBack: { goTo = nil })
                case .stats: StatsView()
                }
            }
            .darkPage()
        }
    }
}

/// a page's picture, filling the hero edge to edge. A wide one (a video's still) would have to be blown up to three
/// times its size for that, so it's shown whole, melting into a blur of itself.
private struct HeroArt: View {
    let url: URL?
    @State private var picture: UIImage?

    private var wide: Bool {
        guard let size = picture?.size, size.height > 0 else { return false }
        return size.width / size.height > 1.2
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Artwork(url: url, corner: 0)
                    .frame(width: w, height: h)
                    .scaleEffect(wide ? 1.3 : 1)
                    .blur(radius: wide ? 36 : 0)
                if wide, let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFill()
                        // 16:9 also cuts off the black bars YouTube puts on its older stills
                        .frame(width: w, height: w * 9 / 16)
                        .clipped()
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16),
                                                     .init(color: .black, location: 0.84), .init(color: .clear, location: 1)],
                                             startPoint: .top, endPoint: .bottom))
                        .position(x: w / 2, y: h * 0.44)
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .task(id: url) {
            guard let url else { return }
            let loaded = await ArtCache.shared.image(for: url)
            if !Task.isCancelled { picture = loaded }
        }
    }
}

/// the label, the big title and the light pill, at the bottom left like the Android hero
private struct HeroText: View {
    let label: String?
    let title: String
    var titleSize: CGFloat = 24
    let pill: String
    let pillIcon: String?
    let arrow: Bool
    let action: (() -> Void)?

    init(label: String?, title: String, titleSize: CGFloat = 24, pill: String, pillIcon: String?, arrow: Bool, action: (() -> Void)?) {
        self.label = label
        self.title = title
        self.titleSize = titleSize
        self.pill = pill
        self.pillIcon = pillIcon
        self.arrow = arrow
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label {
                Text(label)
                    .font(.inter(16, .bold))
                    .tracking(-0.96)
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
                    .padding(.bottom, 2)
            }
            Text(title)
                .font(.inter(titleSize, .bold))
                .tracking(-titleSize * 0.06)
                .lineSpacing(titleSize > 30 ? -4 : 2)
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            pillView
                .padding(.top, 11)
        }
        .padding(.leading, Theme.inset)
        .padding(.trailing, 90)
        .padding(.bottom, 64)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var pillView: some View {
        let content = HStack(spacing: 6) {
            if let pillIcon {
                Image(systemName: pillIcon).font(.system(size: 13, weight: .bold))
                    .padding(.trailing, 3)
            }
            Text(pill).font(.inter(16, .bold)).tracking(-0.96)
            if arrow {
                Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
            }
        }
        .foregroundStyle(Theme.pillInk)
        .padding(.leading, pillIcon == nil ? 17 : 19)
        .padding(.trailing, 17)
        .frame(height: 33)
        .background(Capsule().fill(Theme.pillFill))

        if let action {
            Button(action: action) { content }
                .buttonStyle(Pressable(scale: 0.92))
        } else {
            content
        }
    }
}

/// Android's hero dim: dark at the top for the logo, clear in the middle, black into the rows below. Over a light
/// Home (`paper`) it stays dark behind the words, then fades out into the silver paper instead of stopping at a black edge.
struct HeroScrims: View {
    var paper = false

    private static func black(_ g: Double) -> Color { Color.black.opacity(1 - (1 - 0.36) * (1 - g)) }

    private var stops: [Gradient.Stop] {
        let topEnd = 0.463
        let bottomStart = 0.533
        let bottomEnd = 0.989
        let middle: Double = bottomStart + 0.457 * (bottomEnd - bottomStart)
        var stops: [Gradient.Stop] = [
            Gradient.Stop(color: Self.black(0.86), location: 0),
            Gradient.Stop(color: Self.black(0.59), location: 0.475 * topEnd),
            Gradient.Stop(color: Self.black(0), location: topEnd),
            Gradient.Stop(color: Self.black(0), location: bottomStart),
            Gradient.Stop(color: Self.black(0.59), location: middle),
        ]
        if paper {
            stops.append(Gradient.Stop(color: Self.black(0.9), location: 0.88))
            stops.append(Gradient.Stop(color: Color(uiColor: LightUi.paper), location: 1))
        } else {
            stops.append(Gradient.Stop(color: Self.black(1), location: bottomEnd))
            stops.append(Gradient.Stop(color: Self.black(1), location: 1))
        }
        return stops
    }

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
    }
}

/// A wall of covers leaning up to the right and spilling over every edge, like the Android speed dial hero.
struct TiltedCoverWall: View {
    let covers: [URL]
    @AppStorage(SmoothMode.key) private var smooth = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drifted = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let tile = w * 0.44, gap = w * 0.05
            let side = tile * 4 + gap * 3
            VStack(spacing: gap) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<4, id: \.self) { column in
                            tileView(row: row, column: column, size: tile)
                        }
                    }
                }
            }
            .frame(width: side, height: side)
            // slides slowly along its own lean and back, like a shelf going past
            .offset(x: drifted ? -tile * 0.32 : tile * 0.32)
            .rotationEffect(.degrees(-17))
            .position(x: w * 0.56, y: h * 0.36)
        }
        .onAppear {
            guard !smooth, !reduceMotion, !drifted else { return }
            withAnimation(.easeInOut(duration: 24).repeatForever(autoreverses: true)) { drifted = true }
        }
        .clipped()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func tileView(row: Int, column: Int, size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
        if covers.isEmpty {
            shape.fill(Color(white: 0.85).opacity(0.22)).frame(width: size, height: size)
        } else {
            // a short list repeats, a step further along each row so the same cover never stacks
            Artwork(url: covers[(row * 4 + column + row) % covers.count], corner: size * 0.14)
                .frame(width: size, height: size)
        }
    }
}

/// the two soft arrows on the right of the DJ page, pointing on
private struct SummonChevrons: View {
    var body: some View {
        Canvas { context, size in
            let stroke: CGFloat = 11
            let arm = size.height / 2 - stroke
            let reach = arm * 0.8
            var path = Path()
            for tip in [size.width * 0.3, size.width * 0.72] {
                path.move(to: CGPoint(x: tip - reach, y: size.height / 2 - arm))
                path.addLine(to: CGPoint(x: tip, y: size.height / 2))
                path.addLine(to: CGPoint(x: tip - reach, y: size.height / 2 + arm))
            }
            context.stroke(
                path,
                with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.42), .white.opacity(0.08)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                ),
                style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round)
            )
        }
        .allowsHitTesting(false)
    }
}

enum Screen {
    /// the status bar's height; Home draws under it, so it pads by hand
    @MainActor static var topInset: CGFloat {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return scene?.keyWindow?.safeAreaInsets.top ?? 47
    }
}
