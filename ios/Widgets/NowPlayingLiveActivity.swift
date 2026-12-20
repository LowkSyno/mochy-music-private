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
                    CoverThumb(state: state, size: 58, corner: 14)
                        .shadow(color: glow.opacity(0.55), radius: 10)
                        .padding(.leading, 4)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ReplayMark(playing: state.isPlaying, tint: glow)
                        .padding(.trailing, 6)
                        .padding(.top, 8)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.title)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .lineLimit(1)
                        Text(state.artist)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        if !state.line.isEmpty {
                            Text(state.line)
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(glow)
                                .shadow(color: glow.opacity(0.5), radius: 8)
                                .lineLimit(2)
                                .minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(state.line)
                                .transition(.push(from: .bottom))
                        }
                        ProgressRow(state: state, moving: state.isPlaying && !context.isStale, tint: glow)
                        ControlsRow(state: state, tint: glow, big: 40)
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                }
            } compactLeading: {
                CoverThumb(state: state, size: 24, corner: 7)
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(glow.opacity(0.8), lineWidth: 1))
            } compactTrailing: {
                Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(glow)
                    .contentTransition(.symbolEffect(.replace))
            } minimal: {
                CoverThumb(state: state, size: 24, corner: 12)
                    .overlay(Circle().strokeBorder(glow, lineWidth: 1.5))
            }
            .keylineTint(glow)
            .widgetURL(URL(string: "replay://player"))
        }
    }
}

/// Live Activities 3.0: the card under the clock. The blurred cover fills it, the lyric glows in the cover's
/// colour, and the heart, skip buttons and what's up next sit along the bottom.
struct LockScreenCard: View {
    let state: NowPlayingAttributes.ContentState
    let stale: Bool

    private var glow: Color { Color(hexString: state.glow) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                CoverThumb(state: state, size: 60, corner: 14)
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 5)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.75))
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .lineLimit(1)
                    Text(state.artist)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                ReplayMark(playing: state.isPlaying && !stale, tint: glow)
            }

            if !state.line.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.line)
                        .font(.system(size: 23, weight: .heavy, design: .rounded))
                        .shadow(color: glow.opacity(0.6), radius: 10)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .id(state.line)
                        .transition(.push(from: .bottom))
                    if !state.nextLine.isEmpty {
                        Text(state.nextLine)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.4))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            ProgressRow(state: state, moving: state.isPlaying && !stale, tint: .white)
            ControlsRow(state: state, tint: glow, big: 44)
            if let next = state.nextUp, !next.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "text.line.first.and.arrowtriangle.forward")
                        .font(.system(size: 10, weight: .bold))
                    Text("Up next  ").font(.system(size: 11, weight: .bold)) + Text(next).font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background {
            ZStack {
                LinearGradient(
                    colors: [Color(hexString: state.tint), Color(hexString: state.tintDeep)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if let data = state.art, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 28)
                        .scaleEffect(1.4)
                        .opacity(0.55)
                }
                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [glow.opacity(0.35), .clear], center: .topTrailing, startRadius: 4, endRadius: 220)
            }
        }
    }
}

/// the heart, back, the big play button and next
struct ControlsRow: View {
    let state: NowPlayingAttributes.ContentState
    let tint: Color
    let big: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Button(intent: LikeSongIntent()) {
                Image(systemName: state.liked == true ? "heart.fill" : "heart")
                    .foregroundStyle(state.liked == true ? tint : .white.opacity(0.85))
                    .contentTransition(.symbolEffect(.replace))
            }
            Spacer()
            Button(intent: PreviousSongIntent()) {
                Image(systemName: "backward.fill")
            }
            Spacer()
            Button(intent: PlayPauseIntent()) {
                Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: big * 0.42, weight: .black))
                    .foregroundStyle(.black)
                    .frame(width: big, height: big)
                    .background(.white, in: Circle())
                    .shadow(color: tint.opacity(0.6), radius: 10)
                    .contentTransition(.symbolEffect(.replace))
            }
            Spacer()
            Button(intent: NextSongIntent()) {
                Image(systemName: "forward.fill")
            }
            Spacer()
            Link(destination: URL(string: "replay://player")!) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .font(.system(size: 19, weight: .semibold))
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
    }
}

/// a little Re:Play tag: bars while it plays, a pause sign when it doesn't
struct ReplayMark: View {
    let playing: Bool
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: playing ? "waveform" : "pause.fill")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(tint)
            Text("Re:Play")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
        }
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(.white.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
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
