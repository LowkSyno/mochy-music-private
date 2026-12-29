import CoreImage
import SwiftUI
import UIKit
import Vision

// What the ReEditor works with behind the scenes: the colours in a cover, styles made from them, styles you saved,
// a look as a code to send a friend, and cutting someone out of a picture.

/// the colours of a cover, the most common first, near-doubles left out
enum RePalette {
    static func colors(of image: UIImage?, most: Int = 7) -> [UInt32] {
        guard let cg = image?.cgImage else { return [] }
        let side = 40
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }
        struct Pile { var r = 0, g = 0, b = 0, count = 0 }
        var piles: [Int: Pile] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
            let key = (r / 32) << 10 | (g / 32) << 5 | (b / 32)
            var pile = piles[key] ?? Pile()
            pile.r += r
            pile.g += g
            pile.b += b
            pile.count += 1
            piles[key] = pile
        }
        // a strong colour in a small spot is worth more than another shade of the background
        func worth(_ p: Pile) -> Double {
            let r = Double(p.r) / Double(p.count), g = Double(p.g) / Double(p.count), b = Double(p.b) / Double(p.count)
            let top = max(r, g, b)
            let strength = top > 0 ? (top - min(r, g, b)) / 255 : 0
            return Double(p.count) * (0.35 + strength * 2.2)
        }
        var out: [(Int, Int, Int)] = []
        for pile in piles.values.sorted(by: { worth($0) > worth($1) }) {
            let c = (pile.r / pile.count, pile.g / pile.count, pile.b / pile.count)
            let close = out.contains { abs($0.0 - c.0) + abs($0.1 - c.1) + abs($0.2 - c.2) < 90 }
            if !close { out.append(c) }
            if out.count == most { break }
        }
        return out.map { UInt32(0xFF) << 24 | UInt32($0.0) << 16 | UInt32($0.1) << 8 | UInt32($0.2) }
    }
}

extension UInt32 {
    /// a stored colour's hue, strength and brightness
    var hsb: (h: Double, s: Double, b: Double) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(Color(argb: self)).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return (Double(h), Double(s), Double(b))
    }

    static func hsb(_ h: Double, _ s: Double, _ b: Double) -> UInt32 {
        let hue = h - h.rounded(.down)
        // spelled out: inside UInt32, a plain min or max means the smallest or biggest UInt32
        let strength = Swift.min(Swift.max(s, 0), 1), shine = Swift.min(Swift.max(b, 0), 1)
        return Color(hue: hue, saturation: strength, brightness: shine).argb
    }

    /// how bright it looks to an eye, 0 to 1
    var brightness: Double {
        let r = Double((self >> 16) & 0xFF), g = Double((self >> 8) & 0xFF), b = Double(self & 0xFF)
        return (0.299 * r + 0.587 * g + 0.114 * b) / 255
    }

    /// black or white, whichever reads better on this colour
    var writing: Color { brightness > 0.62 ? .black : .white }
}

extension ReStyle {
    /// Six styles made from this album's own cover, so they always belong to it.
    static func made(from colors: [UInt32]) -> [ReStyle] {
        guard let first = colors.first else { return [] }
        // the strongest colour leads; a black and white cover stays black and white
        let main = colors.max { $0.hsb.s * $0.hsb.b < $1.hsb.s * $1.hsb.b } ?? first
        let m = main.hsb
        let grey = m.s < 0.16
        let other = colors.first { abs($0.hsb.h - m.h) > 0.08 && $0.hsb.s > 0.25 }?.hsb ?? (h: m.h + 0.08, s: m.s, b: m.b)
        let s = grey ? 0 : max(m.s, 0.5)
        let s2 = grey ? 0 : max(other.s, 0.5)
        func c(_ h: Double, _ s: Double, _ b: Double) -> UInt32 { UInt32.hsb(h, s, b) }
        let deep = ReStyle(name: "Deep", background: c(m.h, s * 0.8, 0.12), primary: 0xFFFF_FFFF, secondary: c(m.h, s * 0.3, 0.82),
                tertiary: c(m.h, s * 0.8, 0.92), lyrics: c(m.h, s * 0.45, 1), vignette: 0.35, blend: 0.7,
                extra: { $0.background2 = c(other.h, s2 * 0.8, 0.05) })
        let aurora = ReStyle(name: "Aurora", background: c(m.h, s * 0.85, 0.16), primary: 0xFFFF_FFFF, secondary: c(other.h, s2 * 0.35, 0.9),
                tertiary: c(other.h, s2 * 0.8, 0.95), lyrics: c(other.h, s2 * 0.5, 1), titleFont: .heavy, drift: true, blend: 0.8,
                extra: {
                    $0.background2 = c(other.h, s2 * 0.85, 0.12)
                    $0.aura = true
                    $0.titleFill = .gradient
                    $0.titleColor2 = c(other.h, s2 * 0.6, 1)
                })
        let duo = ReStyle(name: "Duo", background: c(m.h, s * 0.9, 0.1), primary: c(other.h, s2 * 0.3, 1), secondary: c(other.h, s2 * 0.35, 0.8),
                tertiary: c(other.h, s2 * 0.75, 0.95), lyrics: c(other.h, s2 * 0.45, 1), titleFont: .display, blend: 0.6,
                extra: {
                    $0.duoDark = c(m.h, s * 0.9, 0.14)
                    $0.duoLight = c(other.h, s2 * 0.55, 1)
                    $0.buttonShape = .soft
                })
        let pastel = ReStyle(name: "Pastel", background: c(m.h, s * 0.18, 0.96), primary: c(m.h, s * 0.85, 0.2), secondary: c(m.h, s * 0.5, 0.42),
                tertiary: c(m.h, s * 0.75, 0.6), lyrics: c(m.h, s * 0.55, 0.95), bodyFont: nil, blend: 0.85,
                extra: {
                    $0.background2 = c(other.h, s2 * 0.22, 0.93)
                    $0.light = 0.12
                    $0.saturation = -0.15
                })
        let poster = ReStyle(name: "Poster", background: c(m.h, grey ? 0 : 0.85, grey ? 0.1 : 0.55), primary: 0xFFFF_FFFF, secondary: 0xFFFF_FFFF,
                tertiary: 0xFFFF_FFFF, lyrics: c(m.h, s * 0.3, 1), titleFont: .display, blend: 0.25,
                extra: {
                    $0.titleCaps = true
                    $0.size = 1.35
                    $0.buttonShape = .square
                    $0.rowStyle = .numbers
                    $0.contrast = 0.25
                })
        let dream = ReStyle(name: "Dream", background: c(m.h, s * 0.6, 0.2), primary: c(m.h, s * 0.12, 1), secondary: c(m.h, s * 0.25, 0.85),
                tertiary: c(m.h, s * 0.45, 1), lyrics: c(m.h, s * 0.3, 1), titleFont: .script, drift: true, blend: 1,
                extra: {
                    $0.blur = 0.12
                    $0.light = 0.1
                    $0.titleGlow = 0.7
                    $0.air = .dust
                    $0.titleSide = .middle
                })
        return [deep, aurora, duo, pastel, poster, dream]
    }

    /// The whole page done in one tap: a style in the cover's own colours with the shape, letters and buttons that go with it.
    /// Every tap is the next one. A logo stays, and an artist's own drawn name stays the first time.
    static func makeover(from colors: [UInt32], onto look: AlbumLook, turn: Int, artist: Bool) -> AlbumLook {
        let own = made(from: colors)
        let styles = own.isEmpty ? all : own
        var n = styles[turn % styles.count].apply(to: look)
        let logo = look.mode == .image
        n.titleMove = .rise
        n.titleX = 0
        n.titleY = 0
        n.titleSide = .left
        func lettered(_ font: TitleFont, _ size: Double) {
            guard !logo else { return }
            n.mode = .font
            n.titleFontKey = font.rawValue
            n.size = size
            n.titleFill = .plain
        }
        switch turn % 6 {
        case 0:
            // the first one keeps it clean: the title as it is, a little bigger
            if !logo {
                n.mode = .normal
                n.size = artist ? 1 : 1.15
            }
        case 1:
            lettered(.serif, 1.2)
            n.titleSide = .middle
            n.artShape = .card
            n.titleMove = .focus
        case 2:
            lettered(.heavy, 1.2)
            n.fullPage = true
            n.buttonFill = .glass
            n.rowStyle = .cards
            n.titleMove = .zoom
        case 3:
            lettered(.serif, 1.1)
            n.titleSide = .middle
            n.artShape = .arch
            n.buttonShape = .soft
        case 4:
            lettered(.script, 1.3)
            n.titleSide = .middle
            n.artShape = .circle
            n.titleMove = .reveal
        default:
            lettered(.display, 1.2)
            n.aura = true
            n.rowStyle = .numbers
            n.titleMove = .reveal
        }
        if turn % 6 != 2 { n.fullPage = false }
        return n
    }

    /// everything mixed up, but never unreadable: one of the cover's styles with a few lucky extras
    static func surprise(from colors: [UInt32], onto look: AlbumLook) -> AlbumLook {
        let options = made(from: colors) + all
        guard let style = options.randomElement() else { return look }
        var n = style.apply(to: look)
        if n.mode == .font { n.titleFontKey = TitleFont.allCases.randomElement()?.rawValue }
        n.air = Bool.random() ? .none : AlbumLook.Air.allCases.randomElement() ?? .none
        n.airAmount = Double.random(in: 0.3...0.7)
        n.aura = Bool.random()
        n.titleSide = [.left, .left, .middle].randomElement() ?? .left
        n.titleFill = AlbumLook.TitleFill.allCases.randomElement() ?? .plain
        n.buttonShape = AlbumLook.ButtonShape.allCases.randomElement() ?? .pill
        n.rowStyle = AlbumLook.RowStyle.allCases.randomElement() ?? .covers
        return n
    }
}

/// a style you saved yourself, to put on any album
struct ReSavedStyle: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var look: AlbumLook
}

@MainActor
@Observable
final class ReMyStyles {
    static let shared = ReMyStyles()
    private static let key = "rp.reeditor.styles"

    private(set) var all: [ReSavedStyle] = []

    private init() {
        guard let data = UserDefaults.standard.data(forKey: Self.key) else { return }
        all = (try? JSONDecoder().decode([ReSavedStyle].self, from: data)) ?? []
    }

    func save(_ look: AlbumLook, name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        all.insert(ReSavedStyle(name: clean.isEmpty ? "Style \(all.count + 1)" : String(clean.prefix(24)), look: ReCode.bare(look)), at: 0)
        store()
    }

    func remove(_ style: ReSavedStyle) {
        all.removeAll { $0.id == style.id }
        store()
    }

    private func store() {
        guard let data = try? JSONEncoder().encode(all) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}

/// a look as a line of text a friend can paste into their own ReEditor. Only the colours, fonts and effects go in:
/// never pictures, clips or stickers.
enum ReCode {
    private static let start = "RELOOK1."

    /// a look with nothing in it that belongs to one album
    static func bare(_ look: AlbumLook) -> AlbumLook { AlbumLook().dressed(in: look) }

    static func text(for look: AlbumLook) -> String? {
        let encoder = JSONEncoder()
        guard let full = try? encoder.encode(bare(look)), let usual = try? encoder.encode(AlbumLook()),
              let a = (try? JSONSerialization.jsonObject(with: full)) as? [String: Any],
              let b = (try? JSONSerialization.jsonObject(with: usual)) as? [String: Any] else { return nil }
        // only what was changed, so the code stays short
        let changed = a.filter { key, value in
            guard let other = b[key] else { return true }
            return !(value as AnyObject).isEqual(other as AnyObject)
        }
        guard let data = try? JSONSerialization.data(withJSONObject: changed),
              let small = try? (data as NSData).compressed(using: .zlib) as Data else { return nil }
        return start + small.base64EncodedString()
    }

    /// Reads a code. It comes from outside the app, so its size is capped, numbers are pulled back into range and
    /// anything pointing at a file or a clip is dropped.
    static func look(from text: String) -> AlbumLook? {
        guard let at = text.range(of: start) else { return nil }
        let code = text[at.upperBound...].prefix { !$0.isWhitespace }
        guard code.count < 6000, let small = Data(base64Encoded: String(code)),
              let data = try? (small as NSData).decompressed(using: .zlib) as Data, data.count < 60_000,
              let found = try? JSONDecoder().decode(AlbumLook.self, from: data) else { return nil }
        var l = bare(found)
        func fit(_ v: Double, _ low: Double, _ high: Double) -> Double { v.isFinite ? min(max(v, low), high) : low }
        l.size = fit(l.size, 0.6, 1.8)
        l.blend = fit(l.blend, 0, 1)
        l.vignette = fit(l.vignette, 0, 1)
        l.grain = fit(l.grain, 0, 1)
        l.tintAmount = fit(l.tintAmount, 0, 1)
        l.light = fit(l.light, -1, 1)
        l.contrast = fit(l.contrast, -1, 1)
        l.saturation = fit(l.saturation, -1, 1)
        l.warmth = fit(l.warmth, -1, 1)
        l.blur = fit(l.blur, 0, 1)
        l.airAmount = fit(l.airAmount, 0, 1)
        l.titleSpacing = fit(l.titleSpacing, -1, 1)
        l.titleGlow = fit(l.titleGlow, 0, 1)
        l.titleTilt = fit(l.titleTilt, -15, 15)
        l.artSize = fit(l.artSize, 0.5, 1.4)
        l.titleX = fit(l.titleX, -0.6, 0.6)
        l.titleY = fit(l.titleY, -0.75, 0.15)
        return l
    }
}

/// cuts the person or thing out of a picture, on the phone itself
enum ReCutout {
    static func lift(_ image: UIImage) async -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let turn = CGImagePropertyOrientation(image.imageOrientation)
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: cg, orientation: turn)
            guard (try? handler.perform([request])) != nil, let found = request.results?.first, !found.allInstances.isEmpty,
                  let buffer = try? found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: true)
            else { return nil }
            let picture = CIImage(cvPixelBuffer: buffer)
            guard let out = CIContext().createCGImage(picture, from: picture.extent) else { return nil }
            return UIImage(cgImage: out)
        }.value
    }
}

private extension CGImagePropertyOrientation {
    init(_ other: UIImage.Orientation) {
        switch other {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
