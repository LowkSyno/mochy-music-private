// LiveLyrics.kt

package com.mochyy.mochymusic.discord

/** Where the line being sung goes on the Discord status. */
enum class LyricsSpot {
    OFF,
    /** a line of its own under the artist */
    OWN_LINE,
    /** the artist's line, which Discord then also shows beside the user's name in member and friend lists */
    UNDER_NAME,
}

// when to send lyric lines: discord takes five status updates in twenty seconds, so quick lines go out at once while there's room and get spread out as it runs low, instead of five in a row and then a long freeze on an old line
object LiveLyrics {
    /** a status takes a moment to reach other people, so each line leaves a little early (a guess, not measured) */
    const val LeadMs = 400L

    /** a line with less left than this would be old by the time anyone reads it, so the next one is sent instead */
    private const val TooShortMs = 700L

    private val GapsMs = longArrayOf(0L, 1_000L, 2_000L, 4_000L, 6_000L)

    /** how long to leave after the last update, with this many already sent in Discord's window */
    fun gapMs(sentInWindow: Int): Long = GapsMs[sentInWindow.coerceIn(0, GapsMs.lastIndex)]

    /** how long to hold on for the next line, or 0 to send the one being sung */
    fun holdMs(untilNextLineMs: Long): Long = if (untilNextLineMs in 1 until TooShortMs) untilNextLineMs else 0L
}
