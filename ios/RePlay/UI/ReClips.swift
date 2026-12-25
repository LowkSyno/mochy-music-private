// ReClips.swift
// Act 2 on iPhone, like Android's ReClipFinder: YouTube clips for an album page. Find a short logo animation, a
// visualizer or a cut-in on YouTube (or paste a link), watch it in the sheet, and use it as the page's logo or
// artwork. Only the video id is kept; the picture is streamed muted while the page is open, looping the part you
// trimmed. A song's moving cover loop can be the artwork too.

import AVFoundation
import SwiftUI

/// the links YouTube gives for a clip, kept for this session so a page doesn't ask twice
@MainActor
enum ReClipStreams {
    private static var known: [String: Stream] = [:]
    /// when a clip last didn't answer: asked again half a minute later, one bad moment isn't the end of it
    private static var failed: [String: Date] = [:]

    static func stream(_ videoId: String) async -> Stream? {
        if let hit = known[videoId] { return hit }
        if let last = failed[videoId], Date().timeIntervalSince(last) < 30 { return nil }
        do {
            let stream = try await YouTube.shared.videoStream(for: videoId)
            known[videoId] = stream
            return stream
        } catch {
            if !Task.isCancelled { failed[videoId] = Date() }
            return nil
        }
    }

    /// the video id in a YouTube link, or the text itself when it already is one
    static func videoId(in text: String) -> String? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.count == 11, raw.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) { return raw }
        guard let url = URL(string: raw), let host = url.host?.lowercased() else { return nil }
        if host.contains("youtu.be") {
            let id = url.pathComponents.dropFirst().first ?? ""
            return id.count == 11 ? id : nil
        }
        guard host.contains("youtube.com") else { return nil }
        if let v = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value, v.count == 11 {
            return v
        }
        // /shorts/ID, /embed/ID, /live/ID
        let parts = url.pathComponents
        if let i = parts.firstIndex(where: { ["shorts", "embed", "live"].contains($0) }), i + 1 < parts.count, parts[i + 1].count == 11 {
            return parts[i + 1]
        }
        return nil
    }

    static func still(_ videoId: String) -> URL? { URL(string: "https://i.ytimg.com/vi/\(videoId)/hqdefault.jpg") }
}

// MARK: - the player

/// a YouTube clip, muted, looping from `start` to `end` (the whole thing when `end` is nil)
struct ReClipVideo: UIViewRepresentable {
    let videoId: String
    var start: Double = 0
    var end: Double? = nil
    var fill = true
    /// "No black" / "No white" for a logo clip: SwiftUI's blend modes don't reach a video layer, so it's set on the layer
    var blend: AlbumLook.LogoBlend = .none
    var onReady: () -> Void = {}
    var onFail: () -> Void = {}

    func makeUIView(context: Context) -> ReClipPlayerView {
        let view = ReClipPlayerView()
        update(view)
        return view
    }

    func updateUIView(_ view: ReClipPlayerView, context: Context) {
        update(view)
    }

    private func update(_ view: ReClipPlayerView) {
        view.onReady = onReady
        view.onFail = onFail
        switch blend {
        case .none: view.layer.compositingFilter = nil
        case .noBlack: view.layer.compositingFilter = "screenBlendMode"
        case .noWhite: view.layer.compositingFilter = "multiplyBlendMode"
        }
        view.show(videoId, start: start, end: end, fill: fill)
    }

    static func dismantleUIView(_ view: ReClipPlayerView, coordinator: ()) {
        view.tearDown()
    }
}

final class ReClipPlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    var onReady: (() -> Void)?
    var onFail: (() -> Void)?

    private var videoId = ""
    private var start: Double = 0
    private var end: Double?
    private var player: AVPlayer?
    private var boundary: Any?
    private var endWatch: NSObjectProtocol?
    private var readyWatch: NSKeyValueObservation?
    private var loading: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ id: String, start: Double, end: Double?, fill: Bool) {
        playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        let start = max(start, 0)
        let end = end.flatMap { $0 > start + 0.3 ? $0 : nil }
        if id == videoId {
            if start != self.start || end != self.end {
                self.start = start
                self.end = end
                watchEnd()
                rewind()
            }
            return
        }
        tearDown()
        videoId = id
        self.start = start
        self.end = end
        loading = Task { [weak self] in
            let stream = await ReClipStreams.stream(id)
            guard let self, self.videoId == id, !Task.isCancelled else { return }
            if let stream {
                self.load(stream)
            } else {
                self.onFail?()
            }
        }
    }

    private func load(_ stream: Stream) {
        let item = AVPlayerItem(asset: AppProxy.asset(for: stream))
        // a logo or a backdrop doesn't need the sharpest stream; this keeps it light on data
        item.preferredPeakBitRate = 4_000_000
        item.preferredForwardBufferDuration = 6
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        player.actionAtItemEnd = .none
        playerLayer.player = player
        self.player = player
        readyWatch = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { self?.onReady?() }
        }
        endWatch = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            DispatchQueue.main.async { self?.rewind() }
        }
        watchEnd()
        if start > 0 {
            player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
        if window != nil { player.play() }
    }

    /// back to the start of the trimmed part each time it reaches its end
    private func watchEnd() {
        if let boundary, let player { player.removeTimeObserver(boundary) }
        boundary = nil
        guard let end, let player else { return }
        boundary = player.addBoundaryTimeObserver(forTimes: [NSValue(time: CMTime(seconds: end, preferredTimescale: 600))], queue: .main) { [weak self] in
            DispatchQueue.main.async { self?.rewind() }
        }
    }

    private func rewind() {
        guard let player else { return }
        player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        if window != nil { player.play() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { player?.pause() } else { player?.play() }
    }

    func tearDown() {
        loading?.cancel()
        loading = nil
        if let boundary, let player { player.removeTimeObserver(boundary) }
        boundary = nil
        if let endWatch { NotificationCenter.default.removeObserver(endWatch) }
        endWatch = nil
        readyWatch = nil
        player?.pause()
        playerLayer.player = nil
        player = nil
        videoId = ""
    }
}

/// a clip with its still under it until the first frame is up
struct ReClipLayer: View {
    let videoId: String
    var start: Double = 0
    var end: Double? = nil
    var fill = true
    @State private var ready = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            AsyncImage(url: ReClipStreams.still(videoId)) { phase in
                if case .success(let image) = phase {
                    if fill { image.resizable().scaledToFill() } else { image.resizable().scaledToFit() }
                } else {
                    Color.white.opacity(0.04)
                }
            }
            .opacity(ready ? 0 : 1)
            if !reduceMotion {
                ReClipVideo(videoId: videoId, start: start, end: end, fill: fill, onReady: {
                    withAnimation(.easeOut(duration: 0.5)) { ready = true }
                }, onFail: {
                    ready = false
                })
                .opacity(ready ? 1 : 0)
            }
        }
        .onChange(of: videoId) { ready = false }
    }
}

/// a song's moving cover loop (Apple Music, Spotify Canvas or Tidal, from Settings → Canvas), over its cover
struct ReLoopArt: View {
    let song: Song
    var fill = true
    @State private var loop: URL?
    @State private var ready = false

    var body: some View {
        ZStack {
            AsyncImage(url: song.artworkLarge) { phase in
                if case .success(let image) = phase {
                    if fill { image.resizable().scaledToFill() } else { image.resizable().scaledToFit() }
                } else {
                    Color.white.opacity(0.04)
                }
            }
            if let loop {
                LoopingVideo(url: loop, onReady: {
                    withAnimation(.easeOut(duration: 0.5)) { ready = true }
                }, onFail: {
                    ready = false
                })
                .opacity(ready ? 1 : 0)
            }
        }
        .task(id: song.id) {
            ready = false
            loop = await CanvasSources.shared.find(for: song)
        }
    }
}

// MARK: - finding a clip

/// what the clip is for, which picks the words searched first
enum ReClipPurpose: String, Identifiable {
    case logo, artwork, cutIn
    var id: String { rawValue }

    var title: String {
        switch self {
        case .logo: "Find a logo"
        case .artwork: "Find moving artwork"
        case .cutIn: "Find a cut-in"
        }
    }

    func query(album: String, artist: String) -> String {
        let name = [album, artist].filter { !$0.isEmpty }.joined(separator: " ")
        switch self {
        case .logo: return "\(name) logo animation"
        case .artwork: return "\(name) visualizer"
        case .cutIn: return "\(name) cut in"
        }
    }
}

/// a clip that was picked: its id and how long it runs (0 when YouTube didn't say)
struct ReClipPick {
    let videoId: String
    let length: Double
    /// a moving cover instead of a YouTube clip: a stand-in song that carries it, like a song loop
    var loop: Song? = nil
}

/// search YouTube's videos (or paste a link), watch one, use it
struct ReClipFinder: View {
    let purpose: ReClipPurpose
    let album: String
    let artist: String
    let use: (ReClipPick) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [Song] = []
    @State private var searching = false
    @State private var problem: String?
    @State private var picked: Song?
    /// Apple Music, Tidal and Spotify, for artwork only
    @State private var finder = CanvasSearch()
    @State private var loop: CanvasOption?
    @State private var signingIn = false
    @State private var searchTask: Task<Void, Never>?
    @State private var previewFailed = false
    @State private var previewReady = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(purpose.title).font(.inter(22, .black))
                Spacer()
                Button("Cancel") { dismiss() }
                    .font(.inter(15, .semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 12)

            field.padding(.horizontal, 18)

            if let picked {
                preview(picked)
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
            } else if let loop {
                loopPreview(loop)
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
            }

            ScrollView {
                if purpose == .artwork {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Moving covers").font(.inter(17, .bold))
                        CanvasLoopGrid(finder: finder, picked: loop) { option in
                            Haptics.tap()
                            fieldFocused = false
                            picked = nil
                            previewFailed = false
                            previewReady = false
                            loop = option
                        }
                        CanvasSourceNotes(finder: finder, signIn: { signingIn = true })
                        Text("From YouTube").font(.inter(17, .bold)).padding(.top, 6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.top, 16)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                    ForEach(results) { song in
                        Button {
                            Haptics.tap()
                            previewFailed = false
                            previewReady = false
                            loop = nil
                            picked = song
                            fieldFocused = false
                        } label: {
                            resultCard(song)
                        }
                        .buttonStyle(Pressable(scale: 0.96))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 30)
                if searching {
                    ProgressView().tint(.white).padding(.top, 20)
                } else if let problem {
                    VStack(spacing: 10) {
                        Text(problem)
                            .font(.inter(13, .medium))
                            .foregroundStyle(.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                        Button("Try again") { runSearch() }.font(.inter(14, .bold))
                    }
                    .padding(.horizontal, 30)
                    .padding(.vertical, 20)
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .foregroundStyle(.white)
        .background(Color(white: 0.07).ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .darkSheet()
        .sheet(isPresented: $signingIn, onDismiss: findLoops) { SpotifySignInSheet().darkSheet() }
        .task {
            guard query.isEmpty else { return }
            query = purpose.query(album: album, artist: artist)
            if purpose == .artwork { findLoops() }
            runSearch()
        }
        .onDisappear {
            finder.stop()
            searchTask?.cancel()
        }
    }

    private func findLoops() { finder.start(CanvasAsk(album: album, artist: artist)) }

    private func runSearch() {
        searchTask?.cancel()
        searchTask = Task { await search() }
    }

    private func loopPreview(_ option: CanvasOption) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Color.black
                if previewFailed {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.white.opacity(0.7))
                } else {
                    LoopingVideo(url: option.url, onReady: { previewReady = true }, onFail: { previewFailed = true })
                        .id(option.id)
                    if !previewReady { ProgressView().tint(.white) }
                }
            }
            .frame(width: 135, height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(option.title).font(.inter(15, .bold)).lineLimit(2)
                Text(option.source.title).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.55))
                Button { useLoop(option) } label: {
                    Text("Use this").font(.inter(14, .bold)).foregroundStyle(.black)
                        .padding(.horizontal, 18).frame(height: 38)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(Pressable())
                .disabled(previewFailed)
                .opacity(previewFailed ? 0.4 : 1)
                .padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
    }

    private func useLoop(_ option: CanvasOption) {
        Haptics.tap()
        let carrier = Song(id: "loop-" + UUID().uuidString, title: album, artist: artist, album: album,
                           artwork: option.still?.absoluteString)
        Task {
            await CanvasPicks.shared.use(link: option.url, for: carrier.id)
            use(ReClipPick(videoId: "", length: 0, loop: carrier))
            dismiss()
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.5))
            TextField("", text: $query, prompt: Text("Search YouTube or paste a link").foregroundStyle(.white.opacity(0.4)))
                .font(.inter(15, .medium))
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($fieldFocused)
                .onSubmit { runSearch() }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }

    private func preview(_ song: Song) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Color.black
                if previewFailed {
                    VStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle").font(.system(size: 20, weight: .semibold))
                        Text("This video won't play here. Try another one.")
                            .font(.inter(13, .medium))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(20)
                } else {
                    ReClipVideo(videoId: song.id, fill: false, onReady: {
                        withAnimation(.easeOut(duration: 0.3)) { previewReady = true }
                    }, onFail: {
                        previewFailed = true
                    })
                    .id(song.id)
                    if !previewReady { ProgressView().tint(.white) }
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.inter(14, .bold)).lineLimit(1)
                    Text([song.artist, song.durationText].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
                Spacer(minLength: 8)
                Button {
                    Haptics.tap()
                    use(ReClipPick(videoId: song.id, length: Double(song.duration)))
                    dismiss()
                } label: {
                    Text("Use this").font(.inter(14, .bold)).foregroundStyle(.black)
                        .padding(.horizontal, 18).frame(height: 38)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(Pressable())
                .disabled(previewFailed)
                .opacity(previewFailed ? 0.4 : 1)
            }
        }
    }

    private func resultCard(_ song: Song) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: ReClipStreams.still(song.id)) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    Color.white.opacity(0.06)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if !song.durationText.isEmpty {
                    Text(song.durationText)
                        .font(.inter(10, .bold))
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(Capsule().fill(Color.black.opacity(0.7)))
                        .padding(6)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(picked?.id == song.id ? 0.9 : 0), lineWidth: 2)
            )
            Text(song.title)
                .font(.inter(12, .semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // a pasted link goes straight to the preview
        if let id = ReClipStreams.videoId(in: text), text.contains("/") || text.count == 11 {
            let song = (try? await YouTube.shared.song(id)) ?? Song(id: id, title: "YouTube video", artist: "")
            guard !Task.isCancelled else { return }
            searching = false
            previewFailed = false
            previewReady = false
            loop = nil
            picked = song
            if !results.contains(where: { $0.id == id }) { results.insert(song, at: 0) }
            return
        }
        searching = true
        problem = nil
        do {
            let found = try await YouTube.shared.searchClips(text)
            // a newer search took over, and has the spinner
            guard !Task.isCancelled else { return }
            results = found
            if found.isEmpty { problem = "Nothing came up. Try other words, or paste a YouTube link." }
        } catch {
            guard !Task.isCancelled else { return }
            problem = ClipTrouble.words(for: error)
        }
        searching = false
    }
}

/// pick one of the album's songs whose moving cover loop becomes the page's artwork
struct ReLoopPicker: View {
    let songs: [Song]
    let use: (Song) -> Void

    @Environment(\.dismiss) private var dismiss
    /// song id → whether it has a loop, filled in as each one is looked up
    @State private var moving: [String: Bool] = [:]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Song loop").font(.inter(22, .black))
                    Text("A song's moving cover as the page's artwork").font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .font(.inter(15, .semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 12)
            if songs.isEmpty {
                Text("The album's songs haven't loaded yet.")
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(30)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(songs) { song in
                            Button {
                                guard moving[song.id] == true else { return }
                                Haptics.tap()
                                use(song)
                                dismiss()
                            } label: {
                                row(song)
                            }
                            .buttonStyle(Pressable(scale: 0.98))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 30)
                }
            }
        }
        .foregroundStyle(.white)
        .background(Color(white: 0.07).ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .darkSheet()
        .task {
            // each song looked up as the sheet opens, so you can see which ones move
            for song in songs where moving[song.id] == nil {
                let found = await CanvasSources.shared.find(for: song) != nil
                moving[song.id] = found
            }
        }
    }

    private func row(_ song: Song) -> some View {
        let state = moving[song.id]
        return HStack(spacing: 12) {
            Artwork(url: song.artworkSmall, corner: 8).frame(width: 44, height: 44)
            Text(song.title).font(.inter(15, .semibold)).lineLimit(1)
            Spacer(minLength: 6)
            Group {
                switch state {
                case nil: ProgressView().tint(.white).scaleEffect(0.8)
                case true?: Text("Moving").foregroundStyle(.black).padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(Color.white))
                case false?: Text("No loop").foregroundStyle(.white.opacity(0.45))
                }
            }
            .font(.inter(12, .bold))
        }
        .padding(8)
        .opacity(state == false ? 0.55 : 1)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.04)))
        .contentShape(Rectangle())
    }
}
