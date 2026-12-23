import SwiftUI

/// Settings → Sound → Crossfade: how long the songs overlap, how they swap over, and the beat matching
struct CrossfadeSettingsView: View {
    @AppStorage(Crossfade.secondsKey) private var seconds = 0.0
    @AppStorage(Crossfade.styleKey) private var styleName = FadeStyle.smooth.rawValue
    @AppStorage(Crossfade.beatMatchKey) private var beatMatch = false
    @AppStorage(Crossfade.beatPickKey) private var beatPick = false

    private var style: FadeStyle { FadeStyle(rawValue: styleName) ?? .smooth }

    private var beatNote: String {
        SongBeatFinder.works
            ? "Downloaded songs: your iPhone listens to the song itself, so the fade starts right on a bar or a new part. Other songs get their tempo from Deezer, and the few without one fade normally. "
            : "Tempos come from Deezer, so a few songs won't have one; those fade normally. "
    }

    var body: some View {
        SettingsPage(title: "Crossfade", searchable: false) {
            CrossfadeHero(style: style, seconds: seconds, beatMatch: beatMatch)
                .padding(.bottom, 6)
            SettingsGroupCard(label: "Length", note: "How long the end of one song plays over the start of the next. Off plays songs one after the other.") {
                SettingsSearchable(words: ["Length", "Crossfade"]) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Overlap").font(.inter(15, .semibold)).foregroundStyle(Theme.ink)
                            Spacer()
                            Text(seconds == 0 ? "Off" : "\(Int(seconds)) sec")
                                .font(.inter(15, .bold))
                                .foregroundStyle(Theme.gradient)
                                .contentTransition(.numericText())
                        }
                        Slider(value: $seconds, in: 0...12, step: 1) { Text("Overlap") }
                            .tint(Theme.accent)
                            .onChange(of: seconds) { _, _ in Haptics.tick() }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            SettingsGroupCard(label: "Style") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(FadeStyle.allCases) { option in
                        styleCard(option)
                    }
                }
                .padding(12)
            }
            .opacity(seconds == 0 ? 0.5 : 1)
            SettingsGroupCard(label: "Beat", note: beatNote + "Match the beat bends the ending song's speed by up to 8% toward the next one's tempo while they overlap, keeping it in key. It lines up the tempo, not every single beat. Same-beat picks only move songs around on shuffle or radio, so albums and playlists keep their order.") {
                SettingsToggleRow(icon: "metronome.fill", title: "Match the beat", detail: "Eases into the next song's tempo", isOn: $beatMatch)
                SettingsToggleRow(icon: "waveform.path.ecg", title: "Pick songs with the same beat", detail: "Moves the closest tempo out of the next 5 up", isOn: $beatPick)
            }
            .opacity(seconds == 0 ? 0.5 : 1)
        }
    }

    private func styleCard(_ option: FadeStyle) -> some View {
        let on = option == style
        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { styleName = option.rawValue }
            Haptics.tick()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: option.icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(on ? AnyShapeStyle(Color.white) : AnyShapeStyle(Theme.ink))
                        .frame(width: 32, height: 32)
                        .background {
                            if on { Circle().fill(Theme.gradient) } else { Circle().fill(Theme.ink.opacity(0.08)) }
                        }
                    Spacer()
                    FadeCurve(style: option, progress: nil)
                        .frame(width: 44, height: 22)
                }
                Text(option.label).font(.inter(15, .bold)).foregroundStyle(Theme.ink)
                Text(option.blurb)
                    .font(.inter(12, .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.ink.opacity(on ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.gradient, lineWidth: 1.5)
                    .opacity(on ? 1 : 0)
            }
        }
        .buttonStyle(Pressable(scale: 0.96))
    }
}

/// the big card up top: both songs' volumes drawn as two waves, a playhead sweeping through the fade
private struct CrossfadeHero: View {
    let style: FadeStyle
    let seconds: Double
    let beatMatch: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(seconds == 0 ? "Off" : "\(Int(seconds))s")
                    .font(.inter(40, .bold))
                    .tracking(-1.5)
                    .foregroundStyle(Theme.gradient)
                    .contentTransition(.numericText())
                Text(seconds == 0 ? "songs play back to back" : style.label)
                    .font(.inter(16, .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                if beatMatch && seconds > 0 {
                    Label("Beat", systemImage: "metronome.fill")
                        .font(.inter(12, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Theme.gradient, in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: seconds == 0)) { context in
                let cycle = max(seconds, 3) + 1.5
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle) / max(seconds, 3)
                FadeCurve(style: style, progress: seconds == 0 ? nil : min(t, 1))
            }
            .frame(height: 110)
            .opacity(seconds == 0 ? 0.35 : 1)
            HStack {
                Label("Ending song", systemImage: "circle.fill").foregroundStyle(Theme.muted)
                Spacer()
                Label("Next song", systemImage: "circle.fill").foregroundStyle(Theme.accent)
            }
            .font(.inter(12, .semibold))
            .labelStyle(DotLabel())
        }
        .padding(18)
        .background(Theme.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.ink.opacity(0.08)))
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: style)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: beatMatch)
        .padding(.horizontal, 20)
    }
}

private struct DotLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 7))
            configuration.title
        }
    }
}

/// both volume curves of a style; with a progress, a playhead and two dots ride along them
struct FadeCurve: View {
    let style: FadeStyle
    let progress: Double?

    var body: some View {
        Canvas { context, size in
            func line(_ f: (Double) -> Double) -> Path {
                var path = Path()
                for step in 0...60 {
                    let t = Double(step) / 60
                    let point = CGPoint(x: size.width * t, y: size.height * (1 - f(t)))
                    if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                return path
            }
            let width = max(size.height / 30, 1.5)
            context.stroke(line(style.out), with: .color(Theme.muted), style: StrokeStyle(lineWidth: width, lineCap: .round))
            context.stroke(line(style.into), with: .linearGradient(Gradient(colors: [Theme.accent.opacity(0.6), Theme.accent]),
                                                                      startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)),
                           style: StrokeStyle(lineWidth: width, lineCap: .round))
            guard let progress else { return }
            let x = size.width * progress
            context.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) },
                           with: .color(Theme.ink.opacity(0.2)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            for (value, color) in [(style.out(progress), Theme.muted), (style.into(progress), Theme.accent)] {
                let center = CGPoint(x: x, y: size.height * (1 - value))
                context.fill(Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)), with: .color(color))
            }
        }
    }
}
