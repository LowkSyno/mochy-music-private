import SwiftUI
import UIKit

// Act 2 on iPhone: how a dressed-up album page draws its artwork and effects, shared by the album page and the
// ReEditor's preview, like Android's AlbumPageExtras.kt and CoverFx.

/// the colours and font the album page's text uses, set by the page from its look
struct AlbumInk {
    var primary: Color?
    var secondary: Color?
    var bodyFont: String?
    var rows: AlbumLook.RowStyle = .covers
    var hideStars = false
}

private struct AlbumInkKey: EnvironmentKey {
    static let defaultValue = AlbumInk()
}

extension EnvironmentValues {
    var albumInk: AlbumInk {
        get { self[AlbumInkKey.self] }
        set { self[AlbumInkKey.self] = newValue }
    }
}

extension AlbumLook {
    var primaryColor: Color? { primary.map { Color(argb: $0) } }
    var secondaryColor: Color? { secondary.map { Color(argb: $0) } }
    var tertiaryColor: Color? { tertiary.map { Color(argb: $0) } }
    var lyricsColor: Color? { lyrics.map { Color(argb: $0) } }
    var backgroundColor: Color? { background.map { Color(argb: $0) } }
    var tintColor: Color? { tint.map { Color(argb: $0) } }
    var ink: AlbumInk { AlbumInk(primary: primaryColor, secondary: secondaryColor, bodyFont: bodyFont, rows: rowStyle, hideStars: hideStars) }

    /// the page's bottom fade: where it starts and how long it is, from `blend`
    var fadeStops: (start: Double, mid: Double) {
        let start = 0.7 - 0.36 * blend
        return (start, min(start + 0.16 + 0.12 * blend, 0.97))
    }
}

/// your own artwork for the page: a still, a GIF, a YouTube clip or a song's moving cover loop, cropped to fill or shown
/// whole on a soft blurred copy of itself
struct ReArtwork: View {
    let look: AlbumLook

    private var extras: AlbumExtras { AlbumExtras.shared }

    var body: some View {
        if let id = look.artVideo {
            if look.artFill {
                ReClipLayer(videoId: id, fill: true)
            } else {
                ZStack {
                    AsyncImage(url: ReClipStreams.still(id)) { phase in
                        if case .success(let image) = phase { image.resizable().scaledToFill() } else { Color.black }
                    }
                    .scaleEffect(1.3)
                    .blur(radius: 30)
                    ReClipLayer(videoId: id, fill: false)
                }
            }
        } else if let song = look.artLoop {
            ReLoopArt(song: song, fill: true)
        } else if look.artMoving, let data = extras.mediaData(look.artFile) {
            if look.artFill {
                AnimatedPicture(data: data, key: "art-\(look.artFile ?? "")")
            } else {
                ZStack {
                    AnimatedPicture(data: data, key: "art-bg-\(look.artFile ?? "")")
                        .scaleEffect(1.3)
                        .blur(radius: 30)
                    AnimatedPicture(data: data, key: "art-fit-\(look.artFile ?? "")", fill: false)
                }
            }
        } else if let picture = extras.picture(look.artFile) {
            if look.artFill {
                Image(uiImage: picture).resizable().scaledToFill()
            } else {
                ZStack {
                    Image(uiImage: picture).resizable().scaledToFill()
                        .scaleEffect(1.3)
                        .blur(radius: 30)
                    Image(uiImage: picture).resizable().scaledToFit()
                }
            }
        } else {
            Color.white.opacity(0.04)
        }
    }
}

/// the artwork effects laid over it: tint, vignette and film grain
struct ReEffects: View {
    let look: AlbumLook

    var body: some View {
        ZStack {
            if let tint = look.tintColor {
                tint.opacity(look.tintAmount).blendMode(.color)
            }
            if look.vignette > 0 {
                RadialGradient(colors: [.clear, .black.opacity(0.85 * look.vignette)], center: .center, startRadius: 60, endRadius: 420)
            }
            if look.grain > 0 {
                FilmGrain()
                    .opacity(0.5 * look.grain)
                    .blendMode(.overlay)
            }
        }
        .allowsHitTesting(false)
    }
}

/// a tile of fine noise, made once, laid over the artwork like film grain
struct FilmGrain: View {
    private static let tile: UIImage = {
        let side = 128
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            var rng = SystemRandomNumberGenerator()
            for y in 0..<side {
                for x in 0..<side {
                    let v = CGFloat(UInt8.random(in: 0...255, using: &rng)) / 255
                    UIColor(white: v, alpha: 1).setFill()
                    ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }()

    var body: some View {
        Image(uiImage: Self.tile)
            .resizable(resizingMode: .tile)
            .interpolation(.none)
    }
}

/// a slow zoom and pan over the artwork, back and forth; smooth mode keeps it still
struct ReDrift: ViewModifier {
    let on: Bool
    @AppStorage(SmoothMode.key) private var smoothMode = false
    @State private var moved = false

    func body(content: Content) -> some View {
        let live = on && !smoothMode
        content
            .scaleEffect(live && moved ? 1.12 : (live ? 1.02 : 1))
            .offset(x: live && moved ? -14 : 0, y: live && moved ? -8 : 0)
            .animation(live ? .easeInOut(duration: 14).repeatForever(autoreverses: true) : .default, value: moved)
            .onAppear { moved = live }
            .onChange(of: live) { _, now in moved = now }
    }
}

extension View {
    func reDrift(_ on: Bool) -> some View { modifier(ReDrift(on: on)) }
}

/// Frame: a logo (picture, GIF or clip) cropped into a thin band, straight or slanted like a game's cut-in. Zoom and
/// the two position sliders pick which part of the logo shows through.
struct ReCutIn<Content: View>: View {
    let look: AlbumLook
    let height: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        let band = height * min(max(look.frameThickness, 0.25), 1)
        let zoom = min(max(look.frameZoom, 1), 3)
        let slant = look.logoFrame == .slant
        GeometryReader { geo in
            let width = geo.size.width
            content()
                .frame(width: width, height: height)
                .scaleEffect(zoom)
                // -1 shows the left (or top) edge, 1 the right (or bottom)
                .offset(x: -look.frameX * width * (zoom - 1) / 2, y: -look.frameY * height * zoom / 2)
                .frame(width: width, height: band)
                .clipShape(ReStripShape(slant: slant))
        }
        .frame(height: band)
        .overlay(ReStripShape(slant: slant).stroke(Color.white.opacity(0.55), lineWidth: 1.5))
    }
}

/// the cut-in's outline: a plain band, or one leaning forward
struct ReStripShape: Shape {
    let slant: Bool

    func path(in rect: CGRect) -> Path {
        let lean = slant ? min(rect.height * 0.7, rect.width * 0.2) : 0
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + lean, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - lean, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
