import SwiftUI
import UIKit

// Sliding a song row sideways, like the Android app: the row slides over and the action for that side grows out of
// the edge, a dot, then a circle, then a pill that keeps pace with your finger. Past the line it fills with the
// action's colour and you feel a tick; let go there and it happens. Each side's action is picked in Settings →
// Gestures. Swipes need iOS 18 (older iPhones keep the ••• menu, which has every action too).

/// what sliding a song row can do
enum SongSwipeAction: String, CaseIterable, Identifiable {
    case library, queue, playNext, download, off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library: "Add or remove from library"
        case .queue: "Add to queue"
        case .playNext: "Play next"
        case .download: "Download"
        case .off: "Nothing"
        }
    }

    var icon: String {
        switch self {
        case .library: "plus.square.on.square"
        case .queue: "text.append"
        case .playNext: "text.line.first.and.arrowtriangle.forward"
        case .download: "arrow.down.circle"
        case .off: "nosign"
        }
    }

    /// the same colours as Android's: saving purple, queueing green, play next orange, downloads blue
    var color: Color {
        switch self {
        case .library: Color(red: 0x9B / 255, green: 0x72 / 255, blue: 0xF2 / 255)
        case .queue: Color(red: 0x34 / 255, green: 0xC7 / 255, blue: 0x59 / 255)
        case .playNext: Color(red: 0xFF / 255, green: 0x9F / 255, blue: 0x0A / 255)
        case .download: Color(red: 0x0A / 255, green: 0x84 / 255, blue: 0xFF / 255)
        case .off: Theme.ink.opacity(0.12)
        }
    }

    /// the word in the pill once it's wide enough
    @MainActor func label(for song: Song) -> String {
        switch self {
        case .library: Library.shared.isLiked(song) ? "Remove" : "Save"
        case .queue: "Queue"
        case .playNext: "Next"
        case .download: "Download"
        case .off: ""
        }
    }

    @MainActor func perform(on song: Song) {
        switch self {
        case .library:
            let wasLiked = Library.shared.isLiked(song)
            Library.shared.toggleLike(song)
            // liking says so itself; taking one out didn't
            if wasLiked { Toaster.shared.show("Removed from Liked songs", detail: song.title, icon: "heart.slash") }
        case .queue: Player.shared.addToQueue(song)
        case .playNext: Player.shared.playNext(song)
        case .download: Downloads.shared.download([song])
        case .off: break
        }
    }
}

enum SongSwipe {
    /// sliding right, Android's default: add or remove from your library
    static let rightKey = "rp.swipeRight"
    /// sliding left, Android's default: add to the queue
    static let leftKey = "rp.swipeLeft"
    /// the second button a short slide to the right leaves open
    static let secondKey = "rp.swipeSecond"
    static let defaultRight = SongSwipeAction.library
    static let defaultSecond = SongSwipeAction.playNext
    static let defaultLeft = SongSwipeAction.queue
}

extension View {
    /// lets a song row be slid sideways for the actions picked in Settings → Gestures
    func songSwipe(_ song: Song, enabled: Bool = true) -> some View {
        modifier(SongSwipeModifier(song: song, enabled: enabled))
    }
}

/// which row is left open with its two buttons: opening another, or starting a song, closes it
@MainActor
@Observable
private final class OpenRow {
    static let shared = OpenRow()
    var id: UUID?
}

private struct SongSwipeModifier: ViewModifier {
    let song: Song
    let enabled: Bool

    @AppStorage(SongSwipe.rightKey) private var rightRaw = SongSwipe.defaultRight.rawValue
    @AppStorage(SongSwipe.leftKey) private var leftRaw = SongSwipe.defaultLeft.rawValue
    @AppStorage(SongSwipe.secondKey) private var secondRaw = SongSwipe.defaultSecond.rawValue
    @State private var row = UUID()
    /// how far the row was open already when the finger came down
    @State private var base: CGFloat = 0
    @State private var offset: CGFloat = 0
    /// 1 = the right swipe's action is armed, -1 = the left's, 0 = neither
    @State private var armed = 0
    @State private var width: CGFloat = 360

    private var right: SongSwipeAction { SongSwipeAction(rawValue: rightRaw) ?? SongSwipe.defaultRight }
    private var left: SongSwipeAction { SongSwipeAction(rawValue: leftRaw) ?? SongSwipe.defaultLeft }
    private var second: SongSwipeAction { SongSwipeAction(rawValue: secondRaw) ?? SongSwipe.defaultSecond }
    private var hasSecond: Bool { right != .off && second != .off && second != right }
    private var isOpen: Bool { base > 0 }
    /// room for two round buttons
    private static let openWidth: CGFloat = 104
    /// how far to slide before letting go does it: about a third of the row, like Android
    private var line: CGFloat { min(max(width * 0.3, 100), 150) }

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            if enabled && (right != .off || left != .off) {
                content
                    // an open row closes on a tap instead of playing
                    .overlay {
                        if isOpen { Color.clear.contentShape(Rectangle()).onTapGesture { close() } }
                    }
                    .offset(x: offset)
                    .background { pills }
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 200) }
                    .gesture(SwipePanRecognizer(onMove: { move($0 + base) }, onEnd: end))
                    .onChange(of: OpenRow.shared.id) { _, now in if isOpen, now != row { close() } }
                    .task(id: isOpen) {
                        // left alone it closes by itself
                        guard isOpen else { return }
                        try? await Task.sleep(for: .seconds(5))
                        if !Task.isCancelled { close() }
                    }
            } else {
                content
            }
        } else {
            content
        }
    }

    // MARK: - what shows in the gap

    private var pills: some View {
        ZStack {
            if offset > 0, isOpen, armed == 0 {
                buttons
            } else if offset > 0, right != .off {
                pill(right, travel: offset, leading: true)
            }
            if offset < 0, left != .off { pill(left, travel: -offset, leading: false) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(isOpen)
    }

    /// what a short slide to the right leaves open: the full slide's action and one more
    private var buttons: some View {
        HStack(spacing: 8) {
            round(right)
            round(second)
        }
        .padding(.leading, 2)
        .opacity(Double(min(max(offset / Self.openWidth, 0), 1)))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func round(_ action: SongSwipeAction) -> some View {
        Button {
            Haptics.thud()
            action.perform(on: song)
            close()
        } label: {
            Image(systemName: action.icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(action.color))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.title)
    }

    private func close() {
        base = 0
        armed = 0
        if OpenRow.shared.id == row { OpenRow.shared.id = nil }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { offset = 0 }
    }

    private func pill(_ action: SongSwipeAction, travel: CGFloat, leading: Bool) -> some View {
        let room = max(travel - 10, 0)
        let isArmed = armed == (leading ? 1 : -1)
        return HStack(spacing: 6) {
            Image(systemName: action.icon)
                .font(.system(size: 16, weight: .semibold))
            if room > 104 {
                Text(action.label(for: song))
                    .font(.inter(13, .semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        // white on the coloured pill; the page's ink on the empty one, so it shows on a light page too
        .foregroundStyle(isArmed ? Color.white : Theme.ink)
        .opacity(room > 22 ? 1 : 0)
        // a dot that grows into a circle, then stretches into a pill
        .frame(width: room, height: min(max(room, 8), 44))
        .background(Capsule().fill(isArmed ? action.color : Theme.ink.opacity(0.12)))
        .clipShape(Capsule())
        .animation(.easeOut(duration: 0.15), value: isArmed)
        .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
    }

    // MARK: - the finger

    private func move(_ dx: CGFloat) {
        let action = dx > 0 ? right : left
        let distance = abs(dx)
        let sign: CGFloat = dx < 0 ? -1 : 1
        let shown: CGFloat
        if action == .off {
            // a side with nothing on it only gives a little, so the row doesn't feel stuck
            shown = sign * min(distance, 22)
        } else if distance > line {
            // past the line the row only follows a third of the finger, so it feels like it's straining
            shown = sign * (line + (distance - line) / 3)
        } else {
            shown = dx
        }
        offset = shown
        let side: Int
        if action != .off, abs(shown) >= line {
            side = Int(sign)
        } else if armed != 0, armed == Int(sign), abs(shown) >= line - 4 {
            // a few points of give so hovering right on the line doesn't buzz
            side = armed
        } else {
            side = 0
        }
        if side != armed {
            armed = side
            if side != 0 { Haptics.thud() } else { Haptics.tap() }
        }
    }

    private func end(_ finished: Bool) {
        if finished {
            // a slide that stops short of the line leaves both buttons there to tap
            if armed == 0, hasSecond, offset > 48, !isOpen {
                base = Self.openWidth
                OpenRow.shared.id = row
                Haptics.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { offset = Self.openWidth }
                return
            }
            if armed == 1 { right.perform(on: song) } else if armed == -1 { left.perform(on: song) }
        }
        if isOpen {
            close()
            return
        }
        armed = 0
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { offset = 0 }
    }
}

/// a sideways-only drag from UIKit: it only starts when the finger moves more across than down, so lists still scroll
@available(iOS 18.0, *)
private struct SwipePanRecognizer: UIGestureRecognizerRepresentable {
    let onMove: (CGFloat) -> Void
    /// true when the finger lifted, false when the swipe was called off
    let onEnd: (Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.maximumNumberOfTouches = 1
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            onMove(recognizer.translation(in: recognizer.view).x)
        case .ended:
            onEnd(true)
        case .cancelled, .failed:
            onEnd(false)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.3
        }
    }
}

/// Settings → Gestures: what sliding a song each way does, with a little picture of it
struct GestureSettingsView: View {
    @AppStorage(SongSwipe.rightKey) private var rightRaw = SongSwipe.defaultRight.rawValue
    @AppStorage(SongSwipe.leftKey) private var leftRaw = SongSwipe.defaultLeft.rawValue
    @AppStorage(SongSwipe.secondKey) private var secondRaw = SongSwipe.defaultSecond.rawValue

    var body: some View {
        SettingsPage(title: "Gesture", searchable: false) {
            VStack(spacing: 14) {
                card(title: "Swipe right", detail: "Slide a song in any list to the right", leading: true, raw: $rightRaw,
                     fallback: SongSwipe.defaultRight)
                card(title: "Second button", detail: "A short slide to the right leaves this one open next to it", leading: true, raw: $secondRaw,
                     fallback: SongSwipe.defaultSecond)
                card(title: "Swipe left", detail: "Slide a song in any list to the left", leading: false, raw: $leftRaw,
                     fallback: SongSwipe.defaultLeft)
                if !Self.canSwipe {
                    Text("Swiping songs needs iOS 18 or newer. The ••• menu on every song has the same actions.")
                        .font(.inter(.footnote))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
            }
        }
    }

    private static let canSwipe = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 18, minorVersion: 0, patchVersion: 0))

    private func card(title: String, detail: String, leading: Bool, raw: Binding<String>,
                      fallback: SongSwipeAction) -> some View {
        let action = SongSwipeAction(rawValue: raw.wrappedValue) ?? fallback
        return VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.inter(24, .bold)).tracking(-0.6)
            Text(detail).font(.inter(.subheadline)).foregroundStyle(Theme.muted).padding(.top, 4)
            SwipeSketch(action: action, leading: leading)
                .padding(.vertical, 24)
            Menu {
                Picker(title, selection: raw) {
                    ForEach(SongSwipeAction.allCases) { option in
                        Label(option.title, systemImage: option.icon).tag(option.rawValue)
                    }
                }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: action.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(action == .off ? Theme.muted : action.color)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill((action == .off ? Theme.ink : action.color).opacity(0.2)))
                    Text(action.title)
                        .font(.inter(16, .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 12)
                .frame(height: 64)
                .background(Capsule().fill(Theme.ink.opacity(0.06)))
            }
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(SettingsKit.card))
    }
}

/// the picture on each Gestures card: a song row slid over with its action's pill in the gap
private struct SwipeSketch: View {
    let action: SongSwipeAction
    let leading: Bool

    var body: some View {
        HStack(spacing: 10) {
            if leading { pill }
            row
            if !leading { pill }
        }
        .frame(height: 52)
        .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
        .padding(leading ? .trailing : .leading, -40)
        .clipped()
    }

    private var pill: some View {
        Image(systemName: action.icon)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: 96, height: 40)
            .background(Capsule().fill(Theme.ink.opacity(0.1)))
    }

    private var row: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.ink.opacity(0.16)).frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 7) {
                Capsule().fill(Theme.ink.opacity(0.2)).frame(width: 120, height: 8)
                Capsule().fill(Theme.ink.opacity(0.12)).frame(width: 70, height: 8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(width: 230, height: 52)
        .background(Capsule().fill(Theme.ink.opacity(0.08)))
    }
}
