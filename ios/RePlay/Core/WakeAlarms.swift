import ActivityKit
import AppIntents
import AVFoundation
import Foundation
import Observation
import SwiftUI
#if canImport(AlarmKit)
import AlarmKit
#endif

/// One wake-up song: a real iPhone alarm (iOS 26's AlarmKit) that rings with 30 seconds of the song,
/// even on silent, and plays the whole song in Re:Play when you tap Keep playing.
struct WakeAlarm: Codable, Identifiable, Hashable {
    var id: UUID
    var song: Song
    var hour: Int
    var minute: Int
    /// weekdays it repeats on, 1 = Sunday … 7 = Saturday; empty means once
    var days: [Int]
    /// the clip starts about a third in, where the hook usually is, instead of at the intro
    var fromHook: Bool
    var on: Bool
    /// when a one-time alarm goes off; once that's passed it shows as off
    var once: Date?
    /// the sound file in Library/Sounds
    var clip: String

    var timeText: String {
        let date = Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    var daysText: String {
        let set = Set(days)
        if set.isEmpty { return "Once" }
        if set.count == 7 { return "Every day" }
        if set == [2, 3, 4, 5, 6] { return "Weekdays" }
        if set == [1, 7] { return "Weekends" }
        let names = Calendar.current.shortWeekdaySymbols
        return days.sorted().compactMap { names[safe: $0 - 1] }.joined(separator: ", ")
    }
}

@MainActor
@Observable
final class WakeAlarms {
    static let shared = WakeAlarms()
    private static let key = "rp.wakeAlarms"

    private(set) var alarms: [WakeAlarm] = []

    /// AlarmKit came with iOS 26
    static var supported: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    enum Problem: LocalizedError {
        case needsNewerIOS, notAllowed, noSong

        var errorDescription: String? {
            switch self {
            case .needsNewerIOS: return "Wake-up songs need iOS 26."
            case .notAllowed: return "Allow alarms for Re:Play in iPhone Settings → Apps → Re:Play."
            case .noSong: return "Couldn't get that song to ring with. Check your internet and try again."
            }
        }
    }

    private init() {
        load()
        settle()
    }

    // MARK: - doing

    /// makes the clip and sets the alarm
    func add(song: Song, hour: Int, minute: Int, days: [Int], fromHook: Bool) async throws {
        guard Self.supported else { throw Problem.needsNewerIOS }
        try await allow()
        let id = UUID()
        let clip = "replay-wake-\(id.uuidString.prefix(8)).caf"
        try await AlarmClips.make(for: song, named: clip, fromHook: fromHook)
        var alarm = WakeAlarm(id: id, song: song, hour: hour, minute: minute, days: days.sorted(), fromHook: fromHook, on: true, once: nil, clip: clip)
        alarm.once = days.isEmpty ? Self.nextTime(hour: hour, minute: minute) : nil
        do {
            try await schedule(alarm)
        } catch {
            AlarmClips.remove(clip)
            throw error
        }
        alarms.append(alarm)
        alarms.sort { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
        store()
        AppLog.note("wake-up song set, \(days.count) days")
    }

    func setOn(_ alarm: WakeAlarm, _ on: Bool) async throws {
        guard let i = alarms.firstIndex(where: { $0.id == alarm.id }) else { return }
        if on {
            try await allow()
            var again = alarms[i]
            if !FileManager.default.fileExists(atPath: AlarmClips.file(again.clip).path) {
                try await AlarmClips.make(for: again.song, named: again.clip, fromHook: again.fromHook)
            }
            again.once = again.days.isEmpty ? Self.nextTime(hour: again.hour, minute: again.minute) : nil
            try await schedule(again)
            again.on = true
            alarms[i] = again
        } else {
            cancel(alarm.id)
            alarms[i].on = false
        }
        store()
    }

    func remove(_ alarm: WakeAlarm) {
        cancel(alarm.id)
        AlarmClips.remove(alarm.clip)
        alarms.removeAll { $0.id == alarm.id }
        store()
    }

    /// Keep playing on the alarm: the whole song, in the full screen player
    func ring(_ id: String) {
        guard let i = alarms.firstIndex(where: { $0.id.uuidString == id }) else { return }
        let alarm = alarms[i]
        if alarm.days.isEmpty {
            alarms[i].on = false
            store()
        }
        Player.shared.play(alarm.song)
        Player.shared.showFullPlayer = true
    }

    /// one-time alarms that already rang show as off
    func settle() {
        let now = Date()
        var changed = false
        for i in alarms.indices where alarms[i].on && alarms[i].days.isEmpty {
            if let once = alarms[i].once, once < now {
                alarms[i].on = false
                changed = true
            }
        }
        if changed { store() }
    }

    // MARK: - AlarmKit

    private func allow() async throws {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            let manager = AlarmManager.shared
            if manager.authorizationState == .notDetermined {
                _ = try? await manager.requestAuthorization()
            }
            guard manager.authorizationState == .authorized else { throw Problem.notAllowed }
            return
        }
        #endif
        throw Problem.needsNewerIOS
    }

    private func schedule(_ alarm: WakeAlarm) async throws {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            let time = Alarm.Schedule.Relative.Time(hour: alarm.hour, minute: alarm.minute)
            let repeats: Alarm.Schedule.Relative.Recurrence = alarm.days.isEmpty ? .never : .weekly(alarm.days.compactMap(Self.weekday))
            let schedule = Alarm.Schedule.relative(Alarm.Schedule.Relative(time: time, repeats: repeats))
            let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill")
            let keep = AlarmButton(text: "Keep playing", textColor: .black, systemImageName: "play.fill")
            let alert = AlarmPresentation.Alert(title: "\(alarm.song.title)", stopButton: stop, secondaryButton: keep, secondaryButtonBehavior: .custom)
            let attributes = AlarmAttributes<WakeSongInfo>(presentation: AlarmPresentation(alert: alert),
                                                           metadata: WakeSongInfo(songId: alarm.song.id),
                                                           tintColor: .white)
            let configuration = AlarmManager.AlarmConfiguration<WakeSongInfo>(
                countdownDuration: nil,
                schedule: schedule,
                attributes: attributes,
                stopIntent: nil,
                secondaryIntent: PlayWakeSongIntent(alarmID: alarm.id.uuidString),
                sound: .named(alarm.clip)
            )
            _ = try await AlarmManager.shared.schedule(id: alarm.id, configuration: configuration)
            return
        }
        #endif
        throw Problem.needsNewerIOS
    }

    private func cancel(_ id: UUID) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            try? AlarmManager.shared.cancel(id: id)
        }
        #endif
    }

    #if canImport(AlarmKit)
    @available(iOS 26.0, *)
    private static func weekday(_ day: Int) -> Locale.Weekday? {
        switch day {
        case 1: return .sunday
        case 2: return .monday
        case 3: return .tuesday
        case 4: return .wednesday
        case 5: return .thursday
        case 6: return .friday
        case 7: return .saturday
        default: return nil
        }
    }
    #endif

    /// the next time the clock shows hour:minute
    private static func nextTime(hour: Int, minute: Int) -> Date? {
        Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: hour, minute: minute), matchingPolicy: .nextTime)
    }

    // MARK: - remembering

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.key),
              let saved = try? JSONDecoder().decode([WakeAlarm].self, from: data) else { return }
        alarms = saved
    }

    private func store() {
        if let data = try? JSONEncoder().encode(alarms) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}

#if canImport(AlarmKit)
/// what an alarm carries for the system: which song it rings with
@available(iOS 26.0, *)
struct WakeSongInfo: AlarmMetadata {
    var songId: String
}
#endif

/// The alarm's Keep playing button: opens Re:Play and plays the whole song.
struct PlayWakeSongIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Play the wake-up song"
    static let description = IntentDescription("Plays the song your Re:Play alarm rang with.")
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "Alarm")
    var alarmID: String

    init() {}

    init(alarmID: String) {
        self.alarmID = alarmID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        WakeAlarms.shared.ring(alarmID)
        return .result()
    }
}

/// The 30 seconds an alarm rings with: cut from the song, faded in so it wakes you gently,
/// saved where iOS looks for alarm sounds (Library/Sounds).
enum AlarmClips {
    static var folder: URL {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let sounds = library.appendingPathComponent("Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: sounds, withIntermediateDirectories: true)
        return sounds
    }

    static func file(_ name: String) -> URL { folder.appendingPathComponent(name) }

    static func remove(_ name: String) {
        try? FileManager.default.removeItem(at: file(name))
    }

    /// the song's audio: the downloaded copy, or fetched just for this and thrown away after
    @MainActor
    static func make(for song: Song, named name: String, fromHook: Bool) async throws {
        if let local = Downloads.shared.localAudio(for: song.id) {
            try await cut(local, into: file(name), fromHook: fromHook)
            return
        }
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("wake-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: temporary) }
        var skipping: Set<String> = []
        for _ in 0..<3 {
            do {
                let link = try await YouTube.shared.downloadLink(for: song.id, skipping: skipping)
                do {
                    try await Downloads.fetch(link, to: temporary) { _ in }
                    try await cut(temporary, into: file(name), fromHook: fromHook)
                    return
                } catch {
                    skipping.insert(link.client)
                }
            } catch {
                break
            }
        }
        AppLog.note("wake-up clip couldn't be made")
        throw WakeAlarms.Problem.noSong
    }

    /// 30 seconds of 16-bit sound, a 2.5 s fade in and a short fade out
    private static func cut(_ source: URL, into target: URL, fromHook: Bool) async throws {
        try await Task.detached(priority: .userInitiated) {
            let input = try AVAudioFile(forReading: source)
            let format = input.processingFormat
            let rate = format.sampleRate
            let total = Double(input.length) / rate
            let start = fromHook && total > 60 ? min(total * 0.3, total - 32) : 0
            let length = min(30, total - start)
            guard length > 3, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length * rate)) else {
                throw WakeAlarms.Problem.noSong
            }
            input.framePosition = AVAudioFramePosition(start * rate)
            try input.read(into: buffer, frameCount: AVAudioFrameCount(length * rate))
            let frames = Int(buffer.frameLength)
            if let channels = buffer.floatChannelData {
                let fadeIn = min(Int(2.5 * rate), frames)
                let fadeOut = min(Int(1.5 * rate), frames)
                for c in 0..<Int(format.channelCount) {
                    let samples = channels[c]
                    for i in 0..<fadeIn { samples[i] *= Float(i) / Float(fadeIn) }
                    for i in 0..<fadeOut { samples[frames - 1 - i] *= Float(i) / Float(fadeOut) }
                }
            }
            try? FileManager.default.removeItem(at: target)
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: rate,
                AVNumberOfChannelsKey: format.channelCount,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ]
            let output = try AVAudioFile(forWriting: target, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try output.write(from: buffer)
        }.value
    }
}
