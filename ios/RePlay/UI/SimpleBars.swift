import SwiftUI

// The bottom of the app in the Simple look: a small bar of three icons floating at the right, a page's back and more
// buttons at the left of it, and the mini player as one long pill underneath. All of it Liquid Glass on iOS 26. Nothing
// folds away.

/// The page that's open over a tab, for the bars to carry its back and more buttons.
@MainActor
@Observable
final class SimpleBarPages {
    static let shared = SimpleBarPages()

    struct Page: Identifiable {
        let id: UUID
        /// what the page writes in, for the icons to match
        let ink: Color
        let back: () -> Void
        let menu: AnyView
    }

    private var open: [Page] = []
    /// the last one to come on screen
    var top: Page? { open.last }

    private init() {}

    func show(_ page: Page) {
        if let i = open.firstIndex(where: { $0.id == page.id }) {
            open[i] = page
        } else {
            open.append(page)
        }
    }

    func hide(_ id: UUID) { open.removeAll { $0.id == id } }
}

private struct UnderSimpleBarsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// true for pages inside a tab, which the bars are drawn over; a sheet covers them, so its pages keep their own buttons
    var underBars: Bool {
        get { self[UnderSimpleBarsKey.self] }
        set { self[UnderSimpleBarsKey.self] = newValue }
    }
}

/// Hands a page's back and more buttons to the bars, or puts them in the navigation bar where the simple bars aren't.
private struct SimpleBarButtons<Key: Equatable, MenuItems: View>: ViewModifier {
    let ink: Color
    /// changes when the menu would say something else
    let key: Key
    let menu: () -> MenuItems

    @Environment(\.underBars) private var underBars
    @Environment(\.dismiss) private var dismiss
    @State private var id = UUID()
    @State private var showing = false

    func body(content: Content) -> some View {
        if underBars && AppStyle.shared.isSimple(.bars) {
            content
                .toolbar(.hidden, for: .navigationBar)
                .background(SwipeBackEnabler())
                .onAppear {
                    showing = true
                    hand()
                }
                .onDisappear {
                    showing = false
                    SimpleBarPages.shared.hide(id)
                }
                .onChange(of: key) { if showing { hand() } }
                .onChange(of: ink) { if showing { hand() } }
        } else {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu { menu() } label: { Image(systemName: "ellipsis.circle") }
                            .accessibilityLabel("More")
                    }
                }
        }
    }

    private func hand() {
        SimpleBarPages.shared.show(.init(id: id, ink: ink, back: { dismiss() }, menu: AnyView(menu())))
    }
}

extension View {
    func simpleBarButtons<Key: Equatable, MenuItems: View>(ink: Color, key: Key, @ViewBuilder menu: @escaping () -> MenuItems) -> some View {
        modifier(SimpleBarButtons(ink: ink, key: key, menu: menu))
    }
}

struct SimpleBars: View {
    @Binding var tab: AppTab

    static let tabs: [AppTab] = [.home, .library, .search]
    static let tabsHeight: CGFloat = 50
    static let miniHeight: CGFloat = 58
    static let gap: CGFloat = 10

    /// clearer than Re:Play's own bars, which have no soft edge behind them; darker over a light page
    static var shade: Double { AppLook.shared.windowScheme == .light ? 0.24 : 0.05 }

    /// the room a page leaves under its last row
    static func room(playing: Bool) -> CGFloat { playing ? tabsHeight + miniHeight + gap + 8 : tabsHeight + 8 }

    var body: some View {
        let playing = Player.shared.current != nil
        let page = SimpleBarPages.shared.top
        let ink = page?.ink ?? .white
        GeometryReader { geo in
            // one sheet of glass on iOS 26, so the mini player melts up into the icons as it comes and goes
            GlassGroup(spacing: 4) {
                VStack(spacing: Self.gap) {
                    HStack(spacing: 10) {
                        if let page {
                            buttons(page)
                                .transition(.scale(scale: 0.4).combined(with: .opacity))
                        }
                        Spacer(minLength: 0)
                        MochyTabBar(tab: $tab, tabs: Self.tabs, height: Self.tabsHeight, ink: ink, quiet: 0.5, shade: Self.shade)
                            .frame(width: 178)
                    }
                    if playing {
                        SimpleMiniPlayer(ink: ink)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: 560)
            }
            .padding(.horizontal, 20)
            // tucked a little into the home indicator's space
            .padding(.bottom, geo.safeAreaInsets.bottom > 0 ? -8 : 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .background(alignment: .bottom) {
                SoftEdge(edge: .bottom)
                    .environment(\.colorScheme, AppLook.shared.windowScheme)
                    .frame(height: Self.room(playing: playing) + geo.safeAreaInsets.bottom + 14)
                    .offset(y: geo.safeAreaInsets.bottom)
            }
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: playing)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: page?.id)
        }
    }

    @ViewBuilder
    private func buttons(_ page: SimpleBarPages.Page) -> some View {
        Button {
            Haptics.tap()
            page.back()
        } label: {
            glyph("chevron.left", page.ink)
        }
        .buttonStyle(Pressable(scale: 0.88))
        .mochyGlass(Circle(), shade: Self.shade)
        .accessibilityLabel("Back")
        Menu { page.menu } label: { glyph("ellipsis", page.ink) }
            .mochyGlass(Circle(), shade: Self.shade)
            .accessibilityLabel("More")
    }

    private func glyph(_ icon: String, _ ink: Color) -> some View {
        Image(systemName: icon)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(ink)
            .frame(width: Self.tabsHeight, height: Self.tabsHeight)
            .contentShape(Circle())
    }
}

struct SimpleMiniPlayer: View {
    var ink: Color = .white

    private var player: Player { Player.shared }
    /// how far it's been pulled down; far enough closes the song
    @State private var pull: CGFloat = 0

    var body: some View {
        if let song = player.current {
            row(song)
                .foregroundStyle(ink)
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .frame(height: SimpleBars.miniHeight)
                .mochyGlass(Capsule(), shade: SimpleBars.shade)
                .contentShape(Capsule())
                // keeps the music video going once the full player is swiped away
                .background {
                    if VideoMode.shared.isOn && !player.isPodcast { VideoWatcher() }
                }
                .offset(y: pull)
                .opacity(1 - Double(min(pull / 140, 0.6)))
                .onTapGesture { player.showFullPlayer = true }
                .gesture(swipe)
                .accessibilityAction(named: "Open the player") { player.showFullPlayer = true }
                .accessibilityAction(named: "Close the song") { player.close() }
        }
    }

    private func row(_ song: Song) -> some View {
        HStack(spacing: 10) {
            Artwork(url: song.artworkSmall, corner: 8)
                .frame(width: 42, height: 42)
                .overlay {
                    if VideoMode.shared.isOn && VideoMode.shared.look == .playing && !player.isPodcast {
                        VideoSurface()
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .allowsHitTesting(false)
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title).font(.inter(15, .semibold)).lineLimit(1)
                Text(song.artist).font(.inter(12, .medium)).opacity(0.6).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { player.toggle() } label: {
                ZStack {
                    if player.isLoading {
                        ProgressView().tint(ink)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20, weight: .bold))
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Button { player.next() } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 19, weight: .bold))
                    .frame(width: 42, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Next")
        }
        .buttonStyle(Pressable(scale: 0.85))
    }

    /// up opens the player, sideways skips and a long pull down closes the song, the same as Re:Play's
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
}
