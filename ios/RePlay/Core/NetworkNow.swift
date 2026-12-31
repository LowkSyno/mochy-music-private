import Foundation
import Network

/// Whether the phone is on mobile data (or a hotspot, which iOS counts the same) right now.
enum NetworkNow {
    private static let monitor = NWPathMonitor()
    private static let lock = NSLock()
    private static var mobile = false
    private static var gone = false
    private static var known = false
    private static var switches = 0

    /// called once when the app opens
    static func start() {
        monitor.pathUpdateHandler = { path in
            lock.lock()
            let nowGone = path.status == .unsatisfied
            // Wi-Fi to mobile data, the other way round, or back after being away
            if known, !nowGone, gone || mobile != path.isExpensive { switches += 1 }
            if !nowGone {
                mobile = path.isExpensive
                known = true
            }
            gone = nowGone
            lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "replay.network"))
    }

    /// no internet at all
    static var offline: Bool {
        lock.lock()
        defer { lock.unlock() }
        return gone
    }

    /// goes up each time the phone changes networks. YouTube ties a song's link to the address that asked for it, so
    /// links from before the change are no good after it
    static var stamp: Int {
        lock.lock()
        defer { lock.unlock() }
        return switches
    }

    static var onMobileData: Bool {
        lock.lock()
        defer { lock.unlock() }
        return mobile
    }
}
