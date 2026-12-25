// WhatsHot.kt
// home's "What's hot": not one chart for everybody, but what's big right now around the artists you play. for each of
// your top artists it looks up what's ranked highest of theirs today and their newest release, and checks the charts for
// them and for artists like them. worked out on the phone; the only things asked for are public artist pages.
// the iphone app has the same thing in WhatsHot.swift

package com.mochyy.mochymusic.viewmodels

import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.db.MusicDatabase
import com.mochyy.mochymusic.module.catalog.AlbumItem
import com.mochyy.mochymusic.module.catalog.ArtistItem
import com.mochyy.mochymusic.module.catalog.ArtistPage
import com.mochyy.mochymusic.module.catalog.ChartsPage
import com.mochyy.mochymusic.module.catalog.PlaylistItem
import com.mochyy.mochymusic.module.catalog.SearchFilter
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.playback.queues.TasteRules
import com.mochyy.mochymusic.utils.ListeningGenres
import com.mochyy.mochymusic.utils.NotRecommended
import com.mochyy.mochymusic.utils.SongVersions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.Serializable
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit
import kotlin.math.exp
import kotlin.random.Random

@Serializable
data class HotPick(
    val song: SongItem,
    val kind: Kind,
    /** "New from …", "#3 on the charts", "…'s biggest right now" */
    val why: String,
) {
    enum class Kind { Fresh, Chart, Top }
}

/** one of the artists you play most; [fresh] when they put something out this year that's in the picks */
@Serializable
data class HotStar(val artist: ArtistItem, val fresh: Boolean)

@Serializable
data class HotShelf(
    val picks: List<HotPick>,
    val stars: List<HotStar>,
    /** true once there was something of yours to go by; before that it's the plain charts */
    val personal: Boolean,
    val from: String,
    val at: Long,
    /** the artists you play and the ones close to them, lowercased: youtube's own rows are measured against it */
    val circle: List<String> = emptyList(),
)

class WhatsHotFinder(
    private val database: MusicDatabase,
    private val artistPage: suspend (String) -> ArtistPage?,
) {
    private class Favourite(val name: String, val id: String?, val weight: Double)

    // every artist you play, set by [favourites]
    private var playedArtists: List<String> = emptyList()

    private class Scored(val pick: HotPick, var score: Double, val artist: String)

    /** a new shelf, or null when the one there is still good (or nothing could be reached) */
    suspend fun find(
        old: HotShelf?,
        force: Boolean,
        allowed: (SongItem) -> Boolean,
    ): HotShelf? = coroutineScope {
        val favourites = favourites()
        val from = favourites.map { it.name.lowercase() }.sorted().joinToString(",")
        val now = System.currentTimeMillis()
        if (!force && old != null && old.picks.isNotEmpty() && (old.circle.isNotEmpty() || !old.personal)) {
            val age = now - old.at
            // a new favourite counts after half an hour; otherwise it's looked up again every four hours
            if (age in 0..FourHours && (from == old.from || age < HalfHour)) return@coroutineScope null
        }

        val charting = async(Dispatchers.IO) { charts() }
        val pages = favourites.map { favourite ->
            async(Dispatchers.IO) {
                val id = favourite.id
                    ?: CatalogBackend.search(favourite.name, SearchFilter.FILTER_ARTIST).getOrNull()?.items
                        ?.filterIsInstance<ArtistItem>()?.firstOrNull { it.title.equals(favourite.name, ignoreCase = true) }?.id
                    ?: return@async null
                artistPage(id)?.let { favourite to it }
            }
        }.awaitAll().filterNotNull()
        val newest = pages.take(5).map { (favourite, page) ->
            async(Dispatchers.IO) { favourite.name.lowercase() to newestSong(page) }
        }.awaitAll().mapNotNull { (name, song) -> song?.let { name to it } }.toMap()
        val found = discoveries(pages, force)
        val chart = charting.await()
        if (pages.isEmpty() && chart.isEmpty()) return@coroutineScope null

        val scored = mutableListOf<Scored>()
        val mine = HashMap<String, Double>()
        val similar = HashMap<String, Pair<String, Double>>()
        pages.forEach { (favourite, page) ->
            val key = favourite.name.lowercase()
            val name = page.artist.title.ifBlank { favourite.name }
            mine.merge(key, favourite.weight, ::maxOf)
            page.sections.flatMap { it.items }.filterIsInstance<ArtistItem>().take(12).forEach { other ->
                similar.putIfAbsent(other.title.lowercase(), name to favourite.weight)
            }
            topSongs(page).take(if (force) 8 else 2).forEachIndexed { rank, song ->
                val why = if (rank == 0) "$name's biggest right now" else "Big from $name"
                scored += Scored(HotPick(song, HotPick.Kind.Top, why), favourite.weight * maxOf(1 - rank * 0.16, 0.3), key)
            }
            newest[key]?.let { song ->
                scored += Scored(HotPick(song, HotPick.Kind.Fresh, "New from $name"), 0.55 + favourite.weight * 0.75, key)
            }
        }
        scored += found
        chart.forEachIndexed { rank, song ->
            val lead = song.artists.firstOrNull()?.name?.lowercase().orEmpty()
            val height = 1 - rank.toDouble() / maxOf(chart.size, 1) * 0.5
            val weight = mine[lead]
            val near = similar[lead]
            when {
                weight != null ->
                    scored += Scored(HotPick(song, HotPick.Kind.Chart, "#${rank + 1} on the charts"), 0.7 + weight * height, lead)
                near != null ->
                    scored += Scored(HotPick(song, HotPick.Kind.Chart, "Charting, like ${near.first}"), 0.25 + near.second * height * 0.7, lead)
                mine.isEmpty() ->
                    scored += Scored(HotPick(song, HotPick.Kind.Chart, "#${rank + 1} on the charts"), height, lead)
            }
        }
        // pulled down for something new: what was already on show steps back, and the rest is shaken up a little
        if (force) {
            val shown = old?.picks.orEmpty().mapTo(HashSet()) { it.song.id }
            scored.forEach { it.score += Random.nextDouble(-0.15, 0.15) - if (it.pick.song.id in shown) 0.3 else 0.0 }
        }
        // what you had on a minute ago isn't news
        val justPlayed = database.recentlyPlayedIds(8)
        scored.forEach { if (it.pick.song.id in justPlayed) it.score -= 0.4 }

        val titles = HashSet<String>()
        val perArtist = HashMap<String, Int>()
        val picked = scored.sortedByDescending { it.score }.filter { entry ->
            val song = entry.pick.song
            if (song.id in NotRecommended || !allowed(song) || (perArtist[entry.artist] ?: 0) >= 2) return@filter false
            if (!titles.add(plain(song.title) + "|" + entry.artist)) return@filter false
            perArtist.merge(entry.artist, 1, Int::plus)
            true
        }.take(MaxPicks)
        // youtube's chart ranks the videos; it's the songs that belong here
        val picks = picked.map { entry ->
            async(Dispatchers.IO) {
                val song = entry.pick.song
                if (song.isVideoSong) entry.pick.copy(song = SongVersions.songVersion(song)) else entry.pick
            }
        }.awaitAll().distinctBy { it.song.id }
        if (picks.isEmpty()) return@coroutineScope null
        HotShelf(
            picks = picks,
            stars = pages.map { (favourite, page) -> HotStar(page.artist, favourite.name.lowercase() in newest) }.distinctBy { it.artist.id },
            personal = mine.isNotEmpty(),
            from = from,
            at = now,
            circle = if (mine.isEmpty()) emptyList() else (mine.keys + similar.keys + playedArtists).distinct(),
        )
    }

    /** what's biggest by the artists next to yours, the ones several of your artists share first */
    private suspend fun discoveries(pages: List<Pair<Favourite, ArtistPage>>, more: Boolean): List<Scored> = coroutineScope {
        class Near(val artist: ArtistItem, val like: String, var score: Double)

        val mine = pages.mapTo(HashSet()) { (favourite, _) -> favourite.name.lowercase() }
        val near = LinkedHashMap<String, Near>()
        pages.forEach { (favourite, page) ->
            page.sections.flatMap { it.items }.filterIsInstance<ArtistItem>().take(10).forEachIndexed { place, other ->
                val key = other.title.lowercase()
                if (key in mine) return@forEachIndexed
                val score = favourite.weight * (1 - place * 0.05)
                val had = near[key]
                if (had != null) had.score += score * 0.6 else near[key] = Near(other, page.artist.title.ifBlank { favourite.name }, score)
            }
        }
        val order = near.values.sortedByDescending { it.score }
        val chosen = (if (more) order.take(20).shuffled() else order).take(9)
        val most = chosen.maxOfOrNull { it.score }?.takeIf { it > 0 } ?: return@coroutineScope emptyList()
        // gospel only turns up here for somebody who plays gospel
        val yours = mine.mapNotNullTo(HashSet()) { TasteRules.family(ListeningGenres.artistGenre(it)) }
        chosen.map { one ->
            async(Dispatchers.IO) {
                val name = one.artist.title
                val family = TasteRules.marked("", listOf(name), null) ?: TasteRules.family(ListeningGenres.artistGenre(name))
                if (TasteRules.clash(yours, family)) return@async null
                val song = artistPage(one.artist.id)?.let(::topSongs)?.take(if (more) 4 else 1)?.randomOrNull() ?: return@async null
                Scored(HotPick(song, HotPick.Kind.Top, "Because of ${one.like}"), 0.35 + one.score / most * 0.55, name.lowercase())
            }
        }.awaitAll().filterNotNull()
    }

    /** the artists you're into right now, strongest first, weighed against the first (0 to 1) */
    private suspend fun favourites(): List<Favourite> {
        val now = LocalDateTime.now()
        val heat = HashMap<String, Double>()
        val names = HashMap<String, Pair<String, String?>>()
        fun add(name: String?, id: String?, amount: Double) {
            val key = name?.trim()?.lowercase()?.takeIf { it.isNotEmpty() } ?: return
            heat.merge(key, amount, Double::plus)
            // the entry with a real channel id wins, it saves looking the artist up
            if (names[key]?.second == null) names[key] = name.trim() to id
        }
        database.eventsSince(System.currentTimeMillis() - 90 * Day).forEach { event ->
            if (event.song.song.isLocal) return@forEach
            val lead = event.song.artists.firstOrNull() ?: return@forEach
            val ageDays = ChronoUnit.MINUTES.between(event.event.timestamp, now) / 1440.0
            add(lead.name, lead.id.takeIf { it.startsWith("UC") }, exp(-ageDays / 14.0))
        }
        database.recentLikedSongs(100).forEach { song ->
            if (song.song.isLocal) return@forEach
            song.artists.firstOrNull()?.let { add(it.name, it.id.takeIf { id -> id.startsWith("UC") }, 0.15) }
        }
        // twice lately or liked a few times: enough to call them yours
        playedArtists = heat.filterValues { it >= 0.3 }.keys.toList()
        val all = heat.entries.sortedByDescending { it.value }.take(8)
        val most = all.firstOrNull()?.value?.takeIf { it > 0 } ?: return emptyList()
        // a song or two by somebody doesn't make them a favourite
        val top = all.filter { it.value >= most * 0.1 }.takeIf { it.size >= 3 } ?: all
        return top.mapNotNull { (key, value) -> names[key]?.let { (name, id) -> Favourite(name, id, maxOf(value / most, 0.25)) } }
    }

    /** the first row of songs on an artist's page is their biggest ones today */
    private fun topSongs(page: ArtistPage): List<SongItem> =
        page.sections.firstNotNullOfOrNull { section ->
            section.items.filterIsInstance<SongItem>().filterNot { it.isVideoSong }.takeIf { it.size >= 3 }
        }.orEmpty()

    /** the first song of the artist's newest release, when it came out this year (or last, early in january) */
    private suspend fun newestSong(page: ArtistPage): SongItem? {
        val today = LocalDate.now()
        val since = if (today.monthValue == 1) today.year - 1 else today.year
        val albums = page.sections
            .sortedByDescending { it.title.contains("single", ignoreCase = true) }
            .flatMap { it.items }.filterIsInstance<AlbumItem>()
        // singles and albums come newest first, with the year on each
        val release = albums.firstOrNull { (it.year ?: 0) >= since } ?: return null
        val song = CatalogBackend.album(release.browseId).getOrNull()?.songs?.firstOrNull() ?: return null
        return if (song.thumbnail.isBlank()) song.copy(thumbnail = release.thumbnail) else song
    }

    /** today's chart songs: the ones listed on the charts page, or the songs of its first playlist */
    private suspend fun charts(): List<SongItem> {
        val sections = CatalogBackend.getChartsPage().getOrNull()?.sections.orEmpty()
            .sortedByDescending { it.chartType == ChartsPage.ChartType.TOP }
        val listed = sections.flatMap { it.items }.filterIsInstance<SongItem>().distinctBy { it.id }
        if (listed.size >= 10) return listed.take(100)
        sections.forEach { section ->
            val list = section.items.filterIsInstance<PlaylistItem>().firstOrNull() ?: return@forEach
            val songs = CatalogBackend.playlist(list.id).getOrNull()?.songs.orEmpty()
            if (songs.size >= 10) return songs.take(100)
        }
        return listed
    }

    private suspend fun MusicDatabase.recentlyPlayedIds(count: Int): Set<String> =
        eventsSince(System.currentTimeMillis() - 2 * Day).take(count).mapTo(HashSet()) { it.song.id }

    // "Song (Official Video)" and "Song" are the same song
    private fun plain(title: String): String =
        title.lowercase().replace(Regex("[(\\[].*?[)\\]]"), "").filter { it.isLetterOrDigit() }.ifEmpty { title.lowercase() }

    private companion object {
        const val MaxPicks = 15
        const val Day = 86_400_000L
        const val FourHours = 4 * 3_600_000L
        const val HalfHour = 1_800_000L
    }
}
