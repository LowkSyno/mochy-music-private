// the player side of podcasts: picks an episode up where you left it, notes how far you got every few seconds, and marks it played near the end
// the music service calls in from its own listener, so this follows the playing player through crossfades without listening to any of them itself

package com.mochyy.mochymusic.podcasts

import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

class PodcastPlayback(
    private val player: () -> Player,
    private val scope: () -> CoroutineScope,
) {
    private var ticker: Job? = null

    fun start() {
        if (ticker?.isActive == true) return
        ticker = scope().launch {
            while (isActive) {
                delay(SaveEveryMs)
                val p = player()
                if (p.isPlaying) save(p)
            }
        }
    }

    /** true when it was an episode, so the song-only start tricks (like jumping to the best part) stay off it */
    fun onTransition(item: MediaItem?): Boolean {
        val id = item?.mediaId ?: return false
        val episode = Podcasts.episode(id) ?: return false
        if (Podcasts.consumeExactStart(id)) return true
        val p = player()
        val resumeAt = resumePoint(episode) ?: return true
        // a queue restored after a restart already stands at its own spot
        if (p.currentPosition < AlreadyMovedMs) p.seekTo(resumeAt)
        return true
    }

    fun onPlayingChanged(isPlaying: Boolean) {
        if (!isPlaying) save(player())
    }

    fun onDiscontinuity(old: Player.PositionInfo, new: Player.PositionInfo, reason: Int) {
        val oldId = old.mediaItem?.mediaId ?: return
        if (!Podcasts.isEpisode(oldId)) return
        when {
            // rolled on into the next one on its own: this one was heard to the end
            reason == Player.DISCONTINUITY_REASON_AUTO_TRANSITION -> Podcasts.setPlayed(oldId, true)
            // skipped to another one: keep the spot it was left at
            old.mediaItemIndex != new.mediaItemIndex -> Podcasts.savePosition(oldId, old.positionMs, 0)
        }
    }

    private fun save(p: Player) {
        val id = p.currentMediaItem?.mediaId ?: return
        if (!Podcasts.isEpisode(id)) return
        val duration = p.duration.takeIf { it > 0 && it != C.TIME_UNSET } ?: 0
        Podcasts.savePosition(id, p.currentPosition, duration)
    }

    companion object {
        private const val SaveEveryMs = 5_000L
        private const val AlreadyMovedMs = 3_000L
        private const val MinResumeMs = 15_000L
        private const val EndSlackMs = 30_000L

        /** where to start an episode: where it was left, unless it was barely begun, played, or nearly done */
        internal fun resumePoint(episode: Podcasts.Episode): Long? {
            if (episode.played || episode.positionMs < MinResumeMs) return null
            if (episode.durationMs > 0 && episode.positionMs > episode.durationMs - EndSlackMs) return null
            // a few seconds back so you catch the sentence you stopped in
            return (episode.positionMs - RewindOnResumeMs).coerceAtLeast(0)
        }

        private const val RewindOnResumeMs = 3_000L
    }
}
