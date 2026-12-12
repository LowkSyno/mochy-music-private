// Re:Play's Home Screen and Lock Screen widgets: one tap starts your likes, your DJ or your podcast.
// The buttons run audio intents, which iOS runs inside the app, so music starts without opening it.
import AppIntents
import SwiftUI
import WidgetKit

/// what a widget button does
enum QuickAction: String, AppEnum {
    case likes, dj, podcast, playPause, next

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Button"
    static let caseDisplayRepresentations: [QuickAction: DisplayRepresentation] = [
        .likes: DisplayRepresentation(title: "Shuffle likes", image: .init(systemName: "heart.fill")),
        .dj: DisplayRepresentation(title: "My DJ", image: .init(systemName: "headphones")),
        .podcast: DisplayRepresentation(title: "Continue podcast", image: .init(systemName: "mic.fill")),
        .playPause: DisplayRepresentation(title: "Play or pause", image: .init(systemName: "playpause.fill")),
        .next: DisplayRepresentation(title: "Next song", image: .init(systemName: "forward.fill")),
    ]

    var title: String {
        switch self {
        case .likes: return "Likes"
        case .dj: return "DJ"
        case .podcast: return "Podcast"
        case .playPause: return "Play"
        case .next: return "Next"
        }
    }

    var longTitle: String {
        switch self {
        case .likes: return "Shuffle likes"
        case .dj: return "Start my DJ"
        case .podcast: return "Continue podcast"
        case .playPause: return "Play or pause"
        case .next: return "Next song"
        }
    }

    var icon: String {
        switch self {
        case .likes: return "heart.fill"
        case .dj: return "headphones"
        case .podcast: return "mic.fill"
        case .playPause: return "playpause.fill"
        case .next: return "forward.fill"
        }
    }

    /// the same colours as the app's Library tiles
    var colors: [Color] {
        switch self {
        case .likes: return [QuickStyle.pink, QuickStyle.violet]
        case .dj: return [Color(red: 1.0, green: 0.62, blue: 0.32), QuickStyle.pink]
        case .podcast: return [.purple, .indigo]
        case .playPause: return [Color.white.opacity(0.22), Color.white.opacity(0.1)]
        case .next: return [Color.white.opacity(0.22), Color.white.opacity(0.1)]
        }
    }

    /// if a Lock Screen tap opens the app instead of running the button, the app does it from this link
    var link: URL { URL(string: "replay://quick/\(rawValue)")! }
}

enum QuickStyle {
    static let pink = Color(red: 0.98, green: 0.56, blue: 0.78)
    static let violet = Color(red: 0.56, green: 0.52, blue: 1.0)
    static let background = LinearGradient(
        colors: [Color(red: 0.13, green: 0.07, blue: 0.16), Color(red: 0.035, green: 0.035, blue: 0.045)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// a button that runs the action's intent
struct QuickButton<Content: View>: View {
    let action: QuickAction
    @ViewBuilder let label: () -> Content

    var body: some View {
        switch action {
        case .likes: Button(intent: ShuffleLikesIntent(), label: label).buttonStyle(.plain)
        case .dj: Button(intent: StartDJIntent(), label: label).buttonStyle(.plain)
        case .podcast: Button(intent: ContinuePodcastIntent(), label: label).buttonStyle(.plain)
        case .playPause: Button(intent: PlayPauseIntent(), label: label).buttonStyle(.plain)
        case .next: Button(intent: NextSongIntent(), label: label).buttonStyle(.plain)
        }
    }
}

// MARK: - Home Screen: Quick play

struct QuickPlayEntry: TimelineEntry {
    let date: Date
}

struct QuickPlayProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickPlayEntry { QuickPlayEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (QuickPlayEntry) -> Void) {
        completion(QuickPlayEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickPlayEntry>) -> Void) {
        // nothing on it changes by itself
        completion(Timeline(entries: [QuickPlayEntry(date: .now)], policy: .never))
    }
}

struct QuickPlayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.replay.music.widget.quickplay", provider: QuickPlayProvider()) { _ in
            QuickPlayView()
                .containerBackground(for: .widget) { QuickStyle.background }
        }
        .configurationDisplayName("Quick play")
        .description("Shuffle your likes, start your DJ or pick up your podcast in one tap.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct QuickPlayView: View {
    @Environment(\.widgetFamily) private var family

    private let actions: [QuickAction] = [.likes, .dj, .podcast, .playPause]

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 8 : 10) {
            HStack(spacing: 5) {
                Image(systemName: "waveform")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(LinearGradient(colors: [QuickStyle.pink, QuickStyle.violet], startPoint: .leading, endPoint: .trailing))
                Text("Re:Play").font(.caption.weight(.heavy)).foregroundStyle(.white)
                Spacer(minLength: 0)
                if family == .systemMedium {
                    Text("Tap to play").font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.5))
                }
            }
            if family == .systemSmall {
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow {
                        tile(actions[0])
                        tile(actions[1])
                    }
                    GridRow {
                        tile(actions[2])
                        tile(actions[3])
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(actions, id: \.self) { tile($0) }
                }
            }
        }
    }

    private func tile(_ action: QuickAction) -> some View {
        QuickButton(action: action) {
            VStack(spacing: 5) {
                Image(systemName: action.icon)
                    .font(.system(size: family == .systemSmall ? 18 : 20, weight: .semibold))
                if family == .systemMedium {
                    Text(action.title).font(.caption2.weight(.semibold)).lineLimit(1)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: action.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            )
        }
    }
}

// MARK: - Lock Screen (and Home Screen): one button you pick

struct QuickButtonConfig: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Re:Play button"
    static let description = IntentDescription("Pick what the button does.")

    @Parameter(title: "Button", default: .dj)
    var action: QuickAction

    init() {}

    init(action: QuickAction) {
        self.action = action
    }
}

struct QuickButtonEntry: TimelineEntry {
    let date: Date
    let action: QuickAction
}

struct QuickButtonProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> QuickButtonEntry {
        QuickButtonEntry(date: .now, action: .dj)
    }

    func snapshot(for configuration: QuickButtonConfig, in context: Context) async -> QuickButtonEntry {
        QuickButtonEntry(date: .now, action: configuration.action)
    }

    func timeline(for configuration: QuickButtonConfig, in context: Context) async -> Timeline<QuickButtonEntry> {
        Timeline(entries: [QuickButtonEntry(date: .now, action: configuration.action)], policy: .never)
    }
}

struct QuickButtonWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.replay.music.widget.button", intent: QuickButtonConfig.self, provider: QuickButtonProvider()) { entry in
            QuickButtonView(action: entry.action)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: entry.action.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                .widgetURL(entry.action.link)
        }
        .configurationDisplayName("Re:Play button")
        .description("One tap for your DJ, your likes or your podcast. Touch and hold it to pick which.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
    }
}

struct QuickButtonView: View {
    let action: QuickAction
    @Environment(\.widgetFamily) private var family

    var body: some View {
        QuickButton(action: action) {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: action.icon).font(.system(size: 22, weight: .semibold))
                }
                .widgetAccentable()
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    Image(systemName: action.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .widgetAccentable()
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Re:Play").font(.caption2.weight(.semibold)).opacity(0.7)
                        Text(action.longTitle).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 0)
                }
            default:
                VStack(alignment: .leading) {
                    Image(systemName: action.icon).font(.system(size: 34, weight: .semibold))
                    Spacer()
                    Text("Re:Play").font(.caption.weight(.bold)).opacity(0.75)
                    Text(action.longTitle).font(.headline.weight(.bold)).lineLimit(2)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
    }
}
