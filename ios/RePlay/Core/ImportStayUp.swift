import AVFoundation
import UIKit

/// iOS freezes an app a few seconds after you leave it, and a big import with it. While one is running and nothing plays,
/// Re:Play plays silence under whatever else is on, the way AltStore and SideStore stay awake, so songs keep coming with the
/// screen locked or another app open. It ends with the import, and gives up when nothing has come in for half an hour.
@MainActor
final class ImportStayUp {
    static let shared = ImportStayUp()
    /// an import is on, so the screen stays on too
    private(set) var importing = false
    /// the silence was the last thing on, not a song, also while a phone call has it cut off
    private(set) var silent = false

    private static let patience: TimeInterval = 30 * 60
    private var silence: AVAudioPlayer?
    private var watch: Task<Void, Never>?
    private var extra: UIBackgroundTaskIdentifier = .invalid
    private var lastSong = Date()

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ImportStayUp.shared.left() }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ImportStayUp.shared.cameBack() }
        }
    }

    func begin() {
        importing = true
        lastSong = Date()
        UIApplication.shared.isIdleTimerDisabled = true
        if UIApplication.shared.applicationState == .background { left() }
    }

    func end() {
        guard importing else { return }
        importing = false
        UIApplication.shared.isIdleTimerDisabled = false
        cameBack()
    }

    /// another song (or page of the list) came in
    func moved() { lastSong = Date() }

    private func left() {
        guard importing, watch == nil else { return }
        // the moment between leaving and the silence, and all there is when the silence isn't allowed (a phone call)
        extra = UIApplication.shared.beginBackgroundTask(withName: "Re:Play import") {
            MainActor.assumeIsolated { ImportStayUp.shared.endExtra() }
        }
        AppLog.note("import: goes on in the background")
        watch = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                guard Date().timeIntervalSince(self.lastSong) < Self.patience else {
                    AppLog.note("import: nothing came in for half an hour, waiting for the app to open")
                    self.cameBack()
                    return
                }
                self.keepGoing()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func cameBack() {
        watch?.cancel()
        watch = nil
        stopSilence()
        endExtra()
    }

    /// music keeps the app going by itself; the silence is only for when there's none
    private func keepGoing() {
        if Player.shared.isPlaying {
            stopSilence()
        } else if silence?.isPlaying != true {
            startSilence()
        }
    }

    private func startSilence() {
        if silence == nil {
            silence = try? AVAudioPlayer(data: Self.nothing)
            silence?.numberOfLoops = -1
            silence?.volume = 0.01
        }
        let session = AVAudioSession.sharedInstance()
        // mixing: whatever another app is playing goes on. Not allowed during a phone call; it's tried again in a moment
        guard (try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])) != nil,
              (try? session.setActive(true)) != nil, silence?.play() == true else { return }
        if !silent { AppLog.note("import: staying up") }
        silent = true
    }

    private func stopSilence() {
        guard silence != nil else { return }
        silence?.stop()
        silence = nil
        silent = false
        Player.shared.takeSessionBack()
    }

    private func endExtra() {
        guard extra != .invalid else { return }
        UIApplication.shared.endBackgroundTask(extra)
        extra = .invalid
    }

    /// one second of no sound at all, as a WAV
    private static let nothing: Data = {
        let rate: UInt32 = 8000
        let samples = Data(count: Int(rate) * 2)
        func little<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        var wav = Data("RIFF".utf8)
        wav += little(UInt32(36 + samples.count))
        wav += Data("WAVEfmt ".utf8)
        wav += little(UInt32(16))
        wav += little(UInt16(1))
        wav += little(UInt16(1))
        wav += little(rate)
        wav += little(rate * 2)
        wav += little(UInt16(2))
        wav += little(UInt16(16))
        wav += Data("data".utf8)
        wav += little(UInt32(samples.count))
        return wav + samples
    }()
}
