/*
 * What two friends have in common, from both people's most played songs, and the small milestones that come with it.
 * Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
 */
package com.mochyy.mochymusic.social

/** an artist you both play, with a cover to show and the songs of theirs either of you plays */
data class SharedArtist(val name: String, val art: String?, val songs: List<TasteSong>)

private fun artistNames(song: TasteSong) = song.artist.split(", ", " & ", " x ").map { it.trim().lowercase() }.filter { it.isNotEmpty() }

// the same song can have another id on another phone (the video and the album version), so its name counts too
private fun nameKey(song: TasteSong) = song.title.trim().lowercase() + "|" + (artistNames(song).firstOrNull() ?: "")

/** the songs you both play, the ones you both play most first */
fun sharedSongs(mine: List<TasteSong>, theirs: List<TasteSong>): List<TasteSong> {
    val byId = mine.withIndex().associate { it.value.id to it.index }
    val byName = mine.withIndex().filter { artistNames(it.value).isNotEmpty() }.reversed().associate { nameKey(it.value) to it.index }
    return theirs.withIndex()
        .mapNotNull { (at, song) -> (byId[song.id] ?: byName[nameKey(song)])?.let { song to at + it } }
        .sortedBy { it.second }
        .map { it.first }
        .distinctBy { nameKey(it) }
}

/** the artists you both play, each with a cover and their songs from both of you */
fun sharedArtistsWithSongs(mine: List<TasteSong>, theirs: List<TasteSong>, limit: Int = 10): List<SharedArtist> {
    if (mine.isEmpty() || theirs.isEmpty()) return emptyList()
    val names = sharedArtists(listOf(BlendMember("me", "", mine), BlendMember("them", "", theirs)), limit)
    val all = (theirs + mine).distinctBy { nameKey(it) }
    return names.map { name ->
        val songs = all.filter { name.lowercase() in artistNames(it) }
        SharedArtist(name, songs.firstNotNullOfOrNull { it.art }, songs)
    }
}

/** one thing friends reach together; [next] finishes the sentence "Next: …" */
data class FriendStep(val title: String, val next: String, val done: Boolean)

/** [match] is null while their songs aren't known */
fun friendSteps(first: String, sharedArtists: Int, sharedSongs: Int, sentToYou: Int, days: Long, match: Int?): List<FriendStep> = listOf(
    FriendStep("Same artist", "find an artist you both play", sharedArtists > 0),
    FriendStep("Same song", "find a song you both play", sharedSongs > 0),
    FriendStep("First gift", "get a song from $first", sentToYou > 0),
    FriendStep("One month", "be friends for a month", days >= 30),
    FriendStep("In sync", "reach a 50% match", (match ?: 0) >= 50),
    FriendStep("100 days", "be friends for 100 days", days >= 100),
)

fun friendLevel(steps: List<FriendStep>): String = when (steps.count { it.done }) {
    0, 1 -> "Just getting started"
    2, 3 -> "Getting close"
    4, 5 -> "Real ones"
    else -> "Inseparable"
}

/** "Today", "12 days", "5 months", "2 years" */
fun friendsFor(days: Long): String = when {
    days < 1 -> "Today"
    days == 1L -> "1 day"
    days < 60 -> "$days days"
    days < 730 -> "${days / 30} months"
    else -> "${days / 365} years"
}

fun shortTime(minutes: Int): String = if (minutes < 60) "${minutes}m" else "${minutes / 60}h" + if (minutes % 60 == 0) "" else " ${minutes % 60}m"
