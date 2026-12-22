import SwiftUI
import UIKit

/// The floating bar getting out of the way: with a song on, scrolling down a page folds the tab bar into one round
/// button beside a slimmer mini player; scrolling back up (or reaching the top) opens it again. It listens to whatever
/// page is under your finger, so every tab and every page inside it does this without being told to.
/// Settings → Customisation → Shrink the bar.
@MainActor
@Observable
final class BarShrink {
    static let shared = BarShrink()
    static let key = "rp.bar.shrink"

    private(set) var small = false

    @ObservationIgnored private let spy = ScrollSpy()
    @ObservationIgnored private weak var window: UIWindow?

    private var allowed: Bool {
        (UserDefaults.standard.object(forKey: Self.key) as? Bool) ?? true
            && Player.shared.current != nil
            && !AppStyle.shared.isSimple(.bars)
            && !UIAccessibility.isVoiceOverRunning
    }

    /// starts listening on the app's window (once; again only if the window is a new one)
    func attach() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let found = scenes.compactMap(\.keyWindow).first, found !== window else { return }
        window = found
        spy.onScroll = { [weak self] direction in self?.scrolled(direction) }
        // never takes a touch for itself: it's only asked which view a finger landed on
        let listener = UIPanGestureRecognizer()
        listener.delegate = spy
        listener.cancelsTouchesInView = false
        found.addGestureRecognizer(listener)
    }

    func grow() {
        // a page still gliding down would fold it again straight away
        spy.rest()
        set(false)
    }

    #if DEBUG && targetEnvironment(simulator)
    /// for the build's screenshots
    func fold() { set(true) }
    #endif

    private func scrolled(_ direction: ScrollSpy.Direction) {
        // a sheet or the full player scrolling over the bar isn't the page under it
        guard window?.rootViewController?.presentedViewController == nil else { return }
        set(direction == .down && allowed)
    }

    private func set(_ now: Bool) {
        guard now != small else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { small = now }
    }
}

/// Finds the scrolling page under a finger and follows it, also while it glides on after the finger lifts.
@MainActor
final class ScrollSpy: NSObject, UIGestureRecognizerDelegate {
    enum Direction { case up, down }

    var onScroll: ((Direction) -> Void)?
    private weak var page: UIScrollView?
    private var watch: NSKeyValueObservation?
    private var last: CGFloat = 0
    /// how far it has gone one way without turning round
    private var travel: CGFloat = 0
    /// true from when the bar was opened by hand until a finger touches the page again
    private var resting = false

    func rest() {
        resting = true
        travel = 0
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var view = touch.view
        while let here = view {
            // the first one that scrolls up and down; a row of covers going sideways is stepped over
            if let scroll = here as? UIScrollView, !(here is UITextView), scroll.isScrollEnabled,
               scroll.contentSize.height > scroll.bounds.height + 80 {
                resting = false
                travel = 0
                follow(scroll)
                break
            }
            view = here.superview
        }
        return false
    }

    private func follow(_ scroll: UIScrollView) {
        guard scroll !== page else { return }
        page = scroll
        last = place(scroll)
        travel = 0
        watch = scroll.observe(\.contentOffset, options: [.new]) { [weak self] scroll, _ in
            MainActor.assumeIsolated { self?.moved(scroll) }
        }
    }

    /// how far down the page is, without the bounce past either end
    private func place(_ scroll: UIScrollView) -> CGFloat {
        let top = -scroll.adjustedContentInset.top
        let bottom = max(scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height, top)
        return min(max(scroll.contentOffset.y, top), bottom) - top
    }

    private func moved(_ scroll: UIScrollView) {
        let now = place(scroll)
        let step = now - last
        last = now
        if now < 12 {
            travel = 0
            onScroll?(.up)
            return
        }
        // only a finger, or the glide after one: a page that grows or jumps by itself says nothing
        guard step != 0, scroll.isTracking || scroll.isDecelerating else { return }
        if (step > 0) != (travel > 0) { travel = 0 }
        travel += step
        if travel > 36, now > 60, !resting { onScroll?(.down) }
        if travel < -28 { onScroll?(.up) }
    }
}
