// decides which songs autoplay looks for more like, and which of what comes back plays first, so it stays close to what was started instead of drifting from song to song

package com.mochyy.mochymusic.playback.queues

import kotlin.random.Random

object AutoplayPicks {

    data class Started(val id: String, val artists: List<String>)

    // up to [count] of the songs that were started and weren't asked about yet: the artists that fill the list first, and a different artist each time, so one odd song at the end doesn't decide what comes next
    fun seeds(started: List<Started>, used: Set<String>, count: Int = SeedCount, random: Random = Random.Default): List<String> {
        val perArtist = started.groupingBy { it.leadArtist() }.eachCount()
        val left = started
            .distinctBy { it.id }
            .filter { it.id !in used }
            .shuffled(random)
            .sortedByDescending { perArtist[it.leadArtist()] ?: 0 }
        val onePerArtist = left.distinctBy { it.leadArtist() }
        return (onePerArtist + left).distinctBy { it.id }.take(count).map { it.id }
    }

    // puts several stations together: songs more than one of them agrees on, by [artists] or by artists [close] to them first, then the rest in the stations' own order; [fit] moves a song up or down, null leaves it out, without the same artist back to back when there's a choice
    fun <T> blend(
        stations: List<List<T>>,
        artists: Set<String>,
        limit: Int = BatchSize,
        idOf: (T) -> String,
        artistsOf: (T) -> List<String>,
        close: Set<String> = emptySet(),
        fit: (T) -> Double? = { 0.0 },
    ): List<T> {
        class Pick(val item: T, var place: Int) {
            var stations = 0
            val names = artistsOf(item).map(::plain).filter { it.isNotEmpty() }
        }

        val known = artists.mapTo(HashSet(), ::plain)
        val nearby = close.mapTo(HashSet(), ::plain)
        val picks = LinkedHashMap<String, Pick>()
        stations.forEach { station ->
            station.distinctBy(idOf).forEachIndexed { place, item ->
                val pick = picks.getOrPut(idOf(item)) { Pick(item, place) }
                pick.stations++
                pick.place = minOf(pick.place, place)
            }
        }
        val left = picks.values
            .mapNotNull { pick ->
                val fits = fit(pick.item) ?: return@mapNotNull null
                val by = if (pick.names.any(known::contains)) 1.0 else 0.0
                val beside = if (pick.names.any(nearby::contains)) 1.6 else 0.0
                pick to (pick.stations - 1) * 2 + by + beside + fits - minOf(pick.place, 50) * 0.02
            }
            .sortedWith(compareByDescending<Pair<Pick, Double>> { it.second }.thenBy { it.first.place })
            .mapTo(ArrayList()) { it.first }

        val result = ArrayList<T>()
        val lately = ArrayDeque<String>()
        while (left.isNotEmpty() && result.size < limit) {
            val next = left.firstOrNull { it.names.firstOrNull() !in lately } ?: left.first()
            left.remove(next)
            result += next.item
            lately.addLast(next.names.firstOrNull().orEmpty())
            if (lately.size > ArtistGap) lately.removeFirst()
        }
        return result
    }

    // keeps a shuffled order but pulls songs by one artist apart, and lets what was [heard] a moment ago wait at the back
    fun <T> spread(order: List<T>, before: String, artistOf: (T) -> String, heard: (T) -> Boolean): List<T> {
        val (late, first) = order.partition(heard)
        var last = before
        return listOf(first, late).flatMap { part ->
            // the artist with the most songs left goes whenever they'd otherwise pile up at the end
            val byArtist = part.groupBy(artistOf).mapValuesTo(HashMap()) { ArrayDeque(it.value) }
            val left = LinkedHashSet(part)
            buildList {
                while (left.isNotEmpty()) {
                    val crowd = byArtist.maxByOrNull { it.value.size }?.takeIf { it.value.size * 2 > left.size && it.key != last }
                    val next = crowd?.value?.first() ?: left.firstOrNull { artistOf(it).let { by -> by.isEmpty() || by != last } } ?: left.first()
                    left.remove(next)
                    val by = artistOf(next)
                    byArtist[by]?.let { it.remove(next); if (it.isEmpty()) byArtist.remove(by) }
                    last = by
                    add(next)
                }
            }
        }
    }

    private fun Started.leadArtist() = artists.firstOrNull()?.let(::plain)?.takeIf { it.isNotEmpty() } ?: id

    private fun plain(name: String) = name.trim().lowercase()

    private const val SeedCount = 3
    private const val BatchSize = 25
    private const val ArtistGap = 2
}
