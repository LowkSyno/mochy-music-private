// "why isn't it moving?": goes through everything a moving cover needs for one song, the way the player does, and says where it stops

package com.mochyy.mochymusic.canvas

import android.content.Context
import com.mochyy.mochymusic.backend.CanvasBackend
import com.mochyy.mochymusic.constants.CanvasThumbnailAnimationKey
import com.mochyy.mochymusic.constants.CanvasWifiOnlyKey
import com.mochyy.mochymusic.module.TrackQuery
import com.mochyy.mochymusic.modules.graph.AppRoutes
import com.mochyy.mochymusic.modules.graph.Slot
import com.mochyy.mochymusic.modules.graph.SlotItems
import com.mochyy.mochymusic.ui.player.CanvasArtworkPlaybackCache
import com.mochyy.mochymusic.ui.player.CanvasPlays
import com.mochyy.mochymusic.ui.player.canvasSources
import com.mochyy.mochymusic.ui.player.lookUpVideo
import com.mochyy.mochymusic.ui.player.normalizeCanvasArtistName
import com.mochyy.mochymusic.ui.player.normalizeCanvasSongTitle
import com.mochyy.mochymusic.ui.player.originalSongTitle
import com.mochyy.mochymusic.utils.DataSaver
import com.mochyy.mochymusic.utils.OfflineMode
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import com.mochyy.mochymusic.utils.onCostlyNetwork
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** what gets looked at, in the order it's listed */
internal enum class MovingPart { Covers, Offline, Connection, Saver, Apple, Tidal, Spotify, Community, Video, Player }

internal enum class MovingState { Asking, Good, Empty, Blocked }

/** a one-tap way out of what's in the way */
internal enum class MovingFix { CoversOn, UseMobile, SpotifyLogin, SpotifyOn }

internal class MovingLine(val part: MovingPart, val state: MovingState, val trouble: CanvasTrouble? = null, val code: Int? = null, val fix: MovingFix? = null)

/** what the phone and the settings say, before any source is asked */
internal class MovingSetup(
    val covers: Boolean,
    val offline: Boolean,
    val costly: Boolean,
    val wifiOnly: Boolean,
    val saver: Boolean,
)

internal object MovingCheck {
    private const val PackMs = 20_000L
    private const val VideoMs = 25_000L

    internal fun setup(context: Context): MovingSetup = MovingSetup(
        covers = context.dataStore.get(CanvasThumbnailAnimationKey, true) && AppRoutes.isLive(Slot.Canvas),
        offline = OfflineMode.isOn,
        costly = context.onCostlyNetwork(),
        wifiOnly = context.dataStore.get(CanvasWifiOnlyKey, true),
        saver = DataSaver.isActive(context),
    )

    internal fun linesOf(setup: MovingSetup): List<MovingLine> = buildList {
        add(if (setup.covers) MovingLine(MovingPart.Covers, MovingState.Good) else MovingLine(MovingPart.Covers, MovingState.Blocked, fix = MovingFix.CoversOn))
        if (setup.offline) add(MovingLine(MovingPart.Offline, MovingState.Blocked))
        val blocked = setup.costly && setup.wifiOnly
        add(MovingLine(MovingPart.Connection, if (blocked) MovingState.Blocked else MovingState.Good, fix = MovingFix.UseMobile.takeIf { blocked }))
        if (setup.saver) add(MovingLine(MovingPart.Saver, MovingState.Blocked))
    }

    /** [onLine] hears each part as soon as it's known, first as being asked and then with its answer */
    suspend fun run(context: Context, mediaId: String, title: String, artist: String, durationSec: Int?, isVideoSong: Boolean, onLine: (MovingLine) -> Unit) = coroutineScope {
        val setup = setup(context)
        linesOf(setup).forEach(onLine)
        // a cover can be found and still not play on this phone
        CanvasArtworkPlaybackCache.get(mediaId)?.let { onLine(playerLine(listOfNotNull(it.tallUrl, it.preferredAnimationUrl).mapNotNull(CanvasPlays::of))) }
        if (setup.offline) return@coroutineScope
        val track = TrackQuery(
            title = originalSongTitle(normalizeCanvasSongTitle(title)),
            artists = listOf(normalizeCanvasArtistName(artist)),
            album = null,
            durationMs = durationSec?.times(1000L),
        )
        val on = canvasSources(context)
        fun ask(part: MovingPart, look: suspend () -> MovingLine) {
            onLine(MovingLine(part, MovingState.Asking))
            launch { onLine(look()) }
        }
        if (SlotItems.CanvasApple in on) ask(MovingPart.Apple) { CanvasFinder.ask(context, SlotItems.CanvasApple, track, "us").lineFor(MovingPart.Apple) }
        if (SlotItems.CanvasTidal in on && CanvasBackend.providers.isNotEmpty()) ask(MovingPart.Tidal) {
            val said = withTimeoutOrNull(PackMs) { CanvasBackend.askForCanvas(track, listOf(SlotItems.CanvasTidal), false, "us") }
            CanvasSay(said?.artwork, if (said == null || !said.sure) CanvasTrouble.NoAnswer else null).lineFor(MovingPart.Tidal)
        }
        when {
            !SpotifyLogin.isSignedIn(context) -> onLine(MovingLine(MovingPart.Spotify, MovingState.Blocked, CanvasTrouble.SignedOut, fix = MovingFix.SpotifyLogin))
            SlotItems.CanvasSpotify !in on -> onLine(MovingLine(MovingPart.Spotify, MovingState.Blocked, fix = MovingFix.SpotifyOn))
            else -> ask(MovingPart.Spotify) { CanvasFinder.ask(context, SlotItems.CanvasSpotify, track, "us").lineFor(MovingPart.Spotify) }
        }
        ask(MovingPart.Community) { CanvasFinder.ask(context, CanvasFinder.Community, track, "us").lineFor(MovingPart.Community) }
        ask(MovingPart.Video) {
            val found = try {
                withTimeoutOrNull(VideoMs) { lookUpVideo(mediaId, title, artist, isVideoSong) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                null
            }
            MovingLine(MovingPart.Video, if (found != null) MovingState.Good else MovingState.Empty)
        }
    }

    /** [plays] is how each cut of the found cover went; nothing yet when the player hasn't tried one */
    internal fun playerLine(plays: List<Int>): MovingLine = when {
        plays.isEmpty() -> MovingLine(MovingPart.Player, MovingState.Empty)
        plays.any { it == 0 } -> MovingLine(MovingPart.Player, MovingState.Good)
        else -> MovingLine(MovingPart.Player, MovingState.Blocked, CanvasTrouble.NoAnswer, plays.first())
    }

    internal fun CanvasSay.lineFor(part: MovingPart): MovingLine = when {
        artwork != null -> MovingLine(part, MovingState.Good)
        trouble == null -> MovingLine(part, MovingState.Empty)
        else -> MovingLine(part, MovingState.Blocked, trouble, code, MovingFix.SpotifyLogin.takeIf { trouble == CanvasTrouble.SignedOut || trouble == CanvasTrouble.LoginExpired })
    }
}
