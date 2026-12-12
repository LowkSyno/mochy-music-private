// Re:Play's live lyrics card, for the Lock Screen and the Dynamic Island.
// Re:Play is built on Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
import ActivityKit
import AppIntents
import SwiftUI
import UIKit
import WidgetKit

struct NowPlayingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NowPlayingAttributes.self) { context in
            LockScreenCard(state: context.state, stale: context.isStale)
                .activityBackgroundTint(Color(hexString: context.state.tintDeep))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "replay://player"))
        } dynamicIsland: { context in
            let state = context.state
            let glow = Color(hexString: state.glow)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    CoverThumb(state: state, size: 52, corner: 12)
                        .padding(.leading, 4)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 14) {
                        Button(intent: PlayPauseIntent()) {
                            Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                                .frame(width: 22)
                        }
                        Button(intent: NextSongIntent()) {
                            Image(systemName: "forward.fill")
                        }
                    }
                    .font(.system(size: 20, weight: .semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .padding(.trailing, 6)
                    .frame(maxHeight: .infinity)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(state.artist)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        if !state.line.isEmpty {
                            Text(state.line)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(glow)
                                .lineLimit(2)
                                .minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(state.line)
                                .transition(.push(from: .bottom))
                        }
                        ProgressRow(state: state, moving: state.isPlaying && !context.isStale, tint: glow)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                CoverThumb(state: state, size: 24, corner: 7)
            } compactTrailing: {
                Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(glow)
            } minimal: {
                CoverThumb(state: state, size: 24, corner: 12)
            }
            .keylineTint(glow)
            .widgetURL(URL(string: "replay://player"))
        }
    }
}

/// the card under the clock
struct LockScreenCard: View {
    let state: NowPlayingAttributes.ContentState
    let stale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                CoverThumb(state: state, size: 46, corner: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title)
                        .font(.headline)
                        .lineLimit(1)
                    Text(state.artist)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                HStack(spacing: 16) {
                    Button(intent: PreviousSongIntent()) {
                        Image(systemName: "backward.fill")
                    }
                    Button(intent: PlayPauseIntent()) {
                        Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 22, weight: .bold))
                            .frame(width: 26)
                    }
                    Button(intent: NextSongIntent()) {
                        Image(systemName: "forward.fill")
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .buttonStyle(.plain)
            }

            if !state.line.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.line)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .id(state.line)
                        .transition(.push(from: .bottom))
                    if !state.nextLine.isEmpty {
                        Text(state.nextLine)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.4))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            ProgressRow(state: state, moving: state.isPlaying && !stale, tint: .white)
        }
        .foregroundStyle(.white)
        .padding(16)
        .background {
            LinearGradient(
                colors: [Color(hexString: state.tint), Color(hexString: state.tintDeep)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

/// the song's little cover, or a music note in its colours when there's none
struct CoverThumb: View {
    let state: NowPlayingAttributes.ContentState
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        Group {
            if let data = state.art, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(hexString: state.tint)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.45, weight: .bold))
                        .foregroundStyle(Color(hexString: state.glow))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// a bar that moves along by itself while the song plays, with the time gone and the time left
struct ProgressRow: View {
    let state: NowPlayingAttributes.ContentState
    let moving: Bool
    let tint: Color

    private var end: Date { state.startedAt.addingTimeInterval(state.duration) }

    var body: some View {
        HStack(spacing: 8) {
            if moving, end > Date() {
                Text(timerInterval: state.startedAt...end, countsDown: false)
                    .frame(width: 38, alignment: .leading)
                ProgressView(timerInterval: state.startedAt...end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(tint)
                Text(timerInterval: state.startedAt...end, countsDown: true)
                    .frame(width: 38, alignment: .trailing)
            } else {
                Text(Self.clock(state.position))
                    .frame(width: 38, alignment: .leading)
                ProgressView(value: min(max(state.position, 0), state.duration), total: state.duration)
                    .tint(tint)
                Text(Self.clock(max(state.duration - state.position, 0)))
                    .frame(width: 38, alignment: .trailing)
            }
        }
        .font(.caption2.monospacedDigit().weight(.medium))
        .foregroundStyle(.white.opacity(0.6))
        .progressViewStyle(.linear)
    }

    static func clock(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}
