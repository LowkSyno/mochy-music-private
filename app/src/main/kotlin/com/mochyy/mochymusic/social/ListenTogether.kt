// listen together: one phone hosts a room, everyone who joins with its code hears the same song at the same moment.
// the host sends what's playing and where it is over a supabase broadcast channel; guests follow along and
// jump back in line whenever they drift more than a moment apart

package com.mochyy.mochymusic.social

import android.content.Context
import androidx.media3.common.Player
import com.mochyy.mochymusic.extensions.currentMetadata
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.playback.MusicService
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import io.github.jan.supabase.realtime.RealtimeChannel
import io.github.jan.supabase.realtime.broadcast
import io.github.jan.supabase.realtime.broadcastFlow
import io.github.jan.supabase.realtime.channel
import io.github.jan.supabase.realtime.realtime
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import timber.log.Timber
import java.lang.ref.WeakReference
import kotlin.math.abs

/** what the host is playing, sent to the room */
@Serializable
data class JamState(
    val songId: String,
    val title: String,
    val artist: String,
    val artwork: String? = null,
    val durationSec: Int = -1,
    val positionMs: Long,
    val playing: Boolean,
    /** the host's clock when this was sent, so a guest can work out where the song is by now */
    val sentAt: Long,
    val hostName: String = "",
)

/** a guest saying it's here, so the host answers right away and can count who's listening */
@Serializable
data class JamHello(val userId: String, val name: String = "")

/** the room you're in, for the friends tab and the player */
data class JamSession(
    val code: String,
    val hosting: Boolean,
    val hostName: String = "",
    val listeners: Int = 0,
    val nowPlaying: JamState? = null,
)

// a guest more than this far off jumps to the host's spot; less than this sounds the same and isn't worth a skip
private const val DriftMs = 1_500L
// the host repeats itself this often, so a guest who missed a message or joined late catches up
private const val HostRepeatMs = 5_000L
// a guest says hi this often; one quiet for longer has left
private const val HelloEveryMs = 20_000L
private const val HelloForgetMs = 50_000L
private const val RoomLetters = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

object ListenTogether {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var service = WeakReference<MusicService>(null)
    private var channel: RealtimeChannel? = null
    private var loop: Job? = null
    private val guestsSeen = HashMap<String, Long>()

    private val _session = MutableStateFlow<JamSession?>(null)
    val session: StateFlow<JamSession?> = _session

    /** the player service checks in when it starts, so the room can drive (or read) the player */
    fun bind(musicService: MusicService) {
        service = WeakReference(musicService)
    }

    fun hostingCode(): String? = _session.value?.takeIf { it.hosting }?.code

    /** a guest follows the host, so its own "start at the best part" and similar jumps stay out of the way */
    fun isGuest(): Boolean = _session.value?.hosting == false

    private fun myName(): String = (Social.state.value as? SocialState.Ready)?.me?.let { it.displayName.ifBlank { it.username } }.orEmpty()

    /** starts a room with you as the host; returns the code to share, or null when it couldn't */
    suspend fun host(context: Context): String? {
        val client = Social.client() ?: return null
        leave()
        val code = (1..6).map { RoomLetters.random() }.joinToString("")
        return runCatching {
            val ch = client.channel("jam-$code") { broadcast { receiveOwnBroadcasts = false } }
            ch.broadcastFlow<JamHello>(event = "hello").onEach { hello ->
                guestsSeen[hello.userId] = System.currentTimeMillis()
                countGuests()
                sendState()
            }.launchIn(scope)
            ch.subscribe(blockUntilSubscribed = true)
            channel = ch
            _session.value = JamSession(code, hosting = true, hostName = myName())
            loop = scope.launch {
                while (isActive) {
                    delay(HostRepeatMs)
                    countGuests()
                    sendState()
                }
            }
            sendState()
            Social.republish(context)
            code
        }.onFailure { Timber.w(it, "Couldn't start listen together") }.getOrNull()
    }

    /** joins someone's room by its code (or a replay://jam/CODE link); null when it worked, else what went wrong */
    suspend fun join(context: Context, input: String): String? {
        val client = Social.client() ?: return "Friends isn't connected yet"
        val code = input.trim().substringAfterLast('/').uppercase()
        if (code.length < 4) return "That code looks off"
        leave()
        val me = Social.myId() ?: return "Not signed in"
        return runCatching {
            val ch = client.channel("jam-$code") { broadcast { receiveOwnBroadcasts = false } }
            ch.broadcastFlow<JamState>(event = "state").onEach { state -> follow(state) }.launchIn(scope)
            ch.broadcastFlow<JamHello>(event = "bye").onEach {
                leave()
                com.mochyy.mochymusic.ui.component.TopToaster.show("The host ended the room", iconRes = com.mochyy.mochymusic.R.drawable.group)
            }.launchIn(scope)
            ch.subscribe(blockUntilSubscribed = true)
            channel = ch
            _session.value = JamSession(code, hosting = false)
            loop = scope.launch {
                while (isActive) {
                    runCatching { ch.broadcast(event = "hello", message = JamHello(me, myName())) }
                    delay(HelloEveryMs)
                }
            }
            null
        }.getOrElse {
            Timber.w(it, "Couldn't join listen together")
            "Couldn't join, try again"
        }
    }

    /** leaves the room; a host closing it sends everyone home */
    fun leave() {
        val ch = channel ?: run { _session.value = null; return }
        val wasHosting = _session.value?.hosting == true
        channel = null
        loop?.cancel()
        loop = null
        guestsSeen.clear()
        _session.value = null
        val ctx = service.get()
        scope.launch {
            if (wasHosting) runCatching { ch.broadcast(event = "bye", message = JamHello(Social.myId().orEmpty())) }
            runCatching { Social.client()?.realtime?.removeChannel(ch) }
            if (wasHosting && ctx != null) Social.republish(ctx)
        }
    }

    /** the player service calls this whenever the song, play/pause or position changes */
    fun playerChanged() {
        if (_session.value?.hosting == true) scope.launch { sendState() }
    }

    private fun countGuests() {
        val now = System.currentTimeMillis()
        guestsSeen.entries.removeAll { now - it.value > HelloForgetMs }
        _session.value = _session.value?.copy(listeners = guestsSeen.size)
    }

    private suspend fun sendState() {
        val ch = channel ?: return
        val player = service.get()?.player ?: return
        val state = withContext(Dispatchers.Main) {
            val meta = player.currentMetadata ?: return@withContext null
            JamState(
                songId = meta.id,
                title = meta.title,
                artist = meta.artists.joinToString { it.name },
                artwork = meta.thumbnailUrl,
                durationSec = meta.duration,
                positionMs = player.currentPosition,
                playing = player.playWhenReady && player.playbackState != Player.STATE_ENDED,
                sentAt = System.currentTimeMillis(),
                hostName = myName(),
            )
        } ?: return
        _session.value = _session.value?.copy(nowPlaying = state)
        runCatching { ch.broadcast(event = "state", message = state) }
            .onFailure { Timber.w(it, "Listen together message didn't go out") }
    }

    // a guest lines its player up with what the host just said
    private fun follow(state: JamState) {
        _session.value = _session.value?.copy(hostName = state.hostName, nowPlaying = state)
        val svc = service.get() ?: return
        val player = svc.player
        val target = state.positionMs + if (state.playing) (System.currentTimeMillis() - state.sentAt).coerceIn(0, 10_000) else 0
        if (player.currentMetadata?.id != state.songId) {
            val meta = MediaMetadata(
                id = state.songId,
                title = state.title,
                artists = listOf(MediaMetadata.Artist(null, state.artist)),
                duration = state.durationSec,
                thumbnailUrl = state.artwork,
            )
            svc.playQueue(YouTubeQueue(WatchEndpoint(videoId = state.songId), meta), playWhenReady = state.playing)
            // the new song is still loading; the host's next message (a few seconds away) lines up the spot
            return
        }
        if (abs(player.currentPosition - target) > DriftMs) player.seekTo(target)
        if (player.playWhenReady != state.playing) player.playWhenReady = state.playing
    }
}
