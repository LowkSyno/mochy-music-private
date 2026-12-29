import Photos
import PhotosUI
import SwiftUI
import UIKit

// The ReEditor on iPhone, 3.0: the page itself fills the screen at its real size and you work on it with your fingers, for
// albums, artists and playlists. The tools float under it, one low panel at a time that pulls up for more. Drag and pinch
// the artwork, the title and stickers, or draw on it. Undo and redo, hold to see it without your changes, a makeover in one
// tap, styles made from the cover, your own saved styles, and a look as a code for a friend. Kept on this phone only.

private enum ReTool: String, CaseIterable, Identifiable {
    case styles = "Styles"
    case artwork = "Artwork"
    case title = "Title"
    case colors = "Colours"
    case fonts = "Fonts"
    case adjust = "Effects"
    case songs = "Page"
    case draw = "Draw"
    case stickers = "Stickers"
    case sound = "Sound"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .styles: return "wand.and.stars"
        case .artwork: return "photo"
        case .adjust: return "camera.filters"
        case .title: return "textformat"
        case .stickers: return "face.smiling"
        case .colors: return "paintpalette"
        case .songs: return "music.note.list"
        case .draw: return "scribble.variable"
        case .sound: return "music.note"
        case .fonts: return "character.cursor.ibeam"
        }
    }
    /// what your fingers do on the page while this tool is open
    var hint: String? {
        switch self {
        case .artwork: return "Drag and pinch the artwork"
        case .title: return "Drag the title anywhere, pinch to size it"
        case .draw: return "Draw on the artwork"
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
        n.artShape = usual.artShape
        n.artSize = usual.artSize
        n.titleMove = usual.titleMove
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
    /// what the page is called and where it opens, for My pages
    var info: RePageInfo? = nil
    /// a logo the page already has, like Apple Music's drawing of an artist's name
    var logo: UIImage? = nil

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

    // the panel: low, so the whole artwork stays in view, or pulled up
    @State private var tall = false
    @State private var leaving = false
    @State private var makeovers = 0

    // drawing
    @State private var ink = ReInk()
    @State private var brush: ReStroke.Brush = .pen
    @State private var penColor: UInt32?
    @State private var penSize = 6.0
    @State private var rubber = false
    @State private var rubbed = false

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

    private var kind: RePageKind { info?.kind ?? .album }

    /// back to how the page was when the editor opened
    private func throwAway() {
        look = opened ?? AlbumLook()
        done()
    }

    private func done() {
        extras.setLook(look, for: albumId, sweep: false)
        if let info { extras.keep(info) }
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
        ZStack {
            stage
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                HStack(alignment: .bottom) {
                    hint
                    Spacer(minLength: 8)
                    compareButton
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                VStack(spacing: 0) {
                    if let tool {
                        panel(tool)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    dock
                }
                .background {
                    UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                        .fill(Color(white: 0.07).opacity(0.94))
                        .overlay {
                            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous).strokeBorder(Color.white.opacity(0.1))
                        }
                        .ignoresSafeArea(edges: .bottom)
                }
            }
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .ignoresSafeArea(.keyboard)
        .confirmationDialog("Throw your changes away?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Throw them away", role: .destructive, action: throwAway)
            Button("Keep editing", role: .cancel) {}
        }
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
        guard look.stickers.count < 24 else {
            Toaster.shared.show("That's a lot of stickers", detail: "A page can hold 24", icon: "face.smiling")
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
            roundButton("xmark", enabled: true, label: "Close without keeping your changes") {
                if look == opened { throwAway() } else { leaving = true }
            }
            roundButton("arrow.uturn.backward", enabled: !undoStack.isEmpty, label: "Undo", action: undo)
            roundButton("arrow.uturn.forward", enabled: !redoStack.isEmpty, label: "Redo", action: redo)
            Spacer(minLength: 4)
            if busy { ProgressView().tint(.white).frame(width: 40, height: 40) } else { menu }
            Button(action: done) {
                Text("Done")
                    .font(.inter(15, .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(Pressable(scale: 0.93))
            .disabled(busy)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private var menu: some View {
        Menu {
            Button {
                answer = ""
                asking = .styleName
            } label: { Label("Save as my style", systemImage: "bookmark") }
            Button(action: copyCode) { Label("Copy a code for a friend", systemImage: "paperplane") }
            Button(action: pasteCode) { Label("Paste a friend's look", systemImage: "envelope.open") }
            Button(action: savePicture) { Label("Save it as a wallpaper", systemImage: "square.and.arrow.down") }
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
                .background(.ultraThinMaterial, in: Circle())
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
                .background(.ultraThinMaterial, in: Circle())
                .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(Pressable(scale: 0.9))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: the page

    /// the page at its real size. The panel under it is only as tall as leaves the whole artwork in view.
    private var stage: some View {
        let screen = UIScreen.main.bounds.size
        let wide = min(screen.width, 500)
        let band = screen.height * 0.6
        return copy(band: band, looking: comparing ? AlbumLook() : look)
            .frame(width: wide, height: screen.height, alignment: .top)
            .overlay(alignment: .top) { ReInkLine(ink: ink).frame(height: band) }
            .overlay(alignment: .top) { if snapped { guide(band) } }
            .clipped()
            .contentShape(Rectangle())
            .gesture(fingers(scale: 1, frame: CGSize(width: wide, height: band)))
            .overlay(alignment: .top) {
                if tool == .draw {
                    Color.clear
                        .frame(height: band)
                        .contentShape(Rectangle())
                        .gesture(pen(CGSize(width: wide, height: band)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
            .onChange(of: touching) { _, now in
                guard !now else { return }
                before = nil
                snapped = false
            }
    }

    private func copy(band: CGFloat, looking: AlbumLook, bare: Bool = false) -> ReStage {
        ReStage(look: looking, title: title, artist: artist, cover: cover, songs: songs, autoPage: autoPage, autoButton: autoButton,
                motion: bare ? nil : motion, band: band, kind: kind, logo: logo, bare: bare,
                selected: comparing || tool != .stickers ? nil : sticker,
                tapTitle: { open(.title) }, tapArt: tapArt, tapSticker: { id in
                    sticker = id
                    open(.stickers)
                })
    }

    /// drawing, or rubbing whole lines out
    private func pen(_ frame: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let x = Double(value.location.x / frame.width), y = Double(value.location.y / frame.height)
                if rubber {
                    guard let hit = ReStroke.nearest(look.drawing, x: x, y: y, tall: Double(frame.height / frame.width)) else { return }
                    // one sweep of the rubber is one step to undo
                    if !rubbed { pushUndo() }
                    rubbed = true
                    Haptics.tick()
                    live { $0.drawing.remove(at: hit) }
                    return
                }
                guard (0...1).contains(x), (0...1).contains(y) else { return }
                guard var line = ink.line else {
                    if look.drawing.count < ReStroke.most { ink.line = ReStroke(points: [x, y], color: penColor ?? autoInk, size: penSize, brush: brush) }
                    return
                }
                let n = line.points.count
                // points right on top of each other add nothing
                guard abs(x - line.points[n - 2]) + abs(y - line.points[n - 1]) >= 0.004, n < ReStroke.mostPoints * 2 else { return }
                line.points += [x, y]
                ink.line = line
            }
            .onEnded { _ in
                rubbed = false
                if rubber {
                    if look.drawing.isEmpty { rubber = false }
                    return
                }
                guard let line = ink.line else {
                    guard look.drawing.count >= ReStroke.most else { return }
                    Toaster.shared.show("That's as much as one page can hold", detail: "Rub something out first", icon: "scribble.variable")
                    return
                }
                pushUndo()
                live { $0.drawing.append(line) }
                ink.line = nil
            }
    }

    /// white, or black over a light cover, so a line always shows
    private var autoInk: UInt32 {
        guard !palette.isEmpty else { return 0xFFFF_FFFF }
        return palette.map(\.brightness).reduce(0, +) / Double(palette.count) > 0.6 ? 0xFF10_1010 : 0xFFFF_FFFF
    }

    /// the page without its buttons and songs, as a picture in Photos
    private func savePicture() {
        busy = true
        Task {
            defer { busy = false }
            let screen = UIScreen.main.bounds.size
            let renderer = ImageRenderer(content: copy(band: screen.height * 0.6, looking: look, bare: true)
                .frame(width: screen.width, height: screen.height, alignment: .top).clipped().environment(\.colorScheme, .dark))
            renderer.scale = 3
            guard let data = renderer.uiImage?.jpegData(compressionQuality: 0.95) else {
                Toaster.shared.show("The picture didn't save", icon: "exclamationmark.triangle")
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
                Haptics.success()
                Toaster.shared.show("Saved to Photos", detail: "Ready to be a wallpaper", icon: "checkmark")
            } catch {
                Toaster.shared.show("Couldn't save to Photos", icon: "exclamationmark.triangle")
            }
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
            var x = min(max(start.titleX + dx, -0.6), 0.6)
            var y = min(max(start.titleY + dy, -0.75), 0.15)
            // it catches on its own spot, so it's easy to put back
            let home = abs(x) < 0.02 && abs(y) < 0.015 && (start.titleX != 0 || start.titleY != 0)
            if home || (abs(x) < 0.012 && abs(y) < 0.012) { (x, y) = (0, 0) }
            else if abs(x) < 0.018 { x = 0 }
            let middle = x == 0 && y != 0 && start.titleSide == .middle
            if middle != snapped {
                snapped = middle
                if middle { Haptics.tick() }
            }
            live {
                $0.size = min(max(start.size * zoom, 0.6), 1.8)
                $0.titleX = x
                $0.titleY = y
            }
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

    /// low enough that the whole artwork stays in view over it, or pulled up
    private var panelHeight: CGFloat {
        let screen = UIScreen.main.bounds.height
        return tall ? screen * 0.5 : min(max(screen * 0.4 - 142, 170), 250)
    }

    private func panel(_ tool: ReTool) -> some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.3))
                .frame(width: 38, height: 5)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .contentShape(Rectangle())
                .onTapGesture { size(tall: !tall) }
                .gesture(DragGesture(minimumDistance: 8).onEnded { value in
                    if value.translation.height < -20 { size(tall: true) }
                    else if value.translation.height > 20, tall { size(tall: false) }
                    else if value.translation.height > 20 { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { self.tool = nil } }
                })
                .accessibilityLabel(tall ? "Make the panel smaller" : "Make the panel bigger")
                .accessibilityAddTraits(.isButton)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch tool {
                    case .styles: stylesPanel
                    case .artwork: artworkPanel
                    case .adjust: adjustPanel
                    case .title: titlePanel
                    case .stickers: stickersPanel
                    case .colors: colorsPanel
                    case .songs: songsPanel
                    case .fonts: fontsPanel
                    case .draw: drawPanel
                    case .sound: soundPanel
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .id(tool)
            .scrollIndicators(.hidden)
        }
        .frame(height: panelHeight)
        .clipped()
    }

    private func size(tall now: Bool) {
        Haptics.tick()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { tall = now }
    }

    // MARK: draw

    @ViewBuilder private var drawPanel: some View {
        ReScroller {
            ForEach(ReStroke.Brush.allCases, id: \.self) { b in
                Button {
                    Haptics.tick()
                    rubber = false
                    brush = b
                } label: { ReBig(icon: b.icon, text: b.label, on: !rubber && brush == b, wide: 74) }
            }
            Button {
                Haptics.tick()
                rubber = true
            } label: { ReBig(icon: "eraser.fill", text: "Rubber", on: rubber, wide: 74) }
                .disabled(look.drawing.isEmpty)
                .opacity(look.drawing.isEmpty ? 0.4 : 1)
        }
        .buttonStyle(Pressable(scale: 0.94))
        swatches(penColor, key: "pen", none: "Auto", undo: false) { penColor = $0 }
        ReSlider(name: "Thickness", value: penSize, range: 2...26, usual: 6, began: {}) { penSize = $0 }
        if !look.drawing.isEmpty {
            Button {
                rubber = false
                apply { $0.drawing = [] }
            } label: { ReRow(icon: "trash", text: "Clear the drawing", danger: true) }
                .buttonStyle(Pressable(scale: 0.98))
        }
    }

    // MARK: sound

    @ViewBuilder private var soundPanel: some View {
        ReGroup(title: "Theme song", hint: "Plays by itself when you open this page") {
            if songs.isEmpty {
                Text("The songs aren't in yet. Come back in a moment.").font(.inter(13, .medium)).foregroundStyle(.white.opacity(0.6))
            } else {
                ReToggle(icon: "play.square.stack", text: "Over other music", detail: "Off, it only plays when nothing else does", isOn: flag(\.themeOverMusic))
                if look.themeSong != nil {
                    Button { apply { $0.themeSong = nil } } label: { ReRow(icon: "speaker.slash.fill", text: "No theme song") }
                        .buttonStyle(Pressable(scale: 0.98))
                }
                ForEach(songs.prefix(60)) { song in
                    let on = look.themeSong?.id == song.id
                    Button {
                        Haptics.tap()
                        apply { $0.themeSong = song }
                    } label: {
                        HStack(spacing: 12) {
                            Artwork(url: song.artworkSmall, corner: 9).frame(width: 40, height: 40)
                            Text(song.title).font(.inter(14, .semibold)).lineLimit(1)
                            Spacer(minLength: 0)
                            if on { Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)) }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(on ? 0.18 : 0.05)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Pressable(scale: 0.98))
                }
            }
        }
    }

    // MARK: styles

    @ViewBuilder private var stylesPanel: some View {
        HStack {
            Text("Styles").font(.inter(20, .black)).tracking(-0.6)
            Spacer()
            Button {
                Haptics.tap()
                apply { $0 = ReStyle.surprise(from: palette, onto: $0) }
            } label: {
                Image(systemName: "dice.fill")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(Pressable(scale: 0.9))
            .accessibilityLabel("Surprise me")
            Button {
                Haptics.thud()
                apply { $0 = ReStyle.makeover(from: palette, onto: $0, turn: makeovers, artist: kind == .artist) }
                makeovers += 1
            } label: {
                Label("Makeover", systemImage: "wand.and.stars")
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
        ReGroup(title: "Shape", hint: look.artShape == .full ? nil : "It stands on a soft copy of itself") {
            ReScroller {
                ForEach(AlbumLook.ArtShape.allCases, id: \.self) { shape in
                    Button {
                        Haptics.tap()
                        apply { $0.artShape = shape }
                    } label: { ReBig(icon: shape.icon, text: shape.label, on: look.artShape == shape, wide: 70) }
                }
            }
            .buttonStyle(Pressable(scale: 0.94))
            if look.artShape != .full {
                ReSlider(name: "How big", value: look.artSize, range: 0.5...1.4, usual: 1, began: pushUndo) { v in live { $0.artSize = v } }
            }
        }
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
            ReToggle(icon: "arrow.left.and.right.righttriangle.left.righttriangle.right", text: "Mirror", isOn: flag(\.artFlip))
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
        airGroup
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
    private func swatches(_ value: UInt32?, key: String, none: String, undo keeps: Bool = true, set: @escaping (UInt32?) -> Void) -> some View {
        let always: [UInt32] = [0xFFFF_FFFF, 0xFF0B_0B0D, 0xFFFF_3B5C, 0xFFFF_8A3D, 0xFFFF_D23F, 0xFF3D_DC84, 0xFF2E_C5FF, 0xFF6C_6CFF, 0xFFC0_6CFF, 0xFFFF_7AD9]
        return ReScroller {
            Button {
                if keeps { pushUndo() }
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
                        if keeps { pushUndo() }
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
                    if keeps { pushUndo() }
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

    private var airGroup: some View {
        ReGroup(title: "In the air", hint: "Falls or floats over the artwork") {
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
    }

    // MARK: songs and buttons

    @ViewBuilder private var songsPanel: some View {
        ReGroup(title: "Songs", hint: "Pull this panel down to see more of the list") {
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
            if look.titleX != 0 || look.titleY != 0 {
                Button {
                    apply {
                        $0.titleX = 0
                        $0.titleY = 0
                    }
                } label: { ReRow(icon: "arrow.counterclockwise", text: "Put it back in its place") }
                    .buttonStyle(Pressable(scale: 0.98))
            }
        }
        ReGroup(title: "How it comes in", hint: "When the page opens") {
            ReChoice(options: AlbumLook.TitleMove.allCases, label: \.label, value: look.titleMove) { v in apply { $0.titleMove = v } }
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
            ReChoice(options: ReSticker.Move.allCases, label: \.label, value: s.move ?? .still) { v in edit(s.id) { $0.move = v == .still ? nil : v } }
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
    var kind: RePageKind = .album
    var logo: UIImage? = nil
    /// only the page's look: no buttons and no songs, for a picture of it
    var bare = false
    var selected: String? = nil
    let tapTitle: () -> Void
    let tapArt: () -> Void
    let tapSticker: (String) -> Void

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
            if !look.drawing.isEmpty { ReDrawing(lines: look.drawing).frame(height: band) }
            ReStickers(stickers: look.stickers, selected: selected, tap: tapSticker).frame(height: band)
            words
        }
        .environment(\.albumInk, look.ink)
    }

    private var art: some View {
        DressedArt(look: look, cover: cover, motion: motion, band: band)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: look.stackSide, spacing: 0) {
                RePageTitle(title: title, look: look, band: band, logo: logo)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: tapTitle)
                if !artist.isEmpty || kind == .album {
                    Text(artist.isEmpty ? "Artist" : artist)
                        .font(ReFonts.shared.font(look.bodyFont, size: kind == .artist ? 12 : 15) ?? .inter(kind == .artist ? 12 : 15, .bold))
                        .foregroundStyle(look.secondaryColor ?? .white.opacity(0.88))
                        .lineLimit(1)
                        .padding(.top, 8)
                }
                if !look.hideChips, !bare, kind != .artist {
                    AlbumChip(text: songs.count == 1 ? "1 song" : "\(max(songs.count, 1)) songs", icon: "music.note")
                        .padding(.top, 12)
                }
                if !bare {
                    HStack(spacing: 6) {
                        RePlayLabel(look: look, auto: autoButton)
                        ForEach(kind == .artist ? ["heart"] : ["shuffle", "magnifyingglass", "bookmark"], id: \.self) { icon in
                            AlbumCircleButton(icon: icon, ambient: look.tertiary != nil || autoButton != nil, corner: look.buttonShape.corner) {}
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 16)
                    .allowsHitTesting(false)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 36)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, minHeight: band * 0.975, maxHeight: band * 0.975, alignment: Alignment(horizontal: look.stackSide, vertical: .bottom))
            ForEach(Array(songs.prefix(bare ? 0 : 8).enumerated()), id: \.element.id) { index, song in
                AlbumTrackRow(song: song, showStars: kind == .album, number: index + 1) {}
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
