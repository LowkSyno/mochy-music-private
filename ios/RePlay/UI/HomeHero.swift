import SwiftUI
import UIKit

// The big picture at the top of Home, the way the Android app does it: full-bleed art under the status bar,
// dark scrims top and bottom, the logo and your picture over it, and a title with a light pill at the bottom left.
// The first page is your DJ on a tilted wall of your own covers; the rest come from what YouTube Music picked for you.

struct HomeHero: View {
    @Binding var tab: AppTab
    let shelves: [Shelf]

    @State private var page = 0
    @State private var touched = Date.distantPast
    @State private var profileOpen = false
    @State private var goTo: ProfileQuickDestination?

    private var dj: DJ { DJ.shared }
    private var library: Library { Library.shared }

    /// up to three picks from Home's rows, each with the row it came from
    private var picks: [(label: String, item: ShelfItem)] {
        var out: [(String, ShelfItem)] = []
        for shelf in shelves {
            guard let item = shelf.items.first else { continue }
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
        .containerRelativeFrame(.vertical) { height, _ in height * 0.6 }
        .overlay(alignment: .top) { topBar }
        .onChange(of: page) { touched = Date() }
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
        }
        .navigationDestination(item: $goTo) { destination in
            switch destination {
            case .editProfile: SettingsGroupPage(group: .profile)
            case .customisation: SettingsGroupPage(group: .customisation)
            case .settings: SettingsView()
            case .stats: StatsView()
            }
        }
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
            HeroScrims()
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
                HeroScrims()
                HeroText(label: label, title: song.title, pill: "Play", pillIcon: "play.fill", arrow: false) {
                    Player.shared.play(song)
                }
            }
        case .list(let list):
            ZStack(alignment: .bottomLeading) {
                HeroArt(url: list.artworkURL)
                HeroScrims()
                NavigationLink(value: list) {
                    HeroText(label: label, title: list.title, pill: "View", pillIcon: nil, arrow: true, action: nil)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - logo and you

    private var topBar: some View {
        HStack {
            Image("navLogo")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
                .foregroundStyle(.white)
                // hidden while the opening's mark flies in, which lands right here
                .opacity(LaunchState.shared.markFlying ? 0 : 1)
            Spacer()
            Button {
                Haptics.tap()
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) { profileOpen = true }
            } label: {
                profilePicture
            }
            .accessibilityLabel("Your profile")
            .buttonStyle(Pressable())
        }
        .padding(.horizontal, Theme.inset - 2)
        .padding(.top, Screen.topInset + 8)
    }

    private var profilePicture: some View { ProfileBubble(size: 36) }
}

/// a page's picture, filling the hero edge to edge
private struct HeroArt: View {
    let url: URL?

    var body: some View {
        GeometryReader { geo in
            Artwork(url: url, corner: 0)
                .frame(width: geo.size.width, height: geo.size.height)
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

/// Android's hero dim: dark at the top for the logo, clear in the middle, black into the rows below
struct HeroScrims: View {
    private static func black(_ g: Double) -> Color { Color.black.opacity(1 - (1 - 0.36) * (1 - g)) }

    var body: some View {
        let topEnd = 0.463, bottomStart = 0.533, bottomEnd = 0.989
        LinearGradient(
            stops: [
                .init(color: Self.black(0.86), location: 0),
                .init(color: Self.black(0.59), location: 0.475 * topEnd),
                .init(color: Self.black(0), location: topEnd),
                .init(color: Self.black(0), location: bottomStart),
                .init(color: Self.black(0.59), location: bottomStart + 0.457 * (bottomEnd - bottomStart)),
                .init(color: Self.black(1), location: bottomEnd),
                .init(color: Self.black(1), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
    }
}

/// A wall of covers leaning up to the right and spilling over every edge, like the Android speed dial hero.
struct TiltedCoverWall: View {
    let covers: [URL]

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
            .rotationEffect(.degrees(-17))
            .position(x: w * 0.56, y: h * 0.36)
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
