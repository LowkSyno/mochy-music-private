import Accessibility
import AVFoundation
import Foundation
import MediaPlayer
import Observation
import UIKit

/// Why the Lock Screen canvas is moving or not: the last thing that happened with it, and every iPhone setting that
/// stops iOS from playing it. Shown in Settings → Lock Screen → Canvas check.
@MainActor
@Observable
final class LockCanvas {
    static let shared = LockCanvas()

    /// what happened last, in plain words
    private(set) var lastNote = "Nothing played yet"
    private(set) var lastWhen: Date?
    /// how many shapes (square, tall) the last song handed iOS, and how many iOS takes on this iPhone
    private(set) var shapesHanded = 0
    private(set) var shapesSupported = 0

    /// iOS 27: whether Re:Play got the Lock Screen's player; nil before the first song
    var sessionReady: Bool?

    func note(_ text: String) {
        lastNote = text
        lastWhen = Date()
    }

    /// nil until iOS comes for the last song's video, then whether the file was there for it
    private(set) var videoTaken: Bool?

    /// iOS asked for the video itself, which it does when it's about to play it
    func asked(there: Bool) {
        videoTaken = there
        AppLog.note("lock screen video asked for: \(there ? "there" : "gone")")
    }

    func handedOver(shapes: Int, supported: Int, exact: Bool) {
        videoTaken = nil
        shapesHanded = shapes
        shapesSupported = supported
        if supported == 0 {
            note("This iPhone doesn't take moving covers from apps")
        } else if shapes > 0 {
            note("Handed to the Lock Screen (\(shapes == 2 ? "square + tall" : "1 shape"), \(exact ? "cut to fit" : "as it came"))")
        }
    }

    /// one thing to check, and whether it's fine
    struct Check: Identifiable {
        let title: String
        let detail: String
        let ok: Bool
        var id: String { title }
    }

    /// every setting that stops the canvas, fine ones included
    var checks: [Check] {
        var list: [Check] = []
        let ios26: Bool = { if #available(iOS 26.0, *) { return true } else { return false } }()
        list.append(Check(title: "iOS 26 or newer", detail: ios26 ? "You're on it" : "Moving Lock Screen covers need iOS 26", ok: ios26))
        let movingOn = UserDefaults.standard.object(forKey: Player.movingCoversKey) as? Bool ?? true
        list.append(Check(title: "Moving covers", detail: movingOn ? "On" : "Off in Settings → Player", ok: movingOn))
        list.append(Check(title: "Moving Lock Screen", detail: LockLoops.isOn ? "On" : "Off in Settings → Lock Screen", ok: LockLoops.isOn))
        list.append(Check(title: "Play alongside other apps", detail: PlaybackPrefs.playAlongside
            ? "On: iOS takes Re:Play off the Lock Screen while it's on. Turn it off in Settings → Playback" : "Off", ok: !PlaybackPrefs.playAlongside))
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        list.append(Check(title: "Low Power Mode", detail: lowPower ? "On: iOS keeps the cover still" : "Off", ok: !lowPower))
        let reduce = UIAccessibility.isReduceMotionEnabled
        list.append(Check(title: "Reduce Motion", detail: reduce ? "On: iOS keeps the cover still. Settings → Accessibility → Motion" : "Off", ok: !reduce))
        let autoplay = UIAccessibility.isVideoAutoplayEnabled
        list.append(Check(title: "Auto-Play Video Previews", detail: autoplay ? "On" : "Off: iOS keeps the cover still. Settings → Accessibility → Motion", ok: autoplay))
        if #available(iOS 18.0, *) {
            let pictures = AccessibilitySettings.animatedImagesEnabled
            list.append(Check(title: "Auto-Play Animated Images", detail: pictures ? "On" : "Off: iOS keeps the cover still. Settings → Accessibility → Motion", ok: pictures))
        }
        let hot = ProcessInfo.processInfo.thermalState
        let cool = hot == .nominal || hot == .fair
        list.append(Check(title: "Phone temperature", detail: cool ? "Fine" : "Too warm: iOS pauses moving covers until it cools down", ok: cool))
        if #available(iOS 27.0, *) {
            list.append(Check(title: "iOS 27 Lock Screen player", detail: sessionReady == nil
                ? "Not started yet: play a song" : sessionReady == true ? "Running" : "iPhone turned it down. Press play again", ok: sessionReady != false))
        }
        if ios26 {
            list.append(Check(title: "Lock Screen takes app covers", detail: shapesSupported > 0 || shapesHanded > 0
                ? "Yes" : "Not seen yet: play a song with a canvas", ok: shapesSupported > 0 || shapesHanded > 0))
            list.append(Check(title: "iPhone picked up the video", detail: videoTaken == nil
                ? "Not yet: lock the phone while the song plays, then look here again"
                : videoTaken == true ? "Yes, for the last song" : "It came for it, but the file was gone", ok: videoTaken != false))
        }
        return list
    }

    /// the middle of a picture at an exact shape: iOS drops a moving cover whose still is any other shape
    nonisolated static func crop(_ image: UIImage, wide: CGFloat, high: CGFloat) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let target = wide / high
        guard w > 0, h > 0, abs(w / h - target) > 0.001 else { return image }
        var rect: CGRect
        if w / h > target {
            let nw = (h * target).rounded(.down)
            rect = CGRect(x: ((w - nw) / 2).rounded(.down), y: 0, width: nw, height: h)
        } else {
            let nh = (w / target).rounded(.down)
            rect = CGRect(x: 0, y: ((h - nh) / 2).rounded(.down), width: w, height: nh)
        }
        // a few pixels off exact still reads as the wrong shape: snap to whole multiples of the shape
        let unit = min((rect.width / wide).rounded(.down), (rect.height / high).rounded(.down))
        guard unit > 0 else { return image }
        rect.size = CGSize(width: unit * wide, height: unit * high)
        guard let cut = cg.cropping(to: rect) else { return image }
        return UIImage(cgImage: cut, scale: 1, orientation: .up)
    }
}
