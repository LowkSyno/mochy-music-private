import SwiftUI

/// Settings → Lock Screen & player → Why isn't it moving?: goes through everything that can keep a cover still, for the
/// song that's playing, and asks each source again while you watch. Android's MovingCheckPage.
struct MovingCheckView: View {
    @AppStorage(Player.movingCoversKey) private var movingCovers = true
    @State private var search = CanvasSearch()
    @State private var asked: String?
    @State private var signingIn = false

    private var player: Player { Player.shared }
    private var song: Song? { player.isPodcast ? nil : player.current }

    private enum Mark {
        case good, bad, quiet, busy
    }

    private struct Row: Identifiable {
        let title: String
        let detail: String
        let mark: Mark
        var id: String { title }
    }

    private var phone: [Row] {
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled, calm = UIAccessibility.isReduceMotionEnabled
        let still = song.map { CanvasPicks.shared.keepsStill($0.id) } ?? false
        var rows = [
            Row(title: "Moving covers", detail: movingCovers ? "On" : "Off, so every cover stays still", mark: movingCovers ? .good : .bad),
            Row(title: "Internet", detail: NetworkNow.offline ? "You're offline" : "Connected", mark: NetworkNow.offline ? .bad : .good),
            Row(title: "Low Power Mode", detail: low ? "On: Re:Play keeps covers still to save battery" : "Off", mark: low ? .bad : .good),
            Row(title: "Reduce Motion", detail: calm ? "On in iPhone Settings, Accessibility, Motion" : "Off", mark: calm ? .bad : .good),
        ]
        if still { rows.append(Row(title: "This song", detail: "You picked the still cover for it. Pick another under Find a canvas", mark: .bad)) }
        return rows
    }

    private func answer(_ source: CanvasSource) -> Row {
        let on = CanvasOrder.isOn(source)
        let found = search.options.filter { $0.source == source }.count
        switch search.states[source] {
        case .looking: return Row(title: source.title, detail: "Looking…", mark: .busy)
        case .found:
            let many = found == 1 ? "Found one" : found > 1 ? "Found \(found)" : "Found the same one"
            return Row(title: source.title, detail: on ? many : "\(many), but this source is switched off", mark: on ? .good : .bad)
        case .nothing: return Row(title: source.title, detail: "Answered: nothing for this song", mark: .quiet)
        case .noAnswer: return Row(title: source.title, detail: "Didn't answer. Try again in a minute", mark: .bad)
        case .signedOut: return Row(title: source.title, detail: "Needs your Spotify sign-in, a free account works", mark: .bad)
        case nil: return Row(title: source.title, detail: "Not asked yet", mark: .quiet)
        }
    }

    private var verdict: (icon: String, title: String, detail: String) {
        guard let song else { return ("music.note", "Play a song first", "Then come back here and Re:Play checks it.") }
        if phone.contains(where: { $0.mark == .bad }) {
            return ("exclamationmark.triangle.fill", "Something's in the way", "Fix the orange ones below and \(song.title) can move.")
        }
        if player.movingCover != nil { return ("checkmark.seal.fill", "This one moves", "\(song.title) has a canvas and the player is showing it.") }
        if search.looking { return ("magnifyingglass", "Checking \(song.title)", "Asking every source right now.") }
        if search.states[.spotify] == .signedOut, search.options.isEmpty {
            return ("person.badge.key.fill", "Try signing in to Spotify", "The other sources have nothing for this song, and Spotify has the most canvases.")
        }
        if !search.options.isEmpty { return ("hand.tap.fill", "There is one", "Re:Play didn't pick it by itself. Tap Find a canvas to choose it.") }
        if search.states.values.contains(.noAnswer) { return ("wifi.exclamationmark", "A source didn't answer", "The rest have nothing. Check again in a minute.") }
        return ("photo.fill", "No canvas exists for this song", "Every source answered and none has one. Not every song gets one, so its still cover stays.")
    }

    var body: some View {
        SettingsPage(title: "Why isn't it moving?", searchable: false) {
            head
            SettingsGroupCard(label: "Your phone") {
                ForEach(phone) { row in SettingsSearchable(words: [row.title]) { line(row) } }
                if !movingCovers {
                    SettingsButtonRow(icon: "play.rectangle", title: "Turn moving covers on", action: {
                        movingCovers = true
                        if let song { player.canvasChanged(for: song.id) }
                    })
                }
            }
            if song != nil {
                SettingsGroupCard(label: "Who has a canvas",
                                  note: "The Lock Screen has a few rules of its own: Settings, Lock Screen, Canvas check goes through those.") {
                    ForEach(CanvasOrder.order) { source in SettingsSearchable(words: [source.title]) { line(answer(source)) } }
                    if search.states[.spotify] == .signedOut {
                        SettingsButtonRow(icon: "person.badge.key", title: "Sign in to Spotify", action: { signingIn = true }) { SettingsChevron() }
                    }
                }
            }
            SettingsGroupCard {
                if let song {
                    SettingsButtonRow(icon: "sparkles.rectangle.stack", title: "Find a canvas", detail: "For \(song.title)",
                                      action: { CanvasPickerPresenter.show(song) })
                }
                SettingsButtonRow(icon: "arrow.clockwise", title: "Check again", action: check)
            }
        }
        .task(id: player.current?.id) {
            if asked != player.current?.id { check() }
        }
        .onDisappear { search.stop() }
        .sheet(isPresented: $signingIn, onDismiss: check) { SpotifySignInSheet().darkSheet() }
    }

    private func check() {
        asked = player.current?.id
        guard let song else { return }
        search.start(CanvasAsk(song: song))
        // the player looks again too, now that something may have changed
        if player.movingCover == nil { player.canvasChanged(for: song.id) }
    }

    private var head: some View {
        let now = verdict
        return VStack(alignment: .leading, spacing: 8) {
            Image(systemName: now.icon)
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(Theme.ink)
                .contentTransition(.symbolEffect(.replace))
            Text(now.title)
                .font(.inter(26, .bold))
                .tracking(-1)
                .foregroundStyle(Theme.ink)
            Text(now.detail)
                .font(.inter(14, .medium))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Theme.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    private func line(_ row: Row) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                switch row.mark {
                case .good: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.green)
                case .bad: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.orange)
                case .quiet: Image(systemName: "minus.circle.fill").foregroundStyle(Theme.muted)
                case .busy: ProgressView().controlSize(.small)
                }
            }
            .font(.system(size: 18, weight: .semibold))
            .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(.inter(15, .semibold)).foregroundStyle(Theme.ink)
                Text(row.detail).font(.inter(13, .medium)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
