import SwiftUI

/// Settings → Playback → 8D audio, like the 8D card in Android's Audio FX: on or off, how fast the song goes round,
/// how far, and how much room it's in.
struct EightDSettingsView: View {
    private var eightD: EightD { EightD.shared }

    var body: some View {
        SettingsPage(title: "8D audio", searchable: false) {
            SettingsGroupCard(note: "The song circles slowly around your head. Best on headphones. A few songs stream in a way iOS keeps closed; those play normally.") {
                SettingsToggleRow(icon: "arrow.triangle.2.circlepath", title: "8D audio", isOn: Binding(
                    get: { eightD.isOn },
                    set: { eightD.setOn($0) }
                ))
            }
            SettingsGroupCard(label: "Sound") {
                EightDSlider(title: "Rotation speed", shown: speedText, range: 0.05...0.5, value: Binding(
                    get: { eightD.speed },
                    set: { eightD.setSpeed($0) }
                ))
                EightDSlider(title: "Spatial depth", shown: "\(Int((eightD.depth * 100).rounded()))%", range: 0...1, value: Binding(
                    get: { eightD.depth },
                    set: { eightD.setDepth($0) }
                ))
                EightDSlider(title: "Room reverb", shown: roomText, range: 0...1, value: Binding(
                    get: { eightD.room },
                    set: { eightD.setRoom($0) }
                ))
            }
            .opacity(eightD.isOn ? 1 : 0.5)
            SettingsGroupCard {
                SettingsButtonRow(icon: "arrow.counterclockwise", title: "Reset 8D audio settings", action: { eightD.reset() })
            }
        }
    }

    /// "0.15 Hz · about 6.7 s a turn", like Android's
    private var speedText: String {
        let speed = eightD.speed
        return String(format: "%.2f Hz · about %.1f s a turn", speed, 1 / max(speed, 0.01))
    }

    private var roomText: String {
        let room = eightD.room
        if room < 0.34 { return "Small" }
        if room < 0.67 { return "Medium" }
        return "Large"
    }
}

/// a setting you slide, its value written on the right
private struct EightDSlider: View {
    let title: String
    let shown: String
    let range: ClosedRange<Double>
    @Binding var value: Double

    var body: some View {
        SettingsSearchable(words: [title]) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.inter(16, .semibold))
                        .tracking(-0.3)
                        .foregroundStyle(Theme.ink)
                    Spacer(minLength: 8)
                    Text(shown)
                        .font(.inter(13, .medium))
                        .foregroundStyle(SettingsKit.detail)
                        .lineLimit(1)
                }
                Slider(value: $value, in: range)
                    .tint(Theme.ink)
                    .accessibilityLabel(title)
                    .accessibilityValue(shown)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}
