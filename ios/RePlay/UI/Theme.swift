import AVKit
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

// Mochy's look: near-black, grey glass and white, in Inter, the font the Android app ships.
enum Theme {
    static let background = Color(red: 0.027, green: 0.027, blue: 0.031)
    static let surface = Color.white.opacity(0.07)
    static let surfaceStrong = Color.white.opacity(0.12)
    static let stroke = Color.white.opacity(0.09)
    static let muted = Color.white.opacity(0.6)
    /// section titles like "Recently Played"
    static let label = Color.white.opacity(0.69)
    static let accent = Color.white
    static let accent2 = Color(white: 0.78)
    /// the light pill on Home ("View →") and the ink on it
    static let pillFill = Color.white.opacity(0.64)
    static let pillInk = Color(red: 0.184, green: 0.184, blue: 0.184)
    /// how far everything sits in from the screen's edges on Home, like the Android app
    static let inset: CGFloat = 36

    static var gradient: LinearGradient {
        LinearGradient(colors: [Color(white: 0.96), Color(white: 0.82)], startPoint: .topLeading, endPoint: .bottomTrailing)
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

    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.05))
            .overlay {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        Image(systemName: "music.note")
                            .font(.inter(.title3))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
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
    var iconColor: Color = .white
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
        .foregroundStyle(filled ? Color.black : Color.white)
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
        view.activeTintColor = UIColor(Theme.accent)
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
