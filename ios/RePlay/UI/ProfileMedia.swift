import ImageIO
import PhotosUI
import SwiftUI
import UIKit

// Your profile banner and a moving profile picture, like Android's ProfileBanner.kt and AvatarLoop.kt: a picture,
// a GIF or an animated WebP. A moving one is kept as it is (so it has to stay small enough
// to play smoothly); a still one is shrunk. Friends see the banner too (Social/Banners.swift);
// of your profile picture they still get a still one, as before.

@MainActor
@Observable
final class ProfileMedia {
    static let shared = ProfileMedia()

    /// the banner behind your card on the profile page, nil without one
    private(set) var banner: Data?
    /// your moving profile picture, nil without one
    private(set) var loop: Data?
    /// changes whenever one of them does, so the views showing them know to start over
    private(set) var version = 0
    /// the Christmas banner that's on, by its name in the app's assets; your own one waits underneath
    private(set) var holiday: String?
    private static let holidayKey = "rp.banner.holiday"

    /// a moving banner is kept as it is, so it has to stay small enough to play smoothly
    static let maxMovingBytes = 10 * 1024 * 1024
    /// a still picture is shrunk anyway; this only keeps huge files from stalling the phone while they're read
    static let maxStillBytes = 25 * 1024 * 1024

    private init() {
        banner = try? Data(contentsOf: Self.file("profile-banner"))
        loop = try? Data(contentsOf: Self.file("profile-loop"))
        holiday = banner == nil ? nil : UserDefaults.standard.string(forKey: Self.holidayKey)
    }

    private static func file(_ name: String) -> URL {
        let folder = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return folder.appendingPathComponent(name)
    }

    /// true when the picture really moves: a GIF or WebP with more than one frame
    nonisolated static func moves(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetCount(source) > 1
    }

    /// a picture shrunk to at most this many points wide, as a jpeg (or png when it has see-through parts)
    nonisolated static func still(_ data: Data, side: CGFloat) -> Data? {
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, options as CFDictionary) else { return nil }
        let thumb: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumb as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.85)
    }

    /// returns a problem to show, or nil when the banner was saved; taking a Christmas one off brings yours back
    func setBanner(_ data: Data?) -> String? {
        defer { Social.shared.bannerChanged() }
        guard holiday != nil else { return store(data) }
        let own = Self.file("profile-banner-own")
        if let problem = store(data ?? (try? Data(contentsOf: own))) { return problem }
        try? FileManager.default.removeItem(at: own)
        holiday = nil
        UserDefaults.standard.removeObject(forKey: Self.holidayKey)
        return nil
    }

    /// puts a Christmas banner on and keeps your own one for afterwards
    func wearHoliday(_ name: String, _ data: Data) -> String? {
        if holiday == nil {
            let own = Self.file("profile-banner-own")
            try? FileManager.default.removeItem(at: own)
            if let banner {
                do { try banner.write(to: own, options: .atomic) } catch { return "Couldn't keep your own banner safe" }
            }
        }
        if let problem = store(data) { return problem }
        holiday = name
        UserDefaults.standard.set(name, forKey: Self.holidayKey)
        Social.shared.bannerChanged()
        return nil
    }

    /// what friends are told about the banner that's on; nil without one
    var wire: String? {
        guard let banner else { return nil }
        if let holiday { return BannerWire.forBuiltIn(asset: holiday) }
        guard let kind = BannerWire.kind(of: banner) else { return nil }
        let made = (try? FileManager.default.attributesOfItem(atPath: Self.file("profile-banner").path)[.modificationDate]) as? Date
        return BannerWire.own(at: Int((made ?? Date(timeIntervalSince1970: 1)).timeIntervalSince1970 * 1000), kind: kind)
    }

    private func store(_ data: Data?) -> String? {
        guard let data else {
            banner = nil
            try? FileManager.default.removeItem(at: Self.file("profile-banner"))
            version += 1
            return nil
        }
        let kept: Data
        if Self.moves(data) {
            guard data.count <= Self.maxMovingBytes else { return "Moving banners can be up to 10 MB" }
            kept = data
        } else {
            guard data.count <= Self.maxStillBytes, let small = Self.still(data, side: 1600) else { return "That picture couldn't be read" }
            kept = small
        }
        do {
            try kept.write(to: Self.file("profile-banner"), options: .atomic)
        } catch {
            return "Couldn't save it"
        }
        banner = kept
        version += 1
        return nil
    }

    /// keeps a moving profile picture for this phone; nil clears it
    func setLoop(_ data: Data?) {
        if let data, Self.moves(data), data.count <= 15 * 1024 * 1024 {
            try? data.write(to: Self.file("profile-loop"), options: .atomic)
            loop = data
        } else {
            try? FileManager.default.removeItem(at: Self.file("profile-loop"))
            loop = nil
        }
        version += 1
    }
}

/// Plays a GIF or animated WebP one frame at a time (iOS decodes each frame as it's needed, so a long loop doesn't
/// fill the memory), or shows a still picture. It only plays while it's on screen and smooth mode is off.
struct AnimatedPicture: UIViewRepresentable {
    let data: Data
    /// changes when the picture does; comparing the bytes themselves on every redraw would be slow
    let key: String
    var fill = true

    func makeUIView(context: Context) -> AnimatedPictureView {
        let view = AnimatedPictureView()
        view.fill = fill
        view.show(data, key: key)
        return view
    }

    func updateUIView(_ view: AnimatedPictureView, context: Context) {
        view.fill = fill
        view.show(data, key: key)
    }
}

final class AnimatedPictureView: UIView {
    private var data: Data?
    private var key: String?
    /// bumped to stop the frames of an older run
    private var run = 0

    var fill = true {
        didSet { layer.contentsGravity = fill ? .resizeAspectFill : .resizeAspect }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        isUserInteractionEnabled = false
        layer.contentsGravity = .resizeAspectFill
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ data: Data, key: String) {
        guard key != self.key else { return }
        self.key = key
        self.data = data
        start()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { run += 1 } else { start() }
    }

    private func start() {
        run += 1
        let mine = run
        guard let data, window != nil else { return }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return }
        let frames = CGImageSourceGetCount(source)
        if frames <= 1 || SmoothMode.on {
            layer.contents = CGImageSourceCreateImageAtIndex(source, 0, nil)
            return
        }
        // iOS hands over each frame on the main thread at the picture's own pace, until told to stop
        _ = CGAnimateImageDataWithBlock(data as CFData, nil) { [weak self] _, image, stop in
            let keepGoing = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.run == mine else { return false }
                self.layer.contents = image
                return true
            }
            if !keepGoing { stop.pointee = true }
        }
    }
}

/// Settings → Profile & friends → Banner: a wide preview to tap, and remove once there is one
struct ProfileBannerPicker: View {
    @State private var picked: PhotosPickerItem?
    @State private var saving = false

    private var media: ProfileMedia { ProfileMedia.shared }

    var body: some View {
        let banner = media.banner
        let version = media.version
        VStack(alignment: .leading, spacing: 10) {
            PhotosPicker(selection: $picked, matching: .images) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(red: 0x4F / 255, green: 0x4F / 255, blue: 0x4F / 255))
                    if let banner {
                        AnimatedPicture(data: banner, key: "banner-\(version)")
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    } else {
                        Image(systemName: "plus")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    if saving { ProgressView().tint(.white) }
                }
                .aspectRatio(16 / 7, contentMode: .fit)
            }
            .buttonStyle(Pressable(scale: 0.98))
            .disabled(saving)
            .accessibilityLabel(media.banner == nil ? "Add a banner" : "Change your banner")
            Text("Behind your card, and on your profile for friends. A GIF keeps moving.")
                .font(.inter(12, .medium))
                .foregroundStyle(SettingsLook.path)
                .padding(.horizontal, 4)
            if media.banner != nil {
                Button {
                    Haptics.tap()
                    _ = media.setBanner(nil)
                } label: {
                    Text("Remove banner")
                        .font(.inter(15, .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Capsule().fill(Theme.ink.opacity(0.1)))
                }
                .buttonStyle(Pressable(scale: 0.97))
            }
            ChristmasBannerRow()
                .padding(.top, 14)
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            saving = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                saving = false
                picked = nil
                guard let data else {
                    Toaster.shared.show("Banner not changed", detail: "That picture couldn't be read", icon: "photo")
                    return
                }
                if let problem = media.setBanner(data) {
                    Toaster.shared.show("Banner not changed", detail: problem, icon: "photo")
                } else {
                    Toaster.shared.show("Banner updated", icon: "checkmark.circle.fill")
                }
            }
        }
    }
}

/// a round picture of you: your moving one when you picked a GIF, else the still one friends see
struct MyPicture: View {
    let name: String
    let still: Data?
    let size: CGFloat

    private var media: ProfileMedia { ProfileMedia.shared }

    var body: some View {
        if let loop = media.loop {
            AnimatedPicture(data: loop, key: "loop-\(media.version)")
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else if let still, let image = UIImage(data: still) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            ZStack {
                Circle().fill(Color(red: 0x5A / 255, green: 0x5A / 255, blue: 0x60 / 255))
                Text(String(name.first ?? "?").uppercased())
                    .font(.inter(size * 0.4, .bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .frame(width: size, height: size)
        }
    }
}
