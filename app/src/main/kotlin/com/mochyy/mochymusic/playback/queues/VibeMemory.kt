// what has been heard, skipped and turned away while this list plays, so autoplay doesn't bring any of it straight back

package com.mochyy.mochymusic.playback.queues

import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.utils.ArtistGenres

object VibeMemory {
    private const val Kept = 300

    private val heard = LinkedHashMap<String, Long>()
    private val skippedSongs = LinkedHashSet<String>()
    private val skippedArtists = HashMap<String, Int>()
    private val rejectedArtists = HashSet<String>()
    private val rejectedFamilies = HashSet<TasteRules.Family>()

    /** [song] stopped playing after [playedMs]; an early exit counts against its artist until another list starts */
    @Synchronized
    fun left(song: MediaMetadata, playedMs: Long, now: Long = System.currentTimeMillis()) {
        // it never really played, like a song that failed to load
        if (playedMs < 300) return
        val key = TasteRules.songKey(song.title, song.artists.map { it.name })
        remember(key, now)
        val lengthMs = song.duration * 1000L
        if (lengthMs in 1 until 40_000 || playedMs >= 30_000 || (lengthMs > 0 && playedMs >= lengthMs / 2)) return
        skippedSongs += key
        lead(song)?.let { skippedArtists.merge(it, 1, Int::plus) }
    }

    @Synchronized
    fun remember(key: String, at: Long) {
        heard.remove(key)
        heard[key] = at
        while (heard.size > Kept) heard.remove(heard.keys.first())
    }

    /** "not this vibe": its artist and, when it's not what was started, its whole kind of music stay out of this list */
    @Synchronized
    fun reject(song: MediaMetadata, family: TasteRules.Family?, started: Set<TasteRules.Family>) {
        skippedSongs += TasteRules.songKey(song.title, song.artists.map { it.name })
        lead(song)?.let(rejectedArtists::add)
        if (family != null && family !in started) rejectedFamilies += family
    }

    @Synchronized
    fun undoReject(song: MediaMetadata, family: TasteRules.Family?) {
        skippedSongs -= TasteRules.songKey(song.title, song.artists.map { it.name })
        lead(song)?.let(rejectedArtists::remove)
        family?.let(rejectedFamilies::remove)
    }

    @Synchronized
    fun snapshot(now: Long = System.currentTimeMillis()): Snapshot = Snapshot(
        heard = heard.filterValues { now - it < TasteRules.HeardLately }.keys.toSet(),
        skippedSongs = skippedSongs.toSet(),
        skippedArtists = skippedArtists.toMap(),
        rejectedArtists = rejectedArtists.toSet(),
        rejectedFamilies = rejectedFamilies.toSet(),
    )

    // another list is another mood; what was heard still counts, by the clock
    @Synchronized
    fun newList() {
        skippedSongs.clear()
        skippedArtists.clear()
        rejectedArtists.clear()
        rejectedFamilies.clear()
    }

    private fun lead(song: MediaMetadata) = song.artists.firstOrNull()?.name?.let(ArtistGenres::keyOf)?.takeIf { it.isNotEmpty() }

    data class Snapshot(
        val heard: Set<String> = emptySet(),
        val skippedSongs: Set<String> = emptySet(),
        val skippedArtists: Map<String, Int> = emptyMap(),
        val rejectedArtists: Set<String> = emptySet(),
        val rejectedFamilies: Set<TasteRules.Family> = emptySet(),
    )
}
