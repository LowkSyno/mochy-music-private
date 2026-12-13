import SwiftUI

// TEMP: only for one round of CI screenshots of artist pages that have Apple's logo and moving banner;
// taken out right after. The screenshot job's fixed launch tabs are borrowed:
// friends → Lana Del Rey's artist page, library → Billie Eilish's.
enum TempShots {
    static var artistName: String? {
        switch UserDefaults.standard.string(forKey: "rpTab") {
        case "friends": "Lana Del Rey"
        case "library": "Billie Eilish"
        default: nil
        }
    }
}

struct TempShotsCover: View {
    let name: String
    @State private var artist: ArtistRef?

    var body: some View {
        NavigationStack {
            Group {
                if let artist {
                    ArtistView(artist: artist)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .musicDestinations()
        }
        .background(Theme.background.ignoresSafeArea())
        .task { artist = await YouTube.shared.findArtist(named: name) }
    }
}
