import SwiftUI

/// a source's logo, or a plain mark for the list that has none
struct CanvasSourceMark: View {
    let source: CanvasSource
    var size: CGFloat = 42

    var body: some View {
        Group {
            if let logo = source.logo {
                Image(logo).resizable().scaledToFill()
            } else {
                Image(systemName: "person.3.fill")
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(SettingsKit.iconInk)
                    .frame(width: size, height: size)
                    .background(SettingsKit.iconCircle)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

/// Settings → Canvas, like Android's Canvas providers sheet: where moving covers come from and in what order. Re:Play
/// asks them top to bottom and plays the first loop it finds. Drag a row by the lines on its right to move it.
struct CanvasOrderView: View {
    @AppStorage(Player.movingCoversKey) private var movingCovers = true
    @State private var order: [CanvasSource] = CanvasOrder.order
    @State private var off: Set<CanvasSource> = CanvasOrder.off
    /// the row being dragged, how far it's been pulled, and how much of that the swaps already used up
    @State private var dragging: CanvasSource?
    @State private var pull: CGFloat = 0
    @State private var used: CGFloat = 0

    private let rowHeight: CGFloat = 72

    var body: some View {
        SettingsPage(title: "Canvas", searchable: false) {
            SettingsGroupCard(note: "The album's moving cover, or the song's own loop, plays behind the full screen player.") {
                SettingsToggleRow(icon: "play.rectangle", title: "Moving covers", isOn: $movingCovers)
            }
            SettingsGroupCard {
                SettingsLinkRow(icon: "stethoscope", title: "Why isn't it moving?", detail: "Checks the song that's playing") { MovingCheckView() }
            }
            SettingsGroupCard(label: "Order", note: orderNote) {
                SettingsSearchable(words: ["Order", "Canvas"]) {
                    VStack(spacing: 0) {
                        ForEach(order) { source in
                            row(source)
                        }
                    }
                    .coordinateSpace(name: "canvasOrder")
                    .opacity(movingCovers ? 1 : 0.4)
                    .allowsHitTesting(movingCovers)
                }
            }
        }
        .onChange(of: movingCovers) { _, _ in
            Task { await CanvasSources.shared.forget() }
        }
    }

    private var orderNote: String {
        if off.count == CanvasSource.allCases.count {
            return "Everything's off, so songs keep their still cover."
        }
        var note = "Hold the lines on the right and drag to change the order."
        if !off.contains(.spotify) {
            note += " Spotify only answers once you've signed in to it in Integrations."
        }
        return note
    }

    /// its place among the ones that are on, 1 for the first one asked
    private func place(of source: CanvasSource) -> Int? {
        guard !off.contains(source) else { return nil }
        return order.filter { !off.contains($0) }.firstIndex(of: source).map { $0 + 1 }
    }

    private func row(_ source: CanvasSource) -> some View {
        let on = !off.contains(source)
        let lifted = dragging == source
        return HStack(spacing: 14) {
            CanvasSourceMark(source: source)
                .overlay(alignment: .topLeading) {
                    if let number = place(of: source) {
                        Text("\(number)")
                            .font(.inter(11, .bold))
                            .foregroundStyle(SettingsKit.iconInk)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(SettingsKit.iconCircle))
                            .offset(x: -6, y: -6)
                    }
                }
                .saturation(on ? 1 : 0)
                .opacity(on ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(source.title)
                    .font(.inter(16, .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(Theme.ink)
                Text(detail(source, on: on))
                    .font(.inter(13, .medium))
                    .foregroundStyle(SettingsKit.detail)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Haptics.tap()
                flip(source)
            } label: {
                SettingsSwitch(isOn: on)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(source.title)
            .accessibilityValue(on ? "On" : "Off")
            .accessibilityAddTraits(.isToggle)
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink.opacity(lifted ? 0.9 : 0.5))
                .frame(width: 40, height: rowHeight)
                .contentShape(Rectangle())
                .gesture(drag(source))
                .accessibilityLabel("Move \(source.title)")
                .accessibilityAction(named: "Move up") { step(source, by: -1) }
                .accessibilityAction(named: "Move down") { step(source, by: 1) }
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(height: rowHeight)
        .background(Theme.ink.opacity(lifted ? 0.08 : 0))
        .background(SettingsKit.card.opacity(lifted ? 1 : 0))
        .scaleEffect(lifted ? 1.02 : 1)
        .offset(y: lifted ? pull : 0)
        .zIndex(lifted ? 1 : 0)
        // the row in your finger skips the swap animation, so it stays right under it while the others slide past
        .transaction { if lifted { $0.animation = nil } }
    }

    private func detail(_ source: CanvasSource, on: Bool) -> String {
        guard on else { return "Off" }
        switch source {
        case .apple: return "Album moving covers"
        case .tidal: return "Video covers"
        case .spotify: return SpotifyLink.shared.signedIn ? "Song Canvas loops" : "Song Canvas loops, needs a sign-in"
        case .community: return "Loops people collected by hand"
        }
    }

    private func drag(_ source: CanvasSource) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("canvasOrder"))
            .onChanged { value in
                if dragging != source {
                    dragging = source
                    used = 0
                    Haptics.thud()
                }
                pull = value.translation.height - used
                guard let from = order.firstIndex(of: source) else { return }
                if pull > rowHeight / 2, from < order.count - 1 {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { order.swapAt(from, from + 1) }
                    used += rowHeight
                    pull -= rowHeight
                    Haptics.tap()
                } else if pull < -rowHeight / 2, from > 0 {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { order.swapAt(from, from - 1) }
                    used -= rowHeight
                    pull += rowHeight
                    Haptics.tap()
                }
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    dragging = nil
                    pull = 0
                }
                used = 0
                save()
            }
    }

    /// VoiceOver's move up / move down
    private func step(_ source: CanvasSource, by delta: Int) {
        guard let from = order.firstIndex(of: source) else { return }
        let to = from + delta
        guard order.indices.contains(to) else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { order.swapAt(from, to) }
        save()
    }

    private func flip(_ source: CanvasSource) {
        withAnimation(.easeOut(duration: 0.2)) {
            if off.contains(source) { off.remove(source) } else { off.insert(source) }
        }
        save()
    }

    private func save() {
        CanvasOrder.save(order: order, off: off)
        Task { await CanvasSources.shared.forget() }
    }
}
