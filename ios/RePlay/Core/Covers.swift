import Foundation
import UIKit

/// The cover the lock screen shows full screen: as sharp as YouTube has it, and always square
/// (a video still is cut down to its middle, so there are no black bars on the lock screen).
enum Covers {
    /// tries the candidates in order and returns the first picture that loads, made square
    static func lockScreenCover(for song: Song) async -> UIImage? {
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
