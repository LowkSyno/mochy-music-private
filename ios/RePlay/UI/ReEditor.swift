import PhotosUI
import SwiftUI

// Act 2 on iPhone: the ReEditor, like Android's ReEditor.kt. Dress up an album's page: its title (a font or a logo,
// still or moving), its own artwork, colours, fonts, effects, or a whole style in one tap. A live preview at the top,
// undo and redo, and a look can be copied from one album and pasted onto another. Kept on this phone only.

private enum ReTab: String, CaseIterable, Identifiable {
    case styles = "Styles"
    case artwork = "Artwork"
    case title = "Title"
    case colors = "Colors"
    case effects = "Effects"
    case fonts = "Fonts"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .styles: return "sparkles"
        case .artwork: return "photo"
        case .title: return "textformat"
        case .colors: return "paintpalette"
        case .effects: return "camera.filters"
        case .fonts: return "character.cursor.ibeam"
        }
    }
}

/// a whole look in one tap, the same nine Android has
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
        return n
    }

    /// the two colours its little preview shows
    var dot: (Color, Color) {
        (Color(argb: background ?? 0xFF20_2020), Color(argb: tertiary ?? tint ?? 0xFFFF_FFFF))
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

    /// the colours, fonts and effects of a copied look onto another album, keeping that album's own logo and artwork
    static func paste(onto target: AlbumLook) -> AlbumLook? {
        guard let c = look else { return nil }
        var n = target
        n.primary = c.primary
        n.secondary = c.secondary
        n.tertiary = c.tertiary
        n.lyrics = c.lyrics
        n.background = c.background
        n.bodyFont = c.bodyFont
        n.lyricsFont = c.lyricsFont
        n.vignette = c.vignette
        n.grain = c.grain
        n.tint = c.tint
        n.tintAmount = c.tintAmount
        n.drift = c.drift
        n.blend = c.blend
        n.fullPage = c.fullPage
        n.artFill = c.artFill
        if target.mode != .image {
            n.mode = c.mode == .image ? .normal : c.mode
            n.font = c.font
            n.titleFontKey = c.titleFontKey
            n.size = c.size
        }
        return n
    }
}

struct ReEditorSheet: View {
    let albumId: String
    let title: String
    let cover: UIImage?
    /// the album's songs and artist, for Song loop and for what Find on YouTube searches first
    var songs: [Song] = []
    var artist: String = ""

    @Environment(\.dismiss) private var dismiss
    @State private var tab: ReTab = .styles
    @State private var undoStack: [AlbumLook] = []
    @State private var redoStack: [AlbumLook] = []
    @State private var pickedLogo: PhotosPickerItem?
    @State private var pickedArt: PhotosPickerItem?
    @State private var busy = false
    /// the colour being dragged, so one drag is one undo step
    @State private var colorBurst: String?
    @State private var finder: ReClipPurpose?
    @State private var pickingLoop = false

    private var extras: AlbumExtras { AlbumExtras.shared }
    private var look: AlbumLook { extras.look(albumId) }

    var body: some View {
        NavigationStack {
            editor
                .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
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
        // pictures swapped out while editing stay until now, so undo could bring them back
        .onDisappear { extras.sweepMedia(for: albumId) }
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
                $0.artVideo = pick.videoId
                $0.artLoop = nil
                $0.artFile = nil
                $0.artMoving = false
            }
        }
    }

    private var editor: some View {
        VStack(spacing: 0) {
            topBar
            ReEditorPreview(look: look, title: title, cover: cover)
                .padding(.horizontal, 18)
                .padding(.top, 6)
            tabs.padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch tab {
                    case .styles: stylesTab
                    case .artwork: artworkTab
                    case .title: titleTab
                    case .colors: colorsTab
                    case .effects: effectsTab
                    case .fonts: fontsTab
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 30)
            }
        }
        .foregroundStyle(.white)
        .background(Color(white: 0.07).ignoresSafeArea())
        .onChange(of: pickedLogo) { _, item in
            guard let item else { return }
            keep(item, tag: "logo") { l, file, moving in
                l.mode = .image
                l.imageFile = file
                l.logoMoving = moving
                l.logoVideo = nil
            }
            pickedLogo = nil
        }
        .onChange(of: pickedArt) { _, item in
            guard let item else { return }
            keep(item, tag: "art") { l, file, moving in
                l.artFile = file
                l.artMoving = moving
                l.artVideo = nil
                l.artLoop = nil
            }
            pickedArt = nil
        }
    }

    // MARK: editing

    /// changes the look and saves it, one undo step
    private func apply(_ edit: (inout AlbumLook) -> Void) {
        pushUndo()
        colorBurst = nil
        var next = look
        edit(&next)
        extras.setLook(next, for: albumId, sweep: false)
    }

    /// a change in the middle of a drag: saved, no new undo step
    private func live(_ edit: (inout AlbumLook) -> Void) {
        var next = look
        edit(&next)
        extras.setLook(next, for: albumId, sweep: false)
    }

    private func pushUndo() {
        undoStack.append(look)
        if undoStack.count > 40 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    private func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append(look)
        extras.setLook(last, for: albumId, sweep: false)
        Haptics.tap()
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(look)
        extras.setLook(next, for: albumId, sweep: false)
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

    // MARK: top

    private var topBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("ReEditor").font(.inter(22, .black))
                Text(title).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
            Spacer(minLength: 4)
            if busy { ProgressView().tint(.white) }
            roundButton("arrow.uturn.backward", enabled: !undoStack.isEmpty, label: "Undo", action: undo)
            roundButton("arrow.uturn.forward", enabled: !redoStack.isEmpty, label: "Redo", action: redo)
            Menu {
                Button {
                    ReClipboard.look = look
                    Toaster.shared.show("Look copied", detail: "Open another album's ReEditor to paste it", icon: "doc.on.doc")
                } label: { Label("Copy this look", systemImage: "doc.on.doc") }
                Button {
                    if let pasted = ReClipboard.paste(onto: look) {
                        pushUndo()
                        extras.setLook(pasted, for: albumId, sweep: false)
                    }
                } label: { Label("Paste look", systemImage: "doc.on.clipboard") }
                .disabled(ReClipboard.look == nil)
                Divider()
                Button(role: .destructive) {
                    pushUndo()
                    extras.setLook(nil, for: albumId, sweep: false)
                } label: { Label("Reset page", systemImage: "arrow.counterclockwise") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.1)))
            }
            Button { dismiss() } label: {
                Text("Done").font(.inter(14, .bold)).foregroundStyle(.black)
                    .padding(.horizontal, 16).frame(height: 36)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(Pressable())
        }
        .padding(.horizontal, 18)
        .padding(.top, 22)
        .padding(.bottom, 10)
    }

    private func roundButton(_ icon: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.white.opacity(0.1)))
                .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(Pressable())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ReTab.allCases) { t in
                    let on = t == tab
                    Button {
                        Haptics.tap()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { tab = t }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: t.icon).font(.system(size: 13, weight: .semibold))
                            Text(t.rawValue).font(.inter(14, .bold))
                        }
                        .foregroundStyle(on ? Color.black : Color.white.opacity(0.75))
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
        }
    }

    // MARK: tabs

    @ViewBuilder private var stylesTab: some View {
        Text("One tap dresses the whole page. Your logo and artwork stay.")
            .font(.inter(13, .medium)).foregroundStyle(.white.opacity(0.55))
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(ReStyle.all) { style in
                Button {
                    Haptics.tap()
                    apply { $0 = style.apply(to: $0) }
                } label: {
                    VStack(spacing: 8) {
                        ZStack {
                            Circle().fill(style.dot.0)
                            Circle().fill(style.dot.1).frame(width: 18, height: 18).offset(x: 12, y: 12)
                        }
                        .frame(width: 46, height: 46)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                        Text(style.name)
                            .font((style.titleFont?.font(14)) ?? .inter(14, .bold))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(Pressable(scale: 0.95))
            }
        }
    }

    @ViewBuilder private var artworkTab: some View {
        ReGroup(title: "Your artwork", hint: "A picture, a GIF, a clip from YouTube or a song's moving cover in place of the album's cover") {
            PhotosPicker(selection: $pickedArt, matching: .images) {
                ReRow(icon: "photo", text: look.artFile == nil ? "Pick a picture or GIF" : "Change picture")
            }
            .buttonStyle(Pressable(scale: 0.98))
            Button { finder = .artwork } label: {
                ReRow(icon: "play.rectangle", text: look.artVideo == nil ? "Find on YouTube" : "Change the YouTube clip")
            }
            .buttonStyle(Pressable(scale: 0.98))
            Button { pickingLoop = true } label: {
                ReRow(icon: "music.note.tv", text: look.artLoop.map { "Song loop: \($0.title)" } ?? "Song loop")
            }
            .buttonStyle(Pressable(scale: 0.98))
            if look.hasOwnArt {
                Button {
                    apply {
                        $0.artFile = nil
                        $0.artMoving = false
                        $0.artVideo = nil
                        $0.artLoop = nil
                    }
                } label: {
                    ReRow(icon: "trash", text: "Use the album's cover", danger: true)
                }
                .buttonStyle(Pressable(scale: 0.98))
            }
        }
        ReGroup(title: "How it sits", hint: nil) {
            ReToggle(icon: "crop", text: "Fill the space", detail: "Off shows the whole picture, whatever its shape",
                     isOn: Binding(get: { look.artFill }, set: { v in apply { $0.artFill = v } }))
            ReToggle(icon: "rectangle.portrait.fill", text: "Full page", detail: "The artwork stays behind the whole page",
                     isOn: Binding(get: { look.fullPage }, set: { v in apply { $0.fullPage = v } }))
            ReToggle(icon: "play.rectangle", text: "Album's moving cover", detail: "When it has one and no artwork of yours is set",
                     isOn: Binding(get: { look.motion }, set: { v in apply { $0.motion = v } }))
        }
        ReGroup(title: "Melt into the page", hint: "How long the artwork fades into the page colour") {
            ReSlider(value: look.blend, range: 0...1, began: pushUndo) { v in live { $0.blend = v } }
        }
    }

    @ViewBuilder private var titleTab: some View {
        ReGroup(title: "Title", hint: nil) {
            HStack(spacing: 6) {
                ForEach(AlbumLook.Mode.allCases, id: \.self) { mode in
                    let on = look.mode == mode
                    Button {
                        apply { $0.mode = mode }
                    } label: {
                        Text(mode == .normal ? "Default" : mode == .font ? "Font" : "Logo")
                            .font(.inter(13, .bold))
                            .foregroundStyle(on ? Color.black : Color.white.opacity(0.75))
                            .frame(maxWidth: .infinity).frame(height: 36)
                            .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .disabled(mode == .image && !look.hasLogo)
                }
            }
            PhotosPicker(selection: $pickedLogo, matching: .images) {
                ReRow(icon: "photo.badge.plus", text: look.imageFile == nil ? "Pick a logo (PNG or GIF)" : "Change logo")
            }
            .buttonStyle(Pressable(scale: 0.98))
            Button { finder = .logo } label: {
                ReRow(icon: "play.rectangle", text: "Find a logo on YouTube")
            }
            .buttonStyle(Pressable(scale: 0.98))
            Button { finder = .cutIn } label: {
                ReRow(icon: "rectangle.split.3x1", text: "Find a cut-in on YouTube")
            }
            .buttonStyle(Pressable(scale: 0.98))
        }
        if look.logoVideo != nil {
            trimGroup
        }
        if look.mode == .image, look.hasLogo {
            frameGroup
        }
        if look.mode != .normal {
            ReGroup(title: "Size", hint: nil) {
                ReSlider(value: look.size, range: 0.6...1.6, began: pushUndo) { v in live { $0.size = v } }
            }
        }
        if look.mode == .image {
            ReGroup(title: "Blend in", hint: "Make a logo's black or white see-through, so it sits right on your artwork") {
                HStack(spacing: 6) {
                    ForEach(AlbumLook.LogoBlend.allCases, id: \.self) { b in
                        let on = look.logoBlend == b
                        Button { apply { $0.logoBlend = b } } label: {
                            Text(b.label).font(.inter(13, .bold))
                                .foregroundStyle(on ? Color.black : Color.white.opacity(0.75))
                                .frame(maxWidth: .infinity).frame(height: 36)
                                .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        if look.mode == .font {
            ReGroup(title: "Title font", hint: nil) {
                FontChips(selected: look.titleFontKey ?? legacyKey(look.font), includeApp: false) { key in
                    apply { $0.titleFontKey = key }
                }
            }
        }
    }

    @ViewBuilder private var colorsTab: some View {
        Text("Auto follows the artwork. Pick a colour to set it yourself.")
            .font(.inter(13, .medium)).foregroundStyle(.white.opacity(0.55))
        ReGroup(title: "Colours", hint: nil) {
            colorRow("Title", key: "primary", value: look.primary) { v in live { $0.primary = v } }
            colorRow("Text", key: "secondary", value: look.secondary) { v in live { $0.secondary = v } }
            colorRow("Buttons", key: "tertiary", value: look.tertiary) { v in live { $0.tertiary = v } }
            colorRow("Lyrics", key: "lyrics", value: look.lyrics) { v in live { $0.lyrics = v } }
            colorRow("Page", key: "background", value: look.background) { v in live { $0.background = v } }
        }
    }

    private func colorRow(_ label: String, key: String, value: UInt32?, set: @escaping (UInt32?) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.inter(15, .semibold))
            Spacer()
            if value != nil {
                Button {
                    pushUndo()
                    set(nil)
                } label: {
                    Text("Auto").font(.inter(12, .bold)).foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 10).frame(height: 28)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            } else {
                Text("Auto").font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.4))
            }
            ColorPicker(label, selection: Binding(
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
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var effectsTab: some View {
        ReGroup(title: "Vignette", hint: "Darker corners") {
            ReSlider(value: look.vignette, range: 0...1, began: pushUndo) { v in live { $0.vignette = v } }
        }
        ReGroup(title: "Film grain", hint: nil) {
            ReSlider(value: look.grain, range: 0...1, began: pushUndo) { v in live { $0.grain = v } }
        }
        ReGroup(title: "Tint", hint: "A colour laid over the artwork's colours") {
            HStack {
                Text(look.tint == nil ? "Off" : "On").font(.inter(15, .semibold))
                Spacer()
                if look.tint != nil {
                    Button { apply { $0.tint = nil } } label: {
                        Text("Off").font(.inter(12, .bold)).foregroundStyle(.white.opacity(0.7))
                            .padding(.horizontal, 10).frame(height: 28)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
                ColorPicker("Tint", selection: Binding(
                    get: { look.tintColor ?? Color(red: 1, green: 0.35, blue: 0.2) },
                    set: { c in
                        if colorBurst != "tint" {
                            pushUndo()
                            colorBurst = "tint"
                        }
                        live { $0.tint = c.argb | 0xFF00_0000 }
                    }
                ), supportsOpacity: false)
                .labelsHidden()
            }
            if look.tint != nil {
                ReSlider(value: look.tintAmount, range: 0...1, began: pushUndo) { v in live { $0.tintAmount = v } }
            }
        }
        ReGroup(title: "Motion", hint: nil) {
            ReToggle(icon: "move.3d", text: "Drift", detail: "A slow zoom and pan over the artwork",
                     isOn: Binding(get: { look.drift }, set: { v in apply { $0.drift = v } }))
        }
    }

    @ViewBuilder private var fontsTab: some View {
        ReGroup(title: "Text", hint: "The artist, the words about the album and the songs") {
            FontChips(selected: look.bodyFont, includeApp: true) { key in apply { $0.bodyFont = key } }
        }
        ReGroup(title: "Lyrics", hint: "While a song from this album plays, its lyrics sing in this font, in the Lyrics colour") {
            FontChips(selected: look.lyricsFont, includeApp: true) { key in apply { $0.lyricsFont = key } }
        }
        NavigationLink {
            LyricsFontPage()
        } label: {
            ReRow(icon: "plus", text: "Add a font from Files")
        }
        .buttonStyle(Pressable(scale: 0.98))
    }

    private func legacyKey(_ font: AlbumLook.TitleFont) -> String { font.rawValue.uppercased() }

    /// the clip's length for the trim handles: what YouTube said, else a minute
    private var clipLength: Double { look.logoLength > 1 ? look.logoLength : 60 }

    private var trimGroup: some View {
        let length = clipLength
        let end = look.logoTrimEnd ?? length
        return ReGroup(title: "Trim", hint: "Loop just part of the clip: \(Song.clock(look.logoTrimStart)) to \(Song.clock(end))") {
            Text("Start").font(.inter(12, .semibold)).foregroundStyle(.white.opacity(0.6))
            ReSlider(value: look.logoTrimStart, range: 0...length, began: pushUndo) { v in
                live {
                    $0.logoTrimStart = min(v, ($0.logoTrimEnd ?? length) - 0.5)
                }
            }
            Text("End").font(.inter(12, .semibold)).foregroundStyle(.white.opacity(0.6))
            ReSlider(value: end, range: 0...length, began: pushUndo) { v in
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
            HStack(spacing: 6) {
                ForEach(AlbumLook.LogoFrame.allCases, id: \.self) { f in
                    let on = look.logoFrame == f
                    Button { apply { $0.logoFrame = f } } label: {
                        Text(f.label).font(.inter(13, .bold))
                            .foregroundStyle(on ? Color.black : Color.white.opacity(0.75))
                            .frame(maxWidth: .infinity).frame(height: 36)
                            .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
            if look.logoFrame != .none {
                Text("Thickness").font(.inter(12, .semibold)).foregroundStyle(.white.opacity(0.6))
                ReSlider(value: look.frameThickness, range: 0.25...1, began: pushUndo) { v in live { $0.frameThickness = v } }
                Text("Zoom").font(.inter(12, .semibold)).foregroundStyle(.white.opacity(0.6))
                ReSlider(value: look.frameZoom, range: 1...3, began: pushUndo) { v in live { $0.frameZoom = v } }
                Text("Left and right").font(.inter(12, .semibold)).foregroundStyle(.white.opacity(0.6))
                ReSlider(value: look.frameX, range: -1...1, began: pushUndo) { v in live { $0.frameX = v } }
                Text("Up and down").font(.inter(12, .semibold)).foregroundStyle(.white.opacity(0.6))
                ReSlider(value: look.frameY, range: -1...1, began: pushUndo) { v in live { $0.frameY = v } }
            }
        }
    }
}

/// the live preview: a small album page with the artwork, the fade, the title, a song and the Play button
struct ReEditorPreview: View {
    let look: AlbumLook
    let title: String
    let cover: UIImage?

    var body: some View {
        let page = look.backgroundColor ?? Color(white: 0.12)
        let fade = look.fadeStops
        ZStack(alignment: .bottomLeading) {
            page
            Group {
                if look.hasOwnArt {
                    ReArtwork(look: look)
                } else if let cover {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else {
                    Color.white.opacity(0.05)
                }
            }
            .reDrift(look.drift)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { ReEffects(look: look) }
            .clipped()
            LinearGradient(stops: [.init(color: page.opacity(0), location: fade.start),
                                   .init(color: page.opacity(0.78), location: fade.mid),
                                   .init(color: page, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                AlbumTitleView(title: title, look: previewLook)
                Text("Artist · 12 songs")
                    .font(ReFonts.shared.font(look.bodyFont, size: 12) ?? .inter(12, .semibold))
                    .foregroundStyle(look.secondaryColor ?? .white.opacity(0.75))
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                    Text("Play").font(.inter(12, .bold))
                }
                .foregroundStyle(look.tertiaryColor == nil ? Color.black : .white)
                .padding(.horizontal, 12).frame(height: 26)
                .background(Capsule().fill(look.tertiaryColor ?? .white))
            }
            .padding(14)
        }
        .frame(height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .animation(.easeInOut(duration: 0.2), value: look)
    }

    /// the title a bit smaller, so it fits the little preview
    private var previewLook: AlbumLook {
        var l = look
        l.size = look.size * 0.7
        return l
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

/// a slider that saves while dragging and makes one undo step per drag
private struct ReSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    let began: () -> Void
    let changed: (Double) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: Binding(get: { value }, set: changed), in: range) { editing in
                if editing { began() }
            }
            .tint(.white)
            Text("\(Int(((value - range.lowerBound) / (range.upperBound - range.lowerBound) * 100).rounded()))%")
                .font(.inter(12, .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 40, alignment: .trailing)
        }
    }
}
