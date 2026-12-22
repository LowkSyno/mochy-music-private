import SwiftUI
import UIKit

// What the Simple look's pages sit on: one calm colour, the playing cover's own, paler at the top left and at its
// strongest on the right. Android's SimplePage.kt.

extension UIColor {
    /// the same hue, with its strength and brightness worked out again
    func calm(_ change: (_ saturation: CGFloat, _ brightness: CGFloat) -> (CGFloat, CGFloat)) -> UIColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let new = change(saturation, brightness)
        return UIColor(hue: hue, saturation: min(max(new.0, 0), 1), brightness: min(max(new.1, 0), 1), alpha: 1)
    }
}

struct CalmPaper: View {
    @Environment(\.colorScheme) private var scheme
    /// the playing cover's colour, nil while nothing plays
    @State private var cover: UIColor?

    private static let plum = UIColor(red: 0x4A / 255, green: 0x2A / 255, blue: 0x86 / 255, alpha: 1)

    var body: some View {
        let preset = AppTheme.shared.preset
        ZStack {
            // a light page keeps its silver paper, and OLED its black
            if scheme == .light || preset == .oled {
                Theme.background
            } else {
                paint(preset == .mochy || preset == .song ? cover ?? Self.plum : AppTheme.shared.palette.glow)
            }
        }
        .animation(.easeInOut(duration: 0.8), value: cover)
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task(id: Player.shared.current?.artworkSmall) {
            guard let song = Player.shared.current else {
                cover = nil
                return
            }
            guard let found = await CoverTint.of(song.artworkSmall), !Task.isCancelled else { return }
            cover = UIColor(found)
        }
    }

    private func paint(_ color: UIColor) -> some View {
        let base = Color(uiColor: color.calm { s, _ in (min(s, 0.62), 0.22) })
        let strong = Color(uiColor: color.calm { s, _ in (min(s * 1.25, 0.78), 0.28) })
        let pale = Color(uiColor: color.calm { s, _ in (min(s * 0.6, 0.4), 0.27) })
        return ZStack {
            base
            EllipticalGradient(colors: [strong, strong.opacity(0)], center: UnitPoint(x: 1, y: 0.4),
                               startRadiusFraction: 0, endRadiusFraction: 0.9)
            EllipticalGradient(colors: [pale, pale.opacity(0)], center: .topLeading, startRadiusFraction: 0, endRadiusFraction: 0.8)
            EllipticalGradient(colors: [pale.opacity(0.7), pale.opacity(0)], center: .bottomLeading,
                               startRadiusFraction: 0, endRadiusFraction: 0.6)
        }
    }
}

extension View {
    /// the calm colour where this part of the app is Simple, the app's own page colour where it isn't
    func paper(_ area: AppStyle.Area) -> some View {
        background {
            if AppStyle.shared.isSimple(area) {
                CalmPaper()
            } else {
                Theme.background.ignoresSafeArea()
            }
        }
    }
}

/// What scrolls by goes soft before it reaches the edge, with no line where that starts.
struct SoftEdge: View {
    let edge: VerticalEdge

    var body: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.75), location: 0.35),
                                       .init(color: .black, location: 0.7)],
                               startPoint: edge == .bottom ? .top : .bottom, endPoint: edge == .bottom ? .bottom : .top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Your picture at the top of a page. It opens the same popup Home's does.
struct ProfileDoor: View {
    var size: CGFloat = 36
    @State private var open = false
    @State private var goTo: ProfileQuickDestination?

    var body: some View {
        Button {
            Haptics.tap()
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { open = true }
        } label: {
            ProfileBubble(size: size)
                .overlay(alignment: .topTrailing) {
                    // somebody wants to be friends: the simple bars have no Friends tab to say so on
                    if AppStyle.shared.isSimple(.bars), !Social.shared.pendingIncoming.isEmpty {
                        Circle().fill(Color.red).frame(width: 10, height: 10)
                    }
                }
        }
        .buttonStyle(Pressable())
        .accessibilityLabel("Your profile")
        .fullScreenCover(isPresented: $open) {
            ProfileQuickPopup { to, tab in
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) { open = false }
                if let tab { TabDoor.shared.wanted = tab }
                goTo = to
            }
            .presentationBackground(.clear)
            .darkSheet()
        }
        .navigationDestination(item: $goTo) { ProfileQuickPage(destination: $0) { goTo = nil } }
    }
}

/// the page a row of the profile popup opens
struct ProfileQuickPage: View {
    let destination: ProfileQuickDestination
    let back: () -> Void

    var body: some View {
        Group {
            switch destination {
            case .editProfile: SettingsGroupPage(group: .profile)
            case .customisation: SettingsGroupPage(group: .customisation)
            case .settings: SettingsView(onBack: back)
            case .stats: StatsView()
            }
        }
        .darkPage()
    }
}

/// a tab asked for from somewhere that can't reach the bar itself
@MainActor
@Observable
final class TabDoor {
    static let shared = TabDoor()
    var wanted: AppTab?
    private init() {}
}
