import Photos
import SwiftUI

// Hold the cover in the player and the players come up side by side, drawn with the song that's playing. Tap one and the
// player behind changes right away. The same three are in Settings → Customisation.

struct PlayerLookSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text("Switch player").font(.inter(20, .bold)).tracking(-0.5)
                Text(PlayerLooks.shared.now.note)
                    .font(.inter(13, .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .contentTransition(.opacity)
            }
            PlayerLookChooser(ink: .white)
            Text("Hold the cover any time to come back here")
                .font(.inter(12, .medium))
                .foregroundStyle(.white.opacity(0.45))
        }
        .padding(.horizontal, 20)
        .padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .background(Theme.night.ignoresSafeArea())
        .presentationDetents([.height(400)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .presentationBackgroundInteraction(.enabled)
        .darkSheet()
    }
}

/// the three players side by side, the one in use ringed
struct PlayerLookChooser: View {
    var ink: Color = Theme.ink
    @State private var palette = Covers.Palette.plain

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(PlayerLook.allCases) { look in choice(look) }
        }
        .frame(maxWidth: 380)
        .onAppear { paint() }
        .onChange(of: Player.shared.cover) { paint() }
    }

    private func paint() {
        palette = Player.shared.cover.map { Covers.palette(of: $0) } ?? .plain
    }

    private func choice(_ look: PlayerLook) -> some View {
        let on = PlayerLooks.shared.now == look
        return Button {
            guard !on else { return }
            Haptics.thud()
            withAnimation(.easeInOut(duration: 0.35)) { PlayerLooks.shared.pick(look) }
        } label: {
            VStack(spacing: 9) {
                PlayerLookPhone(look: look, cover: Player.shared.cover, palette: palette)
                    .padding(5)
                    .overlay {
                        RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(ink.opacity(on ? 0.9 : 0), lineWidth: 2)
                    }
                HStack(spacing: 5) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 13, weight: .semibold))
                    Text(look.title).font(.inter(14, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundStyle(ink)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(Pressable(scale: 0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(look.title) player. \(look.note)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// a little phone with one of the players on it, everything in hundredths of its width
private struct PlayerLookPhone: View {
    let look: PlayerLook
    let cover: UIImage?
    let palette: Covers.Palette

    var body: some View {
        Color.clear
            .aspectRatio(100.0 / 206.0, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let u = geo.size.width / 100
                    ZStack(alignment: .top) {
                        switch look {
                        case .replay: replay(u)
                        case .melt: melt(u)
                        case .simple: simple(u)
                        }
                        Capsule().fill(.white.opacity(0.5)).frame(width: 16 * u, height: 2 * u).padding(.top, 6 * u)
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1))
    }

    @ViewBuilder private func art(_ w: CGFloat, _ h: CGFloat) -> some View {
        Group {
            if let cover {
                Image(uiImage: cover).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [LookArt.rgb(0xFF7A59), LookArt.rgb(0xD63BA0), LookArt.rgb(0x6A3DF0)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .frame(width: w, height: h)
        .clipped()
    }

    private func words(_ u: CGFloat, tint: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 3 * u) {
            Capsule().fill(tint).frame(width: 46 * u, height: 5 * u)
            Capsule().fill(tint.opacity(0.6)).frame(width: 30 * u, height: 3.6 * u)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bar(_ u: CGFloat, tint: Color, thick: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.white.opacity(0.24))
            Capsule().fill(tint).frame(width: 32 * u)
        }
        .frame(height: thick * u)
    }

    private func buttons(_ u: CGFloat, size: CGFloat, tint: Color = .white) -> some View {
        HStack(spacing: size * 0.95 * u) {
            Image(systemName: "backward.fill").font(.system(size: size * 0.72 * u, weight: .bold))
            Image(systemName: "pause.fill").font(.system(size: size * u, weight: .black))
            Image(systemName: "forward.fill").font(.system(size: size * 0.72 * u, weight: .bold))
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity)
    }

    private func soft(_ u: CGFloat) -> some View {
        art(100 * u, 206 * u).blur(radius: 14 * u, opaque: true).overlay(Color.black.opacity(0.34))
    }

    private func replay(_ u: CGFloat) -> some View {
        ZStack(alignment: .top) {
            soft(u)
            art(100 * u, 116 * u)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            VStack(spacing: 8 * u) {
                words(u)
                bar(u, tint: Color(hexString: palette.accent), thick: 2.4)
                buttons(u, size: 15)
            }
            .padding(.horizontal, 9 * u)
            .padding(.top, 106 * u)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 6 * u, style: .continuous).fill(.white.opacity(0.14)).frame(width: 74 * u, height: 5 * u)
                RoundedRectangle(cornerRadius: 7 * u, style: .continuous).fill(.white.opacity(0.24)).frame(width: 84 * u, height: 26 * u)
                    .overlay(alignment: .leading) { Capsule().fill(.white.opacity(0.8)).frame(width: 40 * u, height: 4 * u).padding(.leading, 8 * u) }
                    .padding(.bottom, -5 * u)
            }
        }
    }

    private func melt(_ u: CGFloat) -> some View {
        let ink = MeltInk(accent: palette.accent)
        return ZStack(alignment: .top) {
            soft(u)
            art(100 * u, 128 * u)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.45), .init(color: .black.opacity(0.5), location: 0.74), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            VStack(spacing: 8 * u) {
                HStack(spacing: 0) {
                    words(u, tint: ink.ink)
                    Image(systemName: "star.fill").font(.system(size: 9 * u)).foregroundStyle(ink.lit)
                }
                bar(u, tint: ink.lit, thick: 3.6)
                buttons(u, size: 20, tint: ink.ink)
                HStack {
                    Image(systemName: "quote.bubble")
                    Spacer()
                    Image(systemName: "headphones")
                    Spacer()
                    Image(systemName: "list.bullet")
                }
                .font(.system(size: 8 * u, weight: .semibold))
                .foregroundStyle(ink.soft)
                .padding(.horizontal, 8 * u)
                .padding(.top, 2 * u)
            }
            .padding(.horizontal, 9 * u)
            .padding(.top, 118 * u)
        }
    }

    private func simple(_ u: CGFloat) -> some View {
        ZStack(alignment: .top) {
            Color(hexString: palette.tint).overlay(Color.black.opacity(0.16))
            VStack(spacing: 9 * u) {
                art(88 * u, 88 * u).clipShape(RoundedRectangle(cornerRadius: 4 * u, style: .continuous))
                VStack(spacing: 9 * u) {
                    words(u)
                    buttons(u, size: 16)
                    bar(u, tint: .white, thick: 1.8)
                }
                .padding(.horizontal, 3 * u)
            }
            .padding(.horizontal, 6 * u)
            .padding(.top, 28 * u)
        }
    }
}

/// Save or use the cover: into Photos, as a wallpaper, or sent to somebody.
struct CoverSheet: View {
    let song: Song
    let wallpaper: () -> Void

    @State private var cover: UIImage?
    @State private var missing = false
    @State private var saving = false
    @State private var saved = false

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                if let cover {
                    Image(uiImage: cover).resizable().scaledToFit()
                } else {
                    Color.white.opacity(0.06).aspectRatio(1, contentMode: .fit)
                        .overlay { if missing { Image(systemName: "photo").font(.system(size: 34)).opacity(0.5) } else { ProgressView().tint(.white) } }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
            .frame(maxWidth: 250, maxHeight: 250)
            VStack(spacing: 2) {
                Text(song.title).font(.inter(17, .bold)).lineLimit(1)
                Text(missing ? "Couldn't get this cover, try again in a moment" : song.artist)
                    .font(.inter(14, .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
            VStack(spacing: 8) {
                Button { Task { await save() } } label: {
                    face(saved ? "checkmark" : "square.and.arrow.down", saved ? "Saved to Photos" : "Save cover", "Goes to your photos")
                }
                .disabled(cover == nil || saving || saved)
                Button(action: wallpaper) { face("iphone", "Use as wallpaper", "Made to fit your screen") }
                if let cover {
                    let picture = Image(uiImage: cover)
                    ShareLink(item: picture, preview: SharePreview(song.title, image: picture)) {
                        face("square.and.arrow.up", "Share cover", "Send it to somebody")
                    }
                }
            }
            .buttonStyle(Pressable(scale: 0.98))
        }
        .padding(.horizontal, 20)
        .padding(.top, 34)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .background(Theme.night.ignoresSafeArea())
        .presentationDetents([.height(600), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .darkSheet()
        .task {
            cover = await SongWallpaper.cover(for: song)
            missing = cover == nil
        }
    }

    private func face(_ icon: String, _ title: String, _ note: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(Circle().fill(.white.opacity(0.1)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.inter(15, .semibold))
                Text(note).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.white.opacity(0.06)))
        .contentShape(Rectangle())
    }

    private func save() async {
        guard let data = cover?.jpegData(compressionQuality: 0.95) else { return }
        saving = true
        defer { saving = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            Toaster.shared.show("Re:Play can't save to Photos", detail: "Allow it in Settings → Re:Play → Photos", icon: "photo")
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            withAnimation { saved = true }
            Haptics.success()
        } catch {
            Toaster.shared.show("Couldn't save to Photos", icon: "exclamationmark.triangle")
        }
    }
}
