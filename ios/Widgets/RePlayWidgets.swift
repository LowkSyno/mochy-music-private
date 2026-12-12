// Re:Play's widget extension: the live lyrics card and the Control Center buttons.
// It started life as part of a fork of Mochy Music (github.com/realidkroo/mochy-music).
import SwiftUI
import WidgetKit

@main
struct RePlayWidgets: WidgetBundle {
    var body: some Widget {
        NowPlayingLiveActivity()
        if #available(iOS 18.0, *) {
            PlayPauseControl()
            NextSongControl()
            ShuffleLikesControl()
        }
    }
}
