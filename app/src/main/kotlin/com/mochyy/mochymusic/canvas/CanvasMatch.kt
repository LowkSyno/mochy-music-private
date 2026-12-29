// how a source's answer is checked against the playing song.
// ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord

package com.mochyy.mochymusic.canvas

import java.text.Normalizer
import java.util.Locale

private val Accents = Regex("\\p{InCombiningDiacriticalMarks}+")
private val NotWord = Regex("[^\\p{L}\\p{N}\\s]")
private val Spaces = Regex("\\s+")
private val ArtistSeparators = Regex(
    "(?:\\s*,\\s*|\\s*&\\s*|\\s+×\\s+|\\s+x\\s+|\\bfeat\\.?(?=\\s)|\\bft\\.?(?=\\s)|\\bfeaturing\\b|\\bwith\\b)",
    RegexOption.IGNORE_CASE,
)
private val GuestPart = Regex("\\s*[(\\[](?:feat\\.?|ft\\.?|featuring|with)\\s[^)\\]]*[)\\]]", RegexOption.IGNORE_CASE)

/** case, accents and punctuation differ between services for the same song, so they're folded away before comparing */
internal fun String.forMatch(): String =
    Normalizer.normalize(this, Normalizer.Form.NFD)
        .replace(Accents, "")
        .lowercase(Locale.ROOT)
        .replace(NotWord, " ")
        .replace(Spaces, " ")
        .trim()

/** a title without its guests: one service lists them in the name, the next one doesn't */
internal fun String.titleForMatch(): String = replace(GuestPart, "").forMatch().ifEmpty { forMatch() }

internal fun splitArtists(raw: String): List<String> =
    raw.split(ArtistSeparators).map { it.forMatch() }.filter { it.isNotBlank() }

/** the same title, and every artist asked for among the ones credited */
internal fun sameSong(gotTitle: String, gotArtists: List<String>, title: String, artist: String): Boolean {
    if (gotTitle.titleForMatch() != title.titleForMatch()) return false
    val wanted = splitArtists(artist)
    val credited = gotArtists.flatMap { listOf(it.forMatch()) + splitArtists(it) }
    return wanted.isNotEmpty() && wanted.all { it in credited }
}
