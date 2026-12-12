// starting podcast episodes from anywhere (a show page, home, the library, a friend's send), always as episodes so they get podcast mode

package com.mochyy.mochymusic.ui.screens.podcast

import androidx.media3.common.MediaItem
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.playback.PlayerConnection
import com.mochyy.mochymusic.playback.queues.ListQueue
import com.mochyy.mochymusic.podcasts.PodcastEpisode
import com.mochyy.mochymusic.podcasts.PodcastShow
import com.mochyy.mochymusic.podcasts.Podcasts

/** a queue holds this many episodes from the one tapped on, older ones after it */
internal const val PodcastQueueMax = 50

/** the episode as the player sees it: the show stands in for the artist (it has no artist page, so no id) and its square cover for the art */
internal fun Podcasts.Episode.toMediaItem(): MediaItem = MediaMetadata(
    id = id,
    title = title,
    artists = listOf(MediaMetadata.Artist(id = null, name = showTitle)),
    duration = (durationMs / 1000).toInt().takeIf { it > 0 } ?: -1,
    thumbnailUrl = cover ?: thumbnail,
).toMediaItem()

internal fun Podcasts.Episode.show(): PodcastShow = PodcastShow(id = showId.orEmpty(), title = showTitle, thumbnail = cover)

/** plays episodes already known to [Podcasts], from [startAtMs] when a chapter was picked */
internal fun playKnownEpisodes(
    connection: PlayerConnection,
    title: String,
    ids: List<String>,
    startIndex: Int = 0,
    startAtMs: Long? = null,
) {
    val episodes = ids.mapNotNull { Podcasts.episode(it) }
    if (episodes.isEmpty()) return
    val start = startIndex.coerceIn(0, episodes.lastIndex)
    val first = episodes[start]
    // already on: a chapter just moves within it
    if (connection.mediaMetadata.value?.id == first.id) {
        if (startAtMs != null) connection.player.seekTo(startAtMs) else connection.togglePlayPause()
        return
    }
    if (startAtMs != null) Podcasts.startExactly(first.id)
    connection.playQueue(
        ListQueue(
            title = title,
            items = episodes.map { it.toMediaItem() },
            startIndex = start,
            position = startAtMs ?: 0L,
        ),
    )
}

/** plays a show's episodes from the one at [index] on, marking them as episodes first so podcast mode is on from the first second */
internal fun playShowEpisodes(
    connection: PlayerConnection,
    show: PodcastShow,
    episodes: List<PodcastEpisode>,
    index: Int,
    startAtMs: Long? = null,
) {
    val list = episodes.drop(index).take(PodcastQueueMax)
    if (list.isEmpty()) return
    Podcasts.remember(show, list)
    playKnownEpisodes(connection, show.title, list.map { it.videoId }, 0, startAtMs)
}

/** a followed show's recent episode, from home or the library */
internal fun playFresh(connection: PlayerConnection, show: PodcastShow, fresh: Podcasts.Fresh) {
    Podcasts.remember(
        show,
        listOf(PodcastEpisode(fresh.id, fresh.title, fresh.thumbnail, null, null, fresh.durationSec, fresh.chapters)),
    )
    playKnownEpisodes(connection, show.title, listOf(fresh.id))
}

/** episode thumbnails are youtube video stills; the share link opens the episode itself */
internal fun episodeLink(id: String): String = "https://music.youtube.com/watch?v=$id"
