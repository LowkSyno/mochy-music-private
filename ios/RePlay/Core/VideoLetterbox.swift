import CoreGraphics
import CoreVideo
import Foundation

/// What one sampled frame says about the bars on one side pair: top and bottom (letterbox) or left and right (pillarbox).
enum AxisReading: Equatable {
    /// the frame can't tell: a fade, a black frame, a dark scene, or bars that don't match
    case unknown
    /// bars cover this share of the frame on each side; 0 means there are none
    case inset(Double)
}

/// Finds black bars baked into a music video's frames, so the picture can zoom past them, and back out when a scene
/// drops them. A straight port of Mochy's VideoLetterbox on Android: it reads a small 144 × 144 copy of the frame,
/// line by line from each edge inwards.
enum VideoLetterbox {
    /// largest bar, per side, worth believing; anything taller is a dark frame, not a bar
    static let maxInset = 0.4
    /// how small a copy of each frame is read
    static let grid = 144

    /// a pixel this dark is bar-black; encoded black decodes to roughly 0-16
    private static let darkLuma = 26
    /// a pixel this bright is clearly picture
    private static let brightLuma = 44
    /// a bar line is almost entirely black and has no real brightness in it
    private static let barDarkFraction = 0.96
    private static let barMaxMean = 16.0
    /// a line inside a bar that carries a channel logo or a subtitle is still mostly black
    private static let mostlyDarkFraction = 0.6
    /// how far a logo or subtitle may interrupt a bar before the bar counts as ended
    private static let maxGap = 0.06
    /// a bar must end in a hard edge onto picture; a dark scene fades out gradually instead
    private static let edgeProbeLines = 3
    private static let edgeBrightFraction = 0.1
    private static let edgeMinMean = 34.0
    /// bars thinner than this are encoder edge noise, not letterboxing
    private static let minBarLines = 2
    /// one extra line is cut so the soft, half-grey line at the bar's edge never shows
    private static let edgeMarginLines = 1
    /// real letterboxing is centred; bars that differ by more than this are a scene, not bars
    private static let symmetryMinLines = 3
    private static let symmetryFraction = 0.2
    /// a frame with almost nothing bright in it is a fade or a black frame
    private static let frameMinBrightFraction = 0.01

    private static let edgeUnknown = -1
    private static let edgeNone = 0

    private struct Line {
        let darkFraction: Double
        let brightFraction: Double
        let mean: Double

        var isBar: Bool { darkFraction >= VideoLetterbox.barDarkFraction && mean <= VideoLetterbox.barMaxMean }
        var isMostlyDark: Bool { darkFraction >= VideoLetterbox.mostlyDarkFraction }
        var isPicture: Bool { brightFraction >= VideoLetterbox.edgeBrightFraction || mean >= VideoLetterbox.edgeMinMean }
    }

    /// reads one frame, given as brightness values (0-255) row by row over the whole video frame
    static func analyze(luma: [UInt8], width: Int, height: Int) -> (vertical: AxisReading, horizontal: AxisReading) {
        guard width >= 8, height >= 8, luma.count >= width * height else { return (.unknown, .unknown) }
        var bright = 0
        for value in luma where Int(value) >= brightLuma { bright += 1 }
        if Double(bright) < Double(width * height) * frameMinBrightFraction { return (.unknown, .unknown) }
        let rows = (0..<height).map { y in lineStats(width) { x in luma[y * width + x] } }
        let columns = (0..<width).map { x in lineStats(height) { y in luma[y * width + x] } }
        return (readAxis(rows), readAxis(columns))
    }

    private static func lineStats(_ length: Int, _ lumaAt: (Int) -> UInt8) -> Line {
        var dark = 0
        var bright = 0
        var sum = 0
        for i in 0..<length {
            let value = Int(lumaAt(i))
            if value <= darkLuma { dark += 1 }
            if value >= brightLuma { bright += 1 }
            sum += value
        }
        let count = Double(length)
        return Line(darkFraction: Double(dark) / count, brightFraction: Double(bright) / count, mean: Double(sum) / count)
    }

    private static func readAxis(_ lines: [Line]) -> AxisReading {
        let count = lines.count
        let start = readEdge(count) { lines[$0] }
        let end = readEdge(count) { lines[count - 1 - $0] }
        // picture touching either edge means there is no letterbox on this axis
        if start == edgeNone || end == edgeNone { return .inset(0) }
        if start == edgeUnknown || end == edgeUnknown { return .unknown }
        let tolerance = max(Double(symmetryMinLines), Double(max(start, end)) * symmetryFraction)
        if Double(abs(start - end)) > tolerance { return .unknown }
        let inset = Double(min(start, end) + edgeMarginLines) / Double(count)
        return .inset(min(inset, maxInset))
    }

    /// how many lines of bar sit at one edge walking inwards: none when the picture starts right at the edge, and
    /// unknown when the frame is too dark to tell
    private static func readEdge(_ count: Int, _ lineAt: (Int) -> Line) -> Int {
        let gap = max(1, Int(Double(count) * maxGap))
        var extent = 0
        var i = 0
        while i < count {
            let line = lineAt(i)
            if line.isBar {
                extent = i + 1
            } else if !line.isMostlyDark || i - extent >= gap {
                break
            }
            i += 1
        }
        if Double(extent) > Double(count) * maxInset { return edgeUnknown }
        if extent < minBarLines { return edgeNone }
        let probeEnd = min(count, extent + edgeProbeLines)
        for j in extent..<probeEnd where lineAt(j).isPicture {
            return extent
        }
        return edgeUnknown
    }

    /// A small grid of brightness values read straight off a video frame: the luma plane of the phone's own video
    /// format (stretched from video range to full range when needed), or worked out from colour for a BGRA frame.
    static func lumaGrid(of buffer: CVPixelBuffer) -> [UInt8]? {
        let format = CVPixelBufferGetPixelFormatType(buffer)
        let videoRange = format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let fullRange = format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        let colour = format == kCVPixelFormatType_32BGRA
        guard videoRange || fullRange || colour else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let planar = CVPixelBufferIsPlanar(buffer)
        let width = planar ? CVPixelBufferGetWidthOfPlane(buffer, 0) : CVPixelBufferGetWidth(buffer)
        let height = planar ? CVPixelBufferGetHeightOfPlane(buffer, 0) : CVPixelBufferGetHeight(buffer)
        let rowBytes = planar ? CVPixelBufferGetBytesPerRowOfPlane(buffer, 0) : CVPixelBufferGetBytesPerRow(buffer)
        guard width >= 8, height >= 8,
              let base = planar ? CVPixelBufferGetBaseAddressOfPlane(buffer, 0) : CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        let size = grid
        var luma = [UInt8](repeating: 0, count: size * size)
        for y in 0..<size {
            // the middle of each cell, so the outermost lines of the frame are read too
            let row = min(height - 1, (y * height + height / 2) / size)
            for x in 0..<size {
                let column = min(width - 1, (x * width + width / 2) / size)
                let value: Int
                if colour {
                    let at = row * rowBytes + column * 4
                    value = (Int(bytes[at + 2]) * 77 + Int(bytes[at + 1]) * 150 + Int(bytes[at]) * 29) >> 8
                } else if videoRange {
                    value = (Int(bytes[row * rowBytes + column]) - 16) * 255 / 219
                } else {
                    value = Int(bytes[row * rowBytes + column])
                }
                luma[y * size + x] = UInt8(min(max(value, 0), 255))
            }
        }
        return luma
    }

    /// Where the whole video frame goes so the picture inside its bars covers the view, centre-cropped; with no bars
    /// it's a plain fill. The frame keeps the video's own shape, so the picture is never stretched.
    static func frame(in view: CGSize, video: CGSize, insetX: Double, insetY: Double) -> CGRect {
        guard view.width > 0, view.height > 0 else { return CGRect(origin: .zero, size: view) }
        let viewAspect = view.width / view.height
        let aspect = video.width > 0 && video.height > 0 ? video.width / video.height : viewAspect
        let keepX = 1 - 2 * CGFloat(min(max(insetX, 0), maxInset))
        let keepY = 1 - 2 * CGFloat(min(max(insetY, 0), maxInset))
        let pictureAspect = aspect * keepX / keepY
        let pictureWidth: CGFloat
        let pictureHeight: CGFloat
        if pictureAspect > viewAspect {
            pictureHeight = view.height
            pictureWidth = view.height * pictureAspect
        } else {
            pictureWidth = view.width
            pictureHeight = view.width / pictureAspect
        }
        let frameWidth = pictureWidth / keepX
        let frameHeight = pictureHeight / keepY
        return CGRect(x: (view.width - frameWidth) / 2, y: (view.height - frameHeight) / 2, width: frameWidth, height: frameHeight)
    }
}

/// Turns per-frame readings for one side pair into a steady inset, so a single odd frame never moves the zoom: bars
/// must show in enough agreeing samples before it zooms in, and be gone for enough before it zooms out.
struct LetterboxStabilizer {
    private static let samplesToZoomIn = 3
    private static let samplesToZoomOut = 2
    private static let tolerance = 0.015
    private static let maxSampleAge = 2.5

    /// the inset the view should be zoomed past right now
    private(set) var inset = 0.0
    private var recent: [(at: Double, inset: Double)] = []

    /// feeds one reading taken at `now` (seconds); true when `inset` changed
    mutating func offer(_ reading: AxisReading, at now: Double) -> Bool {
        recent.removeAll { now - $0.at > LetterboxStabilizer.maxSampleAge }
        guard case .inset(let value) = reading else { return false }
        recent.append((at: now, inset: value))
        let keep = max(LetterboxStabilizer.samplesToZoomIn, LetterboxStabilizer.samplesToZoomOut)
        if recent.count > keep { recent.removeFirst(recent.count - keep) }
        let needed = value > inset ? LetterboxStabilizer.samplesToZoomIn : LetterboxStabilizer.samplesToZoomOut
        guard recent.count >= needed else { return false }
        let window = recent.suffix(needed).map(\.inset)
        guard let high = window.max(), let low = window.min(), high - low <= LetterboxStabilizer.tolerance else { return false }
        // every sample in the window has to point the same way, away from where the view is
        if window.contains(where: { abs($0 - inset) <= LetterboxStabilizer.tolerance }) { return false }
        if window.contains(where: { $0 > inset }) && window.contains(where: { $0 < inset }) { return false }
        // the widest agreeing reading, so no sliver of bar is left showing
        inset = high
        return true
    }

    mutating func reset() {
        inset = 0
        recent = []
    }
}
