import SwiftUI

/// Settings → Integrations: bringing playlists over from Spotify, where fanart.tv's artist logos come from, and room
/// for your own key.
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
        Section {
            Button {
                importing = true
            } label: {
                Label("Bring over a playlist", systemImage: "arrow.down.circle")
                    .foregroundStyle(.white)
            }
        } header: {
            Text("Spotify")
        } footer: {
            Text("Paste a Spotify playlist or album link and Re:Play makes it a playlist here, matched song by song on YouTube Music. No Spotify login needed.")
        }
        .listRowBackground(SettingsLook.bubble)
        .sheet(isPresented: $importing) { SpotifyImportSheet() }

        Section {
            LabeledContent("Artist logos", value: status)
            SecureField("Your own key (optional)", text: $draft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(save)
            if !ownKey.isEmpty {
                Button("Use the built-in key again", role: .destructive) {
                    ownKey = ""
                    draft = ""
                    Toaster.shared.show("Your key is removed", icon: "checkmark.circle.fill")
                }
            }
        } header: {
            Text("fanart.tv")
        } footer: {
            Text(Fanart.builtInKey.isEmpty
                 ? "Fan-made HD logos for artists Apple Music has no clean logo for. Get a free key at fanart.tv and paste it here to switch them on."
                 : "Fan-made HD logos for artists Apple Music has no clean logo for. They're on already; paste your own free fanart.tv key only if you'd rather use yours.")
        }
        .listRowBackground(SettingsLook.bubble)
        .onAppear { draft = ownKey }
    }

    private func save() {
        let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        ownKey = key
        Toaster.shared.show(key.isEmpty ? "Using the built-in key" : "Key saved", icon: "checkmark.circle.fill")
    }
}
