import AVKit
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

// Mochy's look: near-black, grey glass and white, in Inter, the font the Android app ships. On a page drawn light
// (Look.swift) each colour turns over to Android's light one: silver paper, white cards, near-black ink. Everywhere
// else they're exactly the dark ones they always were.
enum Theme {
    /// the page, from the app theme (Settings → Customisation → Theme); reading it here keeps pages in step when it changes
    static var background: Color {
        let palette = AppTheme.shared.palette
        return Color.look(palette.night, palette.paper)
    }
    static let surface = Color.look(UIColor(white: 1, alpha: 0.07), UIColor(white: 1, alpha: 0.92))
    static let surfaceStrong = Color.look(UIColor(white: 1, alpha: 0.12), LightUi.soft)
    static let stroke = Color.look(UIColor(white: 1, alpha: 0.09), UIColor(white: 0, alpha: 0.07))
    static let muted = Color.look(UIColor(white: 1, alpha: 0.6), LightUi.muted)
    /// section titles like "Recently Played"
    static let label = Color.look(UIColor(white: 1, alpha: 0.69), LightUi.ink.withAlphaComponent(0.72))
    static var accent: Color {
        let palette = AppTheme.shared.palette
        return Color.look(palette.glow, palette.ink)
    }
    static let accent2 = Color.look(UIColor(white: 0.78, alpha: 1), UIColor(red: 0x3A / 255, green: 0x3A / 255, blue: 0x40 / 255, alpha: 1))
    /// writing and icons on the page: white on the dark, near-black on the light
    static let ink = Color.look(.white, LightUi.ink)
    /// writing on something filled with ink or the gradient: black on the dark's white pills, white on the light's black ones
    static let onInk = Color.look(.black, .white)
    /// the light pill on Home ("View →") and the ink on it
    static let pillFill = Color.look(UIColor(white: 1, alpha: 0.64), LightUi.ink)
    static let pillInk = Color.look(UIColor(red: 0.184, green: 0.184, blue: 0.184, alpha: 1), .white)
    /// how far everything sits in from the screen's edges on Home, like the Android app
    static let inset: CGFloat = 36

    static var gradient: LinearGradient {
        LinearGradient(colors: [.look(UIColor(white: 0.96, alpha: 1), UIColor(red: 0x2A / 255, green: 0x2A / 255, blue: 0x2E / 255, alpha: 1)),
                                .look(UIColor(white: 0.82, alpha: 1), LightUi.ink)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func statusColor(_ status: String) -> Color {
        switch status {
        case "online": return .green
        case "idle": return .yellow
        case "dnd": return .red
        default: return .gray
        }
    }
}

/// A cover from the internet with a soft placeholder while it loads.
struct Artwork: View {
    let url: URL?
    var corner: CGFloat = 10
    /// shown when none of the cover's own addresses work
    var spare: URL? = nil

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    /// the cover the picture on show belongs to, and the size it was fetched in
    @State private var shown: (url: URL?, step: Int) = (nil, 0)
    /// the size this one is really drawn at; 0 until it's laid out
    @State private var step = 0

    private struct Want: Equatable {
        var url: URL?
        var step: Int
    }

    var body: some View {
        let dots = scale
        Rectangle()
            .fill(Theme.ink.opacity(0.05))
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
                } else {
                    Image(systemName: "music.note")
                        .font(.inter(.title3))
                        .foregroundStyle(Theme.muted)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            // our own loader instead of AsyncImage: covers are kept in memory, the same cover isn't fetched twice at
            // once, and a cover that fails (or got cancelled by scrolling) is tried again instead of staying blank
            .onGeometryChange(for: Int.self) { Song.coverStep(Double(max($0.size.width, $0.size.height) * dots)) } action: { step = $0 }
            .task(id: Want(url: url, step: step)) { await load() }
    }

    /// fetched in the size it's drawn at: sharp when it's big, light when it's a small row
    private func load() async {
        guard let url else {
            image = nil
            shown = (nil, 0)
            return
        }
        let same = shown.url == url && image != nil
        // made smaller: what's there is more than sharp enough
        if same, shown.step >= step { return }
        let links = Song.covers(for: url, step: step) + [spare].compactMap { $0 == url ? nil : $0 }
        if step > 0, let sharp = links.first, let cached = ArtCache.shared.cached(sharp) {
            image = cached
            shown = (url, step)
            return
        }
        // something to look at meanwhile
        if !same { image = ArtCache.shared.cached(url) }
        guard step > 0 else { return }
        for (place, link) in links.enumerated() {
            // the last one is tried again if it fails; a sharper one that isn't there is simply left out
            let loaded = await ArtCache.shared.image(for: link, tries: place == links.count - 1 ? 3 : 1)
            guard !Task.isCancelled else { return }
            guard let loaded else { continue }
            withAnimation(.easeOut(duration: 0.2)) { image = loaded }
            shown = (url, step)
            return
        }
    }
}

/// Covers in memory and on disk (URLCache), one download per cover however many rows show it, three tries each.
final class ArtCache: @unchecked Sendable {
    static let shared = ArtCache()

    private let memory = NSCache<NSURL, UIImage>()
    private let lock = NSLock()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache.shared
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 15
        config.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: config)
    }()

    init() {
        memory.countLimit = 400
        memory.totalCostLimit = 140 * 1024 * 1024
    }

    func cached(_ url: URL) -> UIImage? { memory.object(forKey: url as NSURL) }

    func image(for url: URL, tries: Int = 3) async -> UIImage? {
        if let hit = cached(url) { return hit }
        let task: Task<UIImage?, Never>
        lock.lock()
        if let running = inFlight[url] {
            task = running
        } else {
            task = Task.detached(priority: .userInitiated) { [session] in
                for attempt in 0..<tries {
                    if attempt > 0 { try? await Task.sleep(nanoseconds: UInt64(attempt) * 700_000_000) }
                    guard let reply = try? await session.data(from: url) else { continue }
                    let status = (reply.1 as? HTTPURLResponse)?.statusCode ?? 200
                    guard status < 400, let picture = UIImage(data: reply.0) else { continue }
                    // decoded here, off the main thread, so scrolling doesn't stutter when it shows
                    return picture.preparingForDisplay() ?? picture
                }
                return nil
            }
            inFlight[url] = task
        }
        lock.unlock()
        let result = await task.value
        lock.lock()
        inFlight[url] = nil
        lock.unlock()
        if let result {
            let cost = Int(result.size.width * result.size.height * result.scale * result.scale * 4)
            memory.setObject(result, forKey: url as NSURL, cost: cost)
        }
        return result
    }
}

/// A round profile picture with an optional status dot.
struct Avatar: View {
    let name: String
    let data: Data?
    var size: CGFloat = 44
    var status: String? = nil

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let data, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    ZStack {
                        Color(white: 0.24)
                        Text(String(name.first ?? "?").uppercased())
                            .font(.inter(size * 0.42, .bold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            if let status {
                Circle()
                    .fill(Theme.statusColor(status))
                    .frame(width: size * 0.28, height: size * 0.28)
                    .overlay(Circle().stroke(Theme.background, lineWidth: max(2, size * 0.06)))
            }
        }
    }
}

/// Buttons that squish a little when pressed.
struct Pressable: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.inter(.title3, .bold))
            if let subtitle {
                Text(subtitle).font(.inter(.subheadline)).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Three bouncing bars: "this is playing".
struct EqualizerBars: View {
    var color: Color = Theme.accent
    var animating = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animating)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill(color)
                        .frame(width: 3, height: animating ? 4 + 10 * abs(sin(t * (3.1 + Double(i) * 0.9) + Double(i))) : 5)
                }
            }
            .frame(height: 14, alignment: .bottom)
        }
    }
}

struct Pill: View {
    let title: String
    var icon: String? = nil
    var iconColor: Color = Theme.ink
    var filled = false

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.inter(.caption, .bold)).foregroundStyle(iconColor)
            }
            Text(title).font(.inter(.subheadline, .semibold)).lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .foregroundStyle(filled ? Theme.onInk : Theme.ink)
        .background {
            if filled {
                Capsule().fill(Theme.gradient)
            } else {
                Capsule().fill(Theme.surfaceStrong)
            }
        }
    }
}

extension View {
    /// the soft glassy card used all over the app
    func card(_ corner: CGFloat = 20) -> some View {
        background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
    }
}

/// The AirPlay button (speakers, TVs, AirPods).
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        // the player is always dark, so the lit icon is always white
        view.activeTintColor = .white
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

enum QRCode {
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

extension UIImage {
    /// a centered square copy, for profile pictures
    func squareThumbnail(_ side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { _ in
            let scale = max(side / size.width, side / size.height)
            let w = size.width * scale, h = size.height * scale
            draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
    }
}

extension Bundle {
    var versionText: String {
        let short = infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "0"
        return "\(short) (\(build))"
    }
}

enum Device {
    /// e.g. "iPhone16,2"
    static var model: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }

    @MainActor static var summary: String {
        "\(model) • iOS \(UIDevice.current.systemVersion)"
    }
}

// MARK: - Inter

/// Inter's weights, by the names iOS knows the bundled files under
enum Inter {
    static func name(_ weight: Font.Weight) -> String {
        switch weight {
        case .black, .heavy: return "Inter24pt-ExtraBold"
        case .bold: return "Inter24pt-Bold"
        case .semibold: return "Inter24pt-SemiBold"
        case .medium: return "Inter24pt-Medium"
        case .light, .thin, .ultraLight: return "Inter24pt-Light"
        default: return "Inter24pt-Regular"
        }
    }

    /// iOS's text sizes, so Inter grows with the phone's text size setting like the system font does
    static func metrics(_ style: Font.TextStyle) -> (size: CGFloat, weight: Font.Weight) {
        switch style {
        case .largeTitle: return (34, .bold)
        case .title: return (28, .bold)
        case .title2: return (22, .regular)
        case .title3: return (20, .regular)
        case .headline: return (17, .semibold)
        case .subheadline: return (15, .regular)
        case .callout: return (16, .regular)
        case .footnote: return (13, .regular)
        case .caption: return (12, .regular)
        case .caption2: return (11, .regular)
        default: return (17, .regular)
        }
    }

    /// the navigation bars' titles in Inter too
    static func styleBars() {
        let bar = UINavigationBarAppearance()
        bar.configureWithTransparentBackground()
        if let big = UIFont(name: name(.bold), size: 34) {
            bar.largeTitleTextAttributes = [.font: big, .foregroundColor: UIColor.white, .kern: -1.2]
        }
        if let small = UIFont(name: name(.semibold), size: 17) {
            bar.titleTextAttributes = [.font: small, .foregroundColor: UIColor.white]
        }
        let scrolled = UINavigationBarAppearance()
        scrolled.configureWithDefaultBackground()
        scrolled.largeTitleTextAttributes = bar.largeTitleTextAttributes
        scrolled.titleTextAttributes = bar.titleTextAttributes
        UINavigationBar.appearance().standardAppearance = scrolled
        UINavigationBar.appearance().compactAppearance = scrolled
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        // Mochy's own bar floats over the app instead
        UITabBar.appearance().isHidden = true
    }
}

extension Font {
    /// Inter at a text style's size, scaling with the phone's text size
    static func inter(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        let m = Inter.metrics(style)
        return .custom(Inter.name(weight ?? m.weight), size: m.size, relativeTo: style)
    }

    /// Inter at an exact size
    static func inter(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(Inter.name(weight), size: size, relativeTo: .body)
    }
}
