import SwiftUI

/// Settings → Integrations: bringing playlists over from other apps by link, your Discord status, signing in to Spotify and Apple Music,
/// where fanart.tv's artist logos come from, and room for your own key.
struct IntegrationsSection: View {
    @AppStorage(Fanart.ownKeyKey) private var ownKey = ""
    @State private var draft = ""
    @State private var importing = false

    private var status: String {
        if !ownKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "On, your key" }
        if !Fanart.builtInKey.isEmpty { return "On" }
        return "Off"
    }

    var body: some View {
        SettingsGroupCard(label: "Import",
                          note: "Paste a public playlist or album link and Re:Play makes it a playlist here, matched song by song on YouTube Music. No login needed.") {
            SettingsButtonRow(icon: "link", title: "Import from a playlist link", detail: "Spotify, Apple Music, YouTube Music or Deezer",
                              action: { importing = true }) {
                SettingsChevron()
            }
        }
        .sheet(isPresented: $importing) { PlaylistImportSheet().darkSheet() }

        DiscordLinkCard()

        SpotifyLinkCard()

        AppleMusicLinkCard()

        YouTubeAccountCard()

        SettingsGroupCard(label: "fanart.tv",
                          note: Fanart.builtInKey.isEmpty
                              ? "Fan-made HD logos for artists Apple Music has no clean logo for. Get a free key at fanart.tv and paste it here to switch them on."
                              : "Fan-made HD logos for artists Apple Music has no clean logo for. They're on already; paste your own free fanart.tv key only if you'd rather use yours.") {
            SettingsValueRow(icon: "photo.artframe", title: "Artist logos", value: status)
            SettingsFieldRow(icon: "key", title: "fanart.tv key", prompt: "Your own key (optional)", text: $draft, secure: true, onSubmit: save)
            if !ownKey.isEmpty {
                SettingsButtonRow(icon: "arrow.uturn.backward", title: "Use the built-in key again", tint: .red, action: {
                    ownKey = ""
                    draft = ""
                    Toaster.shared.show("Your key is removed", icon: "checkmark.circle.fill")
                })
            }
        }
        .onAppear { draft = ownKey }
    }

    private func save() {
        let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        ownKey = key
        Toaster.shared.show(key.isEmpty ? "Using the built-in key" : "Key saved", icon: "checkmark.circle.fill")
    }
}
