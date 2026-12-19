// the music video behind guess the song's answer: loaded in the background while everyone is still guessing,
// then kept lined up with the clip that's playing, so it's there the moment the answer shows and moves with the song

package com.mochyy.mochymusic.ui.screens.friends

import android.content.Context
import android.net.ConnectivityManager
import android.view.TextureView
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.lyrics.SongVideoMap
import com.mochyy.mochymusic.playback.MusicService
import com.mochyy.mochymusic.utils.AppProxy
import com.mochyy.mochymusic.utils.VideoStreams
import com.mochyy.mochymusic.utils.toVideoStreams
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import timber.log.Timber
import kotlin.math.abs

// how far apart picture and sound may drift before anything is done about it, and past which it jumps instead of easing
private const val InSyncMs = 70L
private const val JumpMs = 650L
// the picture shows only once it's this close to the sound, so it never fades in visibly off
private const val ShowWithinMs = 220L

internal class GuessVideoDeck(
    private val context: Context,
    private val scope: CoroutineScope,
    private val service: () -> MusicService?,
) {
    private var songId: String? = null
    private var videoId: String? = null
    private var streams: VideoStreams? = null
    // how the video's timeline sits against the song's, worked out by listening to both; until then they're taken as the same
    private var map: SongVideoMap? = null
    private var player: ExoPlayer? = null
    private var loadJob: Job? = null
    private var matchJob: Job? = null
    private var syncJob: Job? = null
    private var view: TextureView? = null

    /** true once the picture is playing and lined up with the sound, so the card can fade it in */
    val showing = mutableStateOf(false)
    /** the video's width over its height, for cropping it to the card */
    val aspect = mutableFloatStateOf(16f / 9f)
    /** a player is loaded for this round (the card mounts its picture view only then) */
    val loaded = mutableStateOf(false)

    private fun videoMsAt(songMs: Long): Long = map?.videoMsAt(songMs) ?: songMs

    /** starts loading [videoId] for the round of [songId], buffering from around where the clip plays */
    fun prepare(songId: String, videoId: String, clipStartMs: Long) {
        if (this.songId == songId && this.videoId == videoId) return
        reset()
        this.songId = songId
        this.videoId = videoId
        loadJob = scope.launch {
            val s = withContext(Dispatchers.IO) {
                runCatching { CatalogBackend.resolveVideoStreams(videoId).getOrNull()?.toVideoStreams() }.getOrNull()
            } ?: return@launch
            if (this@GuessVideoDeck.videoId != videoId) return@launch
            streams = s
            // light on mobile data, a bit sharper on wifi; h264 so every phone decodes it in hardware
            val metered = (context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager)?.isActiveNetworkMetered != false
            val track = s.trackFor(if (metered) 360 else 480) ?: return@launch
            val http = OkHttpDataSource.Factory(AppProxy.sharedClient).setDefaultRequestProperties(s.headers)
            // buffers most of the clip's stretch ahead while paused, so wherever the round ends the picture is already there
            val loadControl = DefaultLoadControl.Builder()
                .setBufferDurationsMs(20_000, 30_000, 400, 800)
                .build()
            val exo = ExoPlayer.Builder(context)
                .setLoadControl(loadControl)
                .setMediaSourceFactory(DefaultMediaSourceFactory(DefaultDataSource.Factory(context, http)))
                .build()
                .apply {
                    volume = 0f
                    setVideoScalingMode(C.VIDEO_SCALING_MODE_SCALE_TO_FIT_WITH_CROPPING)
                    repeatMode = Player.REPEAT_MODE_OFF
                    addListener(object : Player.Listener {
                        override fun onVideoSizeChanged(videoSize: VideoSize) {
                            if (videoSize.width > 0 && videoSize.height > 0) aspect.floatValue = videoSize.width * videoSize.pixelWidthHeightRatio / videoSize.height
                        }
                    })
                    val mime = track.mimeType.substringBefore(';').ifBlank { MimeTypes.VIDEO_MP4 }
                    setMediaItem(MediaItem.Builder().setUri(track.url).setMimeType(mime).build(), videoMsAt(clipStartMs).coerceAtLeast(0L))
                    playWhenReady = false
                    prepare()
                }
            player = exo
            view?.let { exo.setVideoTextureView(it) }
            loaded.value = true
        }
        // listening to both takes a while, so it starts right away; a game round is usually long enough for it
        val sid = songId
        if (videoId != sid) matchJob = scope.launch {
            val found = runCatching { withTimeoutOrNull(40_000L) { service()?.matchSongToVideo(sid, videoId) } }
                .onFailure { Timber.w(it, "Couldn't line up the guess video") }.getOrNull()
            if (this@GuessVideoDeck.videoId == videoId && found != null) map = found
        }
    }

    /** the answer is showing: plays the picture and keeps it on the clip's beat, read from [audioMs] */
    fun start(audioMs: () -> Long?) {
        if (syncJob?.isActive == true) return
        syncJob = scope.launch {
            var lastMapped: SongVideoMap? = null
            while (isActive) {
                val exo = player
                val song = audioMs()
                if (exo == null || song == null || exo.playbackState == Player.STATE_IDLE) {
                    delay(80)
                    continue
                }
                val want = videoMsAt(song)
                if (want < 0 || (exo.duration != C.TIME_UNSET && want > exo.duration)) {
                    // the song is somewhere the video doesn't cover (a long outro, a short video): no picture beats a wrong one
                    showing.value = false
                    exo.playWhenReady = false
                    delay(300)
                    continue
                }
                if (!exo.playWhenReady || map !== lastMapped) {
                    lastMapped = map
                    // a beat ahead, so it lands in step once the decoder catches up
                    exo.seekTo(want + 120L)
                    exo.playWhenReady = true
                    delay(120)
                    continue
                }
                val ahead = exo.currentPosition - want
                when {
                    exo.playbackState == Player.STATE_BUFFERING -> Unit
                    abs(ahead) > JumpMs -> {
                        exo.seekTo(want + 150L)
                        showing.value = false
                    }
                    // a small drift is eased out by running the picture a touch faster or slower, which nobody sees
                    abs(ahead) > InSyncMs -> exo.playbackParameters = PlaybackParameters((1f - ahead / 1000f).coerceIn(0.9f, 1.1f))
                    else -> if (exo.playbackParameters.speed != 1f) exo.playbackParameters = PlaybackParameters.DEFAULT
                }
                if (exo.isPlaying && abs(ahead) < ShowWithinMs) showing.value = true
                delay(if (showing.value) 250 else 90)
            }
        }
    }

    /** the card's picture view; the player draws into whichever view is attached */
    fun attach(textureView: TextureView) {
        view = textureView
        player?.setVideoTextureView(textureView)
    }

    fun detach(textureView: TextureView) {
        if (view !== textureView) return
        player?.clearVideoTextureView(textureView)
        view = null
    }

    /** the round's over: drops this video and anything still loading for it */
    fun reset() {
        loadJob?.cancel()
        matchJob?.cancel()
        syncJob?.cancel()
        loadJob = null
        matchJob = null
        syncJob = null
        player?.release()
        player = null
        streams = null
        map = null
        songId = null
        videoId = null
        showing.value = false
        loaded.value = false
    }

    fun release() = reset()
}
