// CanvasPicker.swift
// Player menu → Find a canvas: every moving cover Apple Music, Tidal and Spotify have for a song, and any YouTube video
// for the rest. Watch one in the Lock Screen's shape, use it, and it plays in the player and on the Lock Screen.

import SwiftUI

/// opens the finder from anywhere, on top of whatever is on screen
@MainActor
enum CanvasPickerPresenter {
    static func show(_ song: Song) {
        Task {
            // let the menu that asked finish closing first
            try? await Task.sleep(nanoseconds: 350_000_000)
            ArtistPresenter.present(CanvasPickerSheet(song: song))
        }
    }
}

struct CanvasPickerSheet: View {
    let song: Song

    /// what's being watched before it's used
    private enum Preview: Equatable {
        case loop(CanvasOption)
        case clip(Song)
    }

    @State private var finder = CanvasSearch()
    @State private var preview: Preview?
    @State private var previewReady = false
    @State private var previewFailed = false
    @State private var words = ""
    @State private var videos: [Song] = []
    @State private var searching = false
    @State private var problem: String?
    @State private var searchTask: Task<Void, Never>?
    /// where in the video the clip starts, in seconds
    @State private var start: Double = 0
    /// the slider's place while a finger is on it; the preview only jumps once it's let go
    @State private var sliding: Double = 0
    @State private var saving: Task<Void, Never>?
    @State private var saved: Double = 0
    @State private var signingIn = false
    @FocusState private var typing: Bool

    private var picks: CanvasPicks { CanvasPicks.shared }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Color.clear.frame(height: 0).id("top")
                        if let preview { stage(preview) }
                        choices
                        loops
                        youtube
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 40)
                }
                .scrollDismissesKeyboard(.immediately)
                .onChange(of: preview) {
                    guard preview != nil else { return }
                    withAnimation(.easeInOut(duration: 0.3)) { reader.scrollTo("top", anchor: .top) }
                }
            }
        }
        .foregroundStyle(.white)
        .background(Color(white: 0.07).ignoresSafeArea())
        .overlay(alignment: .top) { ToastView() }
        .sheet(isPresented: $signingIn, onDismiss: lookAgain) { SpotifySignInSheet().darkSheet() }
        .interactiveDismissDisabled(saving != nil)
        .task {
            guard words.isEmpty else { return }
            let ask = CanvasAsk(song: song)
            words = ask.words + " visualizer"
            finder.start(ask)
            runSearch()
        }
        .onDisappear {
            finder.stop()
            searchTask?.cancel()
            saving?.cancel()
        }
    }

    // MARK: - top

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Find a canvas").font(.inter(22, .black))
                Text("\(song.title) · \(song.artist)")
                    .font(.inter(13, .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            Button("Done") { ArtistPresenter.closeTop() }
                .font(.inter(15, .semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 18)
        .padding(.top, 24)
        .padding(.bottom, 14)
    }

    // MARK: - watching one

    private func stage(_ preview: Preview) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Color.black
                picture(preview)
                if previewFailed {
                    Text("This one won't play here. Try another.")
                        .font(.inter(13, .medium))
                        .multilineTextAlignment(.center)
                        .padding(20)
                } else if !previewReady {
                    ProgressView().tint(.white)
                }
            }
            // the Lock Screen's own shape, so what you see is what fits
            .frame(width: 225, height: 300)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
            Text("The part that shows on the Lock Screen")
                .font(.inter(12, .medium))
                .foregroundStyle(.white.opacity(0.5))
            if case .clip(let video) = preview { startSlider(video) }
            useButton(preview)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func picture(_ preview: Preview) -> some View {
        switch preview {
        case .loop(let option):
            LoopingVideo(url: option.url, onReady: { previewReady = true }, onFail: { previewFailed = true })
                .id(option.id)
        case .clip(let video):
            ReClipVideo(videoId: video.id, start: start, end: start + CanvasClips.seconds, fill: true,
                        onReady: { previewReady = true }, onFail: { previewFailed = true })
                .id(video.id)
        }
    }

    @ViewBuilder private func startSlider(_ video: Song) -> some View {
        let latest = Double(video.duration) - CanvasClips.seconds
        if latest > 1 {
            VStack(spacing: 4) {
                Slider(value: $sliding, in: 0...latest) { editing in
                    if !editing { start = sliding }
                }
                .tint(.white)
                Text("\(Int(CanvasClips.seconds)) seconds from \(Song.clock(sliding))")
                    .font(.inter(12, .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 20)
            .disabled(saving != nil)
        }
    }

    private func useButton(_ preview: Preview) -> some View {
        Button {
            Haptics.tap()
            use(preview)
        } label: {
            Text(saving == nil ? "Use for this song" : saved < 0.99 ? "Saving \(Int(saved * 100))%" : "Cutting it to fit…")
                .font(.inter(15, .bold).monospacedDigit())
                .foregroundStyle(.black)
                .padding(.horizontal, 26)
                .frame(height: 46)
                .background(Capsule().fill(Color.white))
        }
        .buttonStyle(Pressable())
        .disabled(previewFailed || saving != nil)
        .opacity(previewFailed ? 0.4 : 1)
    }

    private func watch(_ next: Preview) {
        guard saving == nil else { return }
        Haptics.tap()
        typing = false
        guard next != preview else { return }
        previewReady = false
        previewFailed = false
        start = 0
        sliding = 0
        preview = next
    }

    private func use(_ preview: Preview) {
        switch preview {
        case .loop(let option):
            finish("Canvas set") { await CanvasPicks.shared.use(link: option.url, for: song.id) }
        case .clip(let video):
            saved = 0
            let from = start
            saving = Task {
                do {
                    let file = try await CanvasClips.make(from: video.id, start: from) { done in
                        await MainActor.run { saved = done }
                    }
                    saving = nil
                    finish("Canvas set") { await CanvasPicks.shared.use(clip: file, for: song.id) }
                } catch {
                    saving = nil
                    guard !Task.isCancelled, !(error is CancellationError) else { return }
                    Toaster.shared.show("Couldn't save this clip", detail: error.localizedDescription, icon: "exclamationmark.triangle.fill")
                }
            }
        }
    }

    private func finish(_ text: String, _ change: @escaping @MainActor () async -> Void) {
        Task {
            await change()
            let on = UserDefaults.standard.object(forKey: Player.movingCoversKey) as? Bool ?? true
            Toaster.shared.show(text, detail: on ? nil : "Turn on Moving covers in Settings to see it", icon: "checkmark.circle.fill")
            ArtistPresenter.closeTop()
        }
    }

    // MARK: - the simple choices

    private var choices: some View {
        let picked = picks.picks[song.id]
        return HStack(spacing: 10) {
            choice("Automatic", "sparkles", on: picked == nil) {
                finish("Re:Play picks the canvas") { await CanvasPicks.shared.automatic(song.id) }
            }
            choice("Still cover", "photo", on: picked?.still == true) {
                finish("This song keeps its still cover") { await CanvasPicks.shared.keepStill(song.id) }
            }
        }
        .disabled(saving != nil)
    }

    private func choice(_ title: String, _ icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Label(title, systemImage: icon)
                .font(.inter(14, .bold))
                .foregroundStyle(on ? Color.black : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(Capsule().fill(Color.white.opacity(on ? 1 : 0.1)))
        }
        .buttonStyle(Pressable(scale: 0.96))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: - the moving covers

    private var loops: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Moving covers").font(.inter(17, .bold))
            CanvasLoopGrid(finder: finder, picked: previewLoop) { watch(.loop($0)) }
            CanvasSourceNotes(finder: finder, signIn: { signingIn = true })
            if finder.states.values.contains(.noAnswer) {
                Button("Look again") { lookAgain() }
                    .font(.inter(13, .bold))
            }
        }
    }

    private var previewLoop: CanvasOption? {
        if case .loop(let option)? = preview { return option }
        return nil
    }

    private func lookAgain() { finder.start(CanvasAsk(song: song)) }

    // MARK: - YouTube

    private var youtube: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("From YouTube").font(.inter(17, .bold))
            field
            if searching {
                ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.vertical, 20)
            } else if let problem {
                VStack(alignment: .leading, spacing: 8) {
                    Text(problem).font(.inter(13, .medium)).foregroundStyle(.white.opacity(0.6))
                    Button("Try again") { runSearch() }.font(.inter(13, .bold))
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                ForEach(videos) { video in
                    Button { watch(.clip(video)) } label: {
                        CanvasClipCard(video: video, picked: preview == .clip(video))
                    }
                    .buttonStyle(Pressable(scale: 0.96))
                }
            }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.5))
            TextField("", text: $words, prompt: Text("Search or paste a YouTube link").foregroundStyle(.white.opacity(0.4)))
                .font(.inter(15, .medium))
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($typing)
                .onSubmit { runSearch() }
            if !words.isEmpty {
                Button { words = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }

    private func runSearch() {
        searchTask?.cancel()
        searchTask = Task { await search() }
    }

    private func search() async {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        problem = nil
        // a pasted link goes straight to the preview
        if let id = ReClipStreams.videoId(in: text), text.contains("/") {
            let video = (try? await YouTube.shared.song(id)) ?? Song(id: id, title: "YouTube video", artist: "")
            guard !Task.isCancelled else { return }
            searching = false
            if !videos.contains(where: { $0.id == id }) { videos.insert(video, at: 0) }
            watch(.clip(video))
            return
        }
        searching = true
        do {
            let found = try await YouTube.shared.searchClips(text)
            guard !Task.isCancelled else { return }
            videos = found
            if found.isEmpty { problem = "Nothing came up. Try other words, or paste a YouTube link." }
        } catch {
            guard !Task.isCancelled else { return }
            problem = ClipTrouble.words(for: error)
        }
        searching = false
    }
}

/// why a YouTube search failed, in plain words
enum ClipTrouble {
    static func words(for error: Error) -> String {
        if let link = error as? URLError, link.code == .notConnectedToInternet || link.code == .networkConnectionLost {
            return "You're offline right now."
        }
        if case YouTubeError.http(let code) = error, code > 0 {
            return "YouTube turned this network away (\(code)). Try again in a bit, or switch between Wi-Fi and mobile data."
        }
        return "YouTube didn't answer, twice. Try again, or paste a link."
    }
}

// MARK: - shared with the ReEditor's Find moving artwork

/// the moving covers found so far, as tall tiles
struct CanvasLoopGrid: View {
    let finder: CanvasSearch
    let picked: CanvasOption?
    let choose: (CanvasOption) -> Void
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        if finder.options.isEmpty, finder.looking {
            ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.vertical, 20)
        }
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(finder.options) { option in
                Button { choose(option) } label: { tile(option) }
                    .buttonStyle(Pressable(scale: 0.96))
            }
        }
    }

    private func tile(_ option: CanvasOption) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Color.white.opacity(0.06)
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay {
                    AsyncImage(url: option.still) { phase in
                        if case .success(let image) = phase {
                            image.resizable().scaledToFill()
                        } else {
                            Image(systemName: "play.fill").foregroundStyle(.white.opacity(0.4))
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(picked == option ? 0.9 : 0), lineWidth: 2)
                )
            Text(option.title).font(.inter(12, .semibold)).lineLimit(1)
            Text(option.source.title).font(.inter(11, .medium)).foregroundStyle(.white.opacity(0.5))
        }
    }
}

/// one short line for each place that had nothing, didn't answer or needs a sign-in
struct CanvasSourceNotes: View {
    let finder: CanvasSearch
    let signIn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(CanvasSource.allCases) { source in
                switch finder.states[source] {
                case .nothing:
                    line("\(source.title): nothing for this one")
                case .noAnswer:
                    line("\(source.title) didn't answer")
                case .signedOut:
                    Button(action: signIn) {
                        Text("Sign in to Spotify to see its canvases too")
                            .font(.inter(13, .bold))
                            .underline()
                    }
                    .buttonStyle(.plain)
                default:
                    EmptyView()
                }
            }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text).font(.inter(12, .medium)).foregroundStyle(.white.opacity(0.5))
    }
}

/// a YouTube result: its still, length and title
struct CanvasClipCard: View {
    let video: Song
    let picked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.white.opacity(0.06)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    AsyncImage(url: ReClipStreams.still(video.id)) { phase in
                        if case .success(let image) = phase { image.resizable().scaledToFill() }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if !video.durationText.isEmpty {
                        Text(video.durationText)
                            .font(.inter(10, .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                            .padding(6)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(picked ? 0.9 : 0), lineWidth: 2)
                )
            Text(video.title)
                .font(.inter(12, .semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
