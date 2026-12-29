import Foundation
import UIKit

/// The cover the lock screen shows full screen: as sharp as YouTube has it, and always square
/// (a video still is cut down to its middle, so there are no black bars on the lock screen).
enum Covers {
    /// tries the candidates in order and returns the first picture that loads, made square
    static func lockScreenCover(for song: Song) async -> UIImage? {
        // a downloaded song brought its cover along, so the Lock Screen has it with no internet too
        if let saved = OfflineFiles.savedCover(song.id) { return saved }
        for url in song.artworkCandidates {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let image = UIImage(data: data),
                  image.size.width >= 200 else { continue }
            return square(image)
        }
        return nil
    }

    /// the middle square of a picture; a 4:3 YouTube still is a 16:9 frame with black bars, so those go first
    static func square(_ image: UIImage, maxSide: CGFloat = 1200) -> UIImage {
        let w = image.size.width * image.scale, h = image.size.height * image.scale
        guard w > 0, h > 0 else { return image }
        var crop = CGRect(x: 0, y: 0, width: w, height: h)
        let aspect = w / h
        if abs(aspect - 4.0 / 3.0) < 0.05 {
            let band = w * 9 / 16
            crop = CGRect(x: 0, y: (h - band) / 2, width: w, height: band)
        }
        let side = min(crop.width, crop.height)
        crop = CGRect(x: crop.midX - side / 2, y: crop.midY - side / 2, width: side, height: side).integral
        guard abs(aspect - 1) > 0.02, let cg = image.cgImage?.cropping(to: crop) else {
            return side > maxSide ? resized(image, to: maxSide) : image
        }
        let cropped = UIImage(cgImage: cg, scale: 1, orientation: image.imageOrientation)
        return side > maxSide ? resized(cropped, to: maxSide) : cropped
    }

    private static func resized(_ image: UIImage, to side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
    }
}

extension Covers {
    struct Palette: Equatable {
        var tint: String
        var deep: String
        var glow: String
        /// a light, clear version of the cover's colour for the player's wavy seek bar, made the way Android's
        /// ArtworkPalette makes its accent (the same hue, saturation kept between 25% and 85%, lightness 72%)
        var accent: String = "#FFFFFF"

        static let plain = Palette(tint: "#3A2440", deep: "#140C18", glow: "#E7C6FF")
    }

    /// the cover's main colour, made dark enough for white text, plus a darker and a brighter version
    static func palette(of image: UIImage) -> Palette {
        guard let cg = image.cgImage else { return .plain }
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return .plain }
        // colourful pixels count more than grey ones, so a bright cover on black still gives its colour
        var r = 0.0, g = 0.0, b = 0.0, total = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let pr = Double(pixels[i]) / 255, pg = Double(pixels[i + 1]) / 255, pb = Double(pixels[i + 2]) / 255
            let high = max(pr, pg, pb), low = min(pr, pg, pb)
            let weight = 0.15 + (high - low) * 2 + high * 0.3
            r += pr * weight; g += pg * weight; b += pb * weight; total += weight
        }
        guard total > 0 else { return .plain }
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        UIColor(red: r / total, green: g / total, blue: b / total, alpha: 1).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let rich = min(saturation * 1.25, 0.85)
        // Android's accent works in lightness rather than brightness: change over, set it, change back
        let lightness = brightness * (1 - saturation / 2)
        let room = min(lightness, 1 - lightness)
        let lightSaturation = min(max(room > 0.001 ? (brightness - lightness) / room : 0, 0.25), 0.85)
        let accentBrightness = 0.72 + lightSaturation * 0.28
        let accentSaturation = 2 * (1 - 0.72 / accentBrightness)
        return Palette(
            tint: hex(hue, rich, min(max(brightness, 0.32), 0.52)),
            deep: hex(hue, min(rich * 1.1, 0.9), min(max(brightness * 0.4, 0.1), 0.2)),
            glow: hex(hue, min(rich, 0.45), 0.95),
            accent: hex(hue, accentSaturation, accentBrightness)
        )
    }

    /// An album page's ambient light: `page` is the colour along the bottom of the cover, so the cover melts into the page
    /// with no edge, kept dark enough for white text; `accent` is a soft, greyed version of the cover's main colour for the
    /// Play button.
    static func ambient(of image: UIImage) -> (page: String, accent: String)? {
        guard let cg = image.cgImage else { return nil }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }

        // the bottom rows, middle part only: the page shows the cover cut down to its middle
        var r = 0.0, g = 0.0, b = 0.0, count = 0.0
        for row in (side - 4)..<side {
            for column in 4..<(side - 4) {
                let i = (row * side + column) * 4
                r += Double(pixels[i]); g += Double(pixels[i + 1]); b += Double(pixels[i + 2]); count += 1
            }
        }
        guard count > 0 else { return nil }
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        UIColor(red: r / count / 255, green: g / count / 255, blue: b / count / 255, alpha: 1)
            .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let page = hex(hue, min(saturation, 0.6), min(max(brightness, 0.05), 0.3))

        // the whole cover's main colour, colourful pixels counting more, made soft for the Play button
        var cr = 0.0, cg2 = 0.0, cb = 0.0, total = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let pr = Double(pixels[i]) / 255, pg = Double(pixels[i + 1]) / 255, pb = Double(pixels[i + 2]) / 255
            let high = max(pr, pg, pb), low = min(pr, pg, pb)
            let weight = 0.15 + (high - low) * 2 + high * 0.3
            cr += pr * weight; cg2 += pg * weight; cb += pb * weight; total += weight
        }
        guard total > 0 else { return (page: page, accent: hex(0, 0, 0.46)) }
        var mainHue: CGFloat = 0, mainSaturation: CGFloat = 0, mainBrightness: CGFloat = 0
        UIColor(red: cr / total, green: cg2 / total, blue: cb / total, alpha: 1)
            .getHue(&mainHue, saturation: &mainSaturation, brightness: &mainBrightness, alpha: &alpha)
        let accent = hex(mainHue, min(mainSaturation * 0.7, 0.34), 0.5)
        return (page: page, accent: accent)
    }

    /// The playing song's colour made into light, for the ambient glow (Settings → Customisation): the cover's main
    /// colour with its saturation kept and lifted to a glowing brightness, so dark covers still give off some. Nil for
    /// a grey cover, which would only light the room grey.
    static func light(of image: UIImage) -> String? {
        guard let cg = image.cgImage else { return nil }
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var r = 0.0, g = 0.0, b = 0.0, total = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let pr = Double(pixels[i]) / 255, pg = Double(pixels[i + 1]) / 255, pb = Double(pixels[i + 2]) / 255
            let high = max(pr, pg, pb), low = min(pr, pg, pb)
            let weight = 0.15 + (high - low) * 2 + high * 0.3
            r += pr * weight; g += pg * weight; b += pb * weight; total += weight
        }
        guard total > 0 else { return nil }
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        UIColor(red: r / total, green: g / total, blue: b / total, alpha: 1).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        guard saturation > 0.08 else { return nil }
        return hex(hue, min(max(saturation * 1.15, 0.35), 1), 0.9)
    }

    /// a cover small enough to ride along in a Live Activity update
    static func tinyJPEG(_ image: UIImage) -> Data? {
        for (side, quality) in [(64.0, 0.6), (52.0, 0.55), (40.0, 0.5)] {
            let small = image.squareThumbnail(side)
            if let data = small.jpegData(compressionQuality: quality), data.count <= 1700 { return data }
        }
        return nil
    }

    /// how bright a picture is overall, 0 to 1
    static func brightness(of image: UIImage) -> Double {
        guard let cg = image.cgImage else { return 0 }
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn: Bool = pixel.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn else { return 0 }
        return (Double(pixel[0]) * 0.2126 + Double(pixel[1]) * 0.7152 + Double(pixel[2]) * 0.0722) / 255
    }

    private static func hex(_ hue: CGFloat, _ saturation: CGFloat, _ brightness: CGFloat) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
