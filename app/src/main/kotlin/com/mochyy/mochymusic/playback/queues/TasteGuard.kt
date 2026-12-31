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
        // songs already in the queue, under every name they go by
        queued: Set<String> = emptySet(),
        allowed: (MediaItem) -> Boolean = { true },
    ): List<MediaItem> = withContext(Dispatchers.IO) {
        val names = starts.flatMapTo(HashSet()) { start -> start.artists.map { it.name } }
        withTimeoutOrNull(Patience) { checked(context, stations, starts, names, wide, queued, allowed) }
            // too slow a connection to ask anyone: what's known already has to do
            ?: ArtistGenres.load(context).let { genres ->
                val worlds = starts.mapNotNullTo(HashSet()) { familyOf(it, genres) }
                val memory = VibeMemory.snapshot()
                blend(stations, names, emptySet()) { item ->
                    if (TasteRules.clash(worlds, familyOf(item.metadata, genres)) || turnedAway(item, memory, genres) || keyOf(item) in queued) null else 0.0
                }
            }
    }

    // a station as it goes into the queue before it's been checked: what's known not to belong is out already and what surely fits leads, for whoever skips in the first seconds. it asks nobody, so nothing waits on it
    suspend fun opening(context: Context, station: List<MediaItem>, start: MediaMetadata): List<MediaItem> {
        val genres = ArtistGenres.load(context)
        val memory = VibeMemory.snapshot()
        val worlds = setOfNotNull(familyOf(start, genres))
        val names = start.artists.mapTo(HashSet()) { ArtistGenres.keyOf(it.name) }
        val left = station.filterNot { item ->
            TasteRules.clash(worlds, familyOf(item.metadata, genres)) || turnedAway(item, memory, genres) ||
                TasteRules.oddCopy(item.metadata?.title.orEmpty(), listOf(start.title))
        }
        return TasteRules.sureFirst(left) { item ->
            item.metadata?.artists.orEmpty().any { ArtistGenres.keyOf(it.name) in names } ||
                familyOf(item.metadata, genres)?.let { worlds.isNotEmpty() && TasteRules.fit(worlds, it, known = false) == TasteRules.Fit.Right } == true
        }
    }

    private suspend fun checked(
        context: Context,
        stations: List<List<MediaItem>>,
        starts: List<MediaMetadata>,
        names: Set<String>,
        wide: Boolean,
        queued: Set<String>,
        allowed: (MediaItem) -> Boolean,
    ): List<MediaItem> = coroutineScope {
        // the artists that fill the list speak for it
        val leads = starts.groupBy { ArtistGenres.keyOf(it.leadArtist()) }.filterKeys { it.isNotEmpty() }
            .values.sortedByDescending { it.size }.take(3).map { it.first() }
        val leadPages = leads.map { async { page(it) } }
        var genres = ArtistGenres.lookUp(context, leads.map { it.leadArtist() })
        val found = leadPages.awaitAll().filterNotNull()
        val ring = found.flatMap(::neighbours)
        val close = ring.mapTo(HashSet()) { it.title }
        var further: Set<String> = emptySet()
        var all = stations
        suspend fun ownStation() = found.firstOrNull()?.artist?.radioEndpoint?.let { radio ->
            CatalogBackend.next(radio).getOrNull()?.items?.map { it.toMediaItem() }?.filter(allowed)
        }.orEmpty()
        if (wide) all = all + listOf(ownStation())

        val skipped = ListeningSignals(context).recentSkips()
        val skippedIds = skipped.mapTo(HashSet()) { it.songId }
        val skippedArtists = skipped.flatMap { it.artists }.groupingBy { ArtistGenres.keyOf(it) }.eachCount().filterValues { it >= 3 }.keys
        val memory = VibeMemory.snapshot()
        val titles = starts.map { it.title }
        val mine = starts.mapTo(HashSet()) { TasteRules.songKey(it.title, it.artists.map { artist -> artist.name }) }

        fun vouched(item: MediaItem): Boolean {
            val by = item.metadata?.artists.orEmpty().map { ArtistGenres.keyOf(it.name) }
            return by.any { key -> names.any { ArtistGenres.keyOf(it) == key } || close.any { ArtistGenres.keyOf(it) == key } || key in further }
        }
        fun worlds(): Set<TasteRules.Family> {
            val known = starts.mapNotNullTo(HashSet()) { familyOf(it, genres) }
            if (known.isEmpty()) TasteRules.worldOf(all.flatten().distinctBy { it.mediaId }.map { familyOf(it.metadata, genres) })?.let(known::add)
            return known
        }

        fun lined(limit: Int): List<MediaItem> {
            val worlds = worlds()
            val seen = HashSet<String>()
            return blend(all, names, close, limit) { item ->
                val key = keyOf(item)
                val theirs = familyOf(item.metadata, genres)
                if (key in mine || key in queued || TasteRules.clash(worlds, theirs) || turnedAway(item, memory, genres)) return@blend null
                var fit = TasteRules.pull(worlds, theirs)
                if (theirs == null && !vouched(item)) fit -= 0.6
                val lead = ArtistGenres.keyOf(item.metadata?.leadArtist().orEmpty())
                if (lead in skippedArtists) fit -= 2.5
                fit -= (memory.skippedArtists[lead] ?: 0) * 1.2
                if (key in memory.heard) fit -= 4.0
                if (item.mediaId in skippedIds) fit -= 4.0
                if (TasteRules.oddCopy(item.metadata?.title.orEmpty(), titles)) fit -= 4.0
                fit
            }.filter { seen.add(keyOf(it)) }
        }
        fun sorted(): List<MediaItem> {
            val worlds = worlds()
            return TasteRules.pick(lined(Batch * 2), Enough) { item ->
                val twice = all.count { station -> station.any { it.mediaId == item.mediaId } } > 1
                val stale = keyOf(item) in memory.heard || item.mediaId in skippedIds || TasteRules.oddCopy(item.metadata?.title.orEmpty(), titles)
                val fit = TasteRules.fit(worlds, familyOf(item.metadata, genres), vouched(item) || twice)
                if (stale && fit == TasteRules.Fit.Right) TasteRules.Fit.Unsure else fit
            }
        }
        fun sure() = sorted().let { list -> list.count { vouched(it) || familyOf(it.metadata, genres) != null } }

        // the ones about to play that nobody speaks for get looked up, then everything is put in order again
        genres = ArtistGenres.lookUp(context, lined(Batch).filterNot(::vouched).mapNotNull { it.metadata?.leadArtist() }.distinct())
        if (sure() < Enough) {
            // not much here belongs, so ask further: the artist's own station, and who the artists beside them sit next to
            val station = if (wide) null else async { ownStation() }
            val pages = ring.distinctBy { it.id }.take(RingPages).map { artist -> async { page(artist.title, artist.id) } }
            further = pages.awaitAll().filterNotNull().flatMap(::neighbours).mapTo(HashSet()) { ArtistGenres.keyOf(it.title) }
            station?.await()?.let { all = all + listOf(it) }
        }
        sorted().take(Batch)
    }

    // what you skipped or turned away in this list doesn't come back in it
    private fun turnedAway(item: MediaItem, memory: VibeMemory.Snapshot, genres: Map<String, String>): Boolean =
        keyOf(item) in memory.skippedSongs ||
            ArtistGenres.keyOf(item.metadata?.leadArtist().orEmpty()) in memory.rejectedArtists ||
            familyOf(item.metadata, genres)?.let { it in memory.rejectedFamilies } == true

    fun keyOf(item: MediaItem): String =
        item.metadata?.let { TasteRules.songKey(it.title, it.artists.map { artist -> artist.name }) } ?: item.mediaId

    private fun neighbours(page: ArtistPage): List<ArtistItem> = page.sections.flatMap { it.items }.filterIsInstance<ArtistItem>()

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
        return page(artist.name, artist.id)
    }

    private suspend fun page(name: String, artistId: String?): ArtistPage? {
        val key = ArtistGenres.keyOf(name)
        pages[key]?.let { return it }
        val id = artistId?.takeIf { it.startsWith("UC") }
            ?: CatalogBackend.search(name, SearchFilter.FILTER_ARTIST).getOrNull()?.items
                ?.filterIsInstance<ArtistItem>()?.firstOrNull { it.title.equals(name, ignoreCase = true) }?.id
            ?: return null
        val page = CatalogBackend.artist(id).getOrNull() ?: return null
        if (pages.size >= KeptPages) pages.clear()
        pages[key] = page
        return page
    }

    private fun MediaMetadata.leadArtist(): String = artists.firstOrNull()?.name.orEmpty()

    private const val Patience = 12_000L
    private const val Batch = 25
    private const val Enough = 10
    private const val RingPages = 4
    private const val KeptPages = 20
}
