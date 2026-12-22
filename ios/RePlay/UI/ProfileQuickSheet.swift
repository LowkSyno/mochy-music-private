import SwiftUI

// Tapping your picture at the top of Home: a small card grows out of it, like Android's profile popup.
// Your picture, name and a "Re:Play page" pill on the dotted card (your banner behind it if you set one),
// then a few quick ways on. Tap outside and it shrinks back into the picture.

/// where the popup sends you once it's shrunk away
enum ProfileQuickDestination: Hashable {
    case editProfile, customisation, settings, stats
}

struct ProfileQuickPopup: View {
    /// where to go once it's shrunk away, a page or one of the tabs (neither: just closed)
    let close: (_ to: ProfileQuickDestination?, _ tab: AppTab?) -> Void

    @State private var shown = false

    private var social: Social { Social.shared }
    private var media: ProfileMedia { ProfileMedia.shared }
    private var name: String { social.me?.name ?? "You" }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(shown ? 0.54 : 0)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { leave(nil) }
                .accessibilityLabel("Close")
                .accessibilityAddTraits(.isButton)
            card
                .frame(width: 292)
                .scaleEffect(shown ? 1 : 0.14, anchor: .topTrailing)
                .opacity(shown ? 1 : 0)
                .padding(.top, 6)
                .padding(.trailing, Theme.inset - 4)
        }
        .onAppear {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { shown = true }
        }
    }

    private var card: some View {
        VStack(spacing: 8) {
            hero
            // the simple bars have no Friends tab
            if AppStyle.shared.isSimple(.bars) {
                let asking = social.pendingIncoming.count
                row(icon: "person.2", title: asking > 0 ? "Friends (\(asking) new)" : "Friends") { leave(nil, tab: .friends) }
            }
            row(icon: "pencil", title: "Edit profile") { leave(.editProfile) }
            VStack(spacing: 0) {
                row(icon: "paintpalette", title: "Customisation", grouped: true) { leave(.customisation) }
                Divider().overlay(Color.white.opacity(0.08)).padding(.leading, 50)
                row(icon: "chart.bar", title: "Listening stats", grouped: true) { leave(.stats) }
                Divider().overlay(Color.white.opacity(0.08)).padding(.leading, 50)
                row(icon: "gearshape", title: "Settings", grouped: true) { leave(.settings) }
            }
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Self.surface))
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Self.sheet))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
    }

    /// the dotted card: picture, name, and the pill to your Re:Play page
    private var hero: some View {
        VStack(spacing: 0) {
            MyPicture(name: name, still: social.me.flatMap { social.avatars[$0.id] }, size: 74)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2))
            HStack(spacing: 5) {
                Text(name)
                    .font(.inter(19, .bold))
                    .tracking(-0.6)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if social.me?.isOwner == true {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.white)
                }
            }
            .padding(.top, 12)
            if let code = social.me?.friendCode {
                Text(code)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 3)
            }
            Button { leave(nil, tab: .settings) } label: {
                Text("Re:Play page")
                    .font(.inter(11.5, .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(Pressable())
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 22)
        .padding(.bottom, 18)
        .padding(.horizontal, 14)
        .background {
            ZStack {
                Self.surface
                if let banner = media.banner {
                    AnimatedPicture(data: banner, key: "banner-\(media.version)")
                    LinearGradient(colors: [.black.opacity(0.35), .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                } else {
                    DotGrid()
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func row(icon: String, title: String, grouped: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 22)
                Text(title)
                    .font(.inter(15, .semibold))
                    .tracking(-0.3)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background {
                if !grouped { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Self.surface) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    /// shrinks back into the picture, then goes where you picked
    private func leave(_ to: ProfileQuickDestination?, tab: AppTab? = nil) {
        Haptics.tap()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { shown = false }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 260_000_000)
            close(to, tab)
        }
    }

    /// the popup's own near-black and the id card's charcoal, like Android's
    static let sheet = Color(red: 0x0C / 255, green: 0x0C / 255, blue: 0x0D / 255)
    static let surface = Color(red: 0x17 / 255, green: 0x17 / 255, blue: 0x18 / 255)
}
