import PhotosUI
import SwiftUI
import UIKit

struct SettingsView: View {
    @AppStorage("rp.shakeToReport") private var shakeToReport = true
    @AppStorage(LiveLyrics.settingKey) private var liveLyrics = true
    @AppStorage(Downloads.autoLikesKey) private var downloadLikes = false
    @State private var showReport = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var nameDraft = ""

    private var social: Social { Social.shared }

    var body: some View {
        Form {
            Section("Friends") {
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
            }

            Section {
                Toggle("Live lyrics on the Lock Screen", isOn: $liveLyrics)
                    .onChange(of: liveLyrics) { _, _ in LiveLyrics.shared.settingChanged() }
            } header: {
                Text("Lock Screen")
            } footer: {
                Text("Shows the line being sung, with play, pause and skip, on your Lock Screen and in the Dynamic Island. The cover fills the Lock Screen either way.")
            }

            DJSettingsSection()

            Section {
                Toggle("Download songs I like", isOn: $downloadLikes)
                    .onChange(of: downloadLikes) { _, on in
                        if on { Downloads.shared.download(Library.shared.liked, quietly: true) }
                    }
                NavigationLink("Downloads") { DownloadsView() }
            } header: {
                Text("Downloads")
            } footer: {
                Text("Every song you ♡ gets saved to this iPhone, so it plays without internet.")
            }

            Section {
                Toggle("Shake to report a bug", isOn: $shakeToReport)
                Button("Report a bug") { showReport = true }
            } header: {
                Text("Help")
            } footer: {
                Text("Shake your iPhone anywhere in the app to send the dev a quick note.")
            }

            Section("About") {
                LabeledContent("Version", value: Bundle.main.versionText)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Re:Play for iPhone is built on top of Mochy Music, the open source Android player by realidkroo.")
                    Link("github.com/realidkroo/mochy-music", destination: URL(string: "https://github.com/realidkroo/mochy-music")!)
                        .foregroundStyle(Theme.accent)
                    Text("Mochy itself grew out of ViviMusic and Metrolist. Music comes from YouTube Music, lyrics from LRCLIB.")
                        .foregroundStyle(Theme.muted)
                    Text("Free forever: no ads, no paywalls, no tracking.")
                        .foregroundStyle(Theme.muted)
                }
                .font(.inter(.subheadline))
                .padding(.vertical, 4)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Settings")
        .onAppear { nameDraft = social.me?.displayName ?? "" }
        .onChange(of: pickedPhoto) { _, item in
            Task { await upload(item) }
        }
        .sheet(isPresented: $showReport) {
            ReportSheet()
        }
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
