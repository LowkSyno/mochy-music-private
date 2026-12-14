import AVFoundation
import SwiftUI

/// The DJ's card on Home: start a set, or see which run is on and switch it up.
struct DJCard: View {
    private var dj: DJ { DJ.shared }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.gradient)
                Image(systemName: dj.isOn ? "waveform" : "headphones")
                    .font(.inter(.title2, .bold))
                    .foregroundStyle(Theme.onInk.opacity(0.8))
                    .symbolEffect(.variableColor.iterative, isActive: dj.isOn && Player.shared.isPlaying)
            }
            .frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(dj.isOn ? (dj.current?.name ?? "Your DJ") : "Your DJ")
                    .font(.inter(.headline))
                Text(dj.isOn ? (dj.current?.run == .vibe ? "Your DJ is on · \(dj.current?.songs.count ?? 0) songs" : "Your DJ is on · \(dj.segments.count) runs") : "A set from your own listening, with a voice between runs")
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            if dj.starting {
                ProgressView()
            } else if dj.isOn {
                HStack(spacing: 6) {
                    Button { dj.switchItUp() } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.inter(.subheadline, .bold))
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Theme.ink.opacity(0.12)))
                    }
                    Button { dj.stop() } label: {
                        Image(systemName: "xmark")
                            .font(.inter(.footnote, .bold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 32, height: 38)
                    }
                }
                .buttonStyle(Pressable())
            } else {
                Image(systemName: "play.fill")
                    .font(.inter(.headline))
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(12)
        .card(20)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !dj.isOn, !dj.starting else { return }
            Task {
                if let problem = await dj.start() {
                    Toaster.shared.show("The DJ can't start yet", detail: problem, icon: "headphones")
                }
            }
        }
        .padding(.horizontal, 20)
    }
}

/// What the DJ is saying, the spoken words bright and the rest dim. Tap to hide it.
struct DJCaptionView: View {
    private var dj: DJ { DJ.shared }

    var body: some View {
        if let caption = dj.caption {
            let cut = caption.text.index(caption.text.startIndex, offsetBy: min(max(caption.spokenTo, 0), caption.text.count))
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "mic.fill")
                    .font(.inter(.footnote, .bold))
                    .foregroundStyle(.black.opacity(0.8))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Theme.gradient))
                (Text(caption.text[..<cut]).foregroundColor(.white)
                    + Text(caption.text[cut...]).foregroundColor(.white.opacity(caption.done ? 1 : 0.38)))
                    .font(.inter(.subheadline, .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .glassPanel(RoundedRectangle(cornerRadius: 20, style: .continuous), stroke: Color.white.opacity(0.08))
            .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
            .padding(.horizontal, 14)
            .onTapGesture { dj.hideCaption() }
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(.easeOut(duration: 0.15), value: caption.spokenTo)
        }
    }
}

/// Settings → DJ: how much it talks and which voice.
struct DJSettingsSection: View {
    @AppStorage(DJ.talkKey) private var talk = DJ.Talk.every.rawValue
    @AppStorage(DJ.voiceKey) private var voiceId = ""
    @AppStorage(OnDeviceAI.djWritesKey) private var djWrites = true

    var body: some View {
        SettingsGroupCard(label: "Smarts",
                          note: OnDeviceAI.isReady
                              ? "The DJ writes what it says and makes vibe playlists with Apple Intelligence, right on your iPhone. Nothing is sent anywhere."
                              : "On an iPhone with Apple Intelligence (iOS 26), the DJ writes what it says and makes smarter vibe playlists, right on the phone.") {
            SettingsValueRow(icon: "sparkles", title: "Apple Intelligence", value: OnDeviceAI.status)
            if OnDeviceAI.isReady {
                SettingsToggleRow(icon: "text.bubble", title: "The DJ writes its own lines", isOn: $djWrites)
            }
        }
        SettingsGroupCard(label: "DJ",
                          note: "For a voice that sounds like a real radio host: in iPhone Settings, search “Voices” and download an English voice marked Enhanced or Premium. It shows up here after.") {
            SettingsMenuRow(icon: "waveform", title: "The DJ talks", selection: $talk,
                            options: DJ.Talk.allCases.map { SettingsOption(label: $0.label, value: $0.rawValue) })
            SettingsLinkRow(icon: "person.wave.2", title: "DJ voice", detail: voiceName) { DJVoicesView() }
        }
    }

    private var voiceName: String {
        guard !voiceId.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: voiceId) else { return "Best on this iPhone" }
        return voice.name
    }
}

struct DJVoicesView: View {
    @AppStorage(DJ.voiceKey) private var voiceId = ""
    @State private var voices: [AVSpeechSynthesisVoice] = []

    var body: some View {
        SettingsPage(title: "DJ voice") {
            SettingsGroupCard {
                row(id: "", name: "Best on this iPhone", detail: "Picks the clearest English voice")
            }
            SettingsGroupCard(label: "Voices", note: "Tap a voice to hear it.") {
                ForEach(voices, id: \.identifier) { voice in
                    row(id: voice.identifier, name: voice.name, detail: detail(voice))
                }
            }
        }
        .onAppear { voices = DJ.voices() }
    }

    private func row(id: String, name: String, detail: String) -> some View {
        SettingsButtonRow(icon: nil, title: name, detail: detail, action: {
            voiceId = id
            if let voice = id.isEmpty ? DJ.voices().first : AVSpeechSynthesisVoice(identifier: id) {
                DJ.shared.preview(voice.identifier)
            }
        }) {
            if voiceId == id {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
        }
        .accessibilityAddTraits(voiceId == id ? .isSelected : [])
    }

    private func detail(_ voice: AVSpeechSynthesisVoice) -> String {
        let place = Locale.current.localizedString(forIdentifier: voice.language) ?? voice.language
        switch voice.quality {
        case .premium: return "\(place) · Premium"
        case .enhanced: return "\(place) · Enhanced"
        default: return place
        }
    }
}
