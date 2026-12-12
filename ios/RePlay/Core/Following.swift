import Foundation
import Observation

/// Artists you follow: kept on this phone, shown in Library → Artists.
@MainActor
@Observable
final class FollowedArtists {
    static let shared = FollowedArtists()

    private(set) var artists: [ArtistRef] = []
    private static let key = "rp.followedArtists"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([ArtistRef].self, from: data) {
            artists = saved
        }
    }

    func isFollowing(_ id: String) -> Bool { artists.contains { $0.id == id } }

    func toggle(_ artist: ArtistRef) {
        if let i = artists.firstIndex(where: { $0.id == artist.id }) {
            artists.remove(at: i)
            Toaster.shared.show("Unfollowed", detail: artist.name, icon: "person.badge.minus")
        } else {
            artists.insert(artist, at: 0)
            Haptics.success()
            Toaster.shared.show("Following", detail: artist.name, icon: "person.crop.circle.badge.checkmark")
        }
        if let data = try? JSONEncoder().encode(artists) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
