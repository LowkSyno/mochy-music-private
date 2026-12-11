// Blend: one mix made of what you and a friend play most, the friends extra on a friend's sheet

package com.mochyy.mochymusic.social

/** whose taste a song in a Blend came from */
enum class BlendSide { BOTH, ME, THEM }

data class BlendSong(val song: TasteSong, val side: BlendSide)

/**
 * Mixes two tastes into one list: songs you both play come first (at most half the mix, so it still brings each of
 * you something new), then one of theirs and one of yours in turn, most played first, [size] songs at most.
 */
fun mixBlend(mine: List<TasteSong>, theirs: List<TasteSong>, size: Int = 40): List<BlendSong> {
    val myRank = mine.withIndex().associate { it.value.id to it.index }
    val theirRank = theirs.withIndex().associate { it.value.id to it.index }
    val sharedIds = myRank.keys intersect theirRank.keys
    val out = ArrayList<BlendSong>(size)
    val used = HashSet<String>()

    theirs.filter { it.id in sharedIds }
        .sortedBy { myRank.getValue(it.id) + theirRank.getValue(it.id) }
        .take(size / 2)
        .forEach { if (used.add(it.id)) out += BlendSong(it, BlendSide.BOTH) }

    fun sideOf(song: TasteSong, side: BlendSide) = if (song.id in sharedIds) BlendSide.BOTH else side
    val theirsLeft = theirs.filter { it.id !in used }.iterator()
    val mineLeft = mine.filter { it.id !in used }.iterator()
    while (out.size < size && (theirsLeft.hasNext() || mineLeft.hasNext())) {
        if (theirsLeft.hasNext()) theirsLeft.next().let { if (used.add(it.id)) out += BlendSong(it, sideOf(it, BlendSide.THEM)) }
        if (out.size < size && mineLeft.hasNext()) mineLeft.next().let { if (used.add(it.id)) out += BlendSong(it, sideOf(it, BlendSide.ME)) }
    }
    return out
}

/**
 * How alike two tastes are, 0 to 100. Shared artists count for more than shared songs: two people who love the same
 * artists rarely have the exact same top songs, and that should still read as a good match.
 */
fun tasteMatch(mine: List<TasteSong>, theirs: List<TasteSong>): Int {
    if (mine.isEmpty() || theirs.isEmpty()) return 0
    fun overlap(a: Set<String>, b: Set<String>): Float =
        if (a.isEmpty() || b.isEmpty()) 0f else (a intersect b).size.toFloat() / minOf(a.size, b.size)
    fun artists(list: List<TasteSong>) = list.flatMap { s -> s.artist.split(", ").map { it.trim().lowercase() } }.filter { it.isNotBlank() }.toSet()
    val songs = overlap(mine.map { it.id }.toSet(), theirs.map { it.id }.toSet())
    val people = overlap(artists(mine), artists(theirs))
    return ((0.4f * songs + 0.6f * people) * 100).toInt().coerceIn(0, 100)
}
