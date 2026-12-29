// asks for a song's moving cover: apple music, spotify and the community list from here, the installed packs beside them, in the
// order picked in settings

package com.mochyy.mochymusic.canvas

import android.content.Context
import com.mochyy.mochymusic.backend.CanvasBackend
import com.mochyy.mochymusic.module.TrackQuery
import com.mochyy.mochymusic.module.catalog.CanvasArtwork
import com.mochyy.mochymusic.modules.graph.SlotItems
import com.mochyy.mochymusic.utils.OfflineMode
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.withTimeoutOrNull
import timber.log.Timber

internal object CanvasFinder {
    /** the hand-made list has no row in the app graph, it's only asked once everything else came up empty */
    const val Community = "community"

    private const val SourceMs = 20_000L
    // the first song after a start waits for spotify's page to open
    private const val SpotifyMs = 45_000L
    private const val PackTurnMs = 5_000L

    /** [sure] is false when a source never got to answer, so "none" may not be true */
    class Answer(val artwork: CanvasArtwork?, val sure: Boolean)

    suspend fun find(context: Context, track: TrackQuery, order: List<String>, storefront: String, community: Boolean = true): Answer {
        if (OfflineMode.isOn || order.isEmpty()) return Answer(null, sure = false)
        // apart from the caller: a pack that won't stop when told to mustn't hold up a cover already found
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        try {
            val pack = scope.async { CanvasBackend.askForCanvas(track, order, SlotItems.CanvasSpotify in order, storefront) }
            val list = if (community) scope.async { ask(context, Community, track, storefront) } else null
            return choose(
                order = order,
                ask = { source -> ask(context, source, track, storefront) },
                pack = { last -> pack.answer(if (last) SourceMs else PackTurnMs) },
                community = { if (list == null) CanvasSay.None else withTimeoutOrNull(SourceMs) { list.await() } },
            )
        } finally {
            scope.cancel()
        }
    }

    private suspend fun Deferred<CanvasBackend.CanvasAnswer>.answer(patience: Long): CanvasBackend.CanvasAnswer? = withTimeoutOrNull(patience) { await() }

    /** the first cover down the [order]; the packs' turn is tidal's, which only they have, or else after the last one */
    internal suspend fun choose(
        order: List<String>,
        ask: suspend (source: String) -> CanvasSay,
        pack: suspend (last: Boolean) -> CanvasBackend.CanvasAnswer?,
        community: suspend () -> CanvasSay?,
    ): Answer {
        var sure = true
        for (source in order) {
            if (source == SlotItems.CanvasTidal) {
                pack(false)?.artwork?.let { return Answer(it, sure = true) }
                continue
            }
            val say = ask(source)
            say.artwork?.let { return Answer(it, sure = true) }
            // not being signed in won't change by asking again
            if (say.trouble != null && say.trouble != CanvasTrouble.SignedOut) sure = false
        }
        val rest = pack(true)
        rest?.artwork?.let { return Answer(it, sure = true) }
        val list = community()
        list?.artwork?.let { return Answer(it, sure = true) }
        // no pack installed isn't a source that broke
        if (rest == null || (!rest.sure && CanvasBackend.providers.isNotEmpty()) || list == null || list.trouble != null) sure = false
        return Answer(null, sure)
    }

    /** one source on its own; never throws, and says so when it couldn't look */
    suspend fun ask(context: Context, source: String, track: TrackQuery, storefront: String): CanvasSay {
        val artist = track.artists.firstOrNull().orEmpty()
        val patience = if (source == SlotItems.CanvasSpotify) SpotifyMs else SourceMs
        return try {
            withTimeoutOrNull(patience) {
                CanvasSay(
                    when (source) {
                        SlotItems.CanvasApple -> runInterruptible(Dispatchers.IO) { AppleMotion.find(track.title, artist, track.album, track.durationMs, storefront) }
                        SlotItems.CanvasSpotify -> SpotifyLoops.find(context, track.title, artist)
                        Community -> runInterruptible(Dispatchers.IO) { CommunityLoops.find(track.title, artist) }
                        else -> null
                    },
                )
            } ?: CanvasSay(null, CanvasTrouble.NoAnswer)
        } catch (e: CancellationException) {
            throw e
        } catch (e: SpotifyLoginException) {
            CanvasSay(null, e.trouble)
        } catch (e: CanvasWebException) {
            Timber.tag("Canvas").w("%s answered %d", source, e.code)
            CanvasSay(null, CanvasTrouble.NoAnswer, e.code.takeIf { it > 0 })
        } catch (e: Exception) {
            // only the kind of error: its words can carry an address
            Timber.tag("Canvas").w("%s broke: %s", source, e.javaClass.simpleName)
            CanvasSay(null, CanvasTrouble.NoAnswer)
        }
    }
}
