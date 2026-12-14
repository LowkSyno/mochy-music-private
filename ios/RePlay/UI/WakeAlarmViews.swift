import SwiftUI

/// Opens the wake-up sheet from anywhere (a song's menu), the same way artist pages open.
@MainActor
enum WakeAlarmPresenter {
    static func show(_ song: Song) {
        Task { @MainActor in
            // let the menu that asked finish closing first
            try? await Task.sleep(nanoseconds: 350_000_000)
            ArtistPresenter.present(WakeAlarmSheet(song: song, presentedByUIKit: true))
        }
    }
}

/// Pick when a song wakes you up: a time, the days, and where in the song it starts.
struct WakeAlarmSheet: View {
    let song: Song
    var presentedByUIKit = false

    @Environment(\.dismiss) private var dismiss
    @State private var time = WakeAlarmSheet.defaultTime
    @State private var days: Set<Int> = []
    @State private var fromHook = true
    @State private var saving = false
    @State private var problem: String?

    /// 7:30 tomorrow morning feels like the usual pick
    private static var defaultTime: Date {
        Calendar.current.date(from: DateComponents(hour: 7, minute: 30)) ?? Date()
    }

    /// the week in the order this phone shows it (Monday first in a lot of places)
    private static var week: [(day: Int, letter: String)] {
        let calendar = Calendar.current
        let letters = calendar.veryShortWeekdaySymbols
        return (0..<7).map { offset in
            let day = (calendar.firstWeekday - 1 + offset) % 7 + 1
            return (day, letters[safe: day - 1] ?? "")
        }
    }

    private var daysText: String {
        WakeAlarm(id: UUID(), song: song, hour: 0, minute: 0, days: Array(days), fromHook: false, on: true, once: nil, clip: "").daysText
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.top, 34)

                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)

                label("Repeat", trailing: daysText).padding(.top, 8)
                dayPicker.padding(.top, 12)

                label("Start from").padding(.top, 26)
                HStack(spacing: 8) {
                    choice("The hook", icon: "sparkles", picked: fromHook) { fromHook = true }
                    choice("The start", icon: "backward.end.fill", picked: !fromHook) { fromHook = false }
                }
                .padding(.top, 12)

                if let problem {
                    Text(problem)
                        .font(.inter(13, .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.top, 18)
                        .transition(.opacity)
                }

                setButton.padding(.top, 28)

                Text("It rings for 30 seconds, even on silent. Tap Keep playing to hear the rest in Re:Play.")
                    .font(.inter(12, .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 14)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 28)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.2), value: problem)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Artwork(url: song.artworkSmall, corner: 12)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text("Wake up to")
                    .font(.inter(13, .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Text(song.title)
                    .font(.inter(24, .bold))
                    .tracking(-1.2)
                    .lineLimit(2)
                if !song.artist.isEmpty {
                    Text(song.artist)
                        .font(.inter(14, .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func label(_ text: String, trailing: String? = nil) -> some View {
        HStack {
            Text(text)
                .font(.inter(15, .semibold))
                .tracking(-0.4)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .contentTransition(.opacity)
            }
        }
    }

    private var dayPicker: some View {
        HStack(spacing: 0) {
            ForEach(Self.week, id: \.day) { entry in
                let picked = days.contains(entry.day)
                Button {
                    if picked { days.remove(entry.day) } else { days.insert(entry.day) }
                    Haptics.tap()
                } label: {
                    Text(entry.letter)
                        .font(.inter(15, .bold))
                        .foregroundStyle(picked ? Theme.pillInk : .white.opacity(0.8))
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(picked ? Theme.pillFill : SettingsLook.bubble))
                }
                .buttonStyle(Pressable())
                .frame(maxWidth: .infinity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: days)
    }

    private func choice(_ text: String, icon: String, picked: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.tap()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(text)
            }
            .font(.inter(14, .semibold))
            .tracking(-0.3)
            .foregroundStyle(.white.opacity(picked ? 1 : 0.7))
            .padding(.horizontal, 15)
            .frame(height: 38)
            .background(Capsule().fill(Color.white.opacity(picked ? 0.18 : 0.08)))
            .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
        }
        .buttonStyle(Pressable())
    }

    private var setButton: some View {
        Button(action: save) {
            HStack(spacing: 8) {
                if saving {
                    ProgressView().tint(Theme.pillInk)
                    Text("Cutting your clip…")
                } else {
                    Image(systemName: "alarm.fill").font(.system(size: 15, weight: .semibold))
                    Text("Set alarm")
                }
            }
            .font(.inter(16, .bold))
            .tracking(-0.8)
            .foregroundStyle(Theme.pillInk)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Capsule().fill(Theme.pillFill))
        }
        .buttonStyle(Pressable(scale: 0.97))
        .disabled(saving)
    }

    private func save() {
        guard !saving else { return }
        saving = true
        problem = nil
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        Task {
            defer { saving = false }
            do {
                try await WakeAlarms.shared.add(song: song, hour: parts.hour ?? 7, minute: parts.minute ?? 30,
                                                days: Array(days), fromHook: fromHook)
                Haptics.success()
                let when = Calendar.current.date(from: parts)?.formatted(date: .omitted, time: .shortened) ?? ""
                Toaster.shared.show("Alarm set for \(when)", detail: song.title, icon: "alarm.fill")
                close()
            } catch {
                Haptics.tap()
                problem = error.localizedDescription
            }
        }
    }

    private func close() {
        if presentedByUIKit { ArtistPresenter.closeTop() } else { dismiss() }
    }
}

/// Settings → Wake-up songs: every alarm, with a switch each, and a quick way to add one.
struct WakeAlarmsSection: View {
    private var alarms: WakeAlarms { WakeAlarms.shared }
    private var player: Player { Player.shared }
    @State private var picking: Song?

    var body: some View {
        if WakeAlarms.supported {
            SettingsGroupCard(label: "Alarms",
                              note: "Rings like a real alarm, even on silent, with 30 seconds of the song. Hold one to delete it.") {
                if alarms.alarms.isEmpty {
                    SettingsSearchable(words: ["No wake-up songs yet", "Alarms"]) {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "alarm")
                                .font(.system(size: 26, weight: .regular))
                                .foregroundStyle(Theme.ink.opacity(0.7))
                            Text("No wake-up songs yet")
                                .font(.inter(17, .semibold))
                                .tracking(-0.4)
                                .foregroundStyle(Theme.ink)
                            Text("Hold any song and pick Wake me up with this.")
                                .font(.inter(13, .medium))
                                .foregroundStyle(SettingsKit.detail)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                    }
                }
                ForEach(alarms.alarms) { alarm in
                    SettingsSearchable(words: [alarm.song.title, alarm.timeText, "Alarms"]) {
                        row(alarm)
                    }
                }
            }
            .onAppear { alarms.settle() }

            if let song = player.current, !Podcasts.shared.isEpisode(song.id) {
                SettingsGroupCard(label: "Playing now") {
                    SettingsSearchable(words: ["Wake me up with this", "Wake up to a song", song.title]) {
                        Button {
                            Haptics.tap()
                            picking = song
                        } label: {
                            HStack(spacing: 14) {
                                Artwork(url: song.artworkSmall, corner: 8).frame(width: 40, height: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Wake me up with this")
                                        .font(.inter(16, .semibold))
                                        .tracking(-0.3)
                                        .foregroundStyle(Theme.ink)
                                    Text(song.title)
                                        .font(.inter(13, .medium))
                                        .foregroundStyle(SettingsKit.detail)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(Theme.ink.opacity(0.8))
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(SettingsRowPress())
                    }
                }
                .sheet(item: $picking) { song in
                    WakeAlarmSheet(song: song)
                        .presentationDetents([.large])
                        .presentationBackground(Theme.night)
                        .presentationCornerRadius(32)
                        .darkSheet()
                }
            }
        } else {
            SettingsGroupCard(note: "Update your iPhone to iOS 26 to wake up to any song, even on silent.") {
                SettingsSearchable(words: ["Wake-up songs need iOS 26", "Alarms"]) {
                    SettingsRowLayout(icon: "alarm", title: "Wake-up songs need iOS 26") { EmptyView() }
                }
            }
        }
    }

    private func row(_ alarm: WakeAlarm) -> some View {
        Button {
            Haptics.tap()
            setOn(alarm, !alarm.on)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(alarm.timeText)
                        .font(.inter(34, .bold))
                        .tracking(-1.6)
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                    Text("\(alarm.song.title) · \(alarm.daysText)")
                        .font(.inter(13, .medium))
                        .foregroundStyle(SettingsKit.detail)
                        .lineLimit(1)
                }
                .opacity(alarm.on ? 1 : 0.45)
                .frame(maxWidth: .infinity, alignment: .leading)
                SettingsSwitch(isOn: alarm.on)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowPress())
        .contextMenu {
            Button(role: .destructive) {
                alarms.remove(alarm)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(alarm.on ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction(named: "Delete") { alarms.remove(alarm) }
    }

    private func setOn(_ alarm: WakeAlarm, _ on: Bool) {
        Task {
            do {
                try await alarms.setOn(alarm, on)
            } catch {
                Toaster.shared.show("Alarm not changed", detail: error.localizedDescription, icon: "exclamationmark.triangle.fill")
            }
        }
    }
}
