import AVKit
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

enum Theme {
    static let background = Color(red: 0.035, green: 0.035, blue: 0.045)
    static let surface = Color.white.opacity(0.06)
    static let surfaceStrong = Color.white.opacity(0.11)
    static let stroke = Color.white.opacity(0.08)
    static let muted = Color.white.opacity(0.58)
    static let accent = Color(red: 0.98, green: 0.56, blue: 0.78)
    static let accent2 = Color(red: 0.56, green: 0.52, blue: 1.0)

    static var gradient: LinearGradient {
        LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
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
                            .font(.title3)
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
                        Theme.gradient
                        Text(String(name.first ?? "?").uppercased())
                            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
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
            Text(title).font(.title3.weight(.bold))
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(Theme.muted)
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
                Image(systemName: icon).font(.caption.weight(.bold)).foregroundStyle(iconColor)
            }
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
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
