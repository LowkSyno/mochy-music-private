import PhotosUI
import SwiftUI
import UIKit

// The ReEditor on iPhone, 2.0: a live copy of the album's page you work on with your fingers, a dock of tools along the
// bottom and one panel at a time over it. Pinch and drag the artwork, the title and stickers right on the page. Undo and
// redo, hold to see it without your changes, styles made from the cover, your own saved styles, and a look as a code
// for a friend. Kept on this phone only.

private enum ReTool: String, CaseIterable, Identifiable {
    case styles = "Styles"
    case artwork = "Artwork"
    case adjust = "Adjust"
    case title = "Title"
    case stickers = "Stickers"
    case colors = "Colours"
    case air = "Air"
    case songs = "Songs"
    case fonts = "Fonts"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .styles: return "wand.and.stars"
        case .artwork: return "photo"
        case .adjust: return "dial.medium"
        case .title: return "textformat"
        case .stickers: return "face.smiling"
        case .colors: return "paintpalette"
        case .air: return "snowflake"
        case .songs: return "music.note.list"
        case .fonts: return "character.cursor.ibeam"
        }
    }
    /// what your fingers do on the page while this tool is open
    var hint: String? {
        switch self {
        case .artwork: return "Drag and pinch the artwork"
        case .title: return "Pinch to size the title"
        case .stickers: return "Drag, pinch and turn a sticker"
        default: return nil
        }
    }
}

/// a whole look in one tap, the nine Android has
struct ReStyle: Identifiable {
    let name: String
    let background: UInt32?
    let primary: UInt32?
    let secondary: UInt32?
    let tertiary: UInt32?
    let lyrics: UInt32?
    var titleFont: TitleFont? = nil
    var bodyFont: TitleFont? = nil
    var vignette: Double = 0
    var grain: Double = 0
    var tint: UInt32? = nil
    var tintAmount: Double = 0.5
    var drift = false
    var blend: Double = 0.5
    /// what only this style does
    var extra: ((inout AlbumLook) -> Void)? = nil

    var id: String { name }

    func apply(to l: AlbumLook) -> AlbumLook {
        var n = l
        n.background = background
        n.primary = primary
        n.secondary = secondary
        n.tertiary = tertiary
        n.lyrics = lyrics
        // a logo stays a logo; otherwise the style's title font, or the album's own title
        if l.mode != .image {
            if let titleFont {
                n.mode = .font
                n.titleFontKey = titleFont.rawValue
            } else {
                n.mode = .normal
            }
        }
        n.bodyFont = bodyFont?.rawValue
        n.vignette = vignette
        n.grain = grain
        n.tint = tint
        n.tintAmount = tintAmount
        n.drift = drift
        n.blend = blend
        // nothing of the last style shines through
        let usual = AlbumLook()
        n.light = usual.light
        n.contrast = usual.contrast
        n.saturation = usual.saturation
        n.warmth = usual.warmth
        n.blur = usual.blur
        n.duoDark = nil
        n.duoLight = nil
        n.air = usual.air
        n.background2 = nil
        n.aura = usual.aura
        n.titleFill = usual.titleFill
        n.titleColor2 = nil
        n.titleSide = usual.titleSide
        n.titleCaps = usual.titleCaps
        n.titleSpacing = usual.titleSpacing
        n.titleGlow = usual.titleGlow
        n.titleTilt = usual.titleTilt
        n.buttonShape = usual.buttonShape
        n.buttonFill = usual.buttonFill
        n.rowStyle = usual.rowStyle
        let logoSize = l.size
        n.size = 1
        extra?(&n)
        if l.mode == .image { n.size = logoSize }
        return n
    }

    static let all: [ReStyle] = [
        ReStyle(name: "Midnight", background: 0xFF0B_0F1E, primary: 0xFFFF_FFFF, secondary: 0xFF9A_A4C7, tertiary: 0xFF6C_8CFF, lyrics: 0xFF9D_B4FF, vignette: 0.5, grain: 0.15, blend: 0.7),
        ReStyle(name: "Neon", background: 0xFF0A_0A0F, primary: 0xFFFF_FFFF, secondary: 0xFFFF_7AD9, tertiary: 0xFF00_F0FF, lyrics: 0xFFFF_4FD8, titleFont: .heavy, vignette: 0.45, tint: 0xFFFF_00CC, tintAmount: 0.28),
        ReStyle(name: "Paper", background: 0xFFF3_EEE3, primary: 0xFF1B_1B1B, secondary: 0xFF5C_574E, tertiary: 0xFFB4_532A, lyrics: 0xFFB4_532A, titleFont: .serif, bodyFont: .serif, grain: 0.4, blend: 0.8),
        ReStyle(name: "Sunset", background: 0xFF2A_0E14, primary: 0xFFFF_E9D6, secondary: 0xFFFF_B38A, tertiary: 0xFFFF_6A3D, lyrics: 0xFFFF_A45C, vignette: 0.3, tint: 0xFFFF_5A36, tintAmount: 0.25),
        ReStyle(name: "Ocean", background: 0xFF04_212B, primary: 0xFFE6_FBFF, secondary: 0xFF7F_D3E6, tertiary: 0xFF00_C2D1, lyrics: 0xFF5C_E1E6, drift: true, blend: 0.75),
        ReStyle(name: "Mono", background: 0xFF0E_0E0E, primary: 0xFFFF_FFFF, secondary: 0xFF9A_9A9A, tertiary: 0xFFFF_FFFF, lyrics: 0xFFFF_FFFF, titleFont: .mono, grain: 0.3, tint: 0xFF80_8080, tintAmount: 1),
        ReStyle(name: "Vapor", background: 0xFF1A_0F2E, primary: 0xFFFF_F1FF, secondary: 0xFFC7_A8FF, tertiary: 0xFFFF_71CE, lyrics: 0xFF01_CDFE, titleFont: .script, tint: 0xFFB9_67FF, tintAmount: 0.3, drift: true),
        ReStyle(name: "Gold", background: 0xFF14_110A, primary: 0xFFFF_F4D6, secondary: 0xFFD8_C08A, tertiary: 0xFFE7_B53C, lyrics: 0xFFF2_C14E, titleFont: .serif, vignette: 0.6),
        // keeps the album's own colours and just makes the artwork look shot on film
        ReStyle(name: "Film", background: nil, primary: nil, secondary: nil, tertiary: nil, lyrics: nil, vignette: 0.55, grain: 0.55, tint: 0xFFC9_A26B, tintAmount: 0.22),
    ]
}

/// a look copied from one album, waiting to be pasted on another; it lives until the app closes
@MainActor
enum ReClipboard {
    static var look: AlbumLook?
}

/// a colour of the page you can pick yourself
private enum ReRole: String, CaseIterable, Identifiable {
    case title = "Title"
    case title2 = "Title 2"
    case text = "Text"
    case buttons = "Buttons"
    case lyrics = "Lyrics"
    case page = "Page"
    case page2 = "Page end"

    var id: String { rawValue }
    var path: WritableKeyPath<AlbumLook, UInt32?> {
        switch self {
        case .title: return \.primary
        case .title2: return \.titleColor2
        case .text: return \.secondary
        case .buttons: return \.tertiary
        case .lyrics: return \.lyrics
        case .page: return \.background
        case .page2: return \.background2
        }
    }
    var hint: String {
        switch self {
        case .title: return "The title and the songs' names"
        case .title2: return "The title fades into this one"
        case .text: return "The artist, and the small text"
        case .buttons: return "Play, and the light behind the songs"
        case .lyrics: return "This album's lyrics, in the player"
        case .page: return "What the artwork melts into"
        case .page2: return "The page fades into this one further down"
        }
    }
}

/// one of the artwork's dials in Adjust
private enum ReDial: String, CaseIterable, Identifiable {
    case light = "Light"
    case contrast = "Contrast"
    case saturation = "Colour"
    case warmth = "Warmth"
    case blur = "Blur"
    case vignette = "Corners"
    case grain = "Grain"
    case melt = "Melt"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .light: return "sun.max.fill"
        case .contrast: return "circle.lefthalf.filled"
        case .saturation: return "drop.fill"
        case .warmth: return "thermometer.medium"
        case .blur: return "aqi.low"
        case .vignette: return "smallcircle.filled.circle"
        case .grain: return "circle.dotted"
        case .melt: return "square.bottomhalf.filled"
        }
    }
    var path: WritableKeyPath<AlbumLook, Double> {
        switch self {
        case .light: return \.light
        case .contrast: return \.contrast
        case .saturation: return \.saturation
        case .warmth: return \.warmth
        case .blur: return \.blur
        case .vignette: return \.vignette
        case .grain: return \.grain
        case .melt: return \.blend
        }
    }
    var range: ClosedRange<Double> {
        switch self {
        case .light, .contrast, .saturation, .warmth: return -1...1
        default: return 0...1
        }
    }
    var usual: Double { self == .melt ? 0.5 : 0 }
}

/// a filter for the artwork: sets Adjust's dials in one tap and leaves the rest of the page alone
private struct ReFilter: Identifiable {
    let name: String
    var light: Double = 0
    var contrast: Double = 0
    var saturation: Double = 0
    var warmth: Double = 0
    var blur: Double = 0
    var vignette: Double = 0
    var grain: Double = 0
    var dark: UInt32? = nil
    var bright: UInt32? = nil

    var id: String { name }

    func apply(to l: inout AlbumLook) {
        l.light = light
        l.contrast = contrast
        l.saturation = saturation
        l.warmth = warmth
        l.blur = blur
        l.vignette = vignette
        l.grain = grain
        l.duoDark = dark
        l.duoLight = bright
        l.tint = nil
    }

    static let all: [ReFilter] = [
        ReFilter(name: "None"),
        ReFilter(name: "Vivid", contrast: 0.2, saturation: 0.5),
        ReFilter(name: "Noir", contrast: 0.4, saturation: -1, vignette: 0.45),
        ReFilter(name: "Faded", light: 0.14, contrast: -0.4, saturation: -0.25),
        ReFilter(name: "Golden", light: 0.05, saturation: 0.1, warmth: 0.75),
        ReFilter(name: "Cold", contrast: 0.12, saturation: -0.15, warmth: -0.7),
        ReFilter(name: "Film", contrast: -0.12, warmth: 0.3, vignette: 0.45, grain: 0.55),
        ReFilter(name: "Haze", light: 0.16, contrast: -0.1, saturation: 0.15, blur: 0.14),
        ReFilter(name: "Night", light: -0.35, contrast: 0.2, warmth: -0.35, vignette: 0.6),
        ReFilter(name: "Blueprint", dark: 0xFF0A_1B5C, bright: 0xFFC4_E4FF),
        ReFilter(name: "Acid", dark: 0xFF1D_0040, bright: 0xFFD8_FF42),
        ReFilter(name: "Rose", dark: 0xFF33_0620, bright: 0xFFFF_C2D9),
        ReFilter(name: "Ember", dark: 0xFF17_0306, bright: 0xFFFF_7A4F),
        ReFilter(name: "Mint", dark: 0xFF02_2B2B, bright: 0xFFBF_FFE4),
    ]
}

struct ReEditorSheet: View {
    let albumId: String
    let title: String
    let cover: UIImage?
    /// the album's songs and artist, for the page's copy, Song loop and what Find on YouTube searches first
    var songs: [Song] = []
    var artist: String = ""
    /// the colours the page takes from the cover by itself, and the album's moving cover
    var autoPage: Color = Color(white: 0.12)
    var autoButton: Color? = nil
    var motion: URL? = nil

    @Environment(\.dismiss) private var dismiss
    /// the look being worked on; saved a moment after every change and when you leave
    @State private var look = AlbumLook()
    @State private var opened: AlbumLook?
    @State private var tool: ReTool? = .styles
    @State private var undoStack: [AlbumLook] = []
    @State private var redoStack: [AlbumLook] = []
    @State private var busy = false
    /// the colour being dragged, so one drag is one undo step
    @State private var colorBurst: String?
    @State private var finder: ReClipPurpose?
    @State private var pickingLoop = false

    @State private var pickedLogo: PhotosPickerItem?
    @State private var pickedArt: PhotosPickerItem?
    @State private var pickedSticker: PhotosPickerItem?
    @State private var pickedCutout: PhotosPickerItem?

    /// the cover's colours, the styles made from them, and a small cover for the cards
    @State private var palette: [UInt32] = []
    @State private var made: [ReStyle] = []
    @State private var thumb: UIImage?

    @State private var dial: ReDial = .light
    @State private var role: ReRole = .title
    @State private var sticker: String?
    @State private var asking: Question?
    @State private var answer = ""

    // fingers on the page
    @GestureState private var touching = false
    @GestureState private var comparing = false
    @State private var before: AlbumLook?
    @State private var snapped = false

    private enum Question: Identifiable {
        case styleName, words, change(String)
        var id: String {
            switch self {
            case .styleName: return "style"
            case .words: return "words"
            case .change(let id): return id
            }
        }
    }

    private var extras: AlbumExtras { AlbumExtras.shared }
    private var pageColor: Color { look.backgroundColor ?? autoPage }

    var body: some View {
        NavigationStack {
            editor
                .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        // the app's own toasts are under this full screen page
        .overlay(alignment: .top) { ToastView() }
        .sheet(item: $finder) { purpose in
            ReClipFinder(purpose: purpose, album: title, artist: artist) { pick in usePick(pick, for: purpose) }
        }
        .sheet(isPresented: $pickingLoop) {
            ReLoopPicker(songs: songs) { song in
                apply {
                    $0.artLoop = song
                    $0.artVideo = nil
                    $0.artFile = nil
                    $0.artMoving = false
                }
            }
        }
        .onAppear {
            guard opened == nil else { return }
            look = extras.look(albumId)
            opened = look
        }
        .task(id: look) {
            guard opened != nil else { return }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            extras.setLook(look, for: albumId, sweep: false)
        }
        .task {
            guard palette.isEmpty else { return }
            palette = RePalette.colors(of: cover)
            made = ReStyle.made(from: palette)
            thumb = await cover?.byPreparingThumbnail(ofSize: CGSize(width: 260, height: 260)) ?? cover
        }
    }

    private func done() {
        extras.setLook(look, for: albumId, sweep: false)
        // pictures swapped out while editing stay until now, so undo could bring them back
        extras.sweepMedia(for: albumId)
        dismiss()
    }

    /// a clip from Find on YouTube: a logo (its black made see-through, like Android), a cut-in strip, or artwork
    private func usePick(_ pick: ReClipPick, for purpose: ReClipPurpose) {
        apply {
            switch purpose {
            case .logo, .cutIn:
                $0.mode = .image
                $0.logoVideo = pick.videoId
                $0.logoLength = pick.length
                $0.logoTrimStart = 0
                $0.logoTrimEnd = nil
                $0.logoBlend = .noBlack
                if purpose == .cutIn, $0.logoFrame == .none { $0.logoFrame = .slant }
            case .artwork:
                $0.artVideo = pick.loop == nil ? pick.videoId : nil
                $0.artLoop = pick.loop
                $0.artFile = nil
                $0.artMoving = false
            }
        }
    }

    private var editor: some View {
        VStack(spacing: 0) {
            topBar
            stage
            if let tool {
                panel(tool)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            dock
        }
        .foregroundStyle(.white)
        .background {
            ZStack {
                Color.black
                LinearGradient(colors: [pageColor.opacity(0.6), pageColor.opacity(0.12)], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.4), value: look.background)
        }
        .ignoresSafeArea(.keyboard)
        .modifier(RePicked(item: $pickedLogo) { item in
            keep(item, tag: "logo") { l, file, moving in
                l.mode = .image
                l.imageFile = file
                l.logoMoving = moving
                l.logoVideo = nil
            }
        })
        .modifier(RePicked(item: $pickedArt) { item in
            keep(item, tag: "art") { l, file, moving in
                l.artFile = file
                l.artMoving = moving
                l.artVideo = nil
                l.artLoop = nil
                l.artZoom = 1
                l.artX = 0
                l.artY = 0
            }
        })
        .modifier(RePicked(item: $pickedSticker) { item in stickPhoto(item, cut: false) })
        .modifier(RePicked(item: $pickedCutout) { item in stickPhoto(item, cut: true) })
        .alert(questionTitle, isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { question in
            TextField(questionPrompt(question), text: $answer)
            Button("Cancel", role: .cancel) {}
            Button("OK") { answered(question) }
        }
    }

    private var questionTitle: String {
        switch asking {
        case .styleName: return "Name your style"
        case .change: return "Change the words"
        default: return "What should it say?"
        }
    }

    private func questionPrompt(_ question: Question) -> String {
        if case .styleName = question { return "My style" }
        return "Your words"
    }

    private func answered(_ question: Question) {
        let words = String(answer.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        switch question {
        case .styleName:
            ReMyStyles.shared.save(look, name: words)
            Haptics.success()
            Toaster.shared.show("Style saved", detail: "It's under Styles on every album", icon: "bookmark.fill")
        case .words:
            guard !words.isEmpty else { return }
            var new = ReSticker(kind: .words, value: words)
            new.color = look.primary ?? 0xFFFF_FFFF
            new.font = look.mode == .font ? look.titleFontKey : nil
            stick(new)
        case .change(let id):
            guard !words.isEmpty else { return }
            edit(id) { $0.value = words }
        }
    }

    // MARK: editing

    /// changes the look, one undo step
    private func apply(_ edit: (inout AlbumLook) -> Void) {
        pushUndo()
        colorBurst = nil
        var next = look
        edit(&next)
        withAnimation(.easeInOut(duration: 0.25)) { look = next }
    }

    /// a change in the middle of a drag: no new undo step
    private func live(_ edit: (inout AlbumLook) -> Void) {
        var next = look
        edit(&next)
        look = next
    }

    private func pushUndo() {
        undoStack.append(look)
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    private func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append(look)
        withAnimation(.easeInOut(duration: 0.25)) { look = last }
        colorBurst = nil
        Haptics.tap()
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(look)
        withAnimation(.easeInOut(duration: 0.25)) { look = next }
        colorBurst = nil
        Haptics.tap()
    }

    private func keep(_ item: PhotosPickerItem, tag: String, _ edit: @escaping (inout AlbumLook, String, Bool) -> Void) {
        busy = true
        Task {
            defer { busy = false }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let kept = extras.keepMedia(data, for: albumId, tag: tag) else {
                Toaster.shared.show("That picture didn't load", detail: "A GIF can be up to 20 MB", icon: "exclamationmark.circle")
                return
            }
            apply { edit(&$0, kept.file, kept.moving) }
        }
    }

    // MARK: stickers

    private var chosen: ReSticker? { look.stickers.first { $0.id == sticker } }

    private func stick(_ new: ReSticker) {
        guard look.stickers.count < 16 else {
            Toaster.shared.show("That's a lot of stickers", detail: "A page can hold 16", icon: "face.smiling")
            return
        }
        apply { $0.stickers.append(new) }
        sticker = new.id
        Haptics.thud()
    }

    private func edit(_ id: String, _ change: (inout ReSticker) -> Void) {
        apply { l in
            if let at = l.stickers.firstIndex(where: { $0.id == id }) { change(&l.stickers[at]) }
        }
    }

    private func editLive(_ id: String, _ change: (inout ReSticker) -> Void) {
        live { l in
            if let at = l.stickers.firstIndex(where: { $0.id == id }) { change(&l.stickers[at]) }
        }
    }

    private func stickPhoto(_ item: PhotosPickerItem, cut: Bool) {
        busy = true
        Task {
            defer { busy = false }
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                Toaster.shared.show("That picture didn't load", icon: "exclamationmark.circle")
                return
            }
            await stickImage(image, cut: cut)
        }
    }

    private func stickCover() {
        guard let cover else { return }
        busy = true
        Task {
            defer { busy = false }
            await stickImage(cover, cut: true)
        }
    }

    private func stickImage(_ image: UIImage, cut: Bool) async {
        var picture = image
        if cut {
            guard let lifted = await ReCutout.lift(image) else {
                Toaster.shared.show("Couldn't find anyone to cut out", detail: "It works best with a clear person or thing", icon: "scissors")
                return
            }
            picture = lifted
        }
        guard let png = picture.pngData(), let file = extras.keepPicture(png, for: albumId) else {
            Toaster.shared.show("That picture didn't save", icon: "exclamationmark.circle")
            return
        }
        stick(ReSticker(kind: .picture, value: file))
    }

    // MARK: top

    private var topBar: some View {
        HStack(spacing: 8) {
            roundButton("arrow.uturn.backward", enabled: !undoStack.isEmpty, label: "Undo", action: undo)
            roundButton("arrow.uturn.forward", enabled: !redoStack.isEmpty, label: "Redo", action: redo)
            Spacer(minLength: 4)
            VStack(spacing: 1) {
                Text("ReEditor").font(.inter(16, .black)).tracking(-0.4)
                Text(title).font(.inter(11, .medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
            Spacer(minLength: 4)
            if busy { ProgressView().tint(.white).frame(width: 40) } else { menu }
            Button(action: done) {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(.black)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white))
            }
            .buttonStyle(Pressable(scale: 0.9))
            .disabled(busy)
            .accessibilityLabel("Done")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    private var menu: some View {
        Menu {
            Button {
                answer = ""
                asking = .styleName
            } label: { Label("Save as my style", systemImage: "bookmark") }
            Button(action: copyCode) { Label("Copy a code for a friend", systemImage: "paperplane") }
            Button(action: pasteCode) { Label("Paste a friend's look", systemImage: "envelope.open") }
            Divider()
            Button {
                ReClipboard.look = look
                Toaster.shared.show("Look copied", detail: "Open another album's ReEditor to paste it", icon: "doc.on.doc")
            } label: { Label("Copy this look", systemImage: "doc.on.doc") }
            Button {
                if let copied = ReClipboard.look { apply { $0 = $0.dressed(in: copied) } }
            } label: { Label("Paste look", systemImage: "doc.on.clipboard") }
            .disabled(ReClipboard.look == nil)
            Divider()
            Button {
                if let opened { apply { $0 = opened } }
            } label: { Label("Undo everything from now", systemImage: "clock.arrow.circlepath") }
            Button(role: .destructive) {
                sticker = nil
                apply { $0 = AlbumLook() }
            } label: { Label("Reset page", systemImage: "arrow.counterclockwise") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .bold))
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.white.opacity(0.12)))
        }
        .accessibilityLabel("More")
    }

    /// the look as text, ready to paste into a chat
    private func copyCode() {
        guard let code = ReCode.text(for: look) else { return }
        UIPasteboard.general.string = "Paste this look into the ReEditor in Re:Play: \(code)"
        Haptics.success()
        Toaster.shared.show("Code copied", detail: "Send it to a friend. Colours, fonts and effects, no pictures", icon: "paperplane.fill")
    }

    private func pasteCode() {
        guard let text = UIPasteboard.general.string, let found = ReCode.look(from: text) else {
            Toaster.shared.show("No look on the clipboard", detail: "Copy the whole message your friend sent, then try again", icon: "envelope.open")
            return
        }
        apply { $0 = $0.dressed(in: found) }
        Haptics.success()
    }

    private func roundButton(_ icon: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.white.opacity(0.12)))
                .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(Pressable(scale: 0.9))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: the page

    private var stage: some View {
        GeometryReader { space in
            let screen = UIScreen.main.bounds.size
            let wide = min(screen.width, 500)
            let band = screen.height * 0.6
            let scale = max(min(space.size.height / (band + (tool == nil ? 170 : 14)), space.size.width * 0.92 / wide), 0.2)
            ReStage(look: comparing ? AlbumLook() : look, title: title, artist: artist, cover: cover, songs: songs,
                    autoPage: autoPage, autoButton: autoButton, motion: motion, band: band,
                    selected: comparing || tool != .stickers ? nil : sticker,
                    tapTitle: { open(.title) }, tapArt: tapArt, tapSticker: { id in
                        sticker = id
                        open(.stickers)
                    })
                .frame(width: wide, height: space.size.height / scale, alignment: .top)
                .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 46, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 1.5)
                }
                .overlay(alignment: .top) { if snapped { guide(band) } }
                .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
                .scaleEffect(scale)
                .frame(width: space.size.width, height: space.size.height)
                .contentShape(Rectangle())
                .gesture(fingers(scale: scale, frame: CGSize(width: wide, height: band)))
                .overlay(alignment: .bottomTrailing) { compareButton }
                .overlay(alignment: .top) { hint }
        }
        .onChange(of: touching) { _, now in
            guard !now else { return }
            before = nil
            snapped = false
        }
    }

    /// the line down the middle while a sticker sits right on it
    private func guide(_ band: CGFloat) -> some View {
        Rectangle().fill(Color.yellow.opacity(0.9)).frame(width: 1.5, height: band).allowsHitTesting(false)
    }

    @ViewBuilder private var hint: some View {
        if let words = tool?.hint, !touching, undoStack.isEmpty {
            Label(words, systemImage: "hand.draw")
                .font(.inter(12, .bold))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 10)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    /// hold it to see the page without your changes
    private var compareButton: some View {
        Image(systemName: comparing ? "eye.slash.fill" : "eye.fill")
            .font(.system(size: 15, weight: .bold))
            .frame(width: 44, height: 44)
            .background(.ultraThinMaterial, in: Circle())
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).updating($comparing) { _, state, _ in state = true })
            .padding(.trailing, 14)
            .padding(.bottom, 10)
            .accessibilityLabel("Hold to see the page without your changes")
    }

    private func open(_ next: ReTool) {
        guard tool != next else { return }
        Haptics.tick()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { tool = next }
    }

    private func tapArt() {
        if sticker != nil { sticker = nil } else { open(.artwork) }
    }

    private func fingers(scale: CGFloat, frame: CGSize) -> some Gesture {
        let pinchAndTurn = SimultaneousGesture(MagnifyGesture(), RotateGesture())
        let all = SimultaneousGesture(DragGesture(minimumDistance: 6), pinchAndTurn)
        return all
            .onChanged { value in
                let drag: CGSize = value.first?.translation ?? CGSize.zero
                let zoom: CGFloat = value.second?.first?.magnification ?? CGFloat(1)
                let turn: Angle = value.second?.second?.rotation ?? Angle.zero
                move(by: drag, zoom: Double(zoom), turn: turn.degrees, scale: scale, frame: frame)
            }
            .updating($touching) { _, state, _ in state = true }
    }

    private func move(by drag: CGSize, zoom: Double, turn: Double, scale: CGFloat, frame: CGSize) {
        let onSticker = tool == .stickers && chosen != nil
        guard onSticker || tool == .artwork || tool == .title else { return }
        if before == nil {
            before = look
            pushUndo()
        }
        guard let start = before else { return }
        let dx = Double(drag.width / scale / frame.width), dy = Double(drag.height / scale / frame.height)
        if onSticker, let id = sticker, let from = start.stickers.first(where: { $0.id == id }) {
            var x = min(max(from.x + dx, 0), 1)
            let y = min(max(from.y + dy, 0), 1)
            let middle = abs(x - 0.5) < 0.018
            if middle { x = 0.5 }
            if middle != snapped {
                snapped = middle
                if middle { Haptics.tick() }
            }
            var angle = (from.angle + turn).truncatingRemainder(dividingBy: 360)
            let straight = (angle / 90).rounded() * 90
            if abs(angle - straight) < 4 { angle = straight }
            editLive(id) {
                $0.x = x
                $0.y = y
                $0.scale = min(max(from.scale * zoom, 0.25), 5)
                $0.angle = angle
            }
        } else if tool == .artwork {
            live {
                $0.artX = min(max(start.artX + dx, -0.5), 0.5)
                $0.artY = min(max(start.artY + dy, -0.5), 0.5)
                $0.artZoom = min(max(start.artZoom * zoom, 1), 4)
            }
        } else if tool == .title {
            live { $0.size = min(max(start.size * zoom, 0.6), 1.8) }
        }
    }

    // MARK: the dock and its panel

    private var dock: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(ReTool.allCases) { t in
                        let on = t == tool
                        Button {
                            Haptics.tap()
                            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { tool = on ? nil : t }
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: t.icon)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(on ? Color.black : Color.white)
                                    .frame(width: 46, height: 34)
                                    .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.1)))
                                Text(t.rawValue).font(.inter(11, on ? .bold : .semibold)).foregroundStyle(.white.opacity(on ? 1 : 0.6))
                            }
                            .frame(width: 66)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(Pressable(scale: 0.92))
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(t)
                    }
                }
                .padding(.horizontal, 12)
            }
            .onChange(of: tool) { _, now in
                guard let now else { return }
                withAnimation { reader.scrollTo(now, anchor: .center) }
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 6)
    }

    private func panel(_ tool: ReTool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch tool {
                case .styles: stylesPanel
                case .artwork: artworkPanel
                case .adjust: adjustPanel
                case .title: titlePanel
                case .stickers: stickersPanel
                case .colors: colorsPanel
                case .air: airPanel
                case .songs: songsPanel
                case .fonts: fontsPanel
                }
            }
            .padding(16)
        }
        .id(tool)
        .scrollIndicators(.hidden)
        .frame(height: min(UIScreen.main.bounds.height * 0.36, 320))
        .background(Color(white: 0.08).opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
        .padding(.horizontal, 10)
        .padding(.top, 10)
    }

    // MARK: styles

    @ViewBuilder private var stylesPanel: some View {
        HStack {
            Text("Styles").font(.inter(20, .black)).tracking(-0.6)
            Spacer()
            Button {
                Haptics.thud()
                apply { $0 = ReStyle.surprise(from: palette, onto: $0) }
            } label: {
                Label("Surprise me", systemImage: "dice.fill")
                    .font(.inter(13, .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(Pressable(scale: 0.92))
        }
        if !made.isEmpty {
            styleRow("Made from this cover", looks: made.map { ($0.name, $0.apply(to: AlbumLook())) }) { index in
                apply { $0 = made[index].apply(to: $0) }
            }
        }
        styleRow("Classics", looks: ReStyle.all.map { ($0.name, $0.apply(to: AlbumLook())) }) { index in
            apply { $0 = ReStyle.all[index].apply(to: $0) }
        }
        mine
    }

    private func styleRow(_ name: String, looks: [(name: String, look: AlbumLook)], pick: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.inter(13, .bold)).foregroundStyle(.white.opacity(0.6))
            ReScroller {
                ForEach(Array(looks.enumerated()), id: \.offset) { index, item in
                    Button {
                        Haptics.tap()
                        pick(index)
                    } label: {
                        ReStyleCard(name: item.name, look: item.look, cover: thumb, page: autoPage)
                    }
                    .buttonStyle(Pressable(scale: 0.94))
                }
            }
        }
    }

    private var mine: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Yours").font(.inter(13, .bold)).foregroundStyle(.white.opacity(0.6))
            ReScroller {
                Button {
                    answer = ""
                    asking = .styleName
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "plus").font(.system(size: 20, weight: .bold))
                        Text("Save this").font(.inter(12, .bold))
                    }
                    .frame(width: 92, height: 124)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.07)))
                }
                .buttonStyle(Pressable(scale: 0.94))
                ForEach(ReMyStyles.shared.all) { style in
                    Button {
                        Haptics.tap()
                        apply { $0 = $0.dressed(in: style.look) }
                    } label: {
                        ReStyleCard(name: style.name, look: style.look, cover: thumb, page: autoPage)
                    }
                    .buttonStyle(Pressable(scale: 0.94))
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { ReMyStyles.shared.remove(style) } }
                    }
                }
            }
        }
    }

    // MARK: artwork

    @ViewBuilder private var artworkPanel: some View {
        ReScroller {
            PhotosPicker(selection: $pickedArt, matching: .images) {
                ReBig(icon: "photo", text: "Photo or GIF", on: look.artFile != nil)
            }
            Button { finder = .artwork } label: { ReBig(icon: "play.rectangle.fill", text: "Find moving", on: look.artVideo != nil) }
            Button { pickingLoop = true } label: { ReBig(icon: "music.note.tv", text: "Song loop", on: look.artLoop != nil) }
            Button {
                apply {
                    $0.artFile = nil
                    $0.artMoving = false
                    $0.artVideo = nil
                    $0.artLoop = nil
                }
            } label: { ReBig(icon: "opticaldisc", text: "Album cover", on: !look.hasOwnArt) }
        }
        .buttonStyle(Pressable(scale: 0.94))
        ReGroup(title: "Zoom and place") {
            ReSlider(name: "Zoom", value: look.artZoom, range: 1...4, usual: 1, began: pushUndo) { v in live { $0.artZoom = v } }
            if look.artZoom != 1 || look.artX != 0 || look.artY != 0 {
                Button {
                    apply {
                        $0.artZoom = 1
                        $0.artX = 0
                        $0.artY = 0
                    }
                } label: { ReRow(icon: "arrow.counterclockwise", text: "Put it back in the middle") }
                    .buttonStyle(Pressable(scale: 0.98))
            }
        }
        ReGroup(title: "How it sits") {
            ReToggle(icon: "rectangle.portrait.fill", text: "Full page", detail: "The artwork stays behind the whole page", isOn: flag(\.fullPage))
            if look.hasOwnArt {
                ReToggle(icon: "crop", text: "Fill the space", detail: "Off shows the whole picture, whatever its shape", isOn: flag(\.artFill))
            } else {
                ReToggle(icon: "play.rectangle", text: "Moving cover", detail: "When this album has one", isOn: flag(\.motion))
            }
            ReToggle(icon: "move.3d", text: "Drift", detail: "A slow zoom and pan", isOn: flag(\.drift))
        }
    }

    private func flag(_ path: WritableKeyPath<AlbumLook, Bool>) -> Binding<Bool> {
        Binding(get: { look[keyPath: path] }, set: { v in apply { $0[keyPath: path] = v } })
    }

    // MARK: adjust

    @ViewBuilder private var adjustPanel: some View {
        ReScroller {
            ForEach(ReFilter.all) { filter in
                Button {
                    Haptics.tap()
                    apply { filter.apply(to: &$0) }
                } label: { filterCard(filter) }
                    .buttonStyle(Pressable(scale: 0.94))
            }
        }
        ReScroller {
            ForEach(ReDial.allCases) { d in
                Button {
                    Haptics.tick()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dial = d }
                } label: { ReDialFace(icon: d.icon, name: d.rawValue, value: look[keyPath: d.path], range: d.range, on: d == dial) }
                    .buttonStyle(Pressable(scale: 0.92))
            }
        }
        ReSlider(name: dial.rawValue, value: look[keyPath: dial.path], range: dial.range, usual: dial.usual, began: pushUndo) { v in
            live { $0[keyPath: dial.path] = v }
        }
        .id(dial)
        if look.artVideo != nil || look.artLoop != nil {
            Text("Some of these don't show on a video. They work on pictures.")
                .font(.inter(12, .medium))
                .foregroundStyle(.white.opacity(0.5))
        }
        tintGroup
    }

    private func filterCard(_ filter: ReFilter) -> some View {
        var l = AlbumLook()
        filter.apply(to: &l)
        return VStack(spacing: 6) {
            Group {
                if let thumb { Image(uiImage: thumb).resizable().scaledToFill() } else { autoPage }
            }
            .frame(width: 66, height: 66)
            .reGrade(l)
            .overlay { ReEffects(look: l) }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(filter.name).font(.inter(11, .bold)).foregroundStyle(.white.opacity(0.7))
        }
    }

    private var tintGroup: some View {
        ReGroup(title: "Tint", hint: "One colour laid over the artwork") {
            swatches(look.tint, key: "tint", none: "Off") { v in live { $0.tint = v } }
            if look.tint != nil {
                ReSlider(name: "Strength", value: look.tintAmount, range: 0...1, usual: 0.5, began: pushUndo) { v in live { $0.tintAmount = v } }
            }
        }
    }

    // MARK: colours

    @ViewBuilder private var colorsPanel: some View {
        ReScroller {
            ForEach(ReRole.allCases) { r in
                let on = r == role
                Button {
                    Haptics.tick()
                    colorBurst = nil
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { role = r }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(look[keyPath: r.path].map { Color(argb: $0) } ?? Color.clear)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, dash: look[keyPath: r.path] == nil ? [3, 3] : [])))
                            .frame(width: 18, height: 18)
                        Text(r.rawValue).font(.inter(13, .bold))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(Capsule().fill(Color.white.opacity(on ? 0.2 : 0.06)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(on ? 0.7 : 0), lineWidth: 1.2))
                }
                .buttonStyle(Pressable(scale: 0.94))
            }
        }
        Text(role.hint).font(.inter(13, .medium)).foregroundStyle(.white.opacity(0.6))
        swatches(look[keyPath: role.path], key: role.rawValue, none: "Auto") { v in
            live {
                $0[keyPath: role.path] = v
                // a second title colour only shows on a fading title
                if role == .title2, v != nil { $0.titleFill = .gradient }
            }
        }
        ReGroup(title: "Living light") {
            ReToggle(icon: "circle.hexagongrid.fill", text: "Slow light behind the songs", detail: "In the page's own colours", isOn: flag(\.aura))
        }
    }

    /// no colour, the cover's colours, a few that always work, and the full picker (with its own eyedropper)
    private func swatches(_ value: UInt32?, key: String, none: String, set: @escaping (UInt32?) -> Void) -> some View {
        let always: [UInt32] = [0xFFFF_FFFF, 0xFF0B_0B0D, 0xFFFF_3B5C, 0xFFFF_8A3D, 0xFFFF_D23F, 0xFF3D_DC84, 0xFF2E_C5FF, 0xFF6C_6CFF, 0xFFC0_6CFF, 0xFFFF_7AD9]
        return ReScroller {
            Button {
                pushUndo()
                colorBurst = nil
                set(nil)
            } label: {
                Text(none)
                    .font(.inter(13, .bold))
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Capsule().fill(Color.white.opacity(value == nil ? 0.22 : 0.07)))
            }
            ColorPicker("Any colour", selection: Binding(
                get: { value.map { Color(argb: $0) } ?? .white },
                set: { c in
                    if colorBurst != key {
                        pushUndo()
                        colorBurst = key
                    }
                    set(c.argb | 0xFF00_0000)
                }
            ), supportsOpacity: false)
            .labelsHidden()
            .frame(width: 44, height: 44)
            ForEach(Array((palette + always).enumerated()), id: \.offset) { index, color in
                Button {
                    Haptics.tick()
                    pushUndo()
                    colorBurst = nil
                    set(color)
                } label: {
                    Circle()
                        .fill(Color(argb: color))
                        .frame(width: 38, height: 38)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.25)))
                        .padding(3)
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: value == color ? 2 : 0))
                }
                .accessibilityLabel(index < palette.count ? "Colour \(index + 1) from the cover" : "Colour \(index - palette.count + 1)")
                if index == palette.count - 1 {
                    Capsule().fill(Color.white.opacity(0.15)).frame(width: 1.5, height: 26)
                }
            }
        }
        .buttonStyle(Pressable(scale: 0.9))
    }

    // MARK: air

    @ViewBuilder private var airPanel: some View {
        Text("In the air").font(.inter(20, .black)).tracking(-0.6)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(AlbumLook.Air.allCases, id: \.self) { air in
                Button {
                    Haptics.tap()
                    apply { $0.air = air }
                } label: { ReBig(icon: air.icon, text: air.label, on: look.air == air, wide: nil) }
                    .buttonStyle(Pressable(scale: 0.94))
            }
        }
        if look.air != .none {
            ReSlider(name: "How much", value: look.airAmount, range: 0...1, usual: 0.5, began: pushUndo) { v in live { $0.airAmount = v } }
        }
    }

    // MARK: songs and buttons

    @ViewBuilder private var songsPanel: some View {
        ReGroup(title: "Songs", hint: "Close this panel to see more of the list") {
            ReChoice(options: AlbumLook.RowStyle.allCases, label: \.label, value: look.rowStyle) { v in apply { $0.rowStyle = v } }
            ReToggle(icon: "star.slash", text: "Hide the stars", isOn: flag(\.hideStars))
            ReToggle(icon: "tag.slash", text: "Hide the year and length", isOn: flag(\.hideChips))
        }
        ReGroup(title: "Buttons") {
            ReChoice(options: AlbumLook.ButtonShape.allCases, label: \.label, value: look.buttonShape) { v in apply { $0.buttonShape = v } }
            ReChoice(options: AlbumLook.ButtonFill.allCases, label: \.label, value: look.buttonFill) { v in apply { $0.buttonFill = v } }
        }
    }

    // MARK: title

    @ViewBuilder private var titlePanel: some View {
        ReScroller {
            Button { apply { $0.mode = .normal } } label: { ReBig(icon: "textformat", text: "Plain", on: look.mode == .normal) }
            Button { apply { $0.mode = .font } } label: { ReBig(icon: "textformat.size", text: "Font", on: look.mode == .font) }
            if look.hasLogo {
                Button { apply { $0.mode = .image } } label: { ReBig(icon: "seal", text: "Logo", on: look.mode == .image) }
            }
            PhotosPicker(selection: $pickedLogo, matching: .images) {
                ReBig(icon: "photo.badge.plus", text: look.imageFile == nil ? "Pick a logo" : "New logo", on: false)
            }
            Button { finder = .logo } label: { ReBig(icon: "play.rectangle", text: "Moving logo", on: false) }
            Button { finder = .cutIn } label: { ReBig(icon: "rectangle.split.3x1", text: "Cut-in", on: false) }
        }
        .buttonStyle(Pressable(scale: 0.94))
        if look.mode == .font {
            FontChips(selected: look.titleFontKey ?? look.font.rawValue.uppercased(), includeApp: false) { key in
                apply { $0.titleFontKey = key }
            }
        }
        if look.mode != .image {
            ReGroup(title: "Letters") {
                ReChoice(options: AlbumLook.TitleFill.allCases, label: \.label, value: look.titleFill) { v in apply { $0.titleFill = v } }
                ReSlider(name: "Glow", value: look.titleGlow, range: 0...1, began: pushUndo) { v in live { $0.titleGlow = v } }
                ReSlider(name: "Spacing", value: look.titleSpacing, range: -0.5...1, began: pushUndo) { v in live { $0.titleSpacing = v } }
                ReToggle(icon: "textformat.abc", text: "All capitals", isOn: flag(\.titleCaps))
            }
        }
        ReGroup(title: "Size and place") {
            ReSlider(name: "Size", value: look.size, range: 0.6...1.8, usual: 1, began: pushUndo) { v in live { $0.size = v } }
            ReSlider(name: "Tilt", value: look.titleTilt, range: -15...15, began: pushUndo) { v in live { $0.titleTilt = abs(v) < 0.6 ? 0 : v } }
            ReChoice(options: AlbumLook.Side.allCases, label: \.name, value: look.titleSide) { v in apply { $0.titleSide = v } }
        }
        if look.mode == .image, look.hasLogo {
            ReGroup(title: "Blend in", hint: "Make a logo's black or white see-through") {
                ReChoice(options: AlbumLook.LogoBlend.allCases, label: \.label, value: look.logoBlend) { v in apply { $0.logoBlend = v } }
            }
            frameGroup
        }
        if look.logoVideo != nil { trimGroup }
    }

    /// the clip's length for the trim handles: what YouTube said, else a minute
    private var clipLength: Double { look.logoLength > 1 ? look.logoLength : 60 }

    private var trimGroup: some View {
        let length = clipLength
        let end = look.logoTrimEnd ?? length
        return ReGroup(title: "Trim", hint: "Loop just part of the clip: \(Song.clock(look.logoTrimStart)) to \(Song.clock(end))") {
            ReSlider(name: "Start", value: look.logoTrimStart, range: 0...length, began: pushUndo) { v in
                live {
                    $0.logoTrimStart = min(v, ($0.logoTrimEnd ?? length) - 0.5)
                }
            }
            ReSlider(name: "End", value: end, range: 0...length, usual: length, began: pushUndo) { v in
                live {
                    let next = max(v, $0.logoTrimStart + 0.5)
                    $0.logoTrimEnd = next >= length - 0.1 ? nil : next
                }
            }
            Button {
                apply {
                    $0.logoVideo = nil
                    $0.logoTrimStart = 0
                    $0.logoTrimEnd = nil
                    if $0.imageFile == nil { $0.mode = .normal }
                }
            } label: {
                ReRow(icon: "trash", text: "Remove the clip", danger: true)
            }
            .buttonStyle(Pressable(scale: 0.98))
        }
    }

    private var frameGroup: some View {
        ReGroup(title: "Frame", hint: "Crop the logo into a thin strip, like a game's cut-in") {
            ReChoice(options: AlbumLook.LogoFrame.allCases, label: \.label, value: look.logoFrame) { v in apply { $0.logoFrame = v } }
            if look.logoFrame != .none {
                ReSlider(name: "Thickness", value: look.frameThickness, range: 0.25...1, usual: 0.5, began: pushUndo) { v in live { $0.frameThickness = v } }
                ReSlider(name: "Zoom", value: look.frameZoom, range: 1...3, usual: 1.4, began: pushUndo) { v in live { $0.frameZoom = v } }
                ReSlider(name: "Left and right", value: look.frameX, range: -1...1, began: pushUndo) { v in live { $0.frameX = v } }
                ReSlider(name: "Up and down", value: look.frameY, range: -1...1, began: pushUndo) { v in live { $0.frameY = v } }
            }
        }
    }

    // MARK: stickers

    @ViewBuilder private var stickersPanel: some View {
        ReScroller {
            Button {
                answer = ""
                asking = .words
            } label: { ReBig(icon: "text.bubble", text: "Words", on: false) }
            if cover != nil {
                Button(action: stickCover) { ReBig(icon: "scissors", text: "Cut from cover", on: false) }
            }
            PhotosPicker(selection: $pickedCutout, matching: .images) {
                ReBig(icon: "person.crop.rectangle", text: "Cut from photo", on: false)
            }
            PhotosPicker(selection: $pickedSticker, matching: .images) {
                ReBig(icon: "photo", text: "Photo or PNG", on: false)
            }
        }
        .buttonStyle(Pressable(scale: 0.94))
        .disabled(busy)
        if let chosen {
            chosenGroup(chosen)
        } else if !look.stickers.isEmpty {
            Text("Tap a sticker on the page to change it.").font(.inter(13, .medium)).foregroundStyle(.white.opacity(0.6))
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
            ForEach(Self.symbols, id: \.self) { name in
                Button {
                    var new = ReSticker(kind: .symbol, value: name)
                    new.color = palette.max { $0.hsb.s * $0.hsb.b < $1.hsb.s * $1.hsb.b } ?? 0xFFFF_FFFF
                    stick(new)
                } label: {
                    Image(systemName: name)
                        .font(.system(size: 19, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
                }
                .buttonStyle(Pressable(scale: 0.88))
            }
        }
    }

    private static let symbols = [
        "heart.fill", "star.fill", "bolt.fill", "flame.fill", "crown.fill", "sparkles", "moon.stars.fill",
        "music.note", "headphones", "guitars.fill", "waveform", "mic.fill", "opticaldisc.fill", "hifispeaker.fill",
        "sun.max.fill", "cloud.fill", "snowflake", "drop.fill", "leaf.fill", "pawprint.fill", "eye.fill",
        "heart.slash.fill", "infinity", "quote.opening", "seal.fill", "burst.fill", "globe", "hand.thumbsup.fill",
    ]

    private func chosenGroup(_ s: ReSticker) -> some View {
        ReGroup(title: "This sticker") {
            HStack(spacing: 8) {
                if s.kind == .words {
                    small("pencil", "Change the words") {
                        answer = s.value
                        asking = .change(s.id)
                    }
                }
                small("plus.square.on.square", "Copy it") {
                    var copy = s
                    copy.id = UUID().uuidString
                    copy.x = min(s.x + 0.08, 1)
                    copy.y = min(s.y + 0.06, 1)
                    stick(copy)
                }
                small("square.3.layers.3d.top.filled", "Bring it to the front") {
                    apply { l in
                        l.stickers.removeAll { $0.id == s.id }
                        l.stickers.append(s)
                    }
                }
                small("sun.max", "Glow", on: s.glow) { edit(s.id) { $0.glow.toggle() } }
                Spacer(minLength: 0)
                small("trash", "Delete") {
                    sticker = nil
                    apply { l in l.stickers.removeAll { $0.id == s.id } }
                }
            }
            if s.kind != .picture {
                swatches(s.color, key: "sticker-\(s.id)", none: "White") { v in editLive(s.id) { $0.color = v ?? 0xFFFF_FFFF } }
            }
            if s.kind == .words {
                FontChips(selected: s.font, includeApp: true) { key in edit(s.id) { $0.font = key } }
            }
            ReSlider(name: "Size", value: s.scale, range: 0.25...5, usual: 1, began: pushUndo) { v in editLive(s.id) { $0.scale = v } }
            ReSlider(name: "Turn", value: s.angle, range: -360...360, usual: 0, began: pushUndo) { v in editLive(s.id) { $0.angle = v } }
        }
    }

    private func small(_ icon: String, _ label: String, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(on ? Color.black : Color.white)
                .frame(width: 42, height: 42)
                .background(Circle().fill(on ? Color.white : Color.white.opacity(0.1)))
        }
        .buttonStyle(Pressable(scale: 0.88))
        .accessibilityLabel(label)
    }

    // MARK: fonts

    @ViewBuilder private var fontsPanel: some View {
        ReGroup(title: "Text", hint: "The artist, the words about the album and the songs") {
            FontChips(selected: look.bodyFont, includeApp: true) { key in apply { $0.bodyFont = key } }
        }
        ReGroup(title: "Lyrics", hint: "This album's songs sing their lyrics in this font") {
            FontChips(selected: look.lyricsFont, includeApp: true) { key in apply { $0.lyricsFont = key } }
        }
        NavigationLink {
            LyricsFontPage()
        } label: {
            ReRow(icon: "plus", text: "Add a font from Files")
        }
        .buttonStyle(Pressable(scale: 0.98))
    }
}

private extension AlbumLook.Side {
    var name: String {
        switch self {
        case .left: return "Left"
        case .middle: return "Middle"
        case .right: return "Right"
        }
    }
}

/// hands over a picture once it's picked, and empties the picker so the same one can be picked again
private struct RePicked: ViewModifier {
    @Binding var item: PhotosPickerItem?
    let use: (PhotosPickerItem) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: item) { _, now in
            guard let now else { return }
            use(now)
            item = nil
        }
    }
}

// MARK: - the live copy of the page

/// The album page's top and first songs, at the iPhone's real size, drawn with the page's own pieces.
struct ReStage: View {
    let look: AlbumLook
    let title: String
    let artist: String
    let cover: UIImage?
    let songs: [Song]
    let autoPage: Color
    let autoButton: Color?
    let motion: URL?
    let band: CGFloat
    var selected: String? = nil
    let tapTitle: () -> Void
    let tapArt: () -> Void
    let tapSticker: (String) -> Void

    @State private var moving = false

    var body: some View {
        let page = look.backgroundColor ?? autoPage
        ZStack(alignment: .top) {
            RePageBack(look: look, page: page)
            if look.fullPage {
                art
                    .overlay {
                        LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: page.opacity(0.35), location: 0.45),
                                               .init(color: page.opacity(0.75), location: 1)], startPoint: .top, endPoint: .bottom)
                    }
            } else {
                art
                    .overlay {
                        LinearGradient(stops: [.init(color: .black.opacity(0.34), location: 0), .init(color: .clear, location: 0.24)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                    .reMelt(look, into: page)
                    .frame(height: band)
            }
            Color.clear.contentShape(Rectangle()).onTapGesture(perform: tapArt)
            ReStickers(stickers: look.stickers, selected: selected, tap: tapSticker).frame(height: band)
            words
        }
        .environment(\.albumInk, look.ink)
    }

    private var art: some View {
        // the clear view gives it its size; the picture spills over and is cut off
        Color.clear
            .overlay {
                ZStack {
                    if look.hasOwnArt {
                        ReArtwork(look: look)
                    } else if let cover {
                        Image(uiImage: cover).resizable().scaledToFill()
                    } else {
                        Color.white.opacity(0.05)
                    }
                    if let motion, look.motion, !look.hasOwnArt {
                        LoopingVideo(url: motion, onReady: { moving = true }, onFail: { moving = false }).opacity(moving ? 1 : 0)
                    }
                }
                .reDrift(look.drift)
            }
            .reGrade(look)
            .rePlace(look)
            .overlay { ReEffects(look: look) }
            .overlay { ReAirView(look: look) }
            .clipped()
            .allowsHitTesting(false)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: look.stackSide, spacing: 0) {
                AlbumTitleView(title: title, look: look)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: tapTitle)
                Text(artist.isEmpty ? "Artist" : artist)
                    .font(ReFonts.shared.font(look.bodyFont, size: 15) ?? .inter(15, .bold))
                    .foregroundStyle(look.secondaryColor ?? .white.opacity(0.88))
                    .lineLimit(1)
                    .padding(.top, 8)
                if !look.hideChips {
                    HStack(spacing: 6) {
                        AlbumChip(text: songs.count == 1 ? "1 song" : "\(max(songs.count, 1)) songs", icon: "music.note")
                    }
                    .padding(.top, 12)
                }
                HStack(spacing: 6) {
                    RePlayLabel(look: look, auto: autoButton)
                    ForEach(["shuffle", "magnifyingglass", "bookmark"], id: \.self) { icon in
                        AlbumCircleButton(icon: icon, ambient: look.tertiary != nil || autoButton != nil, corner: look.buttonShape.corner) {}
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 16)
                .allowsHitTesting(false)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 36)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, minHeight: band * 0.975, maxHeight: band * 0.975, alignment: Alignment(horizontal: look.stackSide, vertical: .bottom))
            ForEach(Array(songs.prefix(8).enumerated()), id: \.element.id) { index, song in
                AlbumTrackRow(song: song, number: index + 1) {}
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - pieces

/// a style as a tiny album page
private struct ReStyleCard: View {
    let name: String
    let look: AlbumLook
    let cover: UIImage?
    let page: Color

    var body: some View {
        let back = look.backgroundColor ?? page
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [back, look.background2.map { Color(argb: $0) } ?? back], startPoint: .center, endPoint: .bottom)
            VStack(spacing: 0) {
                Color.clear
                    .overlay { if let cover { Image(uiImage: cover).resizable().scaledToFill() } }
                    .reGrade(look)
                    .overlay { ReEffects(look: look) }
                    .clipped()
                    .reMelt(look, into: back)
                    .frame(height: 88)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(name)
                    .font((look.mode == .font ? ReFonts.shared.font(look.titleFontKey, size: 14) : nil) ?? .inter(14, .heavy))
                    .foregroundStyle(look.primaryColor ?? .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: look.buttonShape == .square ? 1 : 4, style: .continuous)
                        .fill(look.tertiaryColor ?? .white)
                        .frame(width: 24, height: 8)
                    Capsule().fill((look.secondaryColor ?? .white).opacity(0.6)).frame(width: 26, height: 4)
                }
            }
            .padding(10)
        }
        .frame(width: 92, height: 124)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.16)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }
}

/// a row that scrolls sideways to the panel's very edges
private struct ReScroller<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { content }.padding(.horizontal, 16)
        }
        .padding(.horizontal, -16)
    }
}

/// a square choice: a symbol over its name
private struct ReBig: View {
    let icon: String
    let text: String
    let on: Bool
    var wide: CGFloat? = 96

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 19, weight: .semibold)).frame(height: 24)
            Text(text).font(.inter(12, .bold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(on ? Color.black : Color.white)
        .padding(.horizontal, 6)
        .frame(maxWidth: wide == nil ? .infinity : nil)
        .frame(width: wide, height: 74)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(on ? Color.white : Color.white.opacity(0.08)))
        .contentShape(Rectangle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// a dial in Adjust: its symbol in a ring that fills up with how far it's turned, both ways from the top
private struct ReDialFace: View {
    let icon: String
    let name: String
    let value: Double
    let range: ClosedRange<Double>
    let on: Bool

    var body: some View {
        let part = min(abs(value) / range.upperBound, 1)
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.14), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: part)
                    .stroke(Color.yellow, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .scaleEffect(x: value < 0 ? -1 : 1)
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
            }
            .frame(width: 48, height: 48)
            .background(Circle().fill(Color.white.opacity(on ? 0.2 : 0)))
            Text(name).font(.inter(11, .bold)).foregroundStyle(.white.opacity(on ? 1 : 0.55))
        }
        .frame(width: 62)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// a few choices side by side, the picked one filled in
private struct ReChoice<Option: Hashable>: View {
    let options: [Option]
    let label: KeyPath<Option, String>
    let value: Option
    let pick: (Option) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let on = option == value
                Button {
                    Haptics.tick()
                    pick(option)
                } label: {
                    Text(option[keyPath: label])
                        .font(.inter(13, .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Color.black : Color.white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// font choices as chips: the app's own (when allowed), the built-in title fonts and the ones added from Files
private struct FontChips: View {
    let selected: String?
    let includeApp: Bool
    let pick: (String?) -> Void

    private var fonts: ReFonts { ReFonts.shared }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if includeApp { chip(nil, "App", .inter(20, .bold)) }
                ForEach(TitleFont.allCases) { f in chip(f.rawValue, f.label, f.font(20)) }
                ForEach(fonts.added) { f in chip(f.key, f.name, .custom(f.postScript, size: 20)) }
            }
        }
    }

    private func chip(_ key: String?, _ name: String, _ font: Font) -> some View {
        let on = (selected ?? "") == (key ?? "")
        return Button {
            Haptics.tap()
            pick(key)
        } label: {
            VStack(spacing: 2) {
                Text("Aa").font(font)
                Text(name).font(.inter(11, .medium)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            .frame(minWidth: 58)
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(on ? 0.16 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(on ? 0.6 : 0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct ReGroup<Content: View>: View {
    let title: String
    var hint: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.inter(16, .bold))
            if let hint {
                Text(hint).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.5))
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.06)))
    }
}

private struct ReRow: View {
    let icon: String
    let text: String
    var danger = false

    var body: some View {
        let ink = danger ? Color(red: 1, green: 0.42, blue: 0.42) : Color.white
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: 30, height: 30)
                .background(Circle().fill(ink.opacity(0.12)))
            Text(text).font(.inter(15, .semibold)).foregroundStyle(ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
        .contentShape(Rectangle())
    }
}

private struct ReToggle: View {
    let icon: String
    let text: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.white.opacity(0.1)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(text).font(.inter(15, .semibold))
                    if let detail {
                        Text(detail).font(.inter(11, .medium)).foregroundStyle(.white.opacity(0.5))
                    }
                }
            }
        }
        .tint(.white.opacity(0.85))
    }
}

/// a named slider with its value; one drag is one undo step, and a tap on the value puts it back
private struct ReSlider: View {
    let name: String
    let value: Double
    let range: ClosedRange<Double>
    var usual: Double = 0
    let began: () -> Void
    let changed: (Double) -> Void

    /// how far it's turned from its usual spot, as people read it: -100 to 100
    private var shown: Int {
        let span = value >= usual ? range.upperBound - usual : usual - range.lowerBound
        return span > 0 ? Int(((value - usual) / span * 100).rounded()) : 0
    }

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(name).font(.inter(13, .semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button {
                    guard value != usual else { return }
                    Haptics.tick()
                    began()
                    changed(usual)
                } label: {
                    HStack(spacing: 4) {
                        if value != usual { Image(systemName: "arrow.counterclockwise").font(.system(size: 10, weight: .bold)) }
                        Text(shown > 0 && range.lowerBound < usual ? "+\(shown)" : "\(shown)").font(.inter(13, .bold)).monospacedDigit()
                    }
                    .foregroundStyle(value == usual ? Color.white.opacity(0.5) : Color.yellow)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Put \(name) back")
            }
            Slider(value: Binding(get: { value }, set: { v in
                // catches on its usual spot, so it's easy to find again
                let near = abs(v - usual) < (range.upperBound - range.lowerBound) * 0.015
                if near, value != usual { Haptics.tick() }
                changed(near ? usual : v)
            }), in: range) { editing in
                if editing { began() }
            }
            .tint(.white)
            .accessibilityLabel(name)
        }
    }
}
