import AVFoundation
import SwiftUI

// Stream info: what the song playing now really is, where it comes from and what it comes out of, like Android's page.
// Your own lossless files can be read through here too, to see if they're the real thing.

@MainActor @Observable
final class StreamInfoDoor {
    static let shared = StreamInfoDoor()
    var open = false
    private init() {}
}

struct StreamInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var facts = SoundFacts()

    private var player: Player { Player.shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let song = player.current {
                        InfoSongLine(song: song)
                        sound
                        if let file = losslessFile { FileCheckCard(file: file, saysBits: facts.bits).id(file) }
                        source
                        output
                    } else {
                        Text("Play a song to see what it's made of.")
                            .font(.inter(15, .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Stream info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(.inter(15, .semibold))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.background)
        // read again when the sound changes, and once more when it's really going: a stream says little before that
        .task(id: "\(player.nowStream?.url.absoluteString ?? "")\(player.isPlaying)\(player.isLoading)") {
            let found = await SoundFacts.now(player.nowItem, file: localFile)
            if !Task.isCancelled { facts = found }
        }
    }

    private var localFile: URL? { player.nowStream.flatMap { $0.url.isFileURL ? $0.url : nil } }

    private var losslessFile: URL? { TrueQualityPill.isLossless(player.quality) ? localFile : nil }

    /// "AAC 129k" is AAC, the number has its own row
    private var codec: String { player.quality.split(separator: " ").first.map(String.init) ?? player.quality }

    private var kbps: Int? {
        if let last = player.quality.split(separator: " ").last, last.hasSuffix("k"), let said = Int(last.dropLast()) { return said }
        if let read = facts.kbps { return read }
        guard let bytes = facts.bytes, player.duration > 0 else { return nil }
        return Int(Double(bytes) * 8 / player.duration / 1000)
    }

    private var sound: some View {
        let lossless = TrueQualityPill.isLossless(player.quality)
        return InfoCard(title: "Sound", note: lossless ? nil : "\(codec) is compressed, so it isn't lossless. Songs from YouTube never are.") {
            InfoRow("Format", lossless ? "\(codec), lossless" : codec)
            if let kbps { InfoRow("Bitrate", "\(kbps) kbps") }
            if let rate = facts.sampleRate { InfoRow("Sample rate", InfoWords.kHz(rate)) }
            if let bits = facts.bits { InfoRow("Bit depth", "\(bits)-bit") }
            if let channels = facts.channels { InfoRow("Channels", channels == 1 ? "Mono" : channels == 2 ? "Stereo" : "\(channels)") }
            if let bytes = facts.bytes { InfoRow("File size", ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)) }
        }
    }

    private var source: some View {
        InfoCard(title: "Where it comes from", note: player.nowStream?.standIn == nil ? nil : "The usual upload is blocked where you live, so another one of the same song is playing.") {
            InfoRow("Source", sourceName)
            if player.nowStream?.standIn != nil { InfoRow("Upload", "Another one") }
            if player.nowStream?.proxied == true { InfoRow("Reached through", "Your proxy") }
        }
    }

    private var sourceName: String {
        switch player.nowStream?.client {
        case nil: return "Loading"
        case "file", "own": return "Your own file"
        case "offline": return "Downloaded to this iPhone"
        default: return "YouTube"
        }
    }

    private var output: some View {
        let now = OutputNow.shared
        let bluetooth = now.join == .bluetooth
        return InfoCard(title: "Listening on", note: bluetooth ? "Bluetooth compresses the sound again on its way over, so even a lossless song doesn't arrive as lossless." : nil) {
            InfoRow("Device", now.title)
            InfoRow("Plays at", InfoWords.kHz(AVAudioSession.sharedInstance().sampleRate))
            if EightD.shared.isOn && EightD.shared.reachesSong { InfoRow("Changed by", "8D audio") }
        }
    }
}

/// Library → My files: the check for one file, without playing it
struct FileCheckSheet: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    InfoSongLine(song: song)
                    if let file = MyFiles.shared.url(for: song.id) {
                        FileCheckCard(file: file, saysBits: nil)
                    } else {
                        Text("That file isn't on this iPhone any more").font(.inter(14, .medium)).foregroundStyle(Theme.muted)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(MyFiles.shared.format(of: song.id) ?? "File")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(.inter(15, .semibold))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.background)
    }
}

/// is a lossless file the real thing, or a lossy one saved as lossless?
struct FileCheckCard: View {
    let file: URL
    /// the bits the file says it has, when that's known
    let saysBits: Int?
    @State private var run = 0

    private var checks: FileChecks { FileChecks.shared }
    private var name: String { file.lastPathComponent }

    var body: some View {
        InfoCard(title: "Lossless check", note: nil) {
            if let report = checks.reports[name] {
                answer(report)
            } else if checks.reading == name {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Reading the whole song").font(.inter(15, .semibold))
                    ProgressView(value: min(max(checks.progress, 0), 1)).tint(Theme.ink)
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text(checks.failed.contains(name) ? "Couldn't read this file." : "Reads the whole song to see if it's truly lossless, or an MP3 saved as a lossless file.")
                        .font(.inter(14, .medium))
                        .foregroundStyle(Theme.muted)
                    Button {
                        Haptics.tap()
                        run += 1
                    } label: {
                        Text(checks.failed.contains(name) ? "Try again" : "Check this file")
                            .font(.inter(15, .semibold))
                            .padding(.horizontal, 18)
                            .frame(height: 40)
                            .background(Capsule().fill(Theme.ink.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .disabled(checks.reading != nil)
                }
            }
        }
        // stops by itself when the page closes
        .task(id: "\(name)\(run)") {
            if run > 0, checks.reports[name] == nil { await checks.check(file) }
        }
    }

    @ViewBuilder private func answer(_ report: FileChecks.Report) -> some View {
        let words = Self.words(report.fidelity)
        HStack(spacing: 10) {
            Image(systemName: words.icon).font(.system(size: 18, weight: .semibold))
            Text(words.title).font(.inter(17, .bold)).tracking(-0.4)
            Spacer(minLength: 4)
            if report.fidelity.verdict != .unclear {
                Text("\(Int((report.fidelity.confidence * 100).rounded()))% sure").font(.inter(12, .semibold)).foregroundStyle(Theme.muted)
            }
        }
        Text(words.detail)
            .font(.inter(14, .medium))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
        InfoRow("Sound reaches", InfoWords.kHz(report.fidelity.reachHz))
        if let used = report.bitsUsed {
            InfoRow("Bits with sound in them", saysBits.map { $0 > used ? "\(used) of \($0)" : "\(used)" } ?? "\(used)")
        }
    }

    private static func words(_ found: Fidelity) -> (icon: String, title: String, detail: String) {
        let reach = InfoWords.kHz(found.reachHz), cut = InfoWords.kHz(found.cutoffHz ?? found.reachHz)
        switch found.verdict {
        case .lossless:
            return ("checkmark.seal.fill", "Genuine lossless", "Nothing was cut off the top. The sound goes up to \(reach), the way a real lossless master does.")
        case .lossyTranscode:
            return ("exclamationmark.triangle.fill", "Was lossy before", "Everything above \(cut) is cut off, the way MP3 and AAC do it. It was compressed before it was saved as lossless, so it won't sound better than that.")
        case .upsampled:
            return ("arrow.up.right.circle.fill", "Not real hi-res", "The sound stops at \(cut), so this was made from a normal CD-quality master. It can still be lossless.")
        case .unclear:
            return ("questionmark.circle.fill", "Can't tell", "The sound only reaches \(reach), which leaves too little up top to judge by. Quiet and old songs are often like this.")
        }
    }
}

// MARK: parts

private enum InfoWords {
    /// "44.1 kHz", "48 kHz"
    static func kHz(_ hz: Double) -> String {
        let value = (hz / 100).rounded() / 10
        return value == value.rounded() ? "\(Int(value)) kHz" : String(format: "%.1f kHz", value)
    }
}

private struct InfoSongLine: View {
    let song: Song

    var body: some View {
        HStack(spacing: 12) {
            Artwork(url: song.artworkSmall, corner: 12).frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).font(.inter(17, .bold)).tracking(-0.4).lineLimit(1)
                Text(song.artist).font(.inter(14, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.ink)
    }
}

private struct InfoCard<Rows: View>: View {
    let title: String
    let note: String?
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.inter(13, .semibold)).foregroundStyle(Theme.muted)
            rows()
            if let note {
                Text(note)
                    .font(.inter(13, .medium))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(22)
    }
}

private struct InfoRow: View {
    let name: String
    let value: String

    init(_ name: String, _ value: String) {
        self.name = name
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).font(.inter(15, .medium)).foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            Text(value).font(.inter(15, .semibold)).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
