import SwiftUI
import UIKit

// The Christmas drop: five app icons and four moving banners that are only here from December 1 to January 7.
// Whatever you put on in that time is yours to keep and stays in the pickers afterwards.

@MainActor
@Observable
final class ChristmasDrop {
    static let shared = ChristmasDrop()

    private static let key = "rp.christmas.kept"
    /// the icons and banners used while they were here
    private(set) var kept: Set<String>

    private init() {
        kept = Set(UserDefaults.standard.stringArray(forKey: Self.key) ?? [])
    }

    static var live: Bool {
        let day = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: Date())
        return day.month == 12 || (day.month == 1 && (day.day ?? 31) <= 7)
    }

    func shows(_ id: String) -> Bool { Self.live || kept.contains(id) }

    func keep(_ id: String) {
        guard kept.insert(id).inserted else { return }
        UserDefaults.standard.set(kept.sorted(), forKey: Self.key)
    }

    var icons: [AppIconChoice] { AppIconChoice.christmas.filter { shows($0.id) } }
    var banners: [ChristmasBanner] { ChristmasBanner.allCases.filter { shows($0.asset) } }

    static var note: String {
        live ? "Only here until January 7. Put one on and it's yours to keep." : "The ones you kept from Christmas."
    }
}

enum ChristmasBanner: String, CaseIterable, Identifiable {
    case snowyNight = "SnowyNight", fairyLights = "FairyLights", northernLights = "NorthernLights", candyCane = "CandyCane"

    var id: String { rawValue }
    /// the moving picture, in the app's assets
    var asset: String { "xmasBanner\(rawValue)" }
    /// its first frame, for the picker
    var still: String { "xmasStill\(rawValue)" }

    var title: String {
        switch self {
        case .snowyNight: "Snowy night"
        case .fairyLights: "Fairy lights"
        case .northernLights: "Northern lights"
        case .candyCane: "Candy cane"
        }
    }
}

/// a row of the Christmas banners; tapping one puts it on, and Remove banner brings your own back
struct ChristmasBannerRow: View {
    var ink: Color = Theme.ink

    private var media: ProfileMedia { ProfileMedia.shared }

    var body: some View {
        let banners = ChristmasDrop.shared.banners
        if !banners.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "snowflake").font(.system(size: 13, weight: .bold))
                    Text("Christmas").font(.inter(15, .bold))
                }
                .foregroundStyle(ink)
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(banners) { tile($0) }
                    }
                    .padding(4)
                }
                .scrollIndicators(.hidden)
                Text(ChristmasDrop.note)
                    .font(.inter(12, .medium))
                    .foregroundStyle(ink.opacity(0.55))
            }
        }
    }

    private func tile(_ banner: ChristmasBanner) -> some View {
        let on = media.holiday == banner.asset
        return Button {
            Haptics.tap()
            wear(banner)
        } label: {
            VStack(spacing: 7) {
                Image(banner.still)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 160, height: 70)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .strokeBorder(ink.opacity(on ? 0.95 : 0), lineWidth: 2)
                        .padding(-3))
                Text(banner.title)
                    .font(.inter(12, on ? .bold : .medium))
                    .foregroundStyle(ink.opacity(on ? 1 : 0.6))
            }
        }
        .buttonStyle(Pressable(scale: 0.96))
        .accessibilityLabel("\(banner.title) banner")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func wear(_ banner: ChristmasBanner) {
        guard media.holiday != banner.asset else { return }
        guard let data = NSDataAsset(name: banner.asset)?.data else {
            Toaster.shared.show("Banner not changed", detail: "That one couldn't be read", icon: "photo")
            return
        }
        if let problem = media.wearHoliday(banner.asset, data) {
            Toaster.shared.show("Banner not changed", detail: problem, icon: "photo")
        } else {
            ChristmasDrop.shared.keep(banner.asset)
            Toaster.shared.show("Banner updated", icon: "snowflake")
        }
    }
}
