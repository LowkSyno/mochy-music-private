import SwiftUI
import UIKit

// The app icons from the Android app: the Re:Play mark, its outline and the anime one, each ready-made or on a colour
// of your own. Each is an icon set in the app's pictures (IconMarkWhite, IconOutlineRed, …) made from Android's art.

enum AppIconFamily: String, CaseIterable, Identifiable {
    case mark = "Mark", outline = "Outline", anime = "Anime"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mark: "Re:Play"
        case .outline: "Outline"
        case .anime: "Anime"
        }
    }
}

/// a colour any family can sit on; pale ones take the outline's dark art
enum AppIconColour: String, CaseIterable, Identifiable {
    case red = "Red", orange = "Orange", yellow = "Yellow", green = "Green", teal = "Teal", sky = "Sky"
    case blue = "Blue", indigo = "Indigo", purple = "Purple", pink = "Pink", graphite = "Graphite", cream = "Cream"

    var id: String { rawValue }

    var hex: String {
        switch self {
        case .red: "#E5484D"
        case .orange: "#F76B15"
        case .yellow: "#FFC53D"
        case .green: "#46A758"
        case .teal: "#12A594"
        case .sky: "#68DDFD"
        case .blue: "#0090FF"
        case .indigo: "#3E63DD"
        case .purple: "#8E4EC6"
        case .pink: "#E93D82"
        case .graphite: "#2E3135"
        case .cream: "#F1E7D0"
        }
    }

    var pale: Bool { self == .yellow || self == .sky || self == .cream }
}

struct AppIconChoice: Identifiable, Hashable {
    /// the icon set's name; nil is the main icon
    let iconName: String?
    let label: String
    let family: AppIconFamily
    let background: String
    /// a finished picture for the picker, for icons that aren't art on a plain colour
    var picture: String? = nil

    var id: String { iconName ?? "default" }

    /// the see-through art drawn on the background in the picker
    var art: String {
        switch family {
        case .mark: "iconArtMark"
        case .anime: "iconArtAnime"
        case .outline: Self.isPale(background) ? "iconArtOutlineDark" : "iconArtOutline"
        }
    }

    private static func isPale(_ hex: String) -> Bool {
        ["#D9D9D9", "#FFC53D", "#68DDFD", "#F1E7D0"].contains(hex)
    }

    static let presets: [AppIconChoice] = [
        .init(iconName: nil, label: "Default", family: .mark, background: "#1A1A1A"),
        .init(iconName: "IconMarkWhite", label: "White", family: .mark, background: "#D9D9D9"),
        .init(iconName: "IconMarkBlack", label: "Black", family: .mark, background: "#000000"),
        .init(iconName: "IconMarkMaterial", label: "Material", family: .mark, background: "#4E7D55"),
        .init(iconName: "IconOutline", label: "Outline", family: .outline, background: "#1A1A1A"),
        .init(iconName: "IconOutlineWhite", label: "White", family: .outline, background: "#D9D9D9"),
        .init(iconName: "IconOutlineBlack", label: "Black", family: .outline, background: "#000000"),
        .init(iconName: "IconOutlineMaterial", label: "Material", family: .outline, background: "#4E7D55"),
        .init(iconName: "IconAnimeWhite", label: "White", family: .anime, background: "#D9D9D9"),
        .init(iconName: "IconAnimeDark", label: "Dark", family: .anime, background: "#000000"),
        .init(iconName: "IconAnimeMaterial", label: "Material", family: .anime, background: "#4E7D55"),
    ]

    /// here for Christmas only, see ChristmasDrop
    static let christmas: [AppIconChoice] = [
        festive("Santa", "Santa", .mark),
        festive("Snowfall", "Snowfall", .mark),
        festive("CandyCane", "Candy cane", .outline),
        festive("Lights", "Lights", .mark),
        festive("Anime", "Anime Santa", .anime),
    ]

    private static func festive(_ name: String, _ label: String, _ family: AppIconFamily) -> AppIconChoice {
        .init(iconName: "IconXmas\(name)", label: label, family: family, background: "#A80F1F", picture: "iconArtXmas\(name)")
    }

    static func custom(_ family: AppIconFamily, _ colour: AppIconColour) -> AppIconChoice {
        .init(iconName: "Icon\(family.rawValue)\(colour.rawValue)", label: colour.rawValue, family: family, background: colour.hex)
    }
}

/// the icon as the picker shows it
struct AppIconPreview: View {
    let choice: AppIconChoice
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Color(hexString: choice.background)
            Image(choice.picture ?? choice.art)
                .resizable()
                .scaledToFit()
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous).strokeBorder(Theme.ink.opacity(0.1), lineWidth: 1))
    }
}

/// Settings → Customisation → App icon: the ready-made ones by family, then a family on a colour of your own
struct AppIconPicker: View {
    @State private var current: String? = UIApplication.shared.alternateIconName
    @State private var family: AppIconFamily = .mark

    var body: some View {
        SettingsPage(title: "App icon", searchable: false) {
            VStack(alignment: .leading, spacing: 22) {
                let christmas = ChristmasDrop.shared.icons
                if !christmas.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        row("Christmas", christmas)
                        Text(ChristmasDrop.note)
                            .font(.inter(12, .medium))
                            .foregroundStyle(SettingsLook.path)
                    }
                }
                ForEach(AppIconFamily.allCases) { family in
                    row(family.title, AppIconChoice.presets.filter { $0.family == family })
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("On your colour")
                        .font(.inter(15, .bold))
                        .foregroundStyle(Theme.ink)
                    Picker("Icon", selection: $family) {
                        ForEach(AppIconFamily.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 16) {
                        ForEach(AppIconColour.allCases) { colour in
                            tile(AppIconChoice.custom(family, colour))
                        }
                    }
                }
                Text("iOS asks to confirm the change with a little message, that's normal.")
                    .font(.inter(13, .medium))
                    .foregroundStyle(SettingsLook.path)
            }
            .padding(.bottom, 24)
        }
    }

    private func row(_ title: String, _ choices: [AppIconChoice]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.inter(15, .bold))
                .foregroundStyle(Theme.ink)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(choices) { tile($0) }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func tile(_ choice: AppIconChoice) -> some View {
        let on = choice.iconName == current
        return Button { set(choice) } label: {
            VStack(spacing: 8) {
                AppIconPreview(choice: choice, size: 64)
                    .overlay(RoundedRectangle(cornerRadius: 64 * 0.225 + 4, style: .continuous)
                        .strokeBorder(Theme.ink.opacity(on ? 0.95 : 0), lineWidth: 2)
                        .padding(-4))
                    .scaleEffect(on ? 1.04 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: on)
                Text(choice.label)
                    .font(.inter(12, on ? .bold : .medium))
                    .foregroundStyle(Theme.ink.opacity(on ? 1 : 0.6))
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(choice.family.title) icon, \(choice.label)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func set(_ choice: AppIconChoice) {
        guard UIApplication.shared.supportsAlternateIcons, choice.iconName != current else { return }
        Haptics.tap()
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(choice.iconName)
                current = choice.iconName
                if AppIconChoice.christmas.contains(choice) { ChristmasDrop.shared.keep(choice.id) }
            } catch {
                Toaster.shared.show("Icon not changed", detail: "iOS said no, try again in a moment", icon: "app.badge")
            }
        }
    }
}
