import PhotosUI
import SwiftUI

// Act 2 on iPhone: the profile studio, like Android's EditProfileSheet. Your banner, picture, name and @ live at the
// top exactly how friends see them, three tabs underneath (Look, ID card, Account) and Done pinned at the bottom.

/// the gold "Owner of Re:Play" pill friends see under the owner's name; only the server hands the badge out
struct OwnerTag: View {
    static let gold = Color(red: 1, green: 0xD3 / 255, blue: 0x6B / 255)

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 12, weight: .bold))
            Text("Owner of Re:Play")
                .font(.inter(11, .bold))
                .lineLimit(1)
        }
        .foregroundStyle(Self.gold)
        .padding(.leading, 6)
        .padding(.trailing, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Self.gold.opacity(0.14)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Owner of Re:Play")
    }
}

private enum StudioTab: String, CaseIterable, Identifiable {
    case look = "Look"
    case card = "Card"
    case showcase = "Showcase"
    case account = "Account"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .look: return "photo"
        case .card: return "paintpalette"
        case .showcase: return "star"
        case .account: return "person"
        }
    }
}

struct ProfileStudio: View {
    @Environment(\.dismiss) private var dismiss
    @State private var tab: StudioTab

    init(openShowcase: Bool = false) {
        _tab = State(initialValue: openShowcase ? .showcase : .look)
    }
    @State private var name = ""
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var pickedBanner: PhotosPickerItem?
    @State private var photoBusy = false
    @State private var bannerBusy = false
    @State private var saving = false

    private var social: Social { Social.shared }
    private var media: ProfileMedia { ProfileMedia.shared }

    var body: some View {
        let me = social.me
        let shownName = name.trimmingCharacters(in: .whitespaces).isEmpty ? (me?.name ?? "You") : name
        ZStack(alignment: .bottom) {
            Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1C / 255).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Edit profile")
                        .font(.inter(30, .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.top, 26)
                        .padding(.bottom, 16)
                    preview(me: me, name: shownName)
                        .animation(.easeInOut(duration: 0.25), value: tab)
                    tabs
                        .padding(.horizontal, 18)
                        .padding(.top, 20)
                        .padding(.bottom, 18)
                    VStack(alignment: .leading, spacing: 12) {
                        switch tab {
                        case .look: lookTab
                        case .card: cardTab
                        case .showcase: ShowcaseEditor()
                        case .account: accountTab
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.bottom, 130)
            }
            .scrollDismissesKeyboard(.interactively)
            doneBar(me: me)
        }
        .preferredColorScheme(.dark)
        .onAppear { if name.isEmpty { name = me?.displayName ?? "" } }
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            photoBusy = true
            Task {
                await upload(item)
                photoBusy = false
                pickedPhoto = nil
            }
        }
        .onChange(of: pickedBanner) { _, item in
            guard let item else { return }
            bannerBusy = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                bannerBusy = false
                pickedBanner = nil
                guard let data else {
                    Toaster.shared.show("Banner not changed", detail: "That picture couldn't be read", icon: "photo")
                    return
                }
                if let problem = media.setBanner(data) {
                    Toaster.shared.show("Banner not changed", detail: problem, icon: "photo")
                }
            }
        }
    }

    // MARK: preview

    @ViewBuilder
    private func preview(me: Profile?, name: String) -> some View {
        if tab == .card {
            ProfileLeaningCard(name: name,
                               number: me?.friendCode.replacingOccurrences(of: "RP-", with: "") ?? "00000000000",
                               caption: me.map { "@\($0.username)" } ?? "your RePlay card")
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
                .transition(.opacity)
        } else {
            hero(me: me, name: name)
                .transition(.opacity)
        }
    }

    /// your page as friends see it: the banner, your picture sitting on its edge, your name and @ underneath
    private func hero(me: Profile?, name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                PhotosPicker(selection: $pickedBanner, matching: .images) {
                    ZStack {
                        LinearGradient(colors: [Color(red: 0x3A / 255, green: 0x3A / 255, blue: 0x44 / 255),
                                                Color(red: 0x1F / 255, green: 0x1F / 255, blue: 0x26 / 255)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        if let banner = media.banner {
                            AnimatedPicture(data: banner, key: "studio-banner-\(media.version)")
                        } else {
                            VStack(spacing: 6) {
                                Image(systemName: "plus").font(.system(size: 26, weight: .medium))
                                Text("Tap to add a banner").font(.inter(13, .semibold))
                            }
                            .foregroundStyle(.white.opacity(0.65))
                        }
                        if bannerBusy { ProgressView().tint(.white) }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if media.banner != nil { EditBubble().padding(12) }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
                .buttonStyle(Pressable(scale: 0.98))
                .accessibilityLabel(media.banner == nil ? "Add a banner" : "Change your banner")

                // the picture overlaps the banner's bottom edge, ringed in the page colour so it reads as cut out
                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                    ZStack(alignment: .bottomTrailing) {
                        MyPicture(name: name, still: me.flatMap { social.avatars[$0.id] }, size: 102)
                            .padding(5)
                            .background(Circle().fill(Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1C / 255)))
                            .overlay { if photoBusy { ProgressView().tint(.white) } }
                        EditBubble().offset(x: -2, y: -2)
                    }
                }
                .buttonStyle(Pressable(scale: 0.94))
                .padding(.leading, 18)
                .accessibilityLabel("Change your picture")
            }
            .frame(height: 230)
            Text(name)
                .font(.inter(24, .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.top, 10)
                .padding(.leading, 6)
            if let me {
                Text("@\(me.username)")
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.leading, 6)
                if me.isOwner { OwnerTag().padding(.leading, 4).padding(.top, 8) }
            }
        }
        .padding(.horizontal, 18)
    }

    // MARK: tabs

    private var tabs: some View {
        HStack(spacing: 6) {
            ForEach(StudioTab.allCases) { t in
                let on = t == tab
                Button {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { tab = t }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: t.icon).font(.system(size: 12, weight: .semibold))
                        Text(t.rawValue).font(.inter(13, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(on ? Color.black : Color.white.opacity(0.7))
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(Capsule().fill(on ? Color.white : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(Capsule().fill(Color(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2C / 255)))
    }

    @ViewBuilder private var lookTab: some View {
        StudioGroup(title: "Picture", hint: "Still or moving, a GIF keeps moving on your card and profile") {
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                StudioActionRow(icon: "photo", text: "Change picture")
            }
            .buttonStyle(Pressable(scale: 0.98))
            if media.loop != nil {
                Button {
                    Haptics.tap()
                    media.setLoop(nil)
                } label: {
                    StudioActionRow(icon: "pause.circle", text: "Stop the moving picture", danger: true)
                }
                .buttonStyle(Pressable(scale: 0.98))
            }
        }
        StudioGroup(title: "Banner", hint: "Shows behind your card. A GIF keeps moving.") {
            PhotosPicker(selection: $pickedBanner, matching: .images) {
                StudioActionRow(icon: "photo.artframe", text: media.banner == nil ? "Add a banner" : "Change banner")
            }
            .buttonStyle(Pressable(scale: 0.98))
            if media.banner != nil {
                Button {
                    Haptics.tap()
                    _ = media.setBanner(nil)
                } label: {
                    StudioActionRow(icon: "trash", text: "Remove banner", danger: true)
                }
                .buttonStyle(Pressable(scale: 0.98))
            }
            ChristmasBannerRow(ink: .white)
                .padding(.top, 6)
        }
    }

    @ViewBuilder private var cardTab: some View {
        Text("Pick a finish, it changes on the card above right away")
            .font(.inter(13, .medium))
            .foregroundStyle(.white.opacity(0.55))
            .padding(.horizontal, 4)
        CardFinishPicker()
        Text("Friends see your finish on your card, on iPhone and Android.")
            .font(.inter(12, .medium))
            .foregroundStyle(.white.opacity(0.4))
            .padding(.horizontal, 4)
    }

    @ViewBuilder private var accountTab: some View {
        StudioGroup(title: "Display name", hint: "Your @ stays the same, this is the name on your card") {
            TextField("Your name", text: $name)
                .font(.inter(16, .semibold))
                .foregroundStyle(.white)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(red: 0x35 / 255, green: 0x35 / 255, blue: 0x35 / 255)))
                .onChange(of: name) { _, new in if new.count > 40 { name = String(new.prefix(40)) } }
        }
        Text("Your picture and name are shared with your friends only.")
            .font(.inter(12, .bold))
            .foregroundStyle(.white.opacity(0.4))
            .padding(.horizontal, 4)
    }

    // MARK: done

    private func doneBar(me: Profile?) -> some View {
        Button {
            Haptics.tap()
            save(me: me)
        } label: {
            Text(saving ? "Saving…" : "Done")
                .font(.inter(17, .bold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(Color.white))
        }
        .buttonStyle(Pressable(scale: 0.97))
        .disabled(saving || photoBusy || bannerBusy)
        .padding(.horizontal, 18)
        .padding(.top, 28)
        .padding(.bottom, 12)
        .background(
            LinearGradient(colors: [.clear, Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1C / 255)],
                           startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        )
    }

    private func save(me: Profile?) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // nothing changed in the name: just close, the picture and banner saved the moment they were picked
        guard let me, !clean.isEmpty, clean != me.displayName else {
            dismiss()
            return
        }
        saving = true
        Task {
            if let problem = await social.setDisplayName(clean) {
                Toaster.shared.show("Name not saved", detail: problem, icon: "exclamationmark.triangle.fill")
            }
            saving = false
            dismiss()
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            Toaster.shared.show("Picture not changed", detail: "That picture couldn't be read", icon: "photo")
            return
        }
        // a GIF keeps moving on this phone (your card, your profile); friends get its first frame, like before
        media.setLoop(ProfileMedia.moves(data) ? data : nil)
        guard let jpeg = image.squareThumbnail(256).jpegData(compressionQuality: 0.82) else { return }
        if let problem = await social.uploadAvatar(jpeg) {
            Toaster.shared.show("Picture not changed", detail: problem, icon: "photo")
        }
    }
}

/// the little pencil on things you can tap to change
private struct EditBubble: View {
    var body: some View {
        Image(systemName: "pencil")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: 30, height: 30)
            .background(Circle().fill(Color.white))
    }
}

/// a rounded card with a title, an optional hint and its rows
private struct StudioGroup<Content: View>: View {
    let title: String
    var hint: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.inter(17, .bold)).foregroundStyle(.white)
            if let hint {
                Text(hint).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.55))
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2C / 255)))
    }
}

/// one row inside a group: an icon in a circle and what it does
private struct StudioActionRow: View {
    let icon: String
    let text: String
    var danger = false

    var body: some View {
        let ink = danger ? Color(red: 1, green: 0x6B / 255, blue: 0x6B / 255) : Color.white
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: 32, height: 32)
                .background(Circle().fill(ink.opacity(0.12)))
            Text(text).font(.inter(15, .semibold)).foregroundStyle(ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0x35 / 255, green: 0x35 / 255, blue: 0x35 / 255)))
        .contentShape(Rectangle())
    }
}
