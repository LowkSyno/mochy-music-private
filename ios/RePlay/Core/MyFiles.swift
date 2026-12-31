import AVFoundation
import AudioToolbox
import Foundation
import UIKit

/// Your own music files, brought in from the Files app: FLAC, ALAC, WAV, MP3, AAC. They're copied into Re:Play's own
/// folder on this phone and play straight from there, at their full quality. Lossless files really are lossless here.
@MainActor @Observable
final class MyFiles {
    static let shared = MyFiles()
    nonisolated static let idPrefix = "file:"

    private(set) var songs: [Song] = []
    /// what each file really is, for the player's badge: "FLAC Lossless", "MP3 320k", …
    private(set) var formats: [String: String] = [:]
    private(set) var importing = false

    private struct Saved: Codable {
        var songs: [Song]
        var formats: [String: String]
        var files: [String: String]
    }
    /// song id → file name inside the folder
    private var files: [String: String] = [:]

    private static var folder: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("MyMusic", isDirectory: true)
    }
    private static var index: URL { folder.appendingPathComponent("index.json") }

    private init() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: Self.index), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            // iOS moves the app's folder with every update, so a cover is found by its name, not by where it used to be
            songs = saved.songs.map { song in
                guard let art = song.artwork.flatMap({ URL(string: $0) }), art.isFileURL else { return song }
                var moved = song
                moved.artwork = Self.folder.appendingPathComponent(art.lastPathComponent).absoluteString
                return moved
            }
            formats = saved.formats
            files = saved.files
        }
        // files brought in before Re:Play told Hi-Res apart get looked at once more
        Task { await lookAgain() }
    }

    private func lookAgain() async {
        let key = "rp.myFiles.hiRes"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for (id, format) in formats where format.hasSuffix(" Lossless") && !format.contains("Hi-Res") {
            guard let file = self.url(for: id) else { continue }
            let now = await Self.describe(AVURLAsset(url: file), ext: file.pathExtension.lowercased())
            if formats[id] != nil, now.contains("Hi-Res") { formats[id] = now }
        }
        save()
        UserDefaults.standard.set(true, forKey: key)
    }

    nonisolated static func isFile(_ id: String?) -> Bool { id?.hasPrefix(idPrefix) ?? false }

    func url(for id: String) -> URL? {
        guard let name = files[id] else { return nil }
        let url = Self.folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func format(of id: String) -> String? { formats[id] }

    /// Library → My files → Play my own files first
    static let ownFirstKey = "rp.myFiles.first"
    static var ownFirst: Bool { UserDefaults.standard.object(forKey: ownFirstKey) as? Bool ?? true }

    /// your own better-sounding file of a song that would otherwise be streamed
    func ownCopy(of song: Song) -> (url: URL, format: String)? {
        guard Self.ownFirst, !songs.isEmpty, !Self.isFile(song.id), !Podcasts.shared.isEpisode(song.id) else { return nil }
        let good = songs.filter { OwnCopy.better(formats[$0.id]) }
        guard let file = OwnCopy.match(song, in: good), let url = url(for: file.id), let format = formats[file.id] else { return nil }
        return (url, format)
    }

    /// the music files inside a picked folder, folders in it included
    nonisolated private static func inside(_ folder: URL) -> [URL] {
        let kinds: Set<String> = ["flac", "m4a", "alac", "wav", "aif", "aiff", "mp3", "aac", "caf"]
        let all = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        return (all?.compactMap { $0 as? URL } ?? []).filter { kinds.contains($0.pathExtension.lowercased()) }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    /// everything in a folder picked in the Files app
    func bringIn(folder: URL) async {
        let open = folder.startAccessingSecurityScopedResource()
        defer { if open { folder.stopAccessingSecurityScopedResource() } }
        let found = await Task.detached { Self.inside(folder) }.value
        guard !found.isEmpty else {
            Toaster.shared.show("No music in that folder", detail: "Looked for FLAC, ALAC, WAV, AIFF, MP3 and AAC", icon: "folder")
            return
        }
        await bringIn(found)
    }

    /// copies the picked files in, reading the title, artist, album and cover each file carries
    func bringIn(_ picked: [URL]) async {
        importing = true
        defer { importing = false }
        var added = 0
        for source in picked {
            let open = source.startAccessingSecurityScopedResource()
            defer { if open { source.stopAccessingSecurityScopedResource() } }
            let key = UUID().uuidString.lowercased()
            let ext = source.pathExtension.isEmpty ? "audio" : source.pathExtension.lowercased()
            let name = "\(key).\(ext)"
            let target = Self.folder.appendingPathComponent(name)
            do {
                try FileManager.default.copyItem(at: source, to: target)
            } catch {
                AppLog.note("my files: couldn't copy one file")
                continue
            }
            let asset = AVURLAsset(url: target)
            guard (try? await asset.load(.isPlayable)) == true else {
                try? FileManager.default.removeItem(at: target)
                AppLog.note("my files: a file the iPhone can't play")
                continue
            }
            let id = Self.idPrefix + key
            var song = Song(id: id, title: source.deletingPathExtension().lastPathComponent, artist: "Unknown artist")
            let metadata = (try? await asset.load(.commonMetadata)) ?? []
            for item in metadata {
                switch item.commonKey {
                case .commonKeyTitle?:
                    if let text = try? await item.load(.stringValue), !text.isEmpty { song.title = text }
                case .commonKeyArtist?:
                    if let text = try? await item.load(.stringValue), !text.isEmpty { song.artist = text }
                case .commonKeyAlbumName?:
                    if let text = try? await item.load(.stringValue), !text.isEmpty { song.album = text }
                case .commonKeyArtwork?:
                    if let data = try? await item.load(.dataValue), let image = UIImage(data: data),
                       let jpeg = image.jpegData(compressionQuality: 0.9) {
                        let art = Self.folder.appendingPathComponent("\(key).jpg")
                        if (try? jpeg.write(to: art)) != nil { song.artwork = art.absoluteString }
                    }
                default:
                    break
                }
            }
            if let length = try? await asset.load(.duration), length.seconds.isFinite {
                song.duration = Int(length.seconds.rounded())
            }
            formats[id] = await Self.describe(asset, ext: ext)
            files[id] = name
            songs.insert(song, at: 0)
            added += 1
        }
        save()
        if added > 0 {
            Toaster.shared.show(added == 1 ? "Added 1 file" : "Added \(added) files", icon: "checkmark.circle.fill")
        } else if !picked.isEmpty {
            Toaster.shared.show("Those files didn't play", detail: "The iPhone can't play that kind of file", icon: "exclamationmark.circle.fill")
        }
    }

    func remove(_ song: Song) {
        if let name = files[song.id] {
            try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(name))
            FileChecks.shared.forget(name)
        }
        if let art = song.artwork.flatMap({ URL(string: $0) }), art.isFileURL { try? FileManager.default.removeItem(at: art) }
        songs.removeAll { $0.id == song.id }
        files[song.id] = nil
        formats[song.id] = nil
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(Saved(songs: songs, formats: formats, files: files)) else { return }
        try? data.write(to: Self.index, options: .atomic)
    }

    /// the file's real format from its audio track: lossless only when the file truly is
    private static func describe(_ asset: AVURLAsset, ext: String) async -> String {
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let description = try? await track.load(.formatDescriptions).first else { return ext.uppercased() }
        let kind = CMFormatDescriptionGetMediaSubType(description)
        let rate = (try? await track.load(.estimatedDataRate)) ?? 0
        let kbps = rate > 0 ? " \(Int((Double(rate) / 1000).rounded()))k" : ""
        // more samples a second than a CD or a DVD has
        let samples = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee.mSampleRate ?? 0
        let lossless = samples > 48_000 ? " Hi-Res Lossless" : " Lossless"
        switch kind {
        case kAudioFormatFLAC: return "FLAC" + lossless
        case kAudioFormatAppleLossless: return "ALAC" + lossless
        case kAudioFormatLinearPCM: return (ext == "aiff" || ext == "aif" ? "AIFF" : "WAV") + lossless
        case kAudioFormatMPEGLayer3: return "MP3" + kbps
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2: return "AAC" + kbps
        default: return ext.uppercased() + kbps
        }
    }
}
