import SwiftUI

/// Settings → Playback → Music region: the country YouTube picks songs, charts and Home for, like Android's content
/// country. Auto follows the phone. Changing it doesn't move you anywhere: a song blocked where you live stays
/// blocked (another upload or a proxy for blocked songs helps there), but search and Home come from that country.
enum MusicRegion {
    /// the ones asked for most, then every other country the phone knows
    static let common = ["US", "GB", "CA", "AU", "DE", "FR", "ES", "IT", "NL", "SE", "BR", "MX", "AR", "JP", "KR",
                         "IN", "ID", "PH", "TH", "VN", "TR", "AE", "SA", "ZA", "NG", "AT", "CH", "PL", "IE", "NZ"]

    static func name(_ code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }

    static func flag(_ code: String) -> String {
        code.uppercased().unicodeScalars.compactMap { UnicodeScalar(127_397 + $0.value) }.map { String($0) }.joined()
    }

    static func label(_ saved: String) -> String {
        saved.isEmpty ? "Auto (\(name(YouTube.phoneRegion)))" : name(saved)
    }

    static var all: [String] {
        let rest = Locale.Region.isoRegions.map(\.identifier).filter { $0.count == 2 && !common.contains($0) }
        return common + rest.sorted { name($0) < name($1) }
    }
}

struct MusicRegionPage: View {
    @AppStorage(YouTube.regionKey) private var region = ""
    @State private var query = ""

    private var shown: [String] {
        let words = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !words.isEmpty else { return MusicRegion.all }
        return MusicRegion.all.filter { MusicRegion.name($0).lowercased().contains(words) || $0.lowercased() == words }
    }

    var body: some View {
        List {
            Section {
                TextField("Search countries", text: $query)
                    .autocorrectionDisabled()
            }
            Section {
                row(code: "", title: MusicRegion.label(""), flag: "📱")
            }
            Section("Countries") {
                ForEach(shown, id: \.self) { code in
                    row(code: code, title: MusicRegion.name(code), flag: MusicRegion.flag(code))
                }
            }
        }
        .navigationTitle("Music region")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(code: String, title: String, flag: String) -> some View {
        Button {
            Haptics.tap()
            region = code
        } label: {
            HStack(spacing: 12) {
                Text(flag).font(.system(size: 22))
                Text(title).font(.inter(16, .medium)).foregroundStyle(Theme.ink)
                Spacer()
                if region == code {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                }
            }
        }
    }
}
