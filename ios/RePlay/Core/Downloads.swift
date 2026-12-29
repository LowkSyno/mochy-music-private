import Foundation
import Observation
import UIKit

/// Where saved songs live: Application Support/Downloads, left out of iCloud backups.
enum OfflineFiles {
    static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        var url = base
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return base
    }()

    static var index: URL { folder.appendingPathComponent("downloads.json") }
    static func audio(_ id: String) -> URL { folder.appendingPathComponent("\(id).m4a") }
    static func cover(_ id: String) -> URL { folder.appendingPathComponent("\(id).jpg") }

    /// the sharp cover saved with a song, for the Lock Screen when there's no internet
    static func savedCover(_ id: String) -> UIImage? {
        guard let data = try? Data(contentsOf: cover(id)) else { return nil }
        return UIImage(data: data)
    }
}

enum DownloadError: LocalizedError {
    case refused(Int)
    case tooSmall

    var errorDescription: String? {
        switch self {
        case .refused(let code): return "YouTube refused the download (\(code))"
        case .tooSmall: return "The download came back empty"
        }
    }
}

/// Songs saved on the phone, so they play with no internet: planes, the subway, low data.
/// One song at a time, in small pieces (YouTube slows down big single requests).
@MainActor
@Observable
final class Downloads {
    static let shared = Downloads()
    static let autoLikesKey = "rp.downloadLikes"

    enum Status: Equatable {
        case waiting
        case saving(Double)
        case failed(String)
    }

    /// saved songs, newest first
    private(set) var songs: [Song] = []
    /// songs still to save, in order, and how each one is doing
    private(set) var queue: [Song] = []
    private(set) var status: [String: Status] = [:]
    private(set) var bytes: Int64 = 0

    @ObservationIgnored private var saved: Set<String> = []
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var background: UIBackgroundTaskIdentifier = .invalid

    static var autoLikes: Bool { UserDefaults.standard.bool(forKey: autoLikesKey) }

    private init() {
        load()
    }

    // MARK: - asking

    func isSaved(_ id: String) -> Bool { saved.contains(id) }

    /// the file to play instead of streaming, when the song is on the phone
    func localAudio(for id: String) -> URL? {
        guard saved.contains(id) else { return nil }
        let file = OfflineFiles.audio(id)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    var savingCount: Int { queue.count }

    // MARK: - doing

    func download(_ list: [Song], quietly: Bool = false) {
        var seen = Set(queue.map(\.id))
        let fresh = list.filter { song in
            guard !saved.contains(song.id), !seen.contains(song.id) else { return false }
            seen.insert(song.id)
            return true
        }
        guard !fresh.isEmpty else {
            if !quietly {
                Toaster.shared.show(list.count == 1 ? "Already downloaded" : "All of these are downloaded", icon: "arrow.down.circle.fill")
            }
            return
        }
        for song in fresh {
            status[song.id] = .waiting
        }
        queue.append(contentsOf: fresh)
        if !quietly {
            Toaster.shared.show(
                fresh.count == 1 ? "Downloading" : "Downloading \(fresh.count) songs",
                detail: fresh.count == 1 ? fresh[0].title : "They'll play without internet",
                icon: "arrow.down.circle"
            )
        }
        startWorker()
    }

    /// tries the songs that failed again
    func retryFailed() {
        let failed = queue.filter { if case .failed = status[$0.id] { return true } else { return false } }
        for song in failed { status[song.id] = .waiting }
        startWorker()
    }

    func cancel(_ song: Song) {
        queue.removeAll { $0.id == song.id }
        status[song.id] = nil
    }

    func remove(_ song: Song) {
        cancel(song)
        guard saved.contains(song.id) else { return }
        try? FileManager.default.removeItem(at: OfflineFiles.audio(song.id))
        try? FileManager.default.removeItem(at: OfflineFiles.cover(song.id))
        saved.remove(song.id)
        songs.removeAll { $0.id == song.id }
        store()
    }

    func removeAll() {
        worker?.cancel()
        worker = nil
        queue = []
        status = [:]
        for song in songs {
            try? FileManager.default.removeItem(at: OfflineFiles.audio(song.id))
            try? FileManager.default.removeItem(at: OfflineFiles.cover(song.id))
        }
        songs = []
        saved = []
        store()
    }

    /// the app came back to the front: carry on with anything that paused in the background
    func resume() {
        if queue.contains(where: { status[$0.id] == .waiting }) { startWorker() }
    }

    // MARK: - the saving itself

    private func startWorker() {
        guard worker == nil else { return }
        worker = Task { [weak self] in
            await self?.work()
        }
    }

    private func work() async {
        beginBackground()
        defer {
            worker = nil
            endBackground()
        }
        while !Task.isCancelled, let next = queue.first(where: { status[$0.id] == .waiting }) {
            let paused = await save(next)
            if paused { return }
        }
    }

    /// saves one song; true when it stopped because the app went to the background
    private func save(_ song: Song) async -> Bool {
        status[song.id] = .saving(0)
        var skipping: Set<String> = []
        var problem = "Couldn't download"
        var lastClient: String?
        for _ in 0..<3 {
            do {
                let link = try await StandIns.downloadLink(for: song, skipping: skipping)
                lastClient = link.client
                let id = song.id
                try await Self.fetch(link, to: OfflineFiles.audio(id)) { done in
                    await Downloads.shared.progress(id, done)
                }
                guard status[song.id] != nil else {
                    // cancelled while it was saving
                    try? FileManager.default.removeItem(at: OfflineFiles.audio(id))
                    return false
                }
                if let cover = await Covers.lockScreenCover(for: song), let jpeg = cover.jpegData(compressionQuality: 0.85) {
                    try? jpeg.write(to: OfflineFiles.cover(id))
                }
                queue.removeAll { $0.id == id }
                status[id] = nil
                saved.insert(id)
                songs.insert(song, at: 0)
                store()
                return false
            } catch DownloadError.refused(let code) {
                // this client's link was refused: the next client usually works
                problem = DownloadError.refused(code).localizedDescription
                if let lastClient { skipping.insert(lastClient) }
            } catch {
                if UIApplication.shared.applicationState == .background {
                    status[song.id] = .waiting
                    return true
                }
                problem = error.localizedDescription
                break
            }
        }
        AppLog.note("download of \(song.id) failed: \(problem)")
        if status[song.id] != nil { status[song.id] = .failed(problem) }
        return false
    }

    private func progress(_ id: String, _ done: Double) {
        if status[id] != nil { status[id] = .saving(done) }
    }

    /// downloads in 2 MB pieces into a .part file, then moves it into place
    nonisolated static func fetch(_ link: YouTube.DownloadLink, to destination: URL, progress: @escaping @Sendable (Double) async -> Void) async throws {
        let temp = destination.appendingPathExtension("part")
        try? FileManager.default.removeItem(at: temp)
        FileManager.default.createFile(atPath: temp.path, contents: nil)
        let handle = try FileHandle(forWritingTo: temp)
        defer { try? handle.close() }
        // the same way the link was asked for: through Settings → Proxy when it's on
        let session: URLSession
        if link.proxied, let borrowed = AppProxy.saved() {
            session = URLSession(configuration: AppProxy.configuration(borrowed, base: .ephemeral))
        } else {
            session = AppProxy.isOn ? URLSession(configuration: AppProxy.configuration(base: .ephemeral)) : URLSession.shared
        }
        defer { if session !== URLSession.shared { session.finishTasksAndInvalidate() } }

        let piece: Int64 = 2 * 1024 * 1024
        var offset: Int64 = 0
        var total = link.size
        while true {
            try Task.checkCancellation()
            var request = URLRequest(url: link.url, timeoutInterval: 30)
            request.setValue(link.userAgent, forHTTPHeaderField: "User-Agent")
            let last = total.map { min(offset + piece, $0) - 1 } ?? offset + piece - 1
            request.setValue("bytes=\(offset)-\(last)", forHTTPHeaderField: "Range")
            let (data, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 || code == 206 else { throw DownloadError.refused(code) }
            if total == nil, let range = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Range"),
               let slash = range.lastIndex(of: "/") {
                total = Int64(range[range.index(after: slash)...])
            }
            try handle.write(contentsOf: data)
            if session !== URLSession.shared { ProxyMeter.add(data.count) }
            offset += Int64(data.count)
            // 200 means the whole file came in one go
            if code == 200 || data.isEmpty { break }
            if let total {
                await progress(min(Double(offset) / Double(max(total, 1)), 1))
                if offset >= total { break }
            }
        }
        guard offset > 50_000 else {
            try? FileManager.default.removeItem(at: temp)
            throw DownloadError.tooSmall
        }
        try? handle.close()
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: temp, to: destination)
    }

    /// asks iOS for a little extra time when the app leaves the screen mid-download
    private func beginBackground() {
        guard background == .invalid else { return }
        background = UIApplication.shared.beginBackgroundTask(withName: "Re:Play downloads") { [weak self] in
            MainActor.assumeIsolated {
                self?.endBackground()
            }
        }
    }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }

    // MARK: - remembering

    private func load() {
        guard let data = try? Data(contentsOf: OfflineFiles.index),
              let list = try? JSONDecoder().decode([Song].self, from: data) else { return }
        // only songs whose file is really there
        songs = list.filter { FileManager.default.fileExists(atPath: OfflineFiles.audio($0.id).path) }
        saved = Set(songs.map(\.id))
        recount()
    }

    private func store() {
        if let data = try? JSONEncoder().encode(songs) {
            try? data.write(to: OfflineFiles.index, options: .atomic)
        }
        recount()
    }

    private func recount() {
        var total: Int64 = 0
        for song in songs {
            let path = OfflineFiles.audio(song.id).path
            if let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        bytes = total
    }
}
