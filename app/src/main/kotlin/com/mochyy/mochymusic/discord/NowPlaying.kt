// NowPlaying.kt

package com.mochyy.mochymusic.discord

/** What the player is on, as the Discord status needs it. MusicService fills it in. */
data class NowPlaying(
    val mediaId: String,
    val title: String,
    val artist: String,
    val album: String?,
    val artworkUrl: String?,
    val artistArtworkUrl: String?,
    val durationMs: Long,
    /** where the song was at [readAtMs] */
    val positionMs: Long,
    val readAtMs: Long,
    val speed: Float,
    val isPlaying: Boolean,
    /** "OPUS · 160 kbps", or null until the decoder says */
    val quality: String?,
    /** a YouTube video id, so links can open this exact song */
    val isYouTube: Boolean,
    /** the song's synced lyrics, only loaded while a status line uses {lyric} */
    val lyrics: com.mochyy.mochymusic.car.CarLyricLines? = null,
) {
    fun positionAt(nowMs: Long): Long {
        if (!isPlaying) return positionMs
        val moved = ((nowMs - readAtMs) * speed).toLong()
        return (positionMs + moved).coerceIn(0, durationMs.coerceAtLeast(0))
    }

    /** the line being sung at [nowMs], or null before the first line, in a long instrumental gap, or with no synced lyrics */
    fun lyricAt(nowMs: Long): String? {
        val lines = lyrics?.takeIf { it.mediaId == mediaId && it.synced } ?: return null
        val position = positionAt(nowMs)
        val index = lines.lineAt(position)
        if (index < 0 || lines.isBreak(index, position)) return null
        return lines.lines[index].text.replace('\n', ' ').trim().ifEmpty { null }
    }

    /** whether this song has timed lyrics to follow */
    val hasLiveLyrics: Boolean get() = lyrics?.let { it.mediaId == mediaId && it.synced } == true

    /** how long after [nowMs] the words on show can next change, at most [maxMs] */
    fun nextLyricInMs(nowMs: Long, maxMs: Long): Long =
        if (!hasLiveLyrics || !isPlaying) maxMs else lyrics!!.nextChangeInMs(positionAt(nowMs), speed, maxMs = maxMs)

    fun progressAt(nowMs: Long): Float =
        if (durationMs <= 0) 0f else positionAt(nowMs).toFloat() / durationMs

    companion object {
        /** made-up words for the preview, one every four seconds */
        private fun sampleLyrics() = com.mochyy.mochymusic.car.CarLyricLines(
            mediaId = "",
            lines = List(72) { i ->
                com.mochyy.mochymusic.lyrics.LyricsEntry(time = i * 4_000L, text = SampleWords[i % SampleWords.size])
            },
            offsetMs = 0,
            synced = true,
        )

        private val SampleWords = listOf("The words show up right here", "Line by line as they're sung", "So your friends can sing along")

        /** for the preview when nothing is playing: a song that started 96 seconds ago */
        fun sample(nowMs: Long) = NowPlaying(
            mediaId = "",
            title = "Fake Plastic Trees",
            artist = "Radiohead",
            album = "The Bends",
            artworkUrl = null,
            artistArtworkUrl = null,
            durationMs = 290_000,
            positionMs = 96_000,
            readAtMs = nowMs,
            speed = 1f,
            isPlaying = true,
            quality = "OPUS · 160 kbps",
            isYouTube = false,
            lyrics = sampleLyrics(),
        )
    }
}
