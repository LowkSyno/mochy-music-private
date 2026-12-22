import SwiftUI
import UIKit

/// The two covers on each Browse tile: the first two from the page the tile opens.
/// Fetched four at a time and kept while the app runs, like the Android app's mood cover cache.
@MainActor
@Observable
final class MoodCovers {
    static let shared = MoodCovers()

    private(set) var covers: [BrowseTarget: [URL]] = [:]
    @ObservationIgnored private var requested: Set<BrowseTarget> = []

    /// loads the covers for these tiles in order (top of the screen first), four at a time
    func load(_ targets: [BrowseTarget]) async {
        var queue = targets.filter { !requested.contains($0) }[...]
        guard !queue.isEmpty else { return }
        requested.formUnion(queue)
        await withTaskGroup(of: (BrowseTarget, [URL]).self) { group in
            for _ in 0..<4 {
                guard let target = queue.popFirst() else { break }
                group.addTask { (target, await Self.fetch(target)) }
            }
            for await (target, urls) in group {
                if urls.isEmpty {
                    requested.remove(target)   // try again next time Search opens
                } else {
                    covers[target] = urls
                }
                if let next = queue.popFirst() {
                    group.addTask { (next, await Self.fetch(next)) }
                }
            }
        }
        // anything we never got to (the screen closed) can be asked for again
        for target in queue { requested.remove(target) }
    }

    nonisolated private static func fetch(_ target: BrowseTarget) async -> [URL] {
        guard let result = try? await YouTube.shared.browse(target) else { return [] }
        var urls: [URL] = []
        for item in result.shelves.flatMap(\.items) {
            let raw: String?
            switch item {
            case .song(let song): raw = song.artwork
            case .list(let list): raw = list.artwork
            }
            if let url = Song.sized(raw, 160), !urls.contains(url) { urls.append(url) }
            if urls.count == 2 { return urls }
        }
        for artist in result.artists.flatMap(\.artists) {
            if let url = artist.artworkURL, !urls.contains(url) { urls.append(url) }
            if urls.count == 2 { break }
        }
        return urls
    }
}

/// A Browse tile in YouTube's colour for it, made deep enough for white writing, with two covers stacked in the corner.
struct MoodTileView: View {
    let title: String
    /// YouTube's colour for the tile, as 0xAARRGGBB
    let color: UInt32
    let covers: [URL]
    var height: CGFloat = 98
    var icon: String?

    var body: some View {
        if AppStyle.shared.isSimple(.search) {
            SimpleMoodTile(title: title, color: Self.paint(color)[0], cover: covers.first)
        } else {
            bigTile
        }
    }

    private var bigTile: some View {
        let paint = Self.paint(color)
        let art: CGFloat = height * 0.62
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return ZStack(alignment: .topLeading) {
            LinearGradient(colors: paint, startPoint: .topLeading, endPoint: .bottomTrailing)
            ZStack {
                cover(covers[safe: 1], size: art * 0.9)
                    .rotationEffect(.degrees(-10))
                    .offset(x: -art * 0.42, y: art * 0.1)
                cover(covers[safe: 0], size: art)
                    .rotationEffect(.degrees(14))
            }
            .offset(x: art * 0.16, y: art * 0.2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            VStack(alignment: .leading, spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .bold)) }
                Text(title)
                    .font(.inter(16, .bold))
                    .tracking(-0.5)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.4), radius: 5)
            .padding(14)
        }
        .frame(height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.1)))
    }

    @ViewBuilder
    private func cover(_ url: URL?, size: CGFloat) -> some View {
        if let url {
            Artwork(url: url, corner: 10)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
        }
    }

    /// the tile's two colours, light corner first
    private static func paint(_ argb: UInt32) -> [Color] {
        let tint = RGB.moodTint(argb)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        UIColor(red: CGFloat(tint.r), green: CGFloat(tint.g), blue: CGFloat(tint.b), alpha: 1)
            .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        // a grey stays grey, a colour comes out stronger than YouTube's washed one
        let strong = Double(saturation < 0.08 ? saturation : min(max(saturation * 1.5, 0.45), 0.78))
        return [Color(hue: Double(hue), saturation: strong, brightness: 0.62),
                Color(hue: Double(hue), saturation: strong, brightness: 0.3)]
    }

    struct RGB {
        var r: Double, g: Double, b: Double

        var color: Color { Color(red: r, green: g, blue: b) }

        /// `other` laid over this at `amount` opacity
        func mix(_ other: RGB, _ amount: Double) -> RGB {
            RGB(r: r + (other.r - r) * amount, g: g + (other.g - g) * amount, b: b + (other.b - b) * amount)
        }

        /// YouTube's stripe colour pulled towards a soft grey, so every tile sits in the same dark family
        static func moodTint(_ argb: UInt32) -> RGB {
            let r = Int((argb >> 16) & 0xFF), g = Int((argb >> 8) & 0xFF), b = Int(argb & 0xFF)
            if r == 0 && g == 0 && b == 0 { return RGB(r: 0x3A / 255, g: 0x3A / 255, b: 0x44 / 255) }
            func lift(_ c: Int) -> Double {
                Double(min(max(Int(Double(c) + Double(170 - c) * 0.45), 40), 220)) / 255
            }
            return RGB(r: lift(r), g: lift(g), b: lift(b))
        }
    }
}
