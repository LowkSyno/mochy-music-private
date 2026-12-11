// Blend: one mix made of what you and your friends play most. Two people or a whole group, fresh every day.

package com.mochyy.mochymusic.social

import kotlin.math.max
import kotlin.math.pow
import kotlin.random.Random

/** one person in a Blend and their most played songs, most played first */
data class BlendMember(val id: String, val name: String, val songs: List<TasteSong>)

/** a song in a Blend and who in it plays the song, in the Blend's own member order */
data class BlendSong(val song: TasteSong, val from: List<String>)

/** today's number for Blends: the same all day, so a Blend only changes once a day */
fun blendDay(): Long = java.time.LocalDate.now().toEpochDay()

/** the same group always gets the same key, whoever opened it and in whatever order */
fun blendKey(memberIds: Collection<String>): String = memberIds.distinct().sorted().joinToString(",")

/**
 * Mixes everyone's taste into one list of [size] songs.
 *
 * Songs two or more of you play are the heart of it, up to 40% of the mix, with the most shared first. The rest is
 * taken in turn from each person so nobody drowns the others out. Each person's picks are drawn at random but lean
 * hard towards what they play most, with today's [day] as the seed: the mix is new each day and stays the same
 * within one, and it always still sounds like the people in it. Shared songs are spread through the list instead of
 * all at the start.
 */
fun mixBlend(people: List<BlendMember>, day: Long = blendDay(), size: Int = 40): List<BlendSong> {
    // a fixed order, so the Blend on your phone, your friend's and in a saved playlist are the same mix
    val members = people.distinctBy { it.id }.sortedBy { it.id }
    if (members.isEmpty()) return emptyList()
    val random = Random(day * 1_000_003L + blendKey(members.map { it.id }).hashCode())

    val songById = HashMap<String, TasteSong>()
    val owners = LinkedHashMap<String, MutableList<String>>()
    val weight = HashMap<String, Float>()
    members.forEach { member ->
        val count = max(1, member.songs.size)
        member.songs.distinctBy { it.id }.forEachIndexed { index, song ->
            songById.putIfAbsent(song.id, song)
            owners.getOrPut(song.id) { mutableListOf() }.add(member.id)
            weight[song.id] = (weight[song.id] ?: 0f) + (1f - index.toFloat() / count)
        }
    }

    // each song rolls its little bit of luck once, before sorting: a sort that rolls again on every comparison
    // can see a different order each time and crash
    val sharedLuck = owners.filterValues { it.size >= 2 }.keys
        .associateWith { weight.getValue(it) + random.nextFloat() * 0.35f }
    val shared = sharedLuck.keys
        .sortedWith(
            compareByDescending<String> { owners.getValue(it).size }
                .thenByDescending { sharedLuck.getValue(it) },
        )
        .take((size * 0.4f).toInt())
    val used = shared.toHashSet()

    // each person's own songs in today's order: a weighted draw where the top of their list is far more likely early
    val queues = members.map { member ->
        val own = member.songs.distinctBy { it.id }.filter { it.id !in used }
        own.mapIndexed { index, song ->
            val w = 1f - 0.85f * index / max(1, own.size)
            song.id to random.nextDouble().pow(1.0 / w)
        }
            .sortedByDescending { it.second }
            .map { it.first }
            .toMutableList()
    }

    val sharedQueue = shared.toMutableList()
    val out = ArrayList<String>(size)
    var turn = 0
    var slot = 0
    while (out.size < size && (sharedQueue.isNotEmpty() || queues.any { it.isNotEmpty() })) {
        val sharedTurn = slot % 3 == 2 || queues.all { it.isEmpty() }
        if (sharedTurn && sharedQueue.isNotEmpty()) {
            out += sharedQueue.removeAt(0)
        } else {
            // the next person who still has songs left
            for (step in members.indices) {
                val queue = queues[(turn + step) % members.size]
                val next = generateSequence { queue.removeFirstOrNull() }.firstOrNull { used.add(it) }
                if (next != null) {
                    out += next
                    turn = (turn + step + 1) % members.size
                    break
                }
            }
        }
        slot++
    }
    val order = members.map { it.id }
    return out.map { id -> BlendSong(songById.getValue(id), owners.getValue(id).sortedBy { order.indexOf(it) }) }
}

private fun artistsOf(songs: List<TasteSong>): Map<String, String> =
    songs.flatMap { s -> s.artist.split(", ", " & ", " x ").map { it.trim() } }
        .filter { it.isNotBlank() }
        .associateBy { it.lowercase() }

/**
 * How alike two tastes are, 0 to 100. Shared artists count for more than shared songs: two people who love the same
 * artists rarely have the exact same top songs, and that should still read as a good match.
 */
fun tasteMatch(mine: List<TasteSong>, theirs: List<TasteSong>): Int {
    if (mine.isEmpty() || theirs.isEmpty()) return 0
    fun overlap(a: Set<String>, b: Set<String>): Float =
        if (a.isEmpty() || b.isEmpty()) 0f else (a intersect b).size.toFloat() / minOf(a.size, b.size)
    val songs = overlap(mine.map { it.id }.toSet(), theirs.map { it.id }.toSet())
    val people = overlap(artistsOf(mine).keys, artistsOf(theirs).keys)
    return ((0.4f * songs + 0.6f * people) * 100).toInt().coerceIn(0, 100)
}

/** a group's match: how alike each pair in it is, on average */
fun groupMatch(members: List<BlendMember>): Int {
    val pairs = members.indices.flatMap { a -> (a + 1 until members.size).map { b -> a to b } }
    if (pairs.isEmpty()) return 0
    return pairs.sumOf { (a, b) -> tasteMatch(members[a].songs, members[b].songs) } / pairs.size
}

/** artists two or more of you play, the most shared and most played first, written the way the songs write them */
fun sharedArtists(members: List<BlendMember>, limit: Int = 6): List<String> {
    val count = HashMap<String, Int>()
    val rank = HashMap<String, Int>()
    val shown = HashMap<String, String>()
    members.forEach { member ->
        val seen = HashSet<String>()
        member.songs.forEachIndexed { index, song ->
            artistsOf(listOf(song)).forEach { (key, name) ->
                shown.putIfAbsent(key, name)
                if (seen.add(key)) {
                    count[key] = (count[key] ?: 0) + 1
                    rank[key] = (rank[key] ?: 0) + index
                }
            }
        }
    }
    return count.filterValues { it >= 2 }.keys
        .sortedWith(compareByDescending<String> { count.getValue(it) }.thenBy { rank.getValue(it) })
        .take(limit)
        .map { shown.getValue(it) }
}
