// checks what autoplay is about to line up against the songs it follows: youtube pads the station of a song it knows little about with whatever else comes from the same place, church music after trinibad for one. genres are only known with a metadata pack in, the artists close to the first ones always are

package com.mochyy.mochymusic.playback.queues

import android.content.Context
import androidx.media3.common.MediaItem
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.extensions.metadata
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.module.catalog.ArtistItem
import com.mochyy.mochymusic.module.catalog.ArtistPage
import com.mochyy.mochymusic.module.catalog.SearchFilter
import com.mochyy.mochymusic.utils.ArtistGenres
import com.mochyy.mochymusic.viewmodels.ListeningSignals
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.ConcurrentHashMap

object TasteGuard {
    private val pages = ConcurrentHashMap<String, ArtistPage>()

    // these stations put together, best fit for [starts] first and what doesn't belong left out. [wide] adds the artist's own station
    suspend fun line(
        context: Context,
        stations: List<List<MediaItem>>,
        starts: List<MediaMetadata>,
        wide: Boolean = false,
        allowed: (MediaItem) -> Boolean = { true },
    ): List<MediaItem> = withContext(Dispatchers.IO) {
        val names = starts.flatMapTo(HashSet()) { start -> start.artists.map { it.name } }
        withTimeoutOrNull(Patience) { checked(context, stations, starts, names, wide, allowed) }
            // too slow a connection to ask anyone: what's known already has to do
            ?: ArtistGenres.load(context).let { genres ->
                val worlds = starts.mapNotNullTo(HashSet()) { familyOf(it, genres) }
                blend(stations, names, emptySet()) { item -> if (TasteRules.clash(worlds, familyOf(item.metadata, genres))) null else 0.0 }
            }
    }

    private suspend fun checked(
        context: Context,
        stations: List<List<MediaItem>>,
        starts: List<MediaMetadata>,
        names: Set<String>,
        wide: Boolean,
        allowed: (MediaItem) -> Boolean,
    ): List<MediaItem> = coroutineScope {
        // the artists that fill the list speak for it
        val leads = starts.groupBy { ArtistGenres.keyOf(it.leadArtist()) }.filterKeys { it.isNotEmpty() }
            .values.sortedByDescending { it.size }.take(3).map { it.first() }
        val leadPages = leads.map { async { page(it) } }
        var genres = ArtistGenres.lookUp(context, leads.map { it.leadArtist() })
        val found = leadPages.awaitAll().filterNotNull()
        val close = found.flatMapTo(HashSet()) { page ->
            page.sections.flatMap { it.items }.filterIsInstance<ArtistItem>().map { it.title }
        }
        val own = if (!wide) null else found.firstOrNull()?.artist?.radioEndpoint?.let { radio ->
            CatalogBackend.next(radio).getOrNull()?.items?.map { it.toMediaItem() }?.filter(allowed)
        }
        val all = stations + listOfNotNull(own)
        val skipped = ListeningSignals(context).recentSkips().flatMap { it.artists }.groupingBy { ArtistGenres.keyOf(it) }.eachCount()
            .filterValues { it >= 3 }.keys
        val speaks = (names + close).mapTo(HashSet(), ArtistGenres::keyOf)
        fun vouched(item: MediaItem) = item.metadata?.artists.orEmpty().any { ArtistGenres.keyOf(it.name) in speaks }

        fun lined(limit: Int): List<MediaItem> {
            val worlds = starts.mapNotNullTo(HashSet()) { familyOf(it, genres) }
            if (worlds.isEmpty()) TasteRules.worldOf(all.flatten().distinctBy { it.mediaId }.map { familyOf(it.metadata, genres) })?.let(worlds::add)
            return blend(all, names, close, limit) { item ->
                val theirs = familyOf(item.metadata, genres)
                if (TasteRules.clash(worlds, theirs)) return@blend null
                var fit = TasteRules.pull(worlds, theirs)
                if (theirs == null && !vouched(item)) fit -= 0.6
                if (ArtistGenres.keyOf(item.metadata?.leadArtist().orEmpty()) in skipped) fit -= 2.5
                fit
            }
        }
        // the ones about to play that nobody speaks for get looked up, then everything is put in order again
        val strangers = lined(Batch).filterNot(::vouched).mapNotNull { it.metadata?.leadArtist() }.distinct()
        genres = ArtistGenres.lookUp(context, strangers)
        val picks = lined(Batch * 2)
        // enough to go on: the ones nobody could say anything about stay out altogether
        val sure = picks.filter { item ->
            vouched(item) || familyOf(item.metadata, genres) != null || all.count { station -> station.any { it.mediaId == item.mediaId } } > 1
        }
        (if (sure.size >= Enough) sure else picks).take(Batch)
    }

    private fun blend(stations: List<List<MediaItem>>, artists: Set<String>, close: Set<String>, limit: Int = Batch, fit: (MediaItem) -> Double?) =
        AutoplayPicks.blend(
            stations, artists, limit,
            idOf = { it.mediaId },
            artistsOf = { item -> item.metadata?.artists.orEmpty().map { it.name } },
            close = close,
            fit = fit,
        )

    fun familyOf(song: MediaMetadata?, genres: Map<String, String>): TasteRules.Family? = song?.let {
        TasteRules.marked(it.title, it.artists.map { artist -> artist.name }, it.album?.title)
            ?: TasteRules.family(genres[ArtistGenres.keyOf(it.leadArtist())])
    }

    // only ever the page of the artist by exactly this name, somebody else's would be worse than none
    private suspend fun page(song: MediaMetadata): ArtistPage? {
        val artist = song.artists.firstOrNull() ?: return null
        val key = ArtistGenres.keyOf(artist.name)
        pages[key]?.let { return it }
        val id = artist.id?.takeIf { it.startsWith("UC") }
            ?: CatalogBackend.search(artist.name, SearchFilter.FILTER_ARTIST).getOrNull()?.items
                ?.filterIsInstance<ArtistItem>()?.firstOrNull { it.title.equals(artist.name, ignoreCase = true) }?.id
            ?: return null
        val page = CatalogBackend.artist(id).getOrNull() ?: return null
        if (pages.size >= KeptPages) pages.clear()
        pages[key] = page
        return page
    }

    private fun MediaMetadata.leadArtist(): String = artists.firstOrNull()?.name.orEmpty()

    private const val Patience = 12_000L
    private const val Batch = 25
    private const val Enough = 12
    private const val KeptPages = 20
}
