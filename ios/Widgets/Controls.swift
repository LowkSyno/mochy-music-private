// Re:Play buttons for Control Center, the Lock Screen's bottom corners and the Action Button (iOS 18 and up).
import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct PlayPauseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.replay.music.control.playpause") {
            ControlWidgetButton(action: PlayPauseIntent()) {
                Label("Play or pause", systemImage: "playpause.fill")
            }
        }
        .displayName("Play or pause")
        .description("Pauses Re:Play, or plays it again.")
    }
}

@available(iOS 18.0, *)
struct NextSongControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.replay.music.control.next") {
            ControlWidgetButton(action: NextSongIntent()) {
                Label("Next song", systemImage: "forward.fill")
            }
        }
        .displayName("Next song")
        .description("Skips to the next song in Re:Play.")
    }
}

@available(iOS 18.0, *)
struct ShuffleLikesControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.replay.music.control.shufflelikes") {
            ControlWidgetButton(action: ShuffleLikesIntent()) {
                Label("Shuffle likes", systemImage: "heart.fill")
            }
        }
        .displayName("Shuffle liked songs")
        .description("Shuffles the songs you liked in Re:Play.")
    }
}

@available(iOS 18.0, *)
struct StartDJControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.replay.music.control.dj") {
            ControlWidgetButton(action: StartDJIntent()) {
                Label("My DJ", systemImage: "headphones")
            }
        }
        .displayName("Start my DJ")
        .description("Starts a DJ set from your own listening in Re:Play.")
    }
}

@available(iOS 18.0, *)
struct ContinuePodcastControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.replay.music.control.podcast") {
            ControlWidgetButton(action: ContinuePodcastIntent()) {
                Label("Continue podcast", systemImage: "mic.fill")
            }
        }
        .displayName("Continue podcast")
        .description("Picks up your podcast where you stopped.")
    }
}
