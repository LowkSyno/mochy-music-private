import PhotosUI
import SwiftUI
import UIKit

/// Settings, laid out like Mochy's on Android: the logo and a big title, a search field,
/// one recommended setting, then a round bubble for each group that opens its own page.
struct SettingsView: View {
    @State private var query = ""
    @FocusState private var searching: Bool
    @AppStorage(LiveLyrics.settingKey) private var liveLyrics = true
    @AppStorage(Downloads.autoLikesKey) private var downloadLikes = false

    private var social: Social { Social.shared }

    /// every setting by name, so the search field can find it and say where it lives
    private static let catalog: [SettingEntry] = [
        .init(title: "Change profile picture", group: .profile), .init(title: "Display name", group: .profile),
        .init(title: "Status", group: .profile), .init(title: "Show friends what I'm playing", group: .profile),
        .init(title: "Live lyrics on the Lock Screen", group: .lockScreen), .init(title: "Dynamic Island", group: .lockScreen),
        .init(title: "The DJ talks", group: .dj), .init(title: "DJ voice", group: .dj),
        .init(title: "Download songs I like", group: .downloads), .init(title: "Downloaded songs", group: .downloads),
        .init(title: "Shake to report a bug", group: .help), .init(title: "Report a bug", group: .help),
        .init(title: "Version", group: .about), .init(title: "Credits", group: .about), .init(title: "Mochy Music", group: .about),
    ]

    private var matches: [SettingEntry] {
        let words = query.trimmingCharacters(in: .whitespaces).lowercased()
        return Self.catalog.filter { $0.title.lowercased().contains(words) || $0.group.title.lowercased().contains(words) }
    }

    /// the one setting worth a look right now, like Android's "Recommended item"
    private var recommended: (title: String, group: SettingsGroup, icon: String) {
        if !liveLyrics { return ("Turn on live lyrics", .lockScreen, "lock.iphone") }
        if !downloadLikes { return ("Download songs you like", .downloads, "arrow.down.circle.fill") }
        if social.me != nil, !social.shareListening { return ("Show friends what you play", .profile, "person.2.fill") }
        return ("Pick how the DJ talks", .dj, "waveform")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    // Android's top row: the logo on the left, your picture on the right
                    HStack {
                        Image("navLogo")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 32, height: 32)
                            .foregroundStyle(.white)
                        Spacer()
                        NavigationLink { SettingsGroupPage(group: .profile) } label: {
                            ProfileBubble(size: 40)
                        }
                        .buttonStyle(Pressable())
                    }
                    Text("Settings")
                        .font(.inter(34, .bold))
                        .tracking(-1.7)
                        .foregroundStyle(.white)
                }
                .padding(.top, 4)

                searchField
                    .padding(.top, 16)
                    .padding(.bottom, 18)

                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    recommendedCard
                    Rectangle()
                        .fill(Color.white.opacity(0.1))
                        .frame(height: 0.8)
                        .padding(.vertical, 18)
                    VStack(spacing: 12) {
                        ForEach(SettingsGroup.allCases) { group in
                            NavigationLink(value: group) { CategoryBubble(title: group.title, icon: group.icon) }
                                .buttonStyle(Pressable(scale: 0.97))
                        }
                    }
                } else if matches.isEmpty {
                    Text("Nothing matches \"\(query)\"")
                        .font(.inter(15, .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 12)
                } else {
                    VStack(spacing: 10) {
                        ForEach(matches, id: \.self) { match in
                            NavigationLink(value: match.group) {
                                SettingsResultRow(title: match.title, path: "Settings › \(match.group.title)", icon: match.group.icon)
                            }
                            .buttonStyle(Pressable(scale: 0.97))
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationDestination(for: SettingsGroup.self) { group in
            SettingsGroupPage(group: group)
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            TextField("", text: $query, prompt: Text("Search settings").foregroundStyle(Color(red: 0x77 / 255, green: 0x77 / 255, blue: 0x7D / 255)))
                .font(.inter(15, .medium))
                .tracking(-0.3)
                .foregroundStyle(.white)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($searching)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background(Capsule().fill(SettingsLook.bubble))
        .contentShape(Capsule())
        .onTapGesture { searching = true }
    }

    private var recommendedCard: some View {
        let pick = recommended
        return NavigationLink(value: pick.group) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Recommended item")
                    .font(.inter(13, .medium))
                    .foregroundStyle(.white.opacity(0.55))
                HStack(spacing: 12) {
                    SettingsIcon(name: pick.icon, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(pick.title)
                            .font(.inter(16, .bold))
                            .tracking(-0.4)
                            .foregroundStyle(.white)
                        Text("Settings › \(pick.group.title)")
                            .font(.inter(12, .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(SettingsLook.bubble))
        }
        .buttonStyle(Pressable(scale: 0.97))
    }
}

/// the groups on the Settings page, each with its own page
enum SettingsGroup: String, CaseIterable, Identifiable, Hashable {
    case profile, lockScreen, dj, downloads, help, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .profile: return "Profile & friends"
        case .lockScreen: return "Lock Screen & lyrics"
        case .dj: return "DJ"
        case .downloads: return "Downloads"
        case .help: return "Help & feedback"
        case .about: return "About"
        }
    }

    var icon: String {
        switch self {
        case .profile: return "person.2.fill"
        case .lockScreen: return "lock.iphone"
        case .dj: return "waveform"
        case .downloads: return "arrow.down.circle.fill"
        case .help: return "questionmark.bubble.fill"
        case .about: return "info.circle.fill"
        }
    }
}

/// one setting by name, for the search field
struct SettingEntry: Hashable {
    let title: String
    let group: SettingsGroup
}

/// Mochy's settings colours
enum SettingsLook {
    /// the bubble behind every row, #1C1C1E
    static let bubble = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
    /// the circle behind an icon, #333338
    static let iconCircle = Color(red: 0x33 / 255, green: 0x33 / 255, blue: 0x38 / 255)
}

struct SettingsIcon: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle().fill(SettingsLook.iconCircle)
            Image(systemName: name)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

/// one settings group: a 64pt rounded bubble with its icon in a circle
struct CategoryBubble: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            SettingsIcon(name: icon, size: 40)
            Text(title)
                .font(.inter(17, .semibold))
                .tracking(-0.5)
                .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 64)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(SettingsLook.bubble))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// a search hit: the setting and where it lives
struct SettingsResultRow: View {
    let title: String
    let path: String
    let icon: String

    var body: some View {
        HStack(spacing: 11) {
            SettingsIcon(name: icon, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.inter(16, .semibold)).tracking(-0.4).foregroundStyle(.white)
                Text(path).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SettingsLook.bubble))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// the page behind one bubble: the same settings as before, on Mochy's dark rows
struct SettingsGroupPage: View {
    let group: SettingsGroup

    @AppStorage("rp.shakeToReport") private var shakeToReport = true
    @AppStorage(LiveLyrics.settingKey) private var liveLyrics = true
    @AppStorage(Downloads.autoLikesKey) private var downloadLikes = false
    @State private var showReport = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var nameDraft = ""

    private var social: Social { Social.shared }

    var body: some View {
        Form {
            switch group {
            case .profile: profileSection
            case .lockScreen: lockScreenSection
            case .dj: DJSettingsSection().listRowBackground(SettingsLook.bubble)
            case .downloads: downloadsSection
            case .help: helpSection
            case .about: aboutSection
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(group.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { nameDraft = social.me?.displayName ?? "" }
        .onChange(of: pickedPhoto) { _, item in
            Task { await upload(item) }
        }
        .sheet(isPresented: $showReport) {
            ReportSheet()
        }
    }

    @ViewBuilder private var profileSection: some View {
        Section {
            if let me = social.me {
                HStack(spacing: 14) {
                    Avatar(name: me.name, data: social.avatars[me.id], size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(me.name).font(.inter(.headline))
                        Text("@\(me.username) · \(me.friendCode)").font(.inter(.subheadline)).foregroundStyle(Theme.muted)
                    }
                }
                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                    Label("Change profile picture", systemImage: "photo.on.rectangle")
                }
                TextField("Display name", text: $nameDraft)
                    .submitLabel(.done)
                    .onSubmit {
                        Task {
                            if let problem = await social.setDisplayName(nameDraft) {
                                Toaster.shared.show("Name not saved", detail: problem, icon: "exclamationmark.triangle.fill")
                            } else {
                                Toaster.shared.show("Name saved", icon: "checkmark.circle.fill")
                            }
                        }
                    }
                Picker("Status", selection: Binding(get: { social.status }, set: { social.setStatus($0) })) {
                    ForEach(Social.statuses, id: \.self) { option in
                        Text(option.label).tag(option.wire)
                    }
                }
                Toggle("Show friends what I'm playing", isOn: Binding(get: { social.shareListening }, set: { social.setShareListening($0) }))
            } else {
                Text(friendsLine).foregroundStyle(Theme.muted)
            }
        } header: {
            Text("Friends")
        }
        .listRowBackground(SettingsLook.bubble)
    }

    private var lockScreenSection: some View {
        Section {
            Toggle("Live lyrics on the Lock Screen", isOn: $liveLyrics)
                .onChange(of: liveLyrics) { _, _ in LiveLyrics.shared.settingChanged() }
        } footer: {
            Text("Shows the line being sung, with play, pause and skip, on your Lock Screen and in the Dynamic Island. The cover fills the Lock Screen either way.")
        }
        .listRowBackground(SettingsLook.bubble)
    }

    private var downloadsSection: some View {
        Section {
            Toggle("Download songs I like", isOn: $downloadLikes)
                .onChange(of: downloadLikes) { _, on in
                    if on { Downloads.shared.download(Library.shared.liked, quietly: true) }
                }
            NavigationLink("Downloaded songs") { DownloadsView() }
        } footer: {
            Text("Every song you ♡ gets saved to this iPhone, so it plays without internet.")
        }
        .listRowBackground(SettingsLook.bubble)
    }

    private var helpSection: some View {
        Section {
            Toggle("Shake to report a bug", isOn: $shakeToReport)
            Button("Report a bug") { showReport = true }
        } footer: {
            Text("Shake your iPhone anywhere in the app to send the dev a quick note.")
        }
        .listRowBackground(SettingsLook.bubble)
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: Bundle.main.versionText)
            ReplayCredits()
                .padding(.vertical, 4)
        }
        .listRowBackground(SettingsLook.bubble)
    }

    private var friendsLine: String {
        switch social.state {
        case .off: return "Friends are off in this build."
        case .connecting: return "Connecting…"
        case .needsProfile: return "Pick a username in the Friends tab."
        case .failed(let why): return why
        case .ready: return ""
        }
    }

    private func upload(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
        guard let jpeg = image.squareThumbnail(256).jpegData(compressionQuality: 0.82) else { return }
        if let problem = await Social.shared.uploadAvatar(jpeg) {
            Toaster.shared.show("Picture not changed", detail: problem, icon: "photo")
        } else {
            Toaster.shared.show("Profile picture updated", icon: "checkmark.circle.fill")
        }
    }
}

/// Where Re:Play comes from. Keep this credit: Re:Play is a fork of Mochy Music.
struct ReplayCredits: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Re:Play for iPhone is built on top of Mochy Music, the open source Android player by realidkroo.")
            Link("github.com/realidkroo/mochy-music", destination: URL(string: "https://github.com/realidkroo/mochy-music")!)
                .foregroundStyle(Theme.accent)
            Text("Mochy itself grew out of ViviMusic and Metrolist. Music comes from YouTube Music, lyrics from LRCLIB.")
                .foregroundStyle(Theme.muted)
            Text("Free forever: no ads, no paywalls, no tracking.")
                .foregroundStyle(Theme.muted)
            // the font's license asks for this; its full text ships in the app as Inter-OFL.txt
            Text("Type set in Inter by Rasmus Andersson and the Inter Project Authors, under the SIL Open Font License 1.1.")
                .foregroundStyle(Theme.muted)
        }
        .font(.inter(.subheadline))
    }
}

/// Opens when you shake the phone (or from Settings): a note straight to the dev.
struct ReportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("rp.shakeToReport") private var shakeToReport = true
    @State private var text = ""
    @State private var includeInfo = true
    @State private var sending = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What went wrong?", text: $text, axis: .vertical)
                        .lineLimit(4...10)
                } footer: {
                    Text("Goes straight to the Re:Play dev.")
                }
                Section {
                    Toggle("Include app info", isOn: $includeInfo)
                } footer: {
                    Text("Your iPhone model, iOS version, app version and the last few things the app noted. Nothing else.")
                }
                if let problem {
                    Text(problem).foregroundStyle(.red)
                }
                Section {
                    Toggle("Shake to report", isOn: $shakeToReport)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Report a bug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if sending {
                        ProgressView()
                    } else {
                        Button("Send") { Task { await send() } }
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func send() async {
        sending = true
        problem = nil
        let device = includeInfo ? Device.summary : nil
        let version = includeInfo ? "Re:Play iOS \(Bundle.main.versionText)" : nil
        if let why = await Social.shared.sendBugReport(text, device: device, version: version) {
            problem = why
            sending = false
        } else {
            sending = false
            Haptics.success()
            Toaster.shared.show("Report sent, thank you 🙏", icon: "paperplane.fill")
            dismiss()
        }
    }
}
