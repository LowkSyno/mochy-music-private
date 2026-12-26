// what's hot with your friends: the songs several of them play most, worked out on this phone from the same lists Blend mixes

package com.mochyy.mochymusic.social

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** a song and the ids of the friends who play it a lot, whoever plays it most first */
data class HotSong(val song: TasteSong, val fans: List<String>)

// the same song comes under different ids (video, album version), so its name counts, without what's in brackets
private fun songKey(song: TasteSong): String {
    fun plain(text: String) = text.lowercase().replace(Regex("[(\\[].*?[)\\]]"), "").filter { it.isLetterOrDigit() }
    val title = plain(song.title)
    return if (title.isEmpty()) song.id else title + "|" + plain(song.artist.substringBefore(','))
}

/**
 * Songs two or more friends share come first, the most shared on top. The rest is filled in turn from the top of each
 * friend's list, so one friend with a long list doesn't take the whole row.
 */
fun hotWithFriends(tastes: Map<String, List<TasteSong>>, size: Int = 15): List<HotSong> {
    class Entry(val song: TasteSong) { val fans = LinkedHashMap<String, Float>() }
    val songs = LinkedHashMap<String, Entry>()
    // in a fixed order, so the row doesn't reshuffle every time it's loaded
    val people = tastes.toSortedMap()
    people.forEach { (friend, list) ->
        list.forEachIndexed { index, song ->
            val entry = songs.getOrPut(songKey(song)) { Entry(song) }
            val weight = 1f - index.toFloat() / list.size
            entry.fans[friend] = maxOf(entry.fans[friend] ?: 0f, weight)
        }
    }
    fun Entry.hot() = HotSong(song, fans.entries.sortedByDescending { it.value }.map { it.key })
    val picked = songs.filterValues { it.fans.size >= 2 }.entries
        .sortedWith(compareByDescending<Map.Entry<String, Entry>> { it.value.fans.size }.thenByDescending { it.value.fans.values.sum() })
        .take(size)
        .mapTo(LinkedHashSet()) { it.key }
    val queues = people.values.map { list -> ArrayDeque(list.map(::songKey)) }
    while (picked.size < size && queues.any { it.isNotEmpty() }) {
        for (queue in queues) {
            if (picked.size >= size) break
            while (queue.isNotEmpty()) if (picked.add(queue.removeFirst())) break
        }
    }
    return picked.map { songs.getValue(it).hot() }
}

object FriendsHot {
    private const val FreshMs = 30 * 60_000L
    private val lock = Mutex()
    private var loadedAt = 0L
    private var loadedFor = emptySet<String>()

    private val _songs = MutableStateFlow<List<HotSong>>(emptyList())
    val songs: StateFlow<List<HotSong>> = _songs

    /** loads it for these friends; what's there is kept for half an hour unless [force]d or your friends changed */
    suspend fun load(friendIds: List<String>, force: Boolean = false) = lock.withLock {
        val ids = friendIds.toSet()
        if (ids.isEmpty()) {
            _songs.value = emptyList()
            loadedFor = ids
            return@withLock
        }
        val now = System.currentTimeMillis()
        if (!force && ids == loadedFor && now - loadedAt < FreshMs) return@withLock
        val tastes = Social.tastesOf(ids.toList()).getOrNull() ?: return@withLock
        _songs.value = hotWithFriends(tastes)
        loadedFor = ids
        loadedAt = now
    }
}
