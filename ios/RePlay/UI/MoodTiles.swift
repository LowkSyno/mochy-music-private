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

/// A Browse tile drawn like Mochy's: YouTube's colour fading across a dark tile, with two covers leaning on each other at the right.
struct MoodTileView: View {
    let title: String
    /// YouTube's colour for the tile, as 0xAARRGGBB
    let color: UInt32
    let covers: [URL]

    @State private var textWidth: CGFloat = 0
    @Environment(\.colorScheme) private var scheme

    private static let height: CGFloat = 76

    var body: some View {
        let tint = RGB.moodTint(color)
        // a white tile on a light Search, like Android's, the colour washed over it the same way
        let base = scheme == .light ? RGB.paperTile : RGB.tile
        let start = base.mix(tint, 0.55)
        let end = base.mix(tint, 0.16)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                LinearGradient(colors: [start.color, end.color], startPoint: .leading, endPoint: .trailing)
                ZStack(alignment: .leading) {
                    cover(covers[safe: 1], size: 44)
                        .rotationEffect(.degrees(-24))
                        .offset(x: -2, y: 2)
                    cover(covers[safe: 0], size: 48)
                        .rotationEffect(.degrees(-6))
                        .offset(x: 28, y: 13)
                }
                .frame(width: 84, height: Self.height, alignment: .leading)
                .padding(.trailing, 2)
                .frame(maxWidth: .infinity, alignment: .trailing)
                veil(width: geo.size.width, start: start, end: end)
                Text(title)
                    .font(.inter(15, .semibold))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .background(
                        GeometryReader { text in
                            Color.clear
                                .onAppear { textWidth = text.size.width }
                                .onChange(of: text.size.width) { _, width in textWidth = width }
                        }
                    )
                    .padding(.leading, 14)
                    .padding(.trailing, 70)
            }
        }
        .frame(height: Self.height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func cover(_ url: URL?, size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.look(UIColor(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1F / 255, alpha: 1),
                             UIColor(red: 0xED / 255, green: 0xED / 255, blue: 0xF1 / 255, alpha: 1)))
            .overlay {
                if let url {
                    AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
                        if case .success(let image) = phase {
                            image.resizable().scaledToFill()
                        }
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    /// when a long title runs into the covers, the tile's colour washes over them behind the text
    @ViewBuilder
    private func veil(width w: CGFloat, start: RGB, end: RGB) -> some View {
        let textEnd = 14 + textWidth
        let coverLeft = w - 92.5
        if w > 1, textWidth > 0, textEnd > coverLeft - 4 {
            let solidEnd = min(max(textEnd - 22, 0), max(w - 84, 0))
            let maxFade = max(w - 14, solidEnd)
            let fadeEnd = min(solidEnd + 70, maxFade)
            let span = max(fadeEnd - solidEnd, 1)
            let stops: [Gradient.Stop] = [.init(color: start.color, location: 0)] + (0..<8).map { i -> Gradient.Stop in
                let u = CGFloat(i) / 7
                let eased = u * u * u * (u * (6 * u - 15) + 10)
                let pos = min(max((solidEnd + span * u) / w, 0), 1)
                return .init(color: start.mix(end, pos).color.opacity(1 - eased), location: pos)
            }
            LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
                .allowsHitTesting(false)
        }
    }

    struct RGB {
        var r: Double, g: Double, b: Double

        /// Mochy's tile grey, #121214
        static let tile = RGB(r: 0x12 / 255, g: 0x12 / 255, b: 0x14 / 255)
        /// the light tile, white
        static let paperTile = RGB(r: 1, g: 1, b: 1)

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

/// A Search section title with a thin line under it, like "Moods & moments" on Android.
struct SearchSectionTitle: View {
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.inter(22, .bold))
                .tracking(-0.9)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Rectangle()
                .fill(Color.look(UIColor(red: 0x23 / 255, green: 0x23 / 255, blue: 0x26 / 255, alpha: 1), LightUi.line))
                .frame(height: 1)
                .padding(.top, 12)
        }
        .padding(.bottom, 19)
    }
}
