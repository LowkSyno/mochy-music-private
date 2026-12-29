import SwiftUI

// Settings in plain words, like Android's: what might be wrong first, then every page with what's inside in one line.

/// a page's icon on its own colour, the same one on the main page, a fix card and a search result
struct SettingsColorTile: View {
    let icon: String
    let tint: [Color]
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: tint, startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

struct SettingsGroupTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.inter(20, .bold))
            .tracking(-0.5)
            .foregroundStyle(Theme.ink)
            .padding(.leading, 4)
            .padding(.top, 28)
            .padding(.bottom, 10)
    }
}

/// one page in its group: icon, name and what's inside
struct SettingsPageRow: View {
    let spot: SettingsSpot
    /// a thin line over it, for every row but the first
    var line = false

    private var note: String {
        switch spot {
        case .group(let group): return group.note
        case .stats: return "What you've played, and for how long"
        }
    }

    private var tint: [Color] {
        switch spot {
        case .group(let group): return group.tint
        case .stats: return [Color(hexString: "7FCB6B"), Color(hexString: "3E9140")]
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            SettingsColorTile(icon: spot.filledIcon, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(spot.title).font(.inter(16, .semibold)).tracking(-0.3).foregroundStyle(Theme.ink)
                Text(note)
                    .font(.inter(13, .medium))
                    .foregroundStyle(Theme.ink.opacity(0.6))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.ink.opacity(0.3))
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if line { Rectangle().fill(Theme.ink.opacity(0.08)).frame(height: 0.7).padding(.leading, 70) }
        }
    }
}

/// a search hit: the setting, and the page it's on
struct SettingsResultRow: View {
    let title: String
    let group: SettingsGroup

    var body: some View {
        HStack(spacing: 13) {
            SettingsColorTile(icon: group.icon, tint: group.tint, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.inter(16, .semibold)).tracking(-0.4).foregroundStyle(Theme.ink)
                Text("In \(group.title)").font(.inter(12, .medium)).foregroundStyle(Theme.ink.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SettingsLook.bubble))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// something that bothers people, and the page and row that sort it out
private struct SettingsFix: Identifiable {
    let problem: String
    let answer: String
    let icon: String
    let group: SettingsGroup
    /// the row to light up there; without one it opens the report sheet
    var row: String?
    var id: String { problem }

    static let all: [SettingsFix] = [
        .init(problem: "Songs won't load", answer: "Try a proxy", icon: "network", group: .playback, row: "Proxy"),
        .init(problem: "Music stops by itself", answer: "Let it keep playing", icon: "infinity", group: .playback, row: "Keep playing"),
        .init(problem: "It uses too much data", answer: "Go lighter on mobile data", icon: "arrow.down.circle.fill", group: .playback, row: "On mobile data"),
        .init(problem: "The app feels slow", answer: "Turn on Smooth mode", icon: "speedometer", group: .customisation, row: "Smooth mode"),
        .init(problem: "There's too much going on", answer: "Switch to Simple", icon: "sparkles", group: .customisation, row: "App style"),
        .init(problem: "Covers don't move", answer: "Check moving covers", icon: "play.square.stack.fill", group: .lockScreen, row: "Why isn't it moving?"),
        .init(problem: "My playlists are elsewhere", answer: "Bring them over", icon: "square.and.arrow.down.fill", group: .integrations, row: "Import from a playlist link"),
        .init(problem: "Something else is wrong", answer: "Report a problem", icon: "ladybug.fill", group: .help),
    ]
}

/// the cards for when something's wrong: the problem in the words people use, and what to do about it
struct SettingsFixCards: View {
    @State private var reporting = false

    var body: some View {
        // someone who's on simple already doesn't need to be sent there
        let fixes = SettingsFix.all.filter { $0.row != "App style" || !AppStyle.shared.isSimple(.player) }
        VStack(alignment: .leading, spacing: 10) {
            Text("Fix something")
                .font(.inter(20, .bold))
                .tracking(-0.5)
                .foregroundStyle(Theme.ink)
                .padding(.leading, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(fixes) { fix in
                        if let row = fix.row {
                            NavigationLink { SettingsGroupPage(group: fix.group, highlight: row) } label: { card(fix) }
                        } else {
                            Button { reporting = true } label: { card(fix) }
                        }
                    }
                }
                .buttonStyle(Pressable(scale: 0.96))
            }
            .scrollClipDisabled()
        }
        .sheet(isPresented: $reporting) { ReportSheet().darkSheet() }
    }

    private func card(_ fix: SettingsFix) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            SettingsColorTile(icon: fix.icon, tint: fix.group.tint, size: 32)
            Spacer(minLength: 0)
            Text(fix.problem).font(.inter(15, .semibold)).tracking(-0.3).foregroundStyle(Theme.ink).lineLimit(2)
            Text(fix.answer).font(.inter(12.5, .medium)).foregroundStyle(Theme.ink.opacity(0.6)).lineLimit(2)
        }
        .multilineTextAlignment(.leading)
        .padding(14)
        .frame(width: 160, height: 140, alignment: .leading)
        .background(SettingsLook.tile, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
