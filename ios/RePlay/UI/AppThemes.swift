import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// App themes (Settings → Customisation → Theme): the page colour and the accent across the app, in both light and dark.
/// Mochy's own grey is the default. "Match the song" tints the app from the cover that's playing.
@Observable
final class AppTheme {
    static let shared = AppTheme()
    static let key = "rp.theme"

    enum Preset: String, CaseIterable, Identifiable {
        case mochy, oled, midnight, ocean, sunset, rose, matcha, lavender, song
        var id: String { rawValue }

        var label: String {
            switch self {
            case .mochy: return "Re:Play"
            case .oled: return "OLED"
            case .midnight: return "Midnight"
            case .ocean: return "Ocean"
            case .sunset: return "Sunset"
            case .rose: return "Rose"
            case .matcha: return "Matcha"
            case .lavender: return "Lavender"
            case .song: return "The song"
            }
        }
    }

    struct Palette {
        /// the page on dark and on light
        var night: UIColor
        var paper: UIColor
        /// buttons, switches and highlights on dark and on light
        var glow: UIColor
        var ink: UIColor
    }

    private(set) var preset: Preset
    /// the playing cover's colour, for "The song"
    private(set) var songColor: UIColor?

    private init() {
        preset = Preset(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .mochy
    }

    func set(_ preset: Preset) {
        self.preset = preset
        UserDefaults.standard.set(preset.rawValue, forKey: Self.key)
    }

    var palette: Palette { Self.palette(for: preset, song: songColor) }

    static func palette(for preset: Preset, song: UIColor? = nil) -> Palette {
        func hex(_ value: UInt32) -> UIColor {
            UIColor(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                    blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        }
        let mochyNight = UIColor(red: 0.027, green: 0.027, blue: 0.031, alpha: 1)
        switch preset {
        case .mochy: return Palette(night: mochyNight, paper: LightUi.paper, glow: .white, ink: LightUi.ink)
        case .oled: return Palette(night: .black, paper: .white, glow: .white, ink: .black)
        case .midnight: return Palette(night: hex(0x0A0E1C), paper: hex(0xEEF0F8), glow: hex(0x9DB2FF), ink: hex(0x2C47CF))
        case .ocean: return Palette(night: hex(0x05141A), paper: hex(0xEAF4F6), glow: hex(0x6FD8E3), ink: hex(0x0B7480))
        case .sunset: return Palette(night: hex(0x170C08), paper: hex(0xFBF0EA), glow: hex(0xFF9E68), ink: hex(0xC9501A))
        case .rose: return Palette(night: hex(0x16080E), paper: hex(0xFAEEF2), glow: hex(0xFF94B6), ink: hex(0xB8175A))
        case .matcha: return Palette(night: hex(0x0A110A), paper: hex(0xEEF4EA), glow: hex(0xAEDD93), ink: hex(0x3A7524))
        case .lavender: return Palette(night: hex(0x100C19), paper: hex(0xF3EFFA), glow: hex(0xC8ADFF), ink: hex(0x6339CC))
        case .song:
            guard let song else { return palette(for: .mochy) }
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            song.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            let sat = min(s, 0.75)
            return Palette(night: UIColor(hue: h, saturation: sat * 0.8, brightness: 0.09, alpha: 1),
                           paper: UIColor(hue: h, saturation: sat * 0.12, brightness: 0.96, alpha: 1),
                           glow: UIColor(hue: h, saturation: max(sat * 0.6, 0.25), brightness: 0.95, alpha: 1),
                           ink: UIColor(hue: h, saturation: max(sat, 0.5), brightness: 0.45, alpha: 1))
        }
    }

    /// the player calls this with every new cover; only "The song" uses it
    func coverChanged(_ image: UIImage?) {
        guard let image else { return }
        Task.detached(priority: .utility) {
            let color = AppTheme.average(of: image)
            await MainActor.run {
                AppTheme.shared.songColor = color
            }
        }
    }

    /// the cover's colour: its average, pushed a little brighter and stronger so a dark cover still has a hue
    static func average(of image: UIImage) -> UIColor? {
        guard let input = CIImage(image: image) else { return nil }
        let filter = CIFilter.areaAverage()
        filter.inputImage = input
        filter.extent = input.extent
        guard let output = filter.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(output, toBitmap: &pixel, rowBytes: 4,
                                                                   bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                                                                   format: .RGBA8, colorSpace: nil)
        let color = UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return UIColor(hue: h, saturation: min(s * 1.4, 1), brightness: max(b, 0.5), alpha: 1)
    }
}

/// Settings → Customisation → Theme: a swatch for each theme, the picked one ringed
struct ThemePickerCard: View {
    private var theme: AppTheme { AppTheme.shared }

    var body: some View {
        SettingsGroupCard(label: "Theme", note: "Colours the pages and buttons across the app, in light and dark. \"The song\" follows the cover that's playing.") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(AppTheme.Preset.allCases) { preset in
                        swatch(preset)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        }
    }

    private func swatch(_ preset: AppTheme.Preset) -> some View {
        let palette = AppTheme.palette(for: preset, song: theme.songColor)
        let picked = theme.preset == preset
        return Button {
            Haptics.tap()
            withAnimation(.easeInOut(duration: 0.35)) { theme.set(preset) }
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    Circle().fill(Color(uiColor: palette.night))
                    if preset == .song {
                        Circle()
                            .fill(AngularGradient(colors: [.pink, .orange, .yellow, .green, .cyan, .purple, .pink], center: .center))
                            .padding(12)
                    } else {
                        Circle().fill(Color(uiColor: palette.glow)).padding(14)
                    }
                }
                .frame(width: 52, height: 52)
                .overlay(Circle().strokeBorder(Theme.ink.opacity(picked ? 0.9 : 0.15), lineWidth: picked ? 2.5 : 1))
                Text(preset.label)
                    .font(.inter(11, picked ? .semibold : .medium))
                    .foregroundStyle(Theme.ink.opacity(picked ? 1 : 0.6))
            }
        }
        .buttonStyle(Pressable(scale: 0.9))
        .accessibilityLabel("\(preset.label) theme")
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}
