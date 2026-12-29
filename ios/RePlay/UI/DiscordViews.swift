import PhotosUI
import SwiftUI

/// Settings → Integrations → Discord: the way in to the page
struct DiscordLinkCard: View {
    private var link: DiscordLink { DiscordLink.shared }

    var body: some View {
        SettingsGroupCard(label: "Discord", note: "Shows what you're playing on your Discord profile, with the lyrics and the cover if you like.") {
            SettingsSearchable(words: ["Discord", "Discord live lyrics", "Rich Presence", "status"]) {
                NavigationLink {
                    DiscordView().darkPage()
                } label: {
                    HStack(spacing: 14) {
                        Image("providerDiscord").resizable().scaledToFill()
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Discord").font(.inter(16, .semibold)).tracking(-0.3).foregroundStyle(Theme.ink)
                            Text(link.signedIn ? DiscordView.words(DiscordPresence.shared.state) : "Share what you're listening to")
                                .font(.inter(13, .medium)).foregroundStyle(SettingsKit.detail).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        SettingsChevron()
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SettingsRowPress())
            }
        }
    }
}

/// The Discord page: who's signed in, what your friends see, and what goes on the status. Android's DiscordScreen, from
/// Mochy Music by realidkroo.
struct DiscordView: View {
    @State private var confirmSignOut = false
    @State private var picked: PhotosPickerItem?

    private var link: DiscordLink { DiscordLink.shared }
    private var presence: DiscordPresence { DiscordPresence.shared }
    private var pictures: DiscordPictures { DiscordPictures.shared }
    private var settings: DiscordSettings { presence.settings }

    static func words(_ state: DiscordPresence.State) -> String {
        switch state {
        case .off: return "Off, so your profile shows nothing from Re:Play"
        case .idle: return "Shows up when you play something"
        case .connecting: return "Connecting to Discord…"
        case .retrying: return "Can't reach Discord. Trying again…"
        case .live: return "On your profile now"
        }
    }

    /// one setting, saved as soon as it changes
    private func bound<T>(_ path: WritableKeyPath<DiscordSettings, T>) -> Binding<T> {
        Binding(get: { presence.settings[keyPath: path] }, set: { value in
            var edited = presence.settings
            edited[keyPath: path] = value
            presence.change(edited)
        })
    }

    private var lyricsOn: Binding<Bool> {
        Binding(get: { settings.lyrics != .off }, set: { bound(\.lyrics).wrappedValue = $0 ? .ownLine : .off })
    }

    var body: some View {
        SettingsPage(title: "Discord", searchable: false) {
            account
            preview
            if link.signedIn {
                status
                pictureCard
                lyricsCard
                more
                SettingsGroupCard {
                    SettingsButtonRow(icon: "rectangle.portrait.and.arrow.right", title: "Log out from Discord", tint: .red, action: { confirmSignOut = true })
                }
            }
        }
        .task { if link.signedIn { await link.refreshProfile() } }
        .confirmationDialog("Log out from Discord?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Log out", role: .destructive) { link.signOut() }
        } message: {
            Text("Your status goes away and Discord forgets this phone. Your settings here stay.")
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    pictures.choose(image)
                    presence.nudge()
                } else {
                    Toaster.shared.show("Couldn't use that picture", detail: "Try another one", icon: "photo")
                }
                picked = nil
            }
        }
    }

    // MARK: who

    private var account: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Group {
                    if let avatar = link.profile?.avatar { Artwork(url: URL(string: avatar), corner: 26) } else {
                        Image("providerDiscord").resizable().scaledToFill().clipShape(Circle())
                    }
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(link.signedIn ? link.profile?.name ?? "Signed in" : "Not connected")
                        .font(.inter(20, .bold)).tracking(-0.6).foregroundStyle(Theme.ink).lineLimit(1)
                    Text(link.signedIn ? Self.words(presence.state) : "Log in to turn your status on")
                        .font(.inter(13, .medium)).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }
            if let problem = link.problem {
                Label(problem, systemImage: "exclamationmark.circle.fill").font(.inter(13, .medium)).foregroundStyle(Color.orange)
            }
            if !link.signedIn {
                Button {
                    Haptics.tap()
                    link.signIn()
                } label: {
                    HStack(spacing: 8) {
                        if link.working { ProgressView().tint(.white) }
                        Text(link.working ? "Waiting for Discord…" : "Log in with Discord").font(.inter(16, .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color(red: 0x58 / 255, green: 0x65 / 255, blue: 0xF2 / 255), in: Capsule())
                }
                .buttonStyle(Pressable(scale: 0.98))
                .disabled(link.working)
                Text("Opens Discord's own login page, so your password stays with Discord. The page also lists your friends and invites, because those come bundled with status sharing. Re:Play only reads your name and picture, and shows what you're playing.")
                    .font(.inter(12.5, .medium)).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(SettingsKit.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    // MARK: what friends see

    private var sample: DiscordTrack {
        DiscordTrack(id: "", title: "Your song", artist: "The artist", album: "The album", quality: "AAC", onYouTube: false,
                     seconds: 200, position: 74, playing: true)
    }

    private var preview: some View {
        SettingsGroupCard(label: "What your friends see", note: "Your own profile doesn't show the buttons to you, only to other people.") {
            SettingsSearchable(words: ["What your friends see"]) {
                TimelineView(.periodic(from: .now, by: 1)) { time in
                    let track = presence.track() ?? sample
                    DiscordPreview(activity: DiscordActivity.build(track, settings, now: time.date), track: track, own: pictures.own)
                }
            }
        }
    }

    // MARK: settings

    private var status: some View {
        SettingsGroupCard(label: "Status", note: "With the app closed, iPhone puts Re:Play to sleep soon after you pause. Discord then takes the status down by itself.") {
            SettingsToggleRow(icon: "dot.radiowaves.left.and.right", title: "Show what I'm playing", isOn: bound(\.enabled))
            SettingsToggleRow(icon: "pause.circle", title: "Clear when paused", detail: "Gone at once, back when you play", isOn: bound(\.clearOnPause))
            SettingsMenuRow(icon: "headphones", title: "Says you're", selection: bound(\.kind),
                            options: DiscordKind.allCases.map { SettingsOption(label: $0.label, value: $0) })
        }
    }

    private var movingNote: String? {
        switch settings.picture {
        case .canvas, .spinning:
            return "Discord can't play video, so Re:Play makes a small looping picture and sends it straight to Discord, which deletes it after a day. The still cover shows until it's ready, and for songs without a moving cover. It uses a few MB of data a song."
        case .custom: return "Your picture goes to Discord, which deletes its copy after a day. Re:Play sends it again when it's needed."
        default: return nil
        }
    }

    private var makingWords: String? {
        guard settings.picture == .canvas || settings.picture == .spinning, presence.state == .live || presence.state == .connecting else { return nil }
        switch pictures.making {
        case .none: return nil
        case .looking: return "Looking for a moving cover…"
        case .making: return "Making the moving picture…"
        case .sending: return "Sending it to Discord…"
        case .ready: return "On your status now"
        case .noCanvas: return "This song has no moving cover"
        case .failed: return "Didn't work, trying again in a few minutes"
        case .saving: return "Waits while Low Power Mode is on"
        }
    }

    private var pictureCard: some View {
        SettingsGroupCard(label: "Pictures", note: movingNote) {
            SettingsMenuRow(icon: "photo", title: "Big picture", selection: bound(\.picture),
                            options: DiscordPictureChoice.allCases.map { SettingsOption(label: $0.label, value: $0) })
            if let makingWords { SettingsValueRow(icon: "sparkles", title: "This song", value: makingWords) }
            if settings.picture == .custom {
                let words = pictures.own == nil ? "Choose a picture" : "Change picture"
                SettingsSearchable(words: ["Choose a picture"]) {
                    PhotosPicker(selection: $picked, matching: .images) {
                        SettingsRowLayout(icon: "photo.badge.plus", title: words) { SettingsChevron() }
                    }
                    .buttonStyle(SettingsRowPress())
                }
            }
            SettingsMenuRow(icon: "circle.inset.filled", title: "Small picture", selection: bound(\.badge),
                            options: DiscordBadge.allCases.map { SettingsOption(label: $0.label, value: $0) })
        }
    }

    private var lyricsCard: some View {
        SettingsGroupCard(label: "Live lyrics", note: settings.lyrics == .underName
                          ? "Also beside your name in member and friend lists, so people see the words without opening your profile. Very fast songs skip lines."
                          : "The line being sung, under the artist. Discord limits how often a status can change, so very fast songs skip lines.") {
            SettingsToggleRow(icon: "quote.bubble", title: "Live lyrics", detail: "For songs with timed lyrics", isOn: lyricsOn)
            if settings.lyrics != .off {
                SettingsMenuRow(icon: "text.alignleft", title: "Where they go", selection: bound(\.lyrics),
                                options: [SettingsOption(label: "Own line", value: DiscordLyricsSpot.ownLine),
                                          SettingsOption(label: "By my name", value: DiscordLyricsSpot.underName)])
            }
        }
    }

    private var more: some View {
        SettingsGroupCard {
            SettingsLinkRow(icon: "character.cursor.ibeam", title: "Words and buttons", detail: "Change every line yourself") { DiscordWordsView() }
        }
    }
}

/// Settings → Discord → Words and buttons
private struct DiscordWordsView: View {
    @State private var draft = DiscordPresence.shared.settings

    private var targets: [SettingsOption<DiscordTarget>] { DiscordTarget.allCases.map { SettingsOption(label: $0.label, value: $0) } }

    var body: some View {
        SettingsPage(title: "Words and buttons", searchable: false) {
            SettingsGroupCard(label: "Lines", note: "Empty a box to hide that line.") {
                SettingsFieldRow(icon: "textformat", title: "Activity name", prompt: DiscordText.app, text: $draft.name)
                SettingsFieldRow(icon: "1.circle", title: "First line", prompt: "Hidden", text: $draft.details)
                SettingsFieldRow(icon: "2.circle", title: "Second line", prompt: "Hidden", text: $draft.state)
                SettingsFieldRow(icon: "3.circle", title: "Third line", prompt: "Hidden", text: $draft.largeText)
                SettingsFieldRow(icon: "smallcircle.filled.circle", title: "On the small picture", prompt: "Hidden", text: $draft.smallText)
            }
            SettingsGroupCard(label: "First button") {
                SettingsFieldRow(icon: "rectangle.and.text.magnifyingglass", title: "Label", prompt: "No button", text: $draft.button1.text)
                SettingsMenuRow(icon: "arrow.up.right", title: "Opens", selection: $draft.button1.target, options: targets)
            }
            SettingsGroupCard(label: "Second button") {
                SettingsFieldRow(icon: "rectangle.and.text.magnifyingglass", title: "Label", prompt: "No button", text: $draft.button2.text)
                SettingsMenuRow(icon: "arrow.up.right", title: "Opens", selection: $draft.button2.target, options: targets)
            }
            SettingsGroupCard(label: "Words you can use", note: "They work in every box on this page.") {
                ForEach(DiscordText.placeholders, id: \.word) { one in
                    SettingsValueRow(icon: nil, title: one.word, value: one.means)
                }
            }
            SettingsGroupCard {
                SettingsButtonRow(icon: "arrow.uturn.backward", title: "Back to the usual words", action: reset)
            }
        }
        // a letter at a time would be too much for Discord: it goes out when you stop typing for a moment
        .task(id: draft) {
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { save() }
        }
        .onDisappear(perform: save)
    }

    /// only this page's part, so nothing changed elsewhere meanwhile is undone
    private func save() {
        var all = DiscordPresence.shared.settings
        all.takeWords(from: draft)
        DiscordPresence.shared.change(all)
    }

    private func reset() { draft.takeWords(from: DiscordSettings()) }
}

/// the status about the way Discord draws it, from the same activity that gets sent
private struct DiscordPreview: View {
    let activity: DiscordActivity
    let track: DiscordTrack
    let own: UIImage?

    private var cover: URL? { track.artwork.flatMap { URL(string: $0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(activity.kind == .listening ? "Listening to \(activity.name)" : "Playing \(activity.name)")
                .font(.inter(12, .semibold)).foregroundStyle(Theme.ink.opacity(0.75)).lineLimit(1)
            HStack(alignment: .top, spacing: 12) {
                picture
                VStack(alignment: .leading, spacing: 2) {
                    if let details = activity.details { Text(details).font(.inter(14.5, .semibold)).foregroundStyle(Theme.ink) }
                    if let state = activity.state { Text(state).font(.inter(13, .medium)).foregroundStyle(Theme.ink.opacity(0.75)) }
                    if let line = activity.largeText { Text(line).font(.inter(13, .medium)).foregroundStyle(Theme.ink.opacity(0.75)) }
                    if activity.end != nil { bar.padding(.top, 6) }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(activity.buttons, id: \.label) { button in
                Text(button.label)
                    .font(.inter(13, .semibold)).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).frame(height: 34)
                    .background(Theme.ink.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(20)
        .accessibilityElement(children: .combine)
    }

    private var picture: some View {
        Group {
            switch activity.large {
            case .custom:
                if let own { Image(uiImage: own).resizable().scaledToFill() } else { logo }
            case .logo: logo
            case .local: if let image = Player.shared.cover { Image(uiImage: image).resizable().scaledToFill() } else { logo }
            case .spinning: Artwork(url: cover, corner: 36)
            default: Artwork(url: cover, corner: 0)
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            if let small = activity.small {
                Image(systemName: small == .logo ? "music.note" : track.playing ? "play.fill" : "pause.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.black))
                    .overlay(Circle().strokeBorder(SettingsKit.card, lineWidth: 3))
                    .offset(x: 6, y: 6)
            }
        }
    }

    private var logo: some View {
        Image(systemName: "music.note").font(.system(size: 26, weight: .semibold)).foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.ink.opacity(0.1))
    }

    private var bar: some View {
        HStack(spacing: 8) {
            Text(Song.clock(track.position))
            GeometryReader { box in
                Capsule().fill(Theme.ink.opacity(0.2))
                    .overlay(alignment: .leading) { Capsule().fill(Theme.ink).frame(width: box.size.width * CGFloat(track.progress)) }
            }
            .frame(height: 3)
            Text(Song.clock(track.seconds))
        }
        .font(.inter(11, .medium).monospacedDigit())
        .foregroundStyle(Theme.ink.opacity(0.75))
    }
}
