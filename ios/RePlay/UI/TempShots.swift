import SwiftUI

// TEMP: only for one round of CI screenshots of the new album and artist pages; taken out right after.
// The screenshot job's fixed launch tabs are borrowed: home → artist page scrolled to the bottom,
// friends → album page top, library → The Weeknd's artist page.
enum TempShots {
    static var mode: String? {
        switch UserDefaults.standard.string(forKey: "rpTab") {
        case "home": "artistBottom"
        case "friends": "album"
        case "library": "artist"
        default: nil
        }
    }
}

struct TempShotsCover: View {
    let mode: String
    @State private var list: MusicList?
    @State private var artist: ArtistRef?

    var body: some View {
        NavigationStack {
            Group {
                if let list {
                    if mode == "albumBottom" {
                        AlbumView(list: list).defaultScrollAnchor(.bottom)
                    } else {
                        AlbumView(list: list)
                    }
                } else if let artist {
                    if mode == "artistBottom" {
                        ArtistView(artist: artist).defaultScrollAnchor(.bottom)
                    } else {
                        ArtistView(artist: artist)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .musicDestinations()
        }
        .background(Theme.background.ignoresSafeArea())
        .task {
            if mode.hasPrefix("artist") {
                artist = await YouTube.shared.findArtist(named: "The Weeknd")
            } else {
                list = try? await YouTube.shared.searchAll("Starboy The Weeknd").finds.albums.first
            }
        }
    }
}
