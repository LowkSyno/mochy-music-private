import SwiftUI

// Keeping an artist or a song out of what the app suggests: the two menu rows, and the page in Settings that lists
// them and lets them back in.

struct BlockSongButton: View {
    let song: Song

    var body: some View {
        let blocked = Blocked.shared.isBlocked(song: song.id)
        Button {
            Haptics.tap()
            if blocked {
                Blocked.shared.unblock(song: song.id)
                Toaster.shared.show("It can be suggested again", detail: song.title, icon: "hand.thumbsup")
            } else {
                Blocked.shared.block(song: song)
                Player.shared.dropBlocked()
                Toaster.shared.show("Won't be suggested again", detail: song.title, icon: "hand.thumbsdown")
            }
        } label: {
            Label(blocked ? "Suggest this song again" : "Don't suggest this song",
                  systemImage: blocked ? "hand.thumbsup" : "hand.thumbsdown")
        }
    }
}

struct BlockArtistButton: View {
    let name: String

    var body: some View {
        let blocked = Blocked.shared.isBlocked(artist: name)
        Button {
            Haptics.tap()
            if blocked {
                Blocked.shared.unblock(artist: name)
                Toaster.shared.show("\(name) is unblocked", icon: "hand.raised.slash")
            } else {
                Blocked.shared.block(artist: name)
                Player.shared.dropBlocked()
                Toaster.shared.show("\(name) is blocked", detail: "Undo it in Settings, Playback", icon: "hand.raised")
            }
        } label: {
            Label(blocked ? "Unblock \(name)" : "Block \(name)", systemImage: blocked ? "hand.raised.slash" : "hand.raised")
        }
    }
}

extension Blocked {
    /// "2 artists, 1 song" for the row in Settings
    var summary: String {
        var parts: [String] = []
        if !artists.isEmpty { parts.append(artists.count == 1 ? "1 artist" : "\(artists.count) artists") }
        if !songs.isEmpty { parts.append(songs.count == 1 ? "1 song" : "\(songs.count) songs") }
        return parts.isEmpty ? "Artists and songs you never want suggested" : parts.joined(separator: ", ")
    }
}

/// Settings → Playback → Blocked
struct BlockedPage: View {
    private var blocked: Blocked { Blocked.shared }

    var body: some View {
        SettingsPage(title: "Blocked", searchable: false) {
            if blocked.artists.isEmpty, blocked.songs.isEmpty {
                Text("Nothing is blocked. Hold a song, or open its ••• menu, to block it or its artist. They stay out of Home, radio, Smart Shuffle and autoplay. You can still search for them and play them.")
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.top, 40)
            }
            if !blocked.artists.isEmpty {
                SettingsGroupCard(label: "Artists", note: "Tap one to unblock it.") {
                    ForEach(blocked.artists) { one in
                        SettingsButtonRow(icon: "music.mic", title: one.name, detail: "Unblock") {
                            withAnimation(.easeInOut(duration: 0.2)) { blocked.unblock(artist: one.name) }
                        }
                    }
                }
            }
            if !blocked.songs.isEmpty {
                SettingsGroupCard(label: "Songs", note: "Tap one so it can be suggested again.") {
                    ForEach(blocked.songs) { one in
                        SettingsButtonRow(icon: "music.note", title: one.name, detail: "Suggest again") {
                            withAnimation(.easeInOut(duration: 0.2)) { blocked.unblock(song: one.id) }
                        }
                    }
                }
            }
        }
    }
}
