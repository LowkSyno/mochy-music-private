import PhotosUI
import SwiftUI
import UIKit

/// Settings, laid out like Mochy's newer Android design: the logo, your picture and a big title, a search pill
/// that sticks to the top as you scroll (with your picture beside it), two recommended settings, then the groups as
/// tiles with a soft shape in their corner. A "view" switch at the bottom turns the tiles into a plain list.
struct SettingsView: View {
    @State private var query = ""
    @FocusState private var searching: Bool
    /// where the search pill sits before it starts sticking, and whether it's sticking now
    @State private var markerY: CGFloat = 0
    @State private var pinned = false
    @AppStorage(LiveLyrics.settingKey) private var liveLyrics = false
    @AppStorage(Downloads.autoLikesKey) private var downloadLikes = false
    @AppStorage("rp.settingsGridView") private var gridView = true
    @Environment(\.dismiss) private var dismiss
    /// how to leave when it was opened from Home's profile popup (dismiss alone can't always pop that one)
    var onBack: (() -> Void)? = nil

    private var social: Social { Social.shared }

    /// every setting by name, so the search field can find it and say where it lives
    private static let catalog: [SettingEntry] = [
        .init(title: "Change profile picture", group: .profile), .init(title: "Display name", group: .profile),
        .init(title: "Status", group: .profile), .init(title: "Show friends what I'm playing", group: .profile),
        .init(title: "Live lyrics on the Lock Screen", group: .lockScreen), .init(title: "Dynamic Island", group: .lockScreen),
        .init(title: "Moving covers", group: .lockScreen), .init(title: "Music videos in the player", group: .lockScreen),
        .init(title: "Canvas", group: .lockScreen),
        .init(title: "App style", group: .customisation), .init(title: "Switch player", group: .customisation), .init(title: "Simple mode", group: .customisation),
        .init(title: "Light & dark mode", group: .customisation), .init(title: "Match my phone", group: .customisation),
        .init(title: "Ambient light", group: .customisation), .init(title: "Breathe with the music", group: .customisation),
        .init(title: "Dim when paused", group: .customisation), .init(title: "Ambient brightness", group: .customisation), .init(title: "Smooth mode", group: .customisation),
        .init(title: "App icon", group: .customisation), .init(title: "Christmas", group: .customisation), .init(title: "Card finish", group: .customisation),
        .init(title: "Banner", group: .customisation), .init(title: "Gold card", group: .customisation),
        .init(title: "Play alongside other apps", group: .playback), .init(title: "Resume on Bluetooth", group: .playback),
        .init(title: "Pause when muted", group: .playback), .init(title: "Remember what was playing", group: .playback),
        .init(title: "Keep playing", group: .playback), .init(title: "On mobile data", group: .playback), .init(title: "Keep shuffle on", group: .playback), .init(title: "Smart shuffle", group: .playback), .init(title: "Gesture", group: .playback),
        .init(title: "Swipe right", group: .playback), .init(title: "Swipe left", group: .playback),
        .init(title: "The DJ talks", group: .dj), .init(title: "DJ voice", group: .dj),
        .init(title: "Apple Intelligence", group: .dj), .init(title: "The DJ writes its own lines", group: .dj),
        .init(title: "Wake up to a song", group: .alarms), .init(title: "Alarms", group: .alarms),
        .init(title: "fanart.tv key", group: .integrations), .init(title: "Artist logos", group: .integrations),
        .init(title: "Import from a playlist link", group: .integrations),
        .init(title: "Sign in to Spotify", group: .integrations), .init(title: "Sign in to Apple Music", group: .integrations), .init(title: "Spotify Canvas", group: .integrations),
        .init(title: "Sign in to YouTube Music", group: .integrations), .init(title: "Best quality", group: .playback), .init(title: "Crossfade", group: .playback), .init(title: "Proxy", group: .playback),
        .init(title: "Music region", group: .playback), .init(title: "Results language", group: .playback),
        .init(title: "Download songs I like", group: .downloads), .init(title: "Downloaded songs", group: .downloads),
        .init(title: "Shake to report a bug", group: .help), .init(title: "Report a bug", group: .help),
        .init(title: "Version", group: .about), .init(title: "Credits", group: .about), .init(title: "Mochy Music", group: .about),
    ]

    /// the tiles, in the sections Android groups them into
    private static let sections: [SettingsSection] = [
        .init(label: "You & friends", tiles: [.init(spot: .group(.profile), art: .crowd, wide: true)]),
        .init(label: "Look & feel", tiles: [.init(spot: .group(.customisation), art: .palette, wide: true)]),
        .init(label: "Audio stuff", tiles: [.init(spot: .group(.playback), art: .play, wide: true),
                                            .init(spot: .group(.dj), art: .bars), .init(spot: .group(.lockScreen), art: .roundedSquare)]),
        .init(label: "Extras", tiles: [.init(spot: .group(.alarms), art: .sunrise), .init(spot: .group(.integrations), art: .links)]),
        .init(label: "App usage", tiles: [.init(spot: .group(.downloads), art: .slabs), .init(spot: .stats, art: .target)]),
        .init(label: "Help & about", tiles: [.init(spot: .group(.help), art: .hexagon), .init(spot: .group(.about), art: .triangle)]),
    ]

    private var searchText: String { query.trimmingCharacters(in: .whitespaces) }

    private var matches: [SettingEntry] {
        let words = searchText.lowercased()
        return Self.catalog.filter { $0.title.lowercased().contains(words) || $0.group.title.lowercased().contains(words) }
    }

    /// the two settings worth a look right now
    private var picks: [SettingsPick] {
        var list: [SettingsPick] = []
        if !liveLyrics { list.append(.init(title: "Turn on live lyrics", group: .lockScreen, icon: "music.note.list", row: "Live lyrics on the Lock Screen")) }
        if !downloadLikes { list.append(.init(title: "Download songs you like", group: .downloads, icon: "arrow.down.circle", row: "Download songs I like")) }
        if social.me != nil, !social.shareListening {
            list.append(.init(title: "Show friends what you play", group: .profile, icon: "person.2", row: "Show friends what I'm playing"))
        }
        list.append(.init(title: "Pick how the DJ talks", group: .dj, icon: "waveform", row: "The DJ talks"))
        list.append(.init(title: "Shake to report a bug", group: .help, icon: "iphone.radiowaves.left.and.right", row: "Shake to report a bug"))
        return Array(list.prefix(2))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                header
                    .padding(.horizontal, 20)
                // marks where the search pill would sit if it didn't stick, so we know when it's riding along
                Color.clear
                    .frame(height: 0)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("settingsPage")).minY } action: { markerY = $0 }
                Section {
                    VStack(alignment: .leading, spacing: 0) {
                        if searchText.isEmpty {
                            home
                        } else {
                            results
                        }
                    }
                    .padding(.horizontal, 20)
                } header: {
                    // a stuck header slides down the page as you scroll, so it's sticking once it's below its own spot
                    stickyBar
                        .onGeometryChange(for: Bool.self) { [markerY] proxy in
                            proxy.frame(in: .named("settingsPage")).minY > markerY + 1
                        } action: { pinned = $0 }
                }
            }
            .coordinateSpace(name: "settingsPage")
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .barRoom(24)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Settings")
        .toolbar(.hidden, for: .navigationBar)
        .background(SwipeBackEnabler())
        .lightPage()
        // every link here carries its own page: Settings is pushed from Profile and Library by a plain link, and value
        // links from a page pushed that way made iOS push Settings again instead of the group that was tapped
    }

    // MARK: - the top

    /// back, the logo and your picture, then the big title
    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                backButton
                Image("navLogo")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 28, height: 28)
                    .foregroundStyle(Theme.ink)
                Spacer()
                profileButton
            }
            Text("Settings")
                .font(.inter(34, .bold))
                .tracking(-1.7)
                .foregroundStyle(Theme.ink)
        }
        .padding(.top, 6)
        .padding(.bottom, 16)
    }

    private var backButton: some View {
        Button {
            if let onBack { onBack() } else { dismiss() }
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .glassBubble(Circle(), fallback: SettingsLook.bubble)
        }
        .buttonStyle(Pressable(scale: 0.9))
        .accessibilityLabel("Back")
    }

    private var profileButton: some View {
        NavigationLink { SettingsGroupPage(group: .profile) } label: {
            ProfileBubble(size: 44)
        }
        .buttonStyle(Pressable())
        .accessibilityLabel("Profile & friends")
    }

    /// the search pill; once it reaches the top it sticks there with back on its left and your picture on its right
    private var stickyBar: some View {
        GlassGroup(spacing: 8) {
            HStack(spacing: 8) {
                if pinned {
                    backButton
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                searchField
                if pinned {
                    profileButton
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: pinned)
        .background(alignment: .top) {
            // the page fades out under the pill instead of cutting off hard
            LinearGradient(stops: [.init(color: Theme.background, location: 0),
                                   .init(color: Theme.background, location: 0.62),
                                   .init(color: Theme.background.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -90)
                .padding(.bottom, -26)
                .opacity(pinned ? 1 : 0)
                .allowsHitTesting(false)
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SettingsLook.placeholder)
            TextField("", text: $query, prompt: Text("Search settings").foregroundStyle(SettingsLook.placeholder))
                .font(.inter(15, .medium))
                .tracking(-0.3)
                .foregroundStyle(Theme.ink)
                .tint(Theme.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($searching)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink.opacity(0.7))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .glassBubble(Capsule(), fallback: SettingsLook.bubble)
        .contentShape(Capsule())
        .onTapGesture { searching = true }
    }

    // MARK: - the page

    @ViewBuilder private var home: some View {
        SettingsHero()
            .padding(.top, 4)
        SettingsSectionLabel(text: "Quick controls")
        SettingsQuickControls()
        SettingsSectionLabel(text: "Recommendations")
        recommendations
        ForEach(Self.sections) { section in
            SettingsSectionLabel(text: section.label)
            if gridView {
                tileGrid(section.tiles)
            } else {
                VStack(spacing: 10) {
                    ForEach(section.tiles) { tile in
                        link(tile.spot) { CategoryBubble(title: tile.spot.title, icon: tile.spot.filledIcon) }
                            .buttonStyle(Pressable(scale: 0.97))
                    }
                }
            }
        }
        viewSwitch
            .padding(.top, 28)
    }

    private var recommendations: some View {
        let list = picks
        return VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { index, pick in
                NavigationLink { SettingsGroupPage(group: pick.group, highlight: pick.row) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: pick.icon)
                            .font(.system(size: 19, weight: .regular))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(pick.title)
                                .font(.inter(16, .semibold))
                                .tracking(-0.4)
                                .foregroundStyle(Theme.ink)
                            Text(pick.group.path)
                                .font(.inter(12, .medium))
                                .foregroundStyle(SettingsLook.path)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Pressable(scale: 0.98))
                if index < list.count - 1 {
                    Rectangle()
                        .fill(Theme.ink.opacity(0.08))
                        .frame(height: 1)
                        .padding(.leading, 60)
                        .padding(.trailing, 18)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(SettingsLook.tile))
    }

    /// wide tiles take a whole row, the rest go two to a row
    private func tileGrid(_ tiles: [SettingsTileSpec]) -> some View {
        var rows: [[SettingsTileSpec]] = []
        for tile in tiles {
            if tile.wide || rows.last.map({ $0.count == 2 || $0.first?.wide == true }) ?? true {
                rows.append([tile])
            } else {
                rows[rows.count - 1].append(tile)
            }
        }
        return VStack(spacing: 12) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 12) {
                    ForEach(rows[r]) { tile in
                        link(tile.spot) { SettingsTile(title: tile.spot.title, icon: tile.spot.icon, art: tile.art) }
                            .buttonStyle(Pressable(scale: 0.96))
                    }
                }
            }
        }
    }

    @ViewBuilder private func link<Label: View>(_ spot: SettingsSpot, @ViewBuilder label: () -> Label) -> some View {
        switch spot {
        case .group(let group):
            NavigationLink(destination: { SettingsGroupPage(group: group) }, label: label)
        case .stats:
            NavigationLink(destination: { StatsView().darkPage() }, label: label)
        }
    }

    /// "view" with a grid and a list button, like the switch at the bottom of Android's settings
    private var viewSwitch: some View {
        HStack {
            Text("view")
                .font(.inter(14, .medium))
                .foregroundStyle(SettingsLook.path)
            Spacer()
            HStack(spacing: 4) {
                viewButton(grid: true, icon: "square.grid.2x2")
                viewButton(grid: false, icon: "list.bullet")
            }
            .padding(4)
            .background(Capsule().fill(SettingsLook.tile))
        }
        .padding(.horizontal, 4)
    }

    private func viewButton(grid: Bool, icon: String) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { gridView = grid }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(gridView == grid ? Theme.ink : SettingsLook.path)
                .frame(width: 44, height: 32)
                .background(Capsule().fill(gridView == grid ? SettingsLook.selected : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(grid ? "Show as tiles" : "Show as a list")
        .accessibilityAddTraits(gridView == grid ? .isSelected : [])
    }

    @ViewBuilder private var results: some View {
        if matches.isEmpty {
            Text("Nothing matches \"\(query)\"")
                .font(.inter(15, .medium))
                .foregroundStyle(Theme.ink.opacity(0.6))
                .padding(.horizontal, 4)
                .padding(.vertical, 16)
        } else {
            VStack(spacing: 10) {
                ForEach(matches, id: \.self) { match in
                    NavigationLink { SettingsGroupPage(group: match.group, highlight: match.title) } label: {
                        SettingsResultRow(title: match.title, path: match.group.path, icon: match.group.icon)
                    }
                    .buttonStyle(Pressable(scale: 0.97))
                }
            }
            .padding(.top, 8)
        }
    }
}

/// a small grey label over a group of settings
struct SettingsSectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.inter(14, .medium))
            .foregroundStyle(SettingsLook.path)
            .padding(.leading, 4)
            .padding(.top, 24)
            .padding(.bottom, 10)
    }
}

/// one recommended setting
struct SettingsPick {
    let title: String
    let group: SettingsGroup
    let icon: String
    /// the row on that page to light up when it opens
    var row: String? = nil
}

/// where a tile goes: one of the settings groups, or your listening stats
enum SettingsSpot: Hashable {
    case group(SettingsGroup)
    case stats

    var title: String {
        switch self {
        case .group(let group): return group.title
        case .stats: return "Listening stats"
        }
    }

    /// the thin icon on a tile
    var icon: String {
        switch self {
        case .group(let group): return group.outlineIcon
        case .stats: return "chart.bar"
        }
    }

    /// the filled icon in list view
    var filledIcon: String {
        switch self {
        case .group(let group): return group.icon
        case .stats: return "chart.bar.fill"
        }
    }
}

struct SettingsTileSpec: Identifiable {
    let spot: SettingsSpot
    let art: SettingsTileArt
    var wide = false
    var id: String { spot.title }
}

struct SettingsSection: Identifiable {
    let label: String
    let tiles: [SettingsTileSpec]
    var id: String { label }
}

/// a settings tile: a soft shape tucked in its top right corner, its icon and name in the bottom left
struct SettingsTile: View {
    let title: String
    let icon: String
    let art: SettingsTileArt

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            SettingsLook.tile
            art
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(Theme.ink)
                Text(title)
                    .font(.inter(16, .medium))
                    .tracking(-0.3)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 108)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

/// the soft shapes in the tiles' corners, in muted colours, each half tucked out of sight
enum SettingsTileArt: View {
    case crowd, bars, roundedSquare, slabs, target, hexagon, triangle, sunrise, links, play, palette

    private static func rgb(_ r: Int, _ g: Int, _ b: Int) -> Color {
        Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
    }

    var body: some View {
        switch self {
        case .crowd:
            // circles on a navy blob, for you and your friends
            ZStack {
                RoundedRectangle(cornerRadius: 44, style: .continuous)
                    .fill(Self.rgb(0x1E, 0x27, 0x45))
                    .frame(width: 170, height: 110)
                    .rotationEffect(.degrees(-8))
                Circle().fill(Self.rgb(0x2E, 0x3D, 0x66)).frame(width: 58).offset(x: -40, y: 18)
                Circle().fill(Self.rgb(0x3A, 0x4C, 0x7E)).frame(width: 58).offset(x: 0, y: 10)
                Circle().fill(Self.rgb(0x48, 0x5C, 0x92)).frame(width: 58).offset(x: 40, y: 2)
            }
            .offset(x: 46, y: -34)
        case .bars:
            // green slanted bars, like a level meter
            HStack(alignment: .bottom, spacing: 9) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule()
                        .fill(Self.rgb(0x2C + i * 4, 0x4A + i * 6, 0x2A + i * 3))
                        .frame(width: 16, height: 46 + CGFloat(i) * 16)
                }
            }
            .rotationEffect(.degrees(24))
            .offset(x: 20, y: -26)
        case .roundedSquare:
            // a teal rounded square with a smaller one inside, like a lock screen
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Self.rgb(0x1D, 0x46, 0x47))
                    .frame(width: 96, height: 96)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Self.rgb(0x2C, 0x63, 0x63), lineWidth: 6)
                    .frame(width: 46, height: 46)
            }
            .rotationEffect(.degrees(14))
            .offset(x: 28, y: -26)
        case .slabs:
            // stacked blue-grey slabs, like drives on a shelf
            VStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Self.rgb(0x2B + i * 9, 0x34 + i * 10, 0x40 + i * 12))
                        .frame(width: 104, height: 24)
                        .offset(x: CGFloat(i) * -10)
                }
            }
            .rotationEffect(.degrees(-10))
            .offset(x: 34, y: -10)
        case .target:
            // an olive target
            ZStack {
                Circle().fill(Self.rgb(0x33, 0x38, 0x1C)).frame(width: 110)
                Circle().fill(Self.rgb(0x45, 0x4C, 0x26)).frame(width: 74)
                Circle().fill(Self.rgb(0x5A, 0x63, 0x31)).frame(width: 38)
            }
            .offset(x: 34, y: -34)
        case .hexagon:
            // a brown hexagon
            Image(systemName: "hexagon.fill")
                .font(.system(size: 104))
                .foregroundStyle(Self.rgb(0x4A, 0x33, 0x22))
                .rotationEffect(.degrees(12))
                .offset(x: 30, y: -30)
        case .triangle:
            // a purple triangle
            Image(systemName: "triangle.fill")
                .font(.system(size: 96))
                .foregroundStyle(Self.rgb(0x3A, 0x2D, 0x5C))
                .rotationEffect(.degrees(-16))
                .offset(x: 30, y: -24)
        case .sunrise:
            // a dusty orange sun coming up, with soft rings around it
            ZStack {
                Circle().fill(Self.rgb(0x3A, 0x26, 0x1A)).frame(width: 170)
                Circle().fill(Self.rgb(0x4E, 0x32, 0x1E)).frame(width: 122)
                Circle().fill(Self.rgb(0x6A, 0x43, 0x24)).frame(width: 74)
            }
            .offset(x: 30, y: -58)
        case .links:
            // two linked rings in dusty plum, for the services Re:Play talks to
            ZStack {
                Circle().strokeBorder(Self.rgb(0x4A, 0x2A, 0x44), lineWidth: 14).frame(width: 84).offset(x: -24)
                Circle().strokeBorder(Self.rgb(0x6A, 0x3C, 0x60), lineWidth: 14).frame(width: 84).offset(x: 24)
            }
            .rotationEffect(.degrees(-18))
            .offset(x: 36, y: -28)
        case .play:
            // a teal play button on soft rings, for how songs play
            ZStack {
                Circle().fill(Self.rgb(0x16, 0x2E, 0x2E)).frame(width: 176)
                Circle().fill(Self.rgb(0x1C, 0x3E, 0x3D)).frame(width: 118)
                Image(systemName: "play.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Self.rgb(0x2C, 0x5C, 0x59))
                    .offset(x: 3)
            }
            .offset(x: 40, y: -50)
        case .palette:
            // three soft paint dabs overlapping, for how the app looks
            ZStack {
                Circle().fill(Self.rgb(0x4A, 0x24, 0x3A)).frame(width: 96).offset(x: -40, y: 10)
                Circle().fill(Self.rgb(0x24, 0x34, 0x52)).frame(width: 96).offset(x: 10, y: -24)
                Circle().fill(Self.rgb(0x2E, 0x4A, 0x36)).frame(width: 96).offset(x: 46, y: 26)
            }
            .offset(x: 30, y: -30)
        }
    }
}

/// Settings hides the bar at the top and draws its own back button; this keeps the swipe from the left edge
/// working while it's on screen, and hands the swipe back to iOS as soon as you leave.
struct SwipeBackEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private weak var saved: UIGestureRecognizerDelegate?
        private weak var pop: UIGestureRecognizer?

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let gesture = navigationController?.interactivePopGestureRecognizer else { return }
            if gesture.delegate !== self { saved = gesture.delegate }
            pop = gesture
            gesture.delegate = self
            gesture.isEnabled = true
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            if let pop, pop.delegate === self { pop.delegate = saved }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}

/// the groups on the Settings page, each with its own page
enum SettingsGroup: String, CaseIterable, Identifiable, Hashable {
    case profile, customisation, playback, lockScreen, dj, alarms, integrations, downloads, help, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .profile: return "Profile & friends"
        case .customisation: return "Customisation"
        case .playback: return "Playback & gestures"
        case .lockScreen: return "Lock Screen & lyrics"
        case .dj: return "DJ"
        case .alarms: return "Wake-up songs"
        case .integrations: return "Integrations"
        case .downloads: return "Downloads"
        case .help: return "Help & feedback"
        case .about: return "About"
        }
    }

    /// where it lives, written like a path: "settings/lock-screen"
    var path: String {
        switch self {
        case .profile: return "settings/profile"
        case .customisation: return "settings/customisation"
        case .playback: return "settings/playback"
        case .lockScreen: return "settings/lock-screen"
        case .dj: return "settings/dj"
        case .alarms: return "settings/wake-up"
        case .integrations: return "settings/integrations"
        case .downloads: return "settings/downloads"
        case .help: return "settings/help"
        case .about: return "settings/about"
        }
    }

    /// the thin icon a tile shows
    var outlineIcon: String {
        switch self {
        case .profile: return "person.2"
        case .customisation: return "paintpalette"
        case .playback: return "play.circle"
        case .lockScreen: return "lock.iphone"
        case .dj: return "waveform"
        case .alarms: return "alarm"
        case .integrations: return "puzzlepiece.extension"
        case .downloads: return "arrow.down.circle"
        case .help: return "questionmark.bubble"
        case .about: return "info.circle"
        }
    }

    var icon: String {
        switch self {
        case .profile: return "person.2.fill"
        case .customisation: return "paintpalette.fill"
        case .playback: return "play.circle.fill"
        case .lockScreen: return "lock.iphone"
        case .dj: return "waveform"
        case .alarms: return "alarm.fill"
        case .integrations: return "puzzlepiece.extension.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .help: return "questionmark.bubble.fill"
        case .about: return "info.circle.fill"
        }
    }
}

/// one setting by name, for the search field
struct SettingEntry: Hashable {
    let title: String
    let group: SettingsGroup
}

/// Mochy's settings colours, each with Android's light one beside it
enum SettingsLook {
    private static func rgb(_ r: Int, _ g: Int, _ b: Int) -> UIColor {
        UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    /// the bubble behind every row, #1C1C1E (white on the light)
    static let bubble = Color.look(rgb(0x1C, 0x1C, 0x1E), .white)
    /// the circle behind an icon, #333338
    static let iconCircle = Color.look(rgb(0x33, 0x33, 0x38), rgb(0xED, 0xED, 0xF1))
    /// the tiles and the recommendations card, #1B1B1B
    static let tile = Color.look(rgb(0x1B, 0x1B, 0x1B), .white)
    /// the grey under a title and over each group, #8A8A8E
    static let path = Color.look(rgb(0x8A, 0x8A, 0x8E), LightUi.muted)
    /// the search pill's grey writing, #77777D
    static let placeholder = Color.look(rgb(0x77, 0x77, 0x7D), rgb(0x9A, 0x9A, 0xA2))
    /// the picked side of the view switch, #3D3D41
    static let selected = Color.look(rgb(0x3D, 0x3D, 0x41), LightUi.soft)
}

struct SettingsIcon: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle().fill(SettingsLook.iconCircle)
            Image(systemName: name)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
        .frame(width: size, height: size)
    }
}

/// one settings group: a 64pt rounded bubble with its icon in a circle
struct CategoryBubble: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            SettingsIcon(name: icon, size: 40)
            Text(title)
                .font(.inter(17, .semibold))
                .tracking(-0.5)
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 64)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(SettingsLook.bubble))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// a search hit: the setting and where it lives
struct SettingsResultRow: View {
    let title: String
    let path: String
    let icon: String

    var body: some View {
        HStack(spacing: 11) {
            SettingsIcon(name: icon, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.inter(16, .semibold)).tracking(-0.4).foregroundStyle(Theme.ink)
                Text(path).font(.inter(12, .medium)).foregroundStyle(Theme.ink.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SettingsLook.bubble))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// the page behind one tile, built like Mochy's Android settings pages: big title, search pill, rounded cards
struct SettingsGroupPage: View {
    let group: SettingsGroup
    /// a row a search on the main Settings page pointed at; it lights up when the page opens
    var highlight: String? = nil

    @AppStorage("rp.shakeToReport") private var shakeToReport = true
    @AppStorage(LyricsFont.key) private var lyricsFont = ""
    @AppStorage(LiveLyrics.settingKey) private var liveLyrics = false
    @AppStorage(Downloads.autoLikesKey) private var downloadLikes = false
    @AppStorage(Player.movingCoversKey) private var movingCovers = true
    @AppStorage(PlayerView.oneHandKey) private var oneHandPlayer = false
    @AppStorage(LockLoops.onKey) private var lockLoops = true
    @AppStorage(MovingCoverFiles.cellularKey) private var lockCellular = false
    @AppStorage(AmbientLightView.key) private var ambientLight = true
    @AppStorage(BarShrink.key) private var shrinkBar = true
    @AppStorage(AmbientLightView.breatheKey) private var ambientBreathe = true
    @AppStorage(AmbientLightView.dimPausedKey) private var ambientDimPaused = true
    @AppStorage(AmbientLightView.strengthKey) private var ambientStrength = 1.0
    @AppStorage(SmoothMode.key) private var smoothMode = false
    @AppStorage(CardFinish.key) private var cardFinish = CardFinish.graphite.rawValue
    @AppStorage(PlaybackPrefs.playAlongsideKey) private var playAlongside = false
    @AppStorage(PlaybackPrefs.resumeOnBluetoothKey) private var resumeOnBluetooth = false
    @AppStorage(PlaybackPrefs.pauseWhenMutedKey) private var pauseWhenMuted = false
    @AppStorage(PlaybackPrefs.rememberQueueKey) private var rememberQueue = true
    @AppStorage(PlaybackPrefs.keepShuffleKey) private var keepShuffle = false
    @AppStorage(SmartShuffle.key) private var smartShuffle = true
    @AppStorage(YouTube.bestQualityKey) private var bestQuality = true
    @AppStorage(YouTube.mobileQualityKey) private var mobileQuality = ""
    @AppStorage(PlaybackPrefs.keepPlayingKey) private var keepPlaying = true
    @AppStorage(YouTube.regionKey) private var musicRegion = ""
    @AppStorage(YouTube.languageKey) private var musicLanguage = ""
    @AppStorage(Crossfade.secondsKey) private var crossfadeSeconds = 0.0
    @State private var showReport = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var nameDraft = ""
    @State private var showStudio = false

    private var social: Social { Social.shared }

    var body: some View {
        SettingsPage(title: group.title, highlight: highlight) {
            switch group {
            case .profile: profileSection
            case .customisation: customisationSection
            case .playback: playbackSection
            case .lockScreen: lockScreenSection
            case .dj: DJSettingsSection()
            case .alarms: WakeAlarmsSection()
            case .integrations: IntegrationsSection()
            case .downloads: downloadsSection
            case .help: helpSection
            case .about: aboutSection
            }
        }
        .onAppear { nameDraft = social.me?.displayName ?? "" }
        .onChange(of: pickedPhoto) { _, item in
            Task { await upload(item) }
        }
        .onChange(of: liveLyrics) { _, _ in LiveLyrics.shared.settingChanged() }
        .onChange(of: playAlongside) { _, _ in Player.shared.applySessionMode() }
        .onChange(of: downloadLikes) { _, on in
            if on { Downloads.shared.download(Library.shared.liked, quietly: true) }
        }
        .sheet(isPresented: $showReport) {
            ReportSheet()
                .darkSheet()
        }
    }

    @ViewBuilder private var profileSection: some View {
        if let me = social.me {
            SettingsGroupCard(label: "You") {
                SettingsSearchable(words: [me.name, me.username, "Profile"]) {
                    HStack(spacing: 14) {
                        Avatar(name: me.name, data: social.avatars[me.id], size: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(me.name)
                                .font(.inter(17, .semibold))
                                .tracking(-0.4)
                                .foregroundStyle(Theme.ink)
                            Text("@\(me.username) · \(me.friendCode)")
                                .font(.inter(13, .medium))
                                .foregroundStyle(SettingsKit.detail)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
                SettingsSearchable(words: ["Change profile picture"]) {
                    PhotosPicker(selection: $pickedPhoto, matching: .images) {
                        SettingsRowLayout(icon: "photo.on.rectangle", title: "Change profile picture") {
                            SettingsChevron()
                        }
                    }
                    .buttonStyle(SettingsRowPress())
                }
                SettingsFieldRow(icon: "pencil", title: "Display name", prompt: "Your name", text: $nameDraft) {
                    Task {
                        if let problem = await social.setDisplayName(nameDraft) {
                            Toaster.shared.show("Name not saved", detail: problem, icon: "exclamationmark.triangle.fill")
                        } else {
                            Toaster.shared.show("Name saved", icon: "checkmark.circle.fill")
                        }
                    }
                }
            }
            SettingsGroupCard(label: "Your card") {
                // a sheet like in Friends: as a page, its Done button sat under the tab bar
                SettingsButtonRow(icon: "wand.and.stars", title: "Edit profile", detail: "Picture, banner, card and name in one place",
                                  action: { showStudio = true }) {
                    SettingsChevron()
                }
                SettingsLinkRow(icon: "creditcard", title: "Card finish",
                                detail: (CardFinish(rawValue: cardFinish) ?? .graphite).label) { CardFinishPage() }
                SettingsLinkRow(icon: "photo.artframe", title: "Banner", detail: "A picture or GIF behind your card") { BannerPage() }
            }
            .sheet(isPresented: $showStudio) { ProfileStudio().darkSheet() }
            SettingsGroupCard(label: "Friends") {
                SettingsMenuRow(icon: "face.smiling", title: "Status",
                                selection: Binding(get: { social.status }, set: { social.setStatus($0) }),
                                options: Social.statuses.map { SettingsOption(label: $0.label, value: $0.wire) })
                SettingsToggleRow(icon: "person.2", title: "Show friends what I'm playing",
                                  isOn: Binding(get: { social.shareListening }, set: { social.setShareListening($0) }))
            }
        } else {
            SettingsGroupCard(label: "Friends") {
                SettingsSearchable(words: [friendsLine, "Friends"]) {
                    SettingsRowLayout(icon: "person.2", title: friendsLine) { EmptyView() }
                }
            }
        }
    }

    /// like Android's Customisation page
    @ViewBuilder private var customisationSection: some View {
        SettingsGroupCard(label: "App style", note: "Re:Play is big cards and moving colours, Simple is plain and flat. Take one whole, or pick for each part.") {
            SettingsLinkRow(icon: "iphone", title: "App style", detail: AppStylePage.summary) { AppStylePage() }
        }
        SettingsGroupCard(label: "Player", note: "You can also hold the cover in the player to switch.") {
            SettingsSearchable(words: ["Player", "Switch player", "Melt", "Simple"]) {
                PlayerLookChooser().padding(.horizontal, 14).padding(.vertical, 16).frame(maxWidth: .infinity)
            }
        }
        if ChristmasDrop.live {
            SettingsGroupCard(label: "Christmas", note: ChristmasDrop.note) {
                SettingsLinkRow(icon: "snowflake", title: "Christmas icons", detail: "Five for your Home Screen") { AppIconPicker() }
                SettingsLinkRow(icon: "gift", title: "Christmas banners", detail: "Four that move, behind your card") { BannerPage() }
            }
        }
        LookCard()
        ThemePickerCard()
        SettingsGroupCard(label: "Look", note: "Smooth mode keeps the live card finishes and moving banners still, for a smoother, cooler phone.") {
            SettingsToggleRow(icon: "light.max", title: "Ambient light", detail: "The song's colour glows behind every page", isOn: $ambientLight)
            if ambientLight {
                SettingsToggleRow(icon: "wind", title: "Breathe with the music", detail: "The light rises and falls slowly while a song plays", isOn: $ambientBreathe)
                SettingsToggleRow(icon: "pause.circle", title: "Dim when paused", detail: nil, isOn: $ambientDimPaused)
                AmbientBrightnessRow(value: $ambientStrength)
            }
            SettingsToggleRow(icon: "rectangle.compress.vertical", title: "Shrink the bar", detail: "It folds away while you scroll with music on", isOn: $shrinkBar)
            SettingsToggleRow(icon: "tortoise", title: "Smooth mode", detail: "Fewer moving effects", isOn: $smoothMode)
        }
        SettingsGroupCard(label: "Your card") {
            SettingsLinkRow(icon: "creditcard", title: "Card finish",
                            detail: (CardFinish(rawValue: cardFinish) ?? .graphite).label) { CardFinishPage() }
            SettingsLinkRow(icon: "photo.artframe", title: "Banner", detail: "A picture or GIF behind your card") { BannerPage() }
        }
        SettingsGroupCard(label: "Home Screen") {
            SettingsLinkRow(icon: "app.badge", title: "App icon", detail: "Re:Play, Outline or Anime, on any colour") { AppIconPicker() }
        }
    }

    /// like Android's Playback and Gesture pages
    @ViewBuilder private var playbackSection: some View {
        SettingsGroupCard(label: "Playing", note: playingNote) {
            SettingsToggleRow(icon: "speaker.wave.2", title: "Play alongside other apps", isOn: $playAlongside)
            SettingsToggleRow(icon: "headphones", title: "Resume on Bluetooth", detail: "Earbuds or the car connect, music plays", isOn: $resumeOnBluetooth)
            SettingsToggleRow(icon: "speaker.slash", title: "Pause when muted", detail: "Volume to zero pauses, turn it up to play", isOn: $pauseWhenMuted)
        }
        SettingsGroupCard(label: "Where you listen", note: "Music region picks the country YouTube shows songs, charts and Home for. A song blocked where you live plays from another upload when there is one, or through your proxy if you set one up for blocked songs.") {
            SettingsLinkRow(icon: "globe", title: "Music region", detail: MusicRegion.label(musicRegion)) { MusicRegionPage() }
            SettingsMenuRow(icon: "character.bubble", title: "Results language", selection: $musicLanguage,
                            options: [SettingsOption(label: "English", value: ""), SettingsOption(label: "My phone's", value: "phone")])
            SettingsLinkRow(icon: "network", title: "Proxy",
                            detail: ProxyHub.shared.summary) { ProxySettingsView() }
        }
        SettingsGroupCard(label: "Sound", note: "Best quality picks the highest bitrate YouTube has. Signed in to YouTube Music with Premium, that's 256k instead of 128k. The badge next to the song's name shows what you really get. 8D audio takes the song slowly round your head. Best on headphones.") {
            SettingsToggleRow(icon: "waveform", title: "Best quality", detail: "Highest bitrate YouTube offers", isOn: $bestQuality)
            SettingsMenuRow(icon: "antenna.radiowaves.left.and.right", title: "On mobile data", selection: $mobileQuality,
                            options: [SettingsOption(label: "Same", value: ""), SettingsOption(label: "Standard, 128k", value: "usual"),
                                      SettingsOption(label: "Light, 48k", value: "light")])
            SettingsLinkRow(icon: "wave.3.right", title: "Crossfade",
                            detail: crossfadeSeconds == 0 ? "Off" : "\(Int(crossfadeSeconds)) sec · \(Crossfade.style.label)") { CrossfadeSettingsView() }
            SettingsToggleRow(icon: "arrow.triangle.2.circlepath", title: "8D audio", isOn: Binding(
                get: { EightD.shared.isOn },
                set: { EightD.shared.setOn($0) }
            ))
            SettingsLinkRow(icon: "slider.horizontal.3", title: "8D settings", detail: "Speed, depth and room") { EightDSettingsView() }
        }
        SettingsGroupCard(label: "Lyrics") {
            SettingsLinkRow(icon: "textformat", title: "Lyrics font", detail: ReFonts.shared.label(lyricsFont)) { LyricsFontPage() }
        }
        SettingsGroupCard(label: "Queue") {
            SettingsToggleRow(icon: "clock.arrow.circlepath", title: "Remember what was playing", detail: "Picks up your queue after a restart", isOn: $rememberQueue)
            SettingsToggleRow(icon: "sparkles", title: "Smart shuffle", detail: "Picks songs that go with what's playing, and keeps going when the list ends", isOn: $smartShuffle)
            SettingsToggleRow(icon: "infinity", title: "Keep playing", detail: "Similar songs carry on when a playlist or album ends", isOn: $keepPlaying)
            SettingsToggleRow(icon: "shuffle", title: "Keep shuffle on", detail: "Tapping a song doesn't turn shuffle off", isOn: $keepShuffle)
        }
        SettingsGroupCard(label: "Gestures & covers") {
            SettingsLinkRow(icon: "hand.draw", title: "Gesture", detail: "Swipe a song left or right") { GestureSettingsView() }
            SettingsLinkRow(icon: "square.stack.3d.up", title: "Canvas", detail: "Where moving covers come from") { CanvasOrderView() }
        }
    }

    private var playingNote: String {
        playAlongside
            ? "Other apps' sound keeps going under Re:Play. While this is on, iOS doesn't show Re:Play's controls on the Lock Screen."
            : "Re:Play pauses other apps when it starts, like Apple Music does."
    }

    @ViewBuilder private var lockScreenSection: some View {
        SettingsGroupCard(label: "Lock Screen",
                          note: "Adds a second card under the iPhone's own music player, with the line being sung, on your Lock Screen and in the Dynamic Island. The cover fills the Lock Screen either way.") {
            SettingsToggleRow(icon: "music.note.list", title: "Live lyrics on the Lock Screen", isOn: $liveLyrics)
        }
        if #available(iOS 26.0, *) {
            SettingsGroupCard(label: "Moving wallpaper",
                              note: "While a song plays, your Lock Screen moves with the song's real canvas: the album's moving cover, or its Spotify or Tidal canvas. A song with none keeps its still cover. The next songs get ready ahead of time. Works the same with the Re:Play look and Simple mode. On iOS 27 there's a star next to the player's buttons that likes the song; off in Low Power Mode and Low Data Mode.") {
                SettingsToggleRow(icon: "sparkles", title: "Moving Lock Screen", isOn: $lockLoops)
                SettingsToggleRow(icon: "antenna.radiowaves.left.and.right", title: "Full quality on mobile data", detail: "10-30 MB a song. Off uses a smaller video", isOn: $lockCellular)
                SettingsLinkRow(icon: "stethoscope", title: "Canvas check", detail: "Why it's moving or not") { LockCanvasCheckView() }
            }
        }
        SettingsGroupCard(label: "Player", note: movingCoversNote) {
            SettingsToggleRow(icon: "hand.raised", title: "One-hand mode", isOn: $oneHandPlayer)
            SettingsToggleRow(icon: "play.rectangle", title: "Moving covers", isOn: $movingCovers)
            SettingsLinkRow(icon: "square.stack.3d.up", title: "Canvas", detail: "Where moving covers come from") { CanvasOrderView() }
            SettingsToggleRow(icon: "film", title: "Music videos in the player", isOn: Binding(
                get: { VideoMode.shared.isOn },
                set: { VideoMode.shared.setOn($0) }
            ))
        }
    }

    private var movingCoversNote: String {
        let base = "One-hand mode keeps every player button in thumb reach. A song's music video plays in the full screen player in step with the song, lighter on mobile data; without one, the song's canvas plays when there is one. In the Simple look a tall canvas fills the whole player"
        if #available(iOS 26.0, *) {
            return base + ". Apple's moving covers are saved for your Lock Screen on Wi-Fi only, about 10-30 MB a song, and old ones get cleared out. Off in Low Power Mode."
        }
        return base + ". Skipped in Low Power Mode. On iOS 26 it plays on the Lock Screen too."
    }

    private var downloadsSection: some View {
        SettingsGroupCard(label: "Offline", note: "Every song you ♡ gets saved to this iPhone, so it plays without internet.") {
            SettingsToggleRow(icon: "heart", title: "Download songs I like", isOn: $downloadLikes)
            SettingsLinkRow(icon: "arrow.down.circle", title: "Downloaded songs") { DownloadsView() }
        }
    }

    private var helpSection: some View {
        SettingsGroupCard(label: "Feedback", note: "Shake your iPhone anywhere in the app to send the dev a quick note.") {
            SettingsToggleRow(icon: "iphone.radiowaves.left.and.right", title: "Shake to report a bug", isOn: $shakeToReport)
            SettingsButtonRow(icon: "ladybug", title: "Report a bug", action: { showReport = true }) {
                SettingsChevron()
            }
        }
    }

    @ViewBuilder private var aboutSection: some View {
        SettingsGroupCard(label: "This app") {
            SettingsValueRow(icon: "info.circle", title: "Version", value: Bundle.main.versionText)
        }
        SettingsGroupCard(label: "Credits") {
            SettingsSearchable(words: ["Credits", "Mochy Music", "Re:Play"]) {
                ReplayCredits()
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var friendsLine: String {
        switch social.state {
        case .off: return "Friends are off in this build."
        case .connecting: return "Connecting…"
        case .needsProfile: return "Pick a username in the Friends tab."
        case .failed(let why): return why
        case .ready: return ""
        }
    }

    private func upload(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
        // a GIF keeps moving on this phone (your card, your profile); friends get its first frame, like before
        ProfileMedia.shared.setLoop(ProfileMedia.moves(data) ? data : nil)
        guard let jpeg = image.squareThumbnail(256).jpegData(compressionQuality: 0.82) else { return }
        if let problem = await Social.shared.uploadAvatar(jpeg) {
            Toaster.shared.show("Picture not changed", detail: problem, icon: "photo")
        } else {
            Toaster.shared.show("Profile picture updated", icon: "checkmark.circle.fill")
        }
    }
}

/// Where Re:Play comes from. Keep this credit: Re:Play is a fork of Mochy Music.
struct ReplayCredits: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Re:Play for iPhone is built on top of Mochy Music, the open source Android player by realidkroo.")
            Link("github.com/realidkroo/mochy-music", destination: URL(string: "https://github.com/realidkroo/mochy-music")!)
                .foregroundStyle(Theme.accent)
            Text("Mochy itself grew out of ViviMusic and Metrolist. Music comes from YouTube Music, lyrics from LRCLIB.")
                .foregroundStyle(Theme.muted)
            Text("Free forever: no ads, no paywalls, no tracking.")
                .foregroundStyle(Theme.muted)
            // the font's license asks for this; its full text ships in the app as Inter-OFL.txt
            Text("Type set in Inter by Rasmus Andersson and the Inter Project Authors, under the SIL Open Font License 1.1.")
                .foregroundStyle(Theme.muted)
        }
        .font(.inter(.subheadline))
    }
}

/// Opens when you shake the phone (or from Settings): a note straight to the dev.
struct ReportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("rp.shakeToReport") private var shakeToReport = true
    @State private var text = ""
    @State private var includeInfo = true
    @State private var sending = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What went wrong?", text: $text, axis: .vertical)
                        .lineLimit(4...10)
                } footer: {
                    Text("Goes straight to the Re:Play dev.")
                }
                Section {
                    Toggle("Include app info", isOn: $includeInfo)
                } footer: {
                    Text("Your iPhone model, iOS version, app version and the last few things the app noted. Nothing else.")
                }
                if let problem {
                    Text(problem).foregroundStyle(.red)
                }
                Section {
                    Toggle("Shake to report", isOn: $shakeToReport)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Report a bug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if sending {
                        ProgressView()
                    } else {
                        Button("Send") { Task { await send() } }
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func send() async {
        sending = true
        problem = nil
        let device = includeInfo ? Device.summary : nil
        let version = includeInfo ? "Re:Play iOS \(Bundle.main.versionText)" : nil
        if let why = await Social.shared.sendBugReport(text, device: device, version: version) {
            problem = why
            sending = false
        } else {
            sending = false
            Haptics.success()
            Toaster.shared.show("Report sent, thank you 🙏", icon: "paperplane.fill")
            dismiss()
        }
    }
}

/// Ambient light's brightness, soft to bright, with a little tick every 10%
struct AmbientBrightnessRow: View {
    @Binding var value: Double
    @State private var lastTick = -1

    var body: some View {
        SettingsSearchable(words: ["Ambient brightness", "Brightness"]) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Brightness")
                        .font(.inter(16, .semibold))
                        .tracking(-0.3)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text("\(Int((value * 100).rounded()))%")
                        .font(.inter(14, .medium))
                        .foregroundStyle(SettingsKit.detail)
                        .monospacedDigit()
                }
                Slider(value: $value, in: 0.4...1.8) {
                    Text("Brightness")
                } minimumValueLabel: {
                    Text("Soft").font(.inter(12, .medium)).foregroundStyle(SettingsKit.detail)
                } maximumValueLabel: {
                    Text("Bright").font(.inter(12, .medium)).foregroundStyle(SettingsKit.detail)
                }
                .tint(Theme.ink)
                .onChange(of: value) { _, next in
                    let tick = Int((next * 10).rounded())
                    if tick != lastTick {
                        lastTick = tick
                        Haptics.tap()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
    }
}
