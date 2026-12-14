import SwiftUI
import UIKit

/// The pieces every settings page is built from, matching Mochy's Android settings pages: a round back button, a big
/// title that shrinks into the top bar once you scroll, a search pill that slides up into a round button beside it,
/// and rows grouped in rounded cards with a light icon circle on the left and Mochy's own switch on the right.
enum SettingsKit {
    /// the card behind a group of rows, #141416 (white on the light, like Android's)
    static let card = Color.look(UIColor(red: 0x14 / 255, green: 0x14 / 255, blue: 0x16 / 255, alpha: 1), .white)
    /// the search pill, #1C1C1E
    static let field = Color.look(UIColor(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255, alpha: 1), .white)
    /// the round buttons in the top bar, #2C2C2E
    static let button = Color.look(UIColor(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2E / 255, alpha: 1), .white)
    /// the circle behind a row's icon, #E5E5EA, with the icon drawn in #1C1C1E (#EDEDF1 and near-black on the light)
    static let iconCircle = Color.look(UIColor(red: 0xE5 / 255, green: 0xE5 / 255, blue: 0xEA / 255, alpha: 1),
                                       UIColor(red: 0xED / 255, green: 0xED / 255, blue: 0xF1 / 255, alpha: 1))
    static let iconInk = Color.look(UIColor(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255, alpha: 1), LightUi.ink)
    /// the switch's grey, #8E8E93
    static let grey = Color(red: 0x8E / 255, green: 0x8E / 255, blue: 0x93 / 255)
    /// the switch's track while it's on: the grey on the dark, near-black on the light (Android's switch)
    static let switchOn = Color.look(UIColor(red: 0x8E / 255, green: 0x8E / 255, blue: 0x93 / 255, alpha: 1), LightUi.ink)
    static let detail = Color.look(UIColor(white: 1, alpha: 0.7), LightUi.muted)
}

// MARK: - what the page's search pill holds, handed down to every row

private struct SettingsQueryKey: EnvironmentKey {
    static let defaultValue = ""
}

private struct SettingsHighlightKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// what's typed in the page's search pill; rows that don't match it step aside
    var settingsQuery: String {
        get { self[SettingsQueryKey.self] }
        set { self[SettingsQueryKey.self] = newValue }
    }

    /// the row a search on the main Settings page pointed at, so it lights up when its page opens
    var settingsHighlight: String? {
        get { self[SettingsHighlightKey.self] }
        set { self[SettingsHighlightKey.self] = newValue }
    }
}

/// how many rows are showing, added up from every row, so a card with none left hides itself
struct SettingsRowCount: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

/// whether any of the words match what's typed (everything matches an empty search)
func settingsMatch(_ query: String, _ words: [String]) -> Bool {
    let typed = query.trimmingCharacters(in: .whitespaces)
    guard !typed.isEmpty else { return true }
    return words.contains { $0.localizedCaseInsensitiveContains(typed) }
}

// MARK: - the page

/// A settings page: back button, big title, search pill, then its cards. Once you scroll, the title shrinks into the
/// bar beside the back button and the pill slides up into a round search button at the top right; tap that for the
/// search field again.
struct SettingsPage<Content: View>: View {
    let title: String
    var searchable = true
    /// a row to scroll to and light up when the page opens
    var highlight: String? = nil
    @ViewBuilder var content: Content

    private enum Field { case pill, bar }

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var collapsed = false
    /// the search field under the bar, after the pill has turned into a button
    @State private var searchOpen = false
    @State private var shownRows = 1
    @State private var width: CGFloat = 0
    @State private var restY: CGFloat?
    @FocusState private var focus: Field?

    private let pad: CGFloat = 20
    private let button: CGFloat = 40
    private let top: CGFloat = 16
    private let pillHeight: CGFloat = 52
    /// back button, a gap, then the big title
    private let headerHeight: CGFloat = 118
    private let titleHeight: CGFloat = 41
    private let shrink: CGFloat = 0.62

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // tells the page how far it's scrolled, so the header knows when to fold into the bar
                    Color.clear
                        .frame(height: 0)
                        .onGeometryChange(for: CGFloat.self) { geo in
                            geo.frame(in: .named("settingsSubpage")).minY
                        } action: { y in
                            // measured from where the page first sat, so it doesn't matter where iOS starts counting
                            let rest = restY ?? y
                            if restY == nil { restY = y }
                            let folded = y < rest - 14
                            guard folded != collapsed else { return }
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) {
                                collapsed = folded
                                if !folded { searchOpen = false }
                            }
                        }
                    Color.clear
                        .frame(height: headerHeight + (searchable ? pillHeight + 16 : 0))
                    content
                    if shownRows == 0, !query.isEmpty {
                        Text("Nothing on this page matches \"\(query)\"")
                            .font(.inter(15, .medium))
                            .foregroundStyle(Theme.ink.opacity(0.6))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 16)
                    }
                }
                .padding(.horizontal, pad)
                .onPreferenceChange(SettingsRowCount.self) { shownRows = $0 }
                .environment(\.settingsQuery, query)
                .environment(\.settingsHighlight, highlight)
            }
            .coordinateSpace(name: "settingsSubpage")
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .barRoom(16)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // waits for the page's width so the pill doesn't flash in at the wrong size
            .overlay(alignment: .top) { header.opacity(width > 0 ? 1 : 0) }
            .task {
                guard let highlight else { return }
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) {
                    proxy.scrollTo(highlight, anchor: .center)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .background(SwipeBackEnabler())
        .lightPage()
    }

    // MARK: the header

    private var header: some View {
        let full = max(width - pad * 2, button)
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(height: 0)
            backButton
                .offset(y: top)
            titleView(full: full)
            if searchable {
                pill(full: full)
                if searchOpen {
                    searchField(.bar)
                        .frame(height: pillHeight)
                        .background(Capsule().fill(SettingsKit.field))
                        .offset(y: top + button + 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .padding(.horizontal, pad)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(alignment: .top) { fade }
    }

    /// the page goes soft and dark (or silver, on the light) under the bar once it's folded, instead of cutting off hard
    private var fade: some View {
        let height = top + button + (searchOpen ? pillHeight + 34 : 30)
        let shade = Color.look(.black, LightUi.paper)
        return ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0),
                                             .init(color: .black, location: 0.5),
                                             .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            LinearGradient(stops: [.init(color: shade.opacity(0.9), location: 0),
                                   .init(color: shade.opacity(0.5), location: 0.3),
                                   .init(color: shade.opacity(0.18), location: 0.6),
                                   .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .frame(height: height)
        .ignoresSafeArea(edges: .top)
        .opacity(collapsed ? 1 : 0)
        .allowsHitTesting(false)
    }

    private var backButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: button, height: button)
                .glassBubble(Circle(), fallback: SettingsKit.button)
                .contentShape(Circle())
        }
        .buttonStyle(Pressable(scale: 0.9))
        .accessibilityLabel("Back")
    }

    /// the big title, which shrinks and slides in beside the back button when the page folds
    private func titleView(full: CGFloat) -> some View {
        // room left between the back button and the search button, measured before the shrink
        let foldedRoom = max(full - button * 2 - 14 - 10, 40) / shrink
        return Text(title)
            .font(.inter(34, .bold))
            .tracking(-1.7)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .frame(width: collapsed ? foldedRoom : full, height: titleHeight, alignment: .leading)
            .scaleEffect(collapsed ? shrink : 1, anchor: .topLeading)
            .offset(x: collapsed ? button + 14 : 0,
                    y: collapsed ? top + (button - titleHeight * shrink) / 2 : top + button + 12)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
    }

    /// the search pill, which turns into a round button at the top right once the page folds
    private func pill(full: CGFloat) -> some View {
        ZStack {
            Capsule().fill(collapsed ? SettingsKit.button : SettingsKit.field)
            searchField(.pill)
                .opacity(collapsed ? 0 : 1)
                .allowsHitTesting(!collapsed)
            Image(systemName: searchOpen ? "xmark" : "magnifyingglass")
                .font(.system(size: searchOpen ? 15 : 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .opacity(collapsed ? 1 : 0)
                .accessibilityLabel(searchOpen ? "Hide search" : "Search settings")
                .accessibilityAddTraits(.isButton)
                .accessibilityHidden(!collapsed)
        }
        .frame(width: collapsed ? button : full, height: collapsed ? button : pillHeight)
        .clipShape(Capsule())
        .contentShape(Capsule())
        .onTapGesture {
            if collapsed {
                Haptics.tap()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { searchOpen.toggle() }
                focus = searchOpen ? .bar : nil
            } else {
                focus = .pill
            }
        }
        .offset(x: collapsed ? full - button : 0, y: collapsed ? top : headerHeight)
    }

    private func searchField(_ which: Field) -> some View {
        HStack(spacing: 10) {
            TextField("", text: $query, prompt: Text("Search settings").foregroundStyle(SettingsLook.placeholder))
                .font(.inter(16, .regular))
                .foregroundStyle(Theme.ink)
                .tint(Theme.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($focus, equals: which)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.ink.opacity(0.7))
                        .frame(width: 36, height: 36)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
    }
}

// MARK: - cards

/// A group of rows in one rounded card, with an optional label over it and a note under it. It hides itself when a
/// search leaves none of its rows.
struct SettingsGroupCard<Content: View>: View {
    var label: String? = nil
    var note: String? = nil
    @ViewBuilder var content: Content

    @Environment(\.settingsQuery) private var query
    @State private var rows = 1

    var body: some View {
        let shown = rows > 0
        VStack(alignment: .leading, spacing: 0) {
            if shown, let label {
                Text(label)
                    .font(.inter(15, .bold))
                    .tracking(-0.3)
                    .foregroundStyle(Theme.ink)
                    .padding(.leading, 4)
                    .padding(.bottom, 10)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) { content }
                .padding(.vertical, shown ? 6 : 0)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(SettingsKit.card).opacity(shown ? 1 : 0))
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .onPreferenceChange(SettingsRowCount.self) { rows = $0 }
            if shown, query.isEmpty, let note {
                Text(note)
                    .font(.inter(13, .medium))
                    .foregroundStyle(SettingsLook.path)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                    .padding(.top, 8)
            }
        }
        .padding(.bottom, shown ? 18 : 0)
    }
}

/// Shows what it wraps only while it matches the page's search, counts it so its card knows it's not empty, and
/// lights it up for a moment when a search on the main Settings page brought you here for it.
struct SettingsSearchable<Content: View>: View {
    let words: [String]
    @ViewBuilder var content: Content

    @Environment(\.settingsQuery) private var query
    @Environment(\.settingsHighlight) private var highlight
    @State private var lit = false

    var body: some View {
        if settingsMatch(query, words) {
            content
                .overlay {
                    Theme.ink
                        .opacity(lit ? 0.14 : 0)
                        .allowsHitTesting(false)
                }
                .id(words.first ?? "")
                .preference(key: SettingsRowCount.self, value: 1)
                .task {
                    guard let highlight, words.first == highlight else { return }
                    try? await Task.sleep(for: .milliseconds(650))
                    withAnimation(.easeOut(duration: 0.25)) { lit = true }
                    try? await Task.sleep(for: .milliseconds(1200))
                    withAnimation(.easeOut(duration: 0.7)) { lit = false }
                }
        }
    }
}

// MARK: - rows

/// one row's layout: the icon in its light circle, the title with a line under it, and whatever goes on the right
struct SettingsRowLayout<Trailing: View>: View {
    let icon: String?
    let title: String
    var detail: String? = nil
    var tint: Color = Theme.ink
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 0) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SettingsKit.iconInk)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(SettingsKit.iconCircle))
                    .padding(.trailing, 16)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.inter(16, .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(tint)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.inter(13, .medium))
                        .foregroundStyle(SettingsKit.detail)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
                .padding(.leading, 8)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }
}

/// a soft grey wash while a row is held down
struct SettingsRowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Theme.ink.opacity(configuration.isPressed ? 0.07 : 0))
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Mochy's switch: an empty outlined track with a grey knob when off, a grey track with a white knob when on
struct SettingsSwitch: View {
    let isOn: Bool
    var enabled = true

    var body: some View {
        ZStack {
            Capsule().fill(SettingsKit.switchOn.opacity(isOn ? 1 : 0))
            Capsule().strokeBorder(SettingsKit.grey.opacity(isOn ? 0 : 0.45), lineWidth: 1)
            Circle()
                .fill(isOn ? Color.white : SettingsKit.grey)
                .frame(width: 24, height: 24)
                .padding(4)
                .frame(maxWidth: .infinity, alignment: isOn ? .trailing : .leading)
        }
        .frame(width: 52, height: 32)
        .opacity(enabled ? 1 : 0.38)
        .animation(.easeOut(duration: 0.15), value: isOn)
        .accessibilityHidden(true)
    }
}

/// a row with a switch; tapping anywhere on it flips the switch
struct SettingsToggleRow: View {
    let icon: String?
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingsSearchable(words: [title, detail ?? ""]) {
            Button {
                Haptics.tap()
                isOn.toggle()
            } label: {
                SettingsRowLayout(icon: icon, title: title, detail: detail) {
                    SettingsSwitch(isOn: isOn)
                }
            }
            .buttonStyle(SettingsRowPress())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(isOn ? "On" : "Off")
            .accessibilityAddTraits(.isToggle)
        }
    }
}

/// a row that opens another page, with the little arrow on the right
struct SettingsLinkRow<Destination: View>: View {
    let icon: String?
    let title: String
    var detail: String? = nil
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        SettingsSearchable(words: [title, detail ?? ""]) {
            // a link that carries its own page: value links pushed Settings again instead of the page (see SettingsView).
            // The page stays dark unless it's drawn for both (a settings page turns itself light again)
            NavigationLink {
                destination().darkPage()
            } label: {
                SettingsRowLayout(icon: icon, title: title, detail: detail) {
                    SettingsChevron()
                }
            }
            .buttonStyle(SettingsRowPress())
        }
    }
}

/// a row you tap to do something, with an optional mark on the right
struct SettingsButtonRow<Trailing: View>: View {
    let icon: String?
    let title: String
    var detail: String? = nil
    var tint: Color = Theme.ink
    let action: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        SettingsSearchable(words: [title, detail ?? ""]) {
            Button {
                Haptics.tap()
                action()
            } label: {
                SettingsRowLayout(icon: icon, title: title, detail: detail, tint: tint) { trailing }
            }
            .buttonStyle(SettingsRowPress())
        }
    }
}

extension SettingsButtonRow where Trailing == EmptyView {
    init(icon: String?, title: String, detail: String? = nil, tint: Color = Theme.ink, action: @escaping () -> Void) {
        self.init(icon: icon, title: title, detail: detail, tint: tint, action: action) { EmptyView() }
    }
}

/// a row that only shows a value on the right
struct SettingsValueRow: View {
    let icon: String?
    let title: String
    let value: String

    var body: some View {
        SettingsSearchable(words: [title, value]) {
            SettingsRowLayout(icon: icon, title: title) {
                Text(value)
                    .font(.inter(14, .medium))
                    .foregroundStyle(SettingsKit.detail)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// one choice in a SettingsMenuRow
struct SettingsOption<Value: Hashable>: Hashable {
    let label: String
    let value: Value
}

/// a row that opens a small menu of choices, the picked one written on the right
struct SettingsMenuRow<Value: Hashable>: View {
    let icon: String?
    let title: String
    @Binding var selection: Value
    let options: [SettingsOption<Value>]

    private var picked: String { options.first { $0.value == selection }?.label ?? "" }

    var body: some View {
        SettingsSearchable(words: [title, picked]) {
            Menu {
                Picker(title, selection: $selection) {
                    ForEach(options, id: \.self) { option in
                        Text(option.label).tag(option.value)
                    }
                }
            } label: {
                SettingsRowLayout(icon: icon, title: title) {
                    HStack(spacing: 6) {
                        Text(picked)
                            .font(.inter(14, .medium))
                            .foregroundStyle(SettingsKit.detail)
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.ink.opacity(0.5))
                    }
                }
            }
            .buttonStyle(SettingsRowPress())
            .accessibilityLabel(title)
            .accessibilityValue(picked)
        }
    }
}

/// a row you type in, its title small over the field
struct SettingsFieldRow: View {
    let icon: String?
    let title: String
    let prompt: String
    @Binding var text: String
    var secure = false
    var onSubmit: () -> Void = {}

    var body: some View {
        SettingsSearchable(words: [title]) {
            HStack(spacing: 0) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(SettingsKit.iconInk)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(SettingsKit.iconCircle))
                        .padding(.trailing, 16)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.inter(13, .medium))
                        .foregroundStyle(SettingsKit.detail)
                    Group {
                        if secure {
                            SecureField("", text: $text, prompt: Text(prompt).foregroundStyle(SettingsLook.placeholder))
                        } else {
                            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(SettingsLook.placeholder))
                        }
                    }
                    .font(.inter(16, .semibold))
                    .foregroundStyle(Theme.ink)
                    .tint(Theme.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(onSubmit)
                    .accessibilityLabel(title)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}

/// the little arrow on a row that opens a page
struct SettingsChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.ink.opacity(0.5))
            .accessibilityHidden(true)
    }
}
