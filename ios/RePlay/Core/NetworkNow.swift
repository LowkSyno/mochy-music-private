import Foundation
import Network

/// Whether the phone is on mobile data (or a hotspot, which iOS counts the same) right now.
enum NetworkNow {
    private static let monitor = NWPathMonitor()
    private static let lock = NSLock()
    private static var mobile = false

    /// called once when the app opens
    static func start() {
        monitor.pathUpdateHandler = { path in
            lock.lock()
            mobile = path.isExpensive
            lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "replay.network"))
    }

    static var onMobileData: Bool {
        lock.lock()
        defer { lock.unlock() }
        return mobile
    }
}
