import SwiftUI
import UIKit

// Search in the Simple look: bright tiles, your past searches as a list; and the top result as one plain row.

struct SimpleRecents: View {
    let searches: [String]
    let faces: [String: URL]
    let open: (String) -> Void
    let forget: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(searches, id: \.self) { past in
                HStack(spacing: 12) {
                    Button { open(past) } label: {
                        HStack(spacing: 12) {
                            Group {
                                if let face = faces[past] {
                                    Artwork(url: face, corner: 8)
                                } else {
                                    Image(systemName: "clock").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.muted)
                                }
                            }
                            .frame(width: 44, height: 44)
                            Text(past).font(.inter(15, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    Button { forget(past) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 40, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Forget \(past)")
                }
                .frame(height: 54)
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, SearchSide.now)
        .padding(.trailing, 10)
    }
}

/// The picture in one bright colour: its dark parts stay dark and its light parts take the colour, the name at the foot.
struct SimpleMoodTile: View {
    let title: String
    /// YouTube's colour for the tile, as 0xAARRGGBB
    let argb: UInt32
    let cover: URL?

    /// YouTube's colour turned up until it's bright and plainly itself
    private var paint: Color {
        let raw = UIColor(red: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255, blue: CGFloat(argb & 0xFF) / 255, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        raw.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        // yellow and green look lighter than the rest at the same strength
        let light: CGFloat = hue > 0.11 && hue < 0.47 ? 0.72 : 0.84
        return Color(uiColor: raw.calm { s, _ in s < 0.08 ? (s, 0.55) : (min(max(s, 0.74), 0.94), light) })
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        paint
            .frame(height: 98)
            .overlay {
                if let cover {
                    // the tiles' covers are kept small; this one fills its tile
                    Artwork(url: Song.sized(cover.absoluteString, 480), corner: 0)
                        .grayscale(1)
                        .contrast(1.2)
                        .brightness(0.08)
                        .colorMultiply(paint)
                }
            }
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.5), .init(color: .black.opacity(0.34), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                Text(title)
                    .font(.inter(15, .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
            .contentShape(shape)
    }
}

/// how far Search sits in from the screen's edges
@MainActor
enum SearchSide {
    static var now: CGFloat { AppStyle.shared.isSimple(.search) ? 18 : 24 }
}

/// Search's name, with your past searches behind the round button
struct SimpleSearchHeader: View {
    let history: () -> Void

    var body: some View {
        HStack {
            Text("Search")
                .font(.inter(32, .bold))
                .tracking(-0.4)
                .foregroundStyle(Theme.ink)
            Spacer()
            Button {
                Haptics.tap()
                history()
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 36, height: 36)
                    .glassBubble(Circle(), fallback: Theme.surface)
                    .contentShape(Circle())
            }
            .buttonStyle(Pressable(scale: 0.9))
            .accessibilityLabel("Past searches")
        }
        .padding(.top, 8)
    }
}

/// Everything to browse: a chip for each kind with how many there are, and a few tiles of each until you pick one.
struct SimpleBrowse: View {
    let sections: [MoodSection]
    let surprising: Bool
    let surprise: () -> Void
    let open: (BrowseTarget) -> Void

    /// the section picked, nil for all of them
    @State private var picked: String?
    private var covers: MoodCovers { MoodCovers.shared }
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if !sections.isEmpty { chips }
            ForEach(sections.filter { picked == nil || $0.title == picked }) { section in
                let short = picked == nil && section.tiles.count > 6
                VStack(alignment: .leading, spacing: 0) {
                    SearchHeading(title: section.title, action: "\(section.tiles.count) See all ›",
                                  more: short ? { pick(section.title) } : nil)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(short ? Array(section.tiles.prefix(6)) : section.tiles) { mood in
                            tile(.mood(mood), mood.color)
                        }
                    }
                    .padding(.horizontal, SearchSide.now)
                }
            }
            if picked == nil { more }
        }
        .task(id: sections.count) {
            // the tiles you see first, then the rest
            let first = sections.flatMap { $0.tiles.prefix(6) }
            let rest = sections.flatMap { $0.tiles.dropFirst(6) }
            await covers.load([.charts, .newReleases] + (first + rest).map { BrowseTarget.mood($0) })
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", sections.reduce(0) { $0 + $1.tiles.count }, on: picked == nil) { pick(nil) }
                ForEach(sections) { section in
                    chip(section.title, section.tiles.count, on: picked == section.title) { pick(section.title) }
                }
            }
            .padding(.horizontal, SearchSide.now)
        }
    }

    private func chip(_ name: String, _ count: Int, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(name)
                Text("\(count)").opacity(0.55)
            }
            .font(.inter(13, .semibold))
            .foregroundStyle(on ? Theme.onInk : Theme.ink)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(on ? Theme.ink : Theme.ink.opacity(0.06)))
            .overlay(Capsule().strokeBorder(Theme.ink.opacity(on ? 0 : 0.12), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(Pressable(scale: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchHeading(title: "Explore")
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    tile(.charts, 0xFF4F6BED)
                    tile(.newReleases, 0xFFE0567F)
                }
                if !sections.isEmpty {
                    Button(action: surprise) {
                        HStack(spacing: 12) {
                            Image(systemName: "dice.fill").font(.system(size: 17, weight: .semibold)).frame(width: 30)
                            Text(surprising ? "Finding something…" : "Surprise me").font(.inter(15, .semibold))
                            Spacer(minLength: 0)
                            if surprising { ProgressView() } else { Image(systemName: "play.fill").font(.system(size: 14, weight: .bold)) }
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 56)
                        .background(Theme.surfaceStrong, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Pressable(scale: 0.98))
                }
            }
            .padding(.horizontal, SearchSide.now)
        }
    }

    private func pick(_ title: String?) {
        Haptics.tick()
        withAnimation(.easeOut(duration: 0.2)) { picked = title }
    }

    private func tile(_ target: BrowseTarget, _ argb: UInt32) -> some View {
        Button { open(target) } label: {
            SimpleMoodTile(title: target.title, argb: argb, cover: covers.covers[target]?.first)
        }
        .buttonStyle(Pressable(scale: 0.96))
    }
}

struct SimpleTopResult: View {
    let hero: SearchHero
    let open: () -> Void
    let play: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Artwork(url: hero.url, corner: 0)
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: hero.artist == nil ? 9 : 32, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(hero.title).font(.inter(17, .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                        Text(hero.kind).font(.inter(13, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            Button(action: play) {
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.onInk)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.ink))
            }
            .accessibilityLabel("Play")
        }
        .buttonStyle(Pressable(scale: 0.97))
    }
}
