import CoreText
import SwiftUI
import UIKit

// Act 2 on iPhone, like Android's ReFonts.kt and AlbumLooks.TitleFont: the built-in title fonts, the fonts someone
// added from Files (.ttf or .otf, kept in the app's own folder), and the one place that turns a font key into a Font.
// The lyrics use it now; the ReEditor's album titles use the same keys, so a key means the same font on both phones.

/// the built-in title fonts; the raw value is the key Android stores too
enum TitleFont: String, CaseIterable, Identifiable {
    case display = "DISPLAY"
    case heavy = "HEAVY"
    case serif = "SERIF"
    case mono = "MONO"
    case script = "SCRIPT"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .display: return "Display"
        case .heavy: return "Heavy"
        case .serif: return "Serif"
        case .mono: return "Mono"
        case .script: return "Script"
        }
    }

    func font(_ size: CGFloat) -> Font {
        switch self {
        case .display: return .custom("BBHBartle-Regular", size: size)
        case .heavy: return .inter(size, .heavy)
        case .serif: return .system(size: size, weight: .bold, design: .serif)
        case .mono: return .system(size: size, weight: .bold, design: .monospaced)
        case .script: return .custom("SnellRoundhand-Bold", size: size)
        }
    }
}

/// one font someone added: the key it's saved under, the name it's shown by, its file
struct ReFont: Identifiable, Hashable {
    let key: String
    let name: String
    let postScript: String
    let file: URL
    var id: String { key }
}

@MainActor
@Observable
final class ReFonts {
    static let shared = ReFonts()
    static let filePrefix = "file:"
    /// a font file is a few hundred KB; anything far bigger isn't one
    private static let maxBytes = 15 * 1024 * 1024

    private(set) var added: [ReFont] = []

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("re_fonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private init() { refresh() }

    private func refresh() {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        added = files
            .filter { ["ttf", "otf"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
            .compactMap(Self.register)
    }

    /// makes a font file usable by name for this run of the app; nil when it isn't a font
    private static func register(_ file: URL) -> ReFont? {
        guard let provider = CGDataProvider(url: file as CFURL), let cg = CGFont(provider),
              let psName = cg.postScriptName else { return nil }
        let ps = psName as String
        // already registered (an earlier refresh) is fine, the name still works
        _ = CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        let shown = file.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
        return ReFont(key: filePrefix + file.lastPathComponent, name: shown, postScript: ps, file: file)
    }

    /// copies a picked font into the app; returns a problem to show, or nil when it was added
    func add(from url: URL) -> String? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return "That file couldn't be read" }
        guard data.count <= Self.maxBytes else { return "That file is too big to be a font" }
        let ext = ["ttf", "otf"].contains(url.pathExtension.lowercased()) ? url.pathExtension.lowercased() : "ttf"
        var base = url.deletingPathExtension().lastPathComponent
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " _-")).inverted).joined()
            .trimmingCharacters(in: .whitespaces)
        if base.isEmpty { base = "Font" }
        base = base.replacingOccurrences(of: " ", with: "_")
        var out = Self.folder.appendingPathComponent("\(base).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: out.path) {
            out = Self.folder.appendingPathComponent("\(base)_\(n).\(ext)")
            n += 1
        }
        do { try data.write(to: out, options: .atomic) } catch { return "Couldn't save the font" }
        guard Self.register(out) != nil else {
            try? FileManager.default.removeItem(at: out)
            return "That file isn't a font Re:Play can use"
        }
        refresh()
        return nil
    }

    func remove(_ font: ReFont) {
        _ = CTFontManagerUnregisterFontsForURL(font.file as CFURL, .process, nil)
        try? FileManager.default.removeItem(at: font.file)
        refresh()
    }

    /// the font for a key at a size; nil for the app's own (Inter), so the caller keeps its usual weight
    func font(_ key: String?, size: CGFloat) -> Font? {
        guard let key, !key.isEmpty else { return nil }
        if key.hasPrefix(Self.filePrefix) {
            guard let f = added.first(where: { $0.key == key }) else { return nil }
            return .custom(f.postScript, size: size)
        }
        return TitleFont(rawValue: key)?.font(size)
    }

    /// what a key is called in a list
    func label(_ key: String?) -> String {
        guard let key, !key.isEmpty else { return "App" }
        if key.hasPrefix(Self.filePrefix) { return added.first(where: { $0.key == key })?.name ?? "Missing font" }
        return TitleFont(rawValue: key)?.label ?? "App"
    }
}

/// the font the lyrics are sung in, picked in Settings → Playback → Lyrics font
enum LyricsFont {
    static let key = "rp.lyricsFont"
}
