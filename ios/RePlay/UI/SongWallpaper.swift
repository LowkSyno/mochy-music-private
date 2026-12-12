import AppIntents
import Photos
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// A phone wallpaper made from the song's cover. Apps can't change your wallpaper themselves, so it lands
// in Photos (Share → Use as Wallpaper), or a Shortcut runs "Get song wallpaper" then "Set Wallpaper".

enum WallpaperLook: String, CaseIterable, Identifiable, AppEnum {
    case glow, poster, full, minimal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .glow: return "Glow"
        case .poster: return "Poster"
        case .full: return "Cover"
        case .minimal: return "Minimal"
        }
    }

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Wallpaper look"
    static let caseDisplayRepresentations: [WallpaperLook: DisplayRepresentation] = [
        .glow: "Glow",
        .poster: "Poster",
        .full: "Full cover",
        .minimal: "Minimal",
    ]
}

/// The wallpaper itself, drawn at an iPhone Pro Max's size in points (1290 × 2796 pixels at 3×).
/// The art sits below where the clock goes, and above the flashlight and camera buttons.
struct WallpaperArt: View {
    static let canvas = CGSize(width: 430, height: 932)

    let song: Song
    let cover: UIImage?
    let palette: Covers.Palette
    let look: WallpaperLook
    var showTitle = true

    private var deep: Color { Color(hexString: palette.deep) }

    var body: some View {
        ZStack(alignment: .top) {
            deep
            switch look {
            case .glow: glow
            case .poster: poster
            case .full: full
            case .minimal: minimal
            }
        }
        .frame(width: Self.canvas.width, height: Self.canvas.height)
        .clipped()
        .foregroundStyle(.white)
    }

    private var glow: some View {
        ZStack(alignment: .top) {
            art(fill: true)
                .frame(width: Self.canvas.width, height: Self.canvas.height)
                .blur(radius: 55, opaque: true)
                .saturation(1.25)
            LinearGradient(colors: [.black.opacity(0.18), .black.opacity(0.04), .black.opacity(0.5)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 26) {
                art()
                    .frame(width: 272, height: 272)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: .black.opacity(0.45), radius: 30, y: 16)
                if showTitle { names(size: 24, center: true) }
            }
            .padding(.top, 360)
        }
    }

    private var poster: some View {
        ZStack(alignment: .top) {
            art(fill: true)
                .frame(width: 540, height: 540)
                .frame(width: Self.canvas.width, height: 540)
                .clipped()
            LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: deep, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 541)
            if showTitle {
                names(size: 40, center: false)
                    .padding(.horizontal, 30)
                    .frame(width: Self.canvas.width, alignment: .leading)
                    .padding(.top, 560)
            }
        }
    }

    private var full: some View {
        ZStack(alignment: .bottomLeading) {
            art(fill: true)
                .frame(width: Self.canvas.width, height: Self.canvas.height)
                .clipped()
            if showTitle {
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                names(size: 30, center: false)
                    .padding(.horizontal, 30)
                    .padding(.bottom, 170)
            }
        }
        .frame(width: Self.canvas.width, height: Self.canvas.height)
    }

    private var minimal: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hexString: palette.tint), deep], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hexString: palette.glow).opacity(0.38), .clear],
                           center: UnitPoint(x: 0.5, y: 0.53), startRadius: 0, endRadius: 300)
            VStack(spacing: 22) {
                art()
                    .frame(width: 190, height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                if showTitle { names(size: 19, center: true) }
            }
            .padding(.top, 400)
        }
    }

    @ViewBuilder private func art(fill: Bool = false) -> some View {
        if let cover {
            Image(uiImage: cover).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
        } else {
            ZStack {
                Color(hexString: palette.tint)
                Image(systemName: "music.note").font(.system(size: 64, weight: .semibold)).opacity(0.6)
            }
        }
    }

    private func names(size: CGFloat, center: Bool) -> some View {
        VStack(alignment: center ? .center : .leading, spacing: 4) {
            Text(song.title)
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .lineLimit(2)
            Text(song.artist)
                .font(.system(size: size * 0.66, weight: .semibold))
                .opacity(0.75)
                .lineLimit(1)
        }
        .multilineTextAlignment(center ? .center : .leading)
        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
        .padding(.horizontal, center ? 40 : 0)
    }
}

@MainActor
enum SongWallpaper {
    /// the sharpest cover we can get: the one already on the lock screen, or a fresh download
    static func cover(for song: Song) async -> UIImage? {
        let player = Player.shared
        if player.current?.id == song.id, let art = player.cover { return art }
        return await Covers.lockScreenCover(for: song)
    }

    static func render(_ art: WallpaperArt, scale: CGFloat) -> UIImage? {
        let renderer = ImageRenderer(content: art)
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    static func make(song: Song, look: WallpaperLook, showTitle: Bool) async -> UIImage? {
        let cover = await cover(for: song)
        let palette = cover.map { Covers.palette(of: $0) } ?? .plain
        return render(WallpaperArt(song: song, cover: cover, palette: palette, look: look, showTitle: showTitle), scale: 3)
    }
}

/// Pick a look, see it under a lock screen clock, save it to Photos.
struct WallpaperSheet: View {
    let song: Song

    @Environment(\.dismiss) private var dismiss
    @State private var cover: UIImage?
    @State private var palette = Covers.Palette.plain
    @State private var look: WallpaperLook = .glow
    @State private var showTitle = true
    @State private var preview: UIImage?
    @State private var saving = false
    @State private var saved = false

    private var art: WallpaperArt {
        WallpaperArt(song: song, cover: cover, palette: palette, look: look, showTitle: showTitle)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    phone
                    Picker("Look", selection: $look) {
                        ForEach(WallpaperLook.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Song name", isOn: $showTitle)
                        .tint(Theme.accent)
                        .padding(.horizontal, 4)
                    Text("It saves to Photos. Open it there, tap Share, then Use as Wallpaper.\nWant a new one every song? In the Shortcuts app, add Re:Play's \u{201C}Get song wallpaper\u{201D} with a Set Wallpaper step after it.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Wallpaper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { saveButton }
        }
        .task { await load() }
        .onChange(of: look) { render() }
        .onChange(of: showTitle) { render() }
    }

    private var phone: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return ZStack {
            if let preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .overlay { LockClock() }
            } else {
                shape.fill(Color.white.opacity(0.06))
                    .aspectRatio(WallpaperArt.canvas.width / WallpaperArt.canvas.height, contentMode: .fit)
                    .overlay { ProgressView() }
            }
        }
        .frame(height: 470)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.2), value: look)
    }

    private var saveButton: some View {
        Button { Task { await save() } } label: {
            Label(saved ? "Saved to Photos" : (saving ? "Saving…" : "Save to Photos"),
                  systemImage: saved ? "checkmark.circle.fill" : "square.and.arrow.down")
                .font(.headline)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Capsule().fill(Theme.gradient))
        }
        .buttonStyle(Pressable())
        .disabled(preview == nil || saving)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    @MainActor private func load() async {
        cover = await SongWallpaper.cover(for: song)
        if let cover { palette = Covers.palette(of: cover) }
        render()
    }

    @MainActor private func render() {
        saved = false
        // a lighter copy for the preview; the saved one is drawn sharp at 3×
        preview = SongWallpaper.render(art, scale: 1.5)
    }

    @MainActor private func save() async {
        saving = true
        defer { saving = false }
        guard let data = SongWallpaper.render(art, scale: 3)?.jpegData(compressionQuality: 0.95) else {
            Toaster.shared.show("Couldn't make the wallpaper", icon: "exclamationmark.triangle")
            return
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            Toaster.shared.show("Re:Play can't save to Photos", detail: "Allow it in Settings → Re:Play → Photos", icon: "photo")
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            saved = true
            Haptics.success()
            AppLog.note("wallpaper saved (\(look.rawValue))")
        } catch {
            Toaster.shared.show("Couldn't save to Photos", icon: "exclamationmark.triangle")
            AppLog.note("wallpaper save failed")
        }
    }
}

/// a stand-in lock screen clock on the preview, so you can see where the real one will sit
private struct LockClock: View {
    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            VStack(spacing: 0) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: h * 0.021, weight: .semibold))
                Text(Date.now.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                    .font(.system(size: h * 0.105, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.white.opacity(0.92))
            .shadow(color: .black.opacity(0.2), radius: 4)
            .frame(maxWidth: .infinity)
            .padding(.top, h * 0.075)
        }
        .allowsHitTesting(false)
    }
}

enum WallpaperError: Error, CustomLocalizedStringResourceConvertible {
    case nothingPlaying, failed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .nothingPlaying: return "Nothing is playing in Re:Play right now"
        case .failed: return "Couldn't make the wallpaper"
        }
    }
}

/// For Shortcuts: "Get song wallpaper" → "Set Wallpaper" puts the song on your Lock Screen.
struct SongWallpaperIntent: AppIntent {
    static let title: LocalizedStringResource = "Get song wallpaper"
    static let description = IntentDescription("Makes a wallpaper from the song playing in Re:Play. Put a Set Wallpaper step after it to show the song on your Lock Screen.")

    @Parameter(title: "Look", default: .glow)
    var look: WallpaperLook

    @Parameter(title: "Song name", default: true)
    var showTitle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Get a \(\.$look) wallpaper of the song playing") {
            \.$showTitle
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        guard let song = Player.shared.current else { throw WallpaperError.nothingPlaying }
        guard let data = await SongWallpaper.make(song: song, look: look, showTitle: showTitle)?.jpegData(compressionQuality: 0.92) else {
            throw WallpaperError.failed
        }
        AppLog.note("wallpaper made for Shortcuts (\(look.rawValue))")
        return .result(value: IntentFile(data: data, filename: "Re-Play wallpaper.jpg", type: .jpeg))
    }
}

/// TEMP: all four looks side by side for the automatic screenshots; comes out next commit
struct WallpaperCheckGrid: View {
    let song: Song
    @State private var shots: [UIImage] = []

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(shots.indices, id: \.self) { i in
                Image(uiImage: shots[i]).resizable().scaledToFit().overlay { LockClock() }
            }
        }
        .padding(8)
        .frame(maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .task {
            let cover = await SongWallpaper.cover(for: song)
            let palette = cover.map { Covers.palette(of: $0) } ?? .plain
            shots = WallpaperLook.allCases.compactMap {
                SongWallpaper.render(WallpaperArt(song: song, cover: cover, palette: palette, look: $0), scale: 1.5)
            }
            AppLog.note("wallpaper check: \(shots.count) looks, cover \(cover == nil ? "no" : "yes")")
        }
    }
}
