import SwiftUI

/// Android's import sheet, 1:1: "Select provider" first, then either your account's lists (Spotify and YouTube Music
/// once signed in, Apple Music signed in or from the library on this iPhone) or "Paste a link". Opened from Library → Playlists and
/// from Settings → Integrations.
struct PlaylistImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var step: ImportStep = .providers
    @State private var link = ""
    private var job: PlaylistImport { .shared }
    @State private var soon: String?
    @State private var showMissing = false
    @State private var lists: [AccountList] = []
    @State private var listsError: String?
    @State private var loadingLists = false
    /// the sign-in sheet showing, and the service it's for (still known once it closes)
    @State private var signIn: ImportProvider?
    @State private var signingInto: ImportProvider?
    @FocusState private var typing: Bool
    /// choosing several lists at once, and the ones ticked so far
    @State private var picking = false
    @State private var picked = Set<String>()
    /// Apple Music from the library on this iPhone instead of a signed-in account
    @State private var appleOnPhone = false

    /// `start` opens a signed-in account's lists straight away
    init(start: ImportProvider? = nil) {
        _step = State(initialValue: Self.underway ?? start.map { ImportStep.account($0) } ?? .providers)
    }

    /// Opened from the welcome screen, where the service was picked already: straight to what comes after that, and
    /// going back from there closes this instead of asking for the service again.
    private var fromWelcome = false

    init(entry: ImportEntry) {
        fromWelcome = true
        switch entry {
        case .link: _step = State(initialValue: Self.underway ?? .link)
        case .provider(let provider): _step = State(initialValue: Self.underway ?? .opening(provider))
        }
    }

    /// an import still going, stopped halfway or finished while this was closed opens on its own page
    private static var underway: ImportStep? {
        let job = PlaylistImport.shared
        switch job.stage {
        case .finished, .failed: return .running
        default: break
        }
        return job.busy || job.paused != nil ? .running : nil
    }

    var body: some View {
        ZStack {
            ImportLook.page.ignoresSafeArea()
            if step == .providers {
                providers
                    .transition(.move(edge: .leading).combined(with: .opacity))
            } else if case .account(let provider) = step {
                accountPage(provider)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else if case .opening(let provider) = step {
                ProgressView()
                    .tint(.white)
                    .task {
                        // the sign-in is a sheet of its own, and can only come up once this one is all the way up
                        if !connected(provider), provider != .appleMusic { try? await Task.sleep(for: .milliseconds(550)) }
                        if case .opening = step, signIn == nil { pick(provider) }
                    }
            } else if step == .running {
                running
                    .transition(.opacity)
            } else if step == .appleChoice {
                appleChoice
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                paste
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: step)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(32)
        .presentationBackground(ImportLook.page)
        .interactiveDismissDisabled(job.stage == .reading)
        .onAppear {
            guard !job.pageOpen else { return }
            job.pageOpen = true
            // something read last time but never brought over
            if step != .running, !job.busy { job.reset() }
        }
        .onDisappear {
            job.pageOpen = false
            // seen now, so it isn't shown again next time
            switch job.stage {
            case .finished, .failed: job.reset()
            default: break
            }
        }
        .onChange(of: job.stage) { _, stage in
            if step == .running, stage == .idle { home() }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $signIn, onDismiss: {
            // signed in: straight on to that account's lists
            if let provider = signingInto, connected(provider) {
                openAccount(provider)
            } else if case .opening = step {
                dismiss()
            }
            signingInto = nil
        }) { provider in
            switch provider {
            case .spotify: SpotifySignInSheet()
            case .appleMusic: AppleMusicSignInSheet()
            default: YouTubeSignInSheet()
            }
        }
    }

    private func connected(_ provider: ImportProvider) -> Bool {
        switch provider {
        case .spotify: return SpotifyLink.shared.signedIn
        case .youtubeMusic: return YouTubeAccount.shared.signedIn
        case .appleMusic: return AppleMusicLink.shared.signedIn
        case .tidal: return false
        }
    }

    private func pick(_ provider: ImportProvider) {
        Haptics.tap()
        soon = nil
        switch provider {
        case .tidal:
            withAnimation(.easeOut(duration: 0.2)) {
                soon = "Tidal doesn't let other apps read your library yet. Paste a Spotify, Apple Music or YouTube link instead."
            }
        case .spotify, .youtubeMusic:
            if connected(provider) {
                openAccount(provider)
            } else {
                signingInto = provider
                signIn = provider
            }
        case .appleMusic:
            appleOnPhone = false
            if connected(provider) { openAccount(provider) } else { step = .appleChoice }
        }
    }

    private func openAccount(_ provider: ImportProvider) {
        job.reset()
        lists = []
        listsError = nil
        picking = false
        picked = []
        step = .account(provider)
    }

    /// what the row's little label says
    private func badge(for provider: ImportProvider) -> String? {
        switch provider {
        case .tidal: return "Soon"
        case .appleMusic: return nil
        case .spotify, .youtubeMusic: return connected(provider) ? nil : "Sign in"
        }
    }

    // MARK: - step 1: Select provider

    private var providers: some View {
        ImportPage(icon: "music.note.list", title: "Select provider") {
            VStack(spacing: 10) {
                ForEach(ImportProvider.allCases) { provider in
                    Button {
                        pick(provider)
                    } label: {
                        ImportCard {
                            HStack(spacing: 14) {
                                ProviderLogo(provider: provider)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(provider.name)
                                        .font(.inter(16, .bold))
                                        .foregroundStyle(.white)
                                    Text(provider.detail)
                                        .font(.inter(12))
                                        .foregroundStyle(ImportLook.muted)
                                        .lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if let label = badge(for: provider) {
                                    Text(label)
                                        .font(.inter(11, .bold))
                                        .foregroundStyle(ImportLook.muted)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(ImportLook.buttonSecondary))
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(ImportLook.muted)
                                }
                            }
                        }
                    }
                    .buttonStyle(Pressable(scale: 0.97))
                }

                ImportOr()

                Button {
                    soon = nil
                    step = .link
                } label: {
                    ImportCard {
                        HStack(spacing: 14) {
                            ImportBadge(icon: "link")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Import from a playlist link")
                                    .font(.inter(16, .bold))
                                    .foregroundStyle(.white)
                                Text("Spotify, Apple Music, YouTube or Deezer. No sign-in needed.")
                                    .font(.inter(12))
                                    .foregroundStyle(ImportLook.muted)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .buttonStyle(Pressable(scale: 0.97))

                if let soon {
                    Text(soon)
                        .font(.inter(13, .semibold))
                        .foregroundStyle(ImportLook.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                        .transition(.opacity)
                }
            }
        } footer: {
            ImportButton(title: "hell nah, go back", style: .secondary) { dismiss() }
        }
    }

    // MARK: - Apple Music: sign in, or the library on this iPhone

    private var appleChoice: some View {
        ImportPage(icon: "music.note", title: "Apple Music", subtitle: "Where should Re:Play look?") {
            VStack(spacing: 10) {
                choice(icon: "person.fill", title: "Sign in to Apple Music", detail: "All your playlists and library songs, with covers") {
                    signingInto = .appleMusic
                    signIn = .appleMusic
                }
                choice(icon: "iphone", title: "Use this iPhone's library", detail: "No sign-in, just what the Music app has on this phone") {
                    appleOnPhone = true
                    openAccount(.appleMusic)
                }
            }
        } footer: {
            ImportButton(title: "hell nah, go back", style: .secondary) { home() }
        }
    }

    private func choice(icon: String, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            ImportCard {
                HStack(spacing: 14) {
                    ImportBadge(icon: icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.inter(16, .bold))
                            .foregroundStyle(.white)
                        Text(detail)
                            .font(.inter(12))
                            .foregroundStyle(ImportLook.muted)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ImportLook.muted)
                }
            }
        }
        .buttonStyle(Pressable(scale: 0.97))
    }

    // MARK: - step 2a: your account's lists

    private func accountPage(_ provider: ImportProvider) -> some View {
        ImportPage(icon: "person.crop.circle", title: "Your \(provider.name)",
                   subtitle: job.stage == .idle ? "Pick one to bring over. It becomes a playlist here." : nil) {
            VStack(alignment: .leading, spacing: 16) {
                if job.stage == .idle {
                    accountLists(provider)
                } else {
                    status
                }
            }
        } footer: {
            accountFooter(provider)
        }
        .task(id: provider) { await loadLists(provider) }
    }

    @ViewBuilder
    private func accountLists(_ provider: ImportProvider) -> some View {
        if loadingLists {
            HStack(spacing: 12) {
                ProgressView().controlSize(.small).tint(.white)
                Text("Opening your library…")
                    .font(.inter(15, .semibold))
                    .foregroundStyle(ImportLook.subtitle)
            }
        } else if let listsError {
            Text(listsError)
                .font(.inter(15, .semibold))
                .foregroundStyle(ImportLook.error)
        } else if lists.isEmpty {
            Text("Nothing here to bring over yet.")
                .font(.inter(15, .semibold))
                .foregroundStyle(ImportLook.muted)
        } else {
            pickBar
            VStack(spacing: 10) {
                ForEach(lists) { list in
                    Button {
                        Haptics.tap()
                        if picking {
                            if picked.remove(list.id) == nil { picked.insert(list.id) }
                        } else {
                            let read = reader(provider)
                            job.load { try await read(list) }
                        }
                    } label: {
                        ImportCard {
                            HStack(spacing: 14) {
                                if let cover = list.cover {
                                    Artwork(url: cover, corner: 10)
                                        .frame(width: 48, height: 48)
                                } else {
                                    ImportBadge(icon: list.liked ? "heart.fill" : "music.note.list", size: 48)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(list.name)
                                        .font(.inter(16, .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if !list.detail.isEmpty {
                                        Text(list.detail)
                                            .font(.inter(12))
                                            .foregroundStyle(ImportLook.muted)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if picking {
                                    Image(systemName: picked.contains(list.id) ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundStyle(picked.contains(list.id) ? Color.white : ImportLook.muted)
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(ImportLook.muted)
                                }
                            }
                        }
                    }
                    .buttonStyle(Pressable(scale: 0.97))
                    .accessibilityAddTraits(picking && picked.contains(list.id) ? .isSelected : [])
                }
            }
        }
    }

    /// "Pick several", then "Select all"
    private var pickBar: some View {
        HStack(spacing: 8) {
            pickChip(picking ? "Pick one instead" : "Pick several") {
                picking.toggle()
                picked = []
            }
            if picking {
                // every playlist; the liked songs and the whole library are huge, so those are ticked by hand
                let all = Set(lists.filter { !$0.liked }.map(\.id))
                pickChip(picked.isSuperset(of: all) && !all.isEmpty ? "Select none" : "All playlists") {
                    picked = picked.isSuperset(of: all) ? [] : picked.union(all)
                }
            }
            Spacer(minLength: 0)
        }
        .animation(.easeOut(duration: 0.2), value: picking)
    }

    private func pickChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Text(title)
                .font(.inter(13, .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(ImportLook.buttonSecondary))
        }
        .buttonStyle(Pressable(scale: 0.94))
    }

    @ViewBuilder private func accountFooter(_ provider: ImportProvider) -> some View {
        switch job.stage {
        case .idle where picking && !picked.isEmpty:
            ImportButton(title: picked.count == 1 ? "Bring over 1 playlist" : "Bring over \(picked.count) playlists") {
                job.bringOver(all: lists.filter { picked.contains($0.id) }, reader: reader(provider))
                picking = false
                picked = []
            }
        case .ready:
            ImportButton(title: importTitle) { job.bringOver() }
        case .matching:
            ImportButton(title: "Close and keep listening") { dismiss() }
        case .finished(let playlistId, _, _):
            if let playlistId {
                ImportButton(title: "Play it") {
                    if let playlist = Library.shared.playlist(playlistId) {
                        Player.shared.playAll(playlist.songs)
                    }
                    dismiss()
                }
            }
        default:
            EmptyView()
        }
        ImportButton(title: accountBackTitle, style: .secondary) { accountBack() }
    }

    private var accountBackTitle: String {
        switch job.stage {
        case .idle: return "hell nah, go back"
        case .reading, .matching: return "Stop"
        case .finished: return "Bring over another"
        default: return "Pick another"
        }
    }

    private func accountBack() {
        if job.busy {
            job.cancel()
        } else if job.stage != .idle {
            job.reset()
        } else {
            home()
        }
    }

    private func loadLists(_ provider: ImportProvider) async {
        loadingLists = true
        listsError = nil
        do {
            switch provider {
            case .spotify: lists = try await LinkReader.spotifyLists()
            case .youtubeMusic: lists = try await LinkReader.youTubeLists()
            case .appleMusic: lists = try await appleOnPhone ? LinkReader.appleLists() : LinkReader.appleAccountLists()
            case .tidal: lists = []
            }
        } catch {
            listsError = error.localizedDescription
        }
        loadingLists = false
    }

    private func reader(_ provider: ImportProvider) -> (AccountList) async throws -> ImportedList {
        let onPhone = appleOnPhone
        return { list in
            switch provider {
            case .spotify: return try await LinkReader.spotifyRead(list)
            case .youtubeMusic: return try await LinkReader.youTubeRead(list)
            case .appleMusic:
                if onPhone { return try await LinkReader.appleRead(list) }
                return try await LinkReader.appleAccountRead(list)
            case .tidal: throw AccountImportError.nothing
            }
        }
    }

    // MARK: - an import from before

    private var running: some View {
        ImportPage(icon: "square.and.arrow.down", title: "Your import") {
            VStack(alignment: .leading, spacing: 16) { status }
        } footer: {
            footerButtons
        }
    }

    // MARK: - step 2: Paste a link

    private var paste: some View {
        ImportPage(icon: "link", title: "Paste a link",
                   subtitle: "Any public playlist or album from Spotify, Apple Music, YouTube Music, YouTube or Deezer.") {
            VStack(alignment: .leading, spacing: 16) {
                field
                status
            }
        } footer: {
            footerButtons
        }
        .onChange(of: link) { _, _ in
            // a new link clears what the old one showed
            if !job.busy, job.stage != .idle { job.reset() }
        }
    }

    private var recognised: Bool { LinkReader.detect(link) != nil }

    /// the link field, with a Paste chip while it's empty since a link nearly always comes from the clipboard
    private var field: some View {
        HStack(spacing: 10) {
            TextField("", text: $link, prompt: Text("Playlist or album link").foregroundColor(ImportLook.faint))
                .font(.inter(16, .semibold))
                .foregroundStyle(.white)
                .tint(.white)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.go)
                .focused($typing)
                .onSubmit {
                    if recognised, !job.busy, job.stage != .ready { job.read(link) }
                }
                .disabled(job.busy)
            if link.isEmpty {
                // the system's own Paste button, so iPhone doesn't ask "Allow Paste?" every time
                PasteButton(payloadType: String.self) { pasted in
                    if let first = pasted.first { link = first.trimmingCharacters(in: .whitespacesAndNewlines) }
                }
                .labelStyle(.titleOnly)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(ImportLook.buttonPrimary)
            } else if !job.busy {
                Button {
                    link = ""
                    job.reset()
                } label: {
                    Text("Clear")
                        .font(.inter(13, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(ImportLook.buttonPrimary))
                }
                .buttonStyle(Pressable(scale: 0.92))
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(minHeight: 50)
        .background(Capsule().fill(ImportLook.field))
    }

    @ViewBuilder private var status: some View {
        switch job.stage {
        case .idle:
            if !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !recognised {
                Text("That link isn't from a service we can read yet.")
                    .font(.inter(14))
                    .foregroundStyle(ImportLook.muted)
            }
        case .reading:
            HStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
                Text(readingLine)
                    .font(.inter(15, .semibold).monospacedDigit())
                    .foregroundStyle(ImportLook.subtitle)
            }
            batchLine
        case .failed(let why):
            Text(why)
                .font(.inter(15, .semibold))
                .foregroundStyle(ImportLook.error)
        case .ready:
            if let list = job.list { ImportPreviewCard(list: list) }
            if let paused = job.paused {
                Text(paused)
                    .font(.inter(14, .semibold))
                    .foregroundStyle(ImportLook.subtitle)
            }
        case .matching(let done, let total):
            batchLine
            if let list = job.list { ImportPreviewCard(list: list) }
            VStack(alignment: .leading, spacing: 8) {
                MatchingLine()
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .tint(.white)
                Text("\(done) of \(total)")
                    .font(.inter(12).monospacedDigit())
                    .foregroundStyle(ImportLook.muted)
                if total > 100 {
                    Text("The playlist is in your Library already and fills up as songs are found, so you can close this page and listen. If Re:Play itself closes, start the import again and it carries on where it stopped.")
                        .font(.inter(12))
                        .foregroundStyle(ImportLook.faint)
                        .padding(.top, 4)
                }
            }
        case .finished(let playlistId, let found, let total):
            if let list = job.list { ImportPreviewCard(list: list) }
            Label(result(playlistId: playlistId, found: found, total: total),
                  systemImage: found > 0 ? "checkmark.circle.fill" : "xmark.circle")
                .font(.inter(15, .semibold))
                .foregroundStyle(found > 0 ? Color.white : ImportLook.error)
            missing
        }
    }

    private var readingLine: String {
        let reading = ImportReading.shared
        guard reading.read > 0 else { return "Reading the playlist…" }
        return reading.total > reading.read ? "Reading songs… \(reading.read) of \(reading.total)" : "Reading songs… \(reading.read)"
    }

    /// which playlist it's on when several come over
    @ViewBuilder private var batchLine: some View {
        if let batch = job.batch {
            Text("Playlist \(batch.index + 1) of \(batch.of) · \(batch.name)")
                .font(.inter(13, .semibold))
                .foregroundStyle(ImportLook.muted)
                .lineLimit(1)
        }
    }

    private func result(playlistId: String?, found: Int, total: Int) -> String {
        if let batch = job.batch {
            var line = "Brought over \(batch.made) of \(batch.of) playlists with \(found) of \(total) songs."
            if !batch.failed.isEmpty { line += " Didn't work: \(batch.failed.joined(separator: ", "))." }
            return line
        }
        if job.list?.single == true {
            return found > 0 ? "Playing it now" : "Couldn't find that song on YouTube Music"
        }
        if playlistId != nil {
            return "Made \"\(job.list?.name ?? "your playlist")\" with \(found) of \(total) songs. It's in Library → Playlists."
        }
        return "None of the songs turned up on YouTube Music"
    }

    /// the songs nothing close enough was found for
    @ViewBuilder private var missing: some View {
        if !job.missing.isEmpty, job.list?.single != true {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { showMissing.toggle() }
                } label: {
                    HStack {
                        Text("Not found (\(job.missing.count))")
                            .font(.inter(15, .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(ImportLook.muted)
                            .rotationEffect(.degrees(showMissing ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showMissing {
                    ForEach(Array(job.missing.enumerated()), id: \.offset) { _, track in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.inter(14, .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(track.artists.joined(separator: ", "))
                                .font(.inter(12))
                                .foregroundStyle(ImportLook.muted)
                                .lineLimit(1)
                        }
                    }
                }
                Text("Search for these yourself and add them from any ••• menu.")
                    .font(.inter(12))
                    .foregroundStyle(ImportLook.faint)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(ImportLook.card))
        }
    }

    @ViewBuilder private var footerButtons: some View {
        switch job.stage {
        case .ready:
            ImportButton(title: importTitle) {
                typing = false
                job.bringOver()
            }
        case .matching:
            ImportButton(title: "Close and keep listening") { dismiss() }
        case .finished(let playlistId, _, _):
            if let playlistId {
                ImportButton(title: "Play it") {
                    if let playlist = Library.shared.playlist(playlistId) {
                        Player.shared.playAll(playlist.songs)
                    }
                    dismiss()
                }
            } else {
                ImportButton(title: "Import another") {
                    link = ""
                    job.reset()
                }
            }
        case _ where step == .running:
            EmptyView()
        default:
            ImportButton(title: job.stage == .reading ? "Reading…" : "Read playlist", enabled: recognised && !job.busy) {
                typing = false
                job.read(link)
            }
        }
        ImportButton(title: backTitle, style: .secondary) { back() }
    }

    private var importTitle: String {
        guard let list = job.list else { return "Import" }
        if list.single { return "Play it" }
        return list.tracks.count == 1 ? "Import 1 song" : "Import \(list.tracks.count) songs"
    }

    private var backTitle: String {
        switch job.stage {
        case .matching: return "Stop"
        case .finished: return "Done"
        default: return "hell nah, go back"
        }
    }

    private func back() {
        if job.busy {
            job.cancel()
            return
        }
        if case .finished = job.stage {
            dismiss()
            return
        }
        typing = false
        if step == .running { job.reset() }
        home()
    }

    private func home() {
        if fromWelcome { dismiss() } else { step = .providers }
    }
}

/// what the search is doing: looking, or waiting for YouTube to answer again
private struct MatchingLine: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { clock in
            Text(line(at: clock.date))
                .font(.inter(15, .semibold).monospacedDigit())
                .foregroundStyle(ImportLook.subtitle)
        }
    }

    private func line(at now: Date) -> String {
        guard let until = ImportRest.shared.until else { return "Finding the songs on YouTube Music…" }
        let left = Int(until.timeIntervalSince(now).rounded(.up))
        return left > 0 ? "YouTube needs a short break. Carrying on by itself in \(left) s" : "Trying YouTube again…"
    }
}

/// what was tapped on the welcome screen
enum ImportEntry: Identifiable {
    case provider(ImportProvider), link

    var id: String {
        switch self {
        case .provider(let provider): return provider.id
        case .link: return "link"
        }
    }
}

private enum ImportStep: Equatable {
    case providers, link, appleChoice, running
    case opening(ImportProvider)
    case account(ImportProvider)
}

// MARK: - the pieces, in Android's onboarding look

/// Android's onboarding colours
private enum ImportLook {
    static let page = rgb(0x1C1C1C)
    static let card = rgb(0x2C2C2C)
    static let field = rgb(0x2C2C2C)
    static let subtitle = rgb(0xBDBDBD)
    static let muted = rgb(0x8C8C8C)
    static let faint = rgb(0x6A6A6A)
    static let buttonPrimary = rgb(0x5E5E5E)
    static let buttonSecondary = rgb(0x353535)
    static let badge = rgb(0xD9D9D9)
    static let error = rgb(0xFF8A80)
    static let deezer = rgb(0xA238FF)

    static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// a page: badge, big title, grey subtitle, then the content, with the buttons pinned to the bottom
private struct ImportPage<Content: View, Footer: View>: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ImportBadge(icon: icon)
                    Text(title)
                        .font(.inter(34, .bold))
                        .foregroundStyle(.white)
                        .padding(.top, 22)
                    if let subtitle {
                        Text(subtitle)
                            .font(.inter(18, .bold))
                            .foregroundStyle(ImportLook.subtitle)
                            .lineSpacing(2)
                            .padding(.top, 10)
                    }
                    content
                        .padding(.top, 22)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 34)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            VStack(spacing: 10) {
                footer
            }
            .padding(.horizontal, 24)
            .padding(.top, 6)
            .padding(.bottom, 18)
        }
    }
}

/// the light circle with a dark icon at the top of each page
private struct ImportBadge: View {
    let icon: String
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(ImportLook.page)
            .frame(width: size, height: size)
            .background(Circle().fill(ImportLook.badge))
    }
}

private struct ImportCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(ImportLook.card))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// a line, "or", a line
private struct ImportOr: View {
    var body: some View {
        HStack(spacing: 14) {
            Rectangle().fill(ImportLook.card).frame(height: 1)
            Text("or")
                .font(.inter(13, .semibold))
                .foregroundStyle(ImportLook.muted)
            Rectangle().fill(ImportLook.card).frame(height: 1)
        }
        .padding(.vertical, 6)
    }
}

/// the pill buttons; pressing dips them like the app's other buttons
private struct ImportButton: View {
    enum Style { case primary, secondary }

    let title: String
    var style: Style = .primary
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.inter(15, .bold))
                .foregroundStyle(style == .primary ? Color.white : ImportLook.muted)
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.horizontal, 20)
                .background(Capsule().fill(style == .primary ? ImportLook.buttonPrimary : ImportLook.buttonSecondary))
                .contentShape(Capsule())
        }
        .buttonStyle(Pressable(scale: 0.97))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.25)
    }
}

/// what the link holds: cover, name, where it's from and how many songs, then who made it
private struct ImportPreviewCard: View {
    let list: ImportedList

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(ImportLook.page)
                    Image(systemName: "music.note.list")
                        .font(.system(size: 28))
                        .foregroundStyle(ImportLook.muted)
                    if let cover = list.cover {
                        AsyncImage(url: cover) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            }
                        }
                    }
                }
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text(list.name)
                        .font(.inter(17, .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        SourceMark(source: list.source, size: 18)
                        Text("\(list.source.name) · \(songs)")
                            .font(.inter(12))
                            .foregroundStyle(ImportLook.muted)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let by = list.by, !by.isEmpty {
                HStack(spacing: 8) {
                    Text(String(by.prefix(1)).uppercased())
                        .font(.inter(11, .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(ImportLook.buttonPrimary))
                    Text("by \(by)")
                        .font(.inter(13, .semibold))
                        .foregroundStyle(ImportLook.subtitle)
                        .lineLimit(1)
                }
            }
            if let note = list.note {
                Text(note)
                    .font(.inter(12))
                    .foregroundStyle(ImportLook.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(ImportLook.card))
    }

    private var songs: String {
        list.tracks.count == 1 ? "1 song" : "\(list.tracks.count) songs"
    }
}

/// the four services on Android's provider list
enum ImportProvider: String, CaseIterable, Identifiable {
    case spotify, appleMusic, youtubeMusic, tidal

    var id: String { rawValue }

    init?(_ source: ImportSource) {
        switch source {
        case .spotify: self = .spotify
        case .appleMusic: self = .appleMusic
        case .youtube: self = .youtubeMusic
        case .deezer: return nil
        }
    }

    var name: String {
        switch self {
        case .spotify: return "Spotify"
        case .appleMusic: return "Apple Music"
        case .youtubeMusic: return "YouTube Music"
        case .tidal: return "Tidal"
        }
    }

    var detail: String {
        switch self {
        case .spotify: return "Liked Songs and playlists"
        case .appleMusic: return "Library playlists and Favorite Songs"
        case .youtubeMusic: return "Liked music and playlists · also supports sync"
        case .tidal: return "My Tracks and your playlists"
        }
    }

    var asset: String {
        switch self {
        case .spotify: return "providerSpotify"
        case .appleMusic: return "providerAppleMusic"
        case .youtubeMusic: return "providerYouTubeMusic"
        case .tidal: return "providerTidal"
        }
    }

    /// how far the logo is blown up so its own edges fall outside the tile
    var zoom: CGFloat {
        switch self {
        case .spotify: return 1
        case .appleMusic: return 1.1
        case .youtubeMusic, .tidal: return 1.06
        }
    }

    var backdrop: [Color] {
        switch self {
        case .spotify: return [ImportLook.rgb(0x191414), ImportLook.rgb(0x191414)]
        case .appleMusic: return [ImportLook.rgb(0xFA5C70), ImportLook.rgb(0xFA2D48)]
        case .youtubeMusic: return [ImportLook.rgb(0xFF0000), ImportLook.rgb(0xFF0000)]
        case .tidal: return [.black, .black]
        }
    }
}

/// each service's app icon in the rounded square app icons use
struct ProviderLogo: View {
    let provider: ImportProvider
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            LinearGradient(colors: provider.backdrop, startPoint: .top, endPoint: .bottom)
            if provider == .tidal {
                // a round logo on white: kept inside a black disc so no white edge shows
                art.clipShape(Circle())
            } else {
                art
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        .accessibilityLabel(provider.name)
    }

    private var art: some View {
        Image(provider.asset)
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .scaleEffect(provider.zoom)
    }
}

/// the little logo next to "Spotify · 42 songs"
struct SourceMark: View {
    let source: ImportSource
    var size: CGFloat = 18

    var body: some View {
        if let provider = ImportProvider(source) {
            ProviderLogo(provider: provider, size: size)
        } else {
            Image(systemName: "music.note")
                .font(.system(size: size * 0.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).fill(ImportLook.deezer))
        }
    }
}
