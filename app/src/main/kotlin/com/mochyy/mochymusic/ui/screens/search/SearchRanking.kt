// SearchRanking.kt

package com.mochyy.mochymusic.ui.screens.search

import com.mochyy.mochymusic.module.catalog.AlbumItem
import com.mochyy.mochymusic.module.catalog.ArtistItem
import com.mochyy.mochymusic.module.catalog.CatalogItem
import com.mochyy.mochymusic.module.catalog.PlaylistItem
import com.mochyy.mochymusic.module.catalog.SearchSummary
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.module.catalog.isAiGeneratedText
import com.mochyy.mochymusic.module.catalog.looksAiGenerated

// youtube's own first pick, unless another result matches the typed words clearly better; taking the first song anywhere showed songs nobody searched for
internal fun pickTopResult(items: List<CatalogItem>, query: String, known: Set<String> = emptySet()): CatalogItem? {
    if (items.isEmpty()) return null
    val words = searchWords(query)
    if (words.isEmpty()) return items.first()
    val typed = words.joinToString(" ")

    // a song or album of the same name that youtube puts first is the one people mean ("Hello")
    items.first().takeIf { it is SongItem || it is AlbumItem }
        ?.takeIf { first -> !first.looksAiGenerated() && searchWords(FeaturedCredit.replace(first.title, "")).joinToString(" ") == typed }
        ?.let { return it }

    items.filterIsInstance<ArtistItem>()
        .firstOrNull { searchWords(it.title).joinToString(" ") == typed }
        ?.let { return it }

    // the highest score wins, and on a tie the one youtube put first
    var best: CatalogItem? = null
    var bestScore = 0
    items.forEach { item ->
        val score = matchScore(item, words, typed, known)
        if (score > bestScore) {
            best = item
            bestScore = score
        }
    }
    return best ?: items.first()
}

// marks the section re:play builds itself from the rows that really match what was typed
internal const val ExactMatchesMarker = "\u0000exact"

/**
 * "exact matches" used to be youtube's first shelf as it came, which is often songs that don't match at all.
 * now it's the songs, videos and albums from every shelf that cover what was typed, best match first; the rest of
 * the shelves follow with those rows taken out. with nothing matching well, youtube's own shelves show as they are
 */
internal fun rankedSections(sections: List<SearchSummary>, query: String, topId: String?, known: Set<String> = emptySet()): List<SearchSummary> {
    val words = searchWords(query)
    if (words.isEmpty() || sections.isEmpty()) return sections
    val typed = words.joinToString(" ")
    val pool = sections.flatMap { it.items }
        .filter { it is SongItem || it is AlbumItem }
        .distinctBy { it.id }
        .filter { it.id != topId }
    // with only an artist's name typed, their songs come before somebody else's song that is called the same
    fun CatalogItem.byTyped() = when (this) {
        is SongItem -> artists.any { searchWords(it.name).joinToString(" ") == typed }
        is AlbumItem -> artists.orEmpty().any { searchWords(it.name).joinToString(" ") == typed }
        else -> false
    }
    val artistNamed = pool.count { it.byTyped() } >= 3
    val scored = pool.map { it to matchScore(it, words, typed, known) + if (artistNamed && it.byTyped()) 100 else 0 }
    // every typed word found (100+) first; if nothing covers them all, the ones covering most of them
    val strong = scored.filter { it.second >= 100 }.ifEmpty { scored.filter { it.second >= 60 } }
    val exact = strong.sortedByDescending { it.second }.map { it.first }.take(6)
    if (exact.isEmpty()) return sections
    val taken = exact.mapTo(HashSet()) { it.id }
    return listOf(SearchSummary(ExactMatchesMarker, exact)) +
        sections.map { it.copy(items = it.items.filter { item -> item.id !in taken }) }
}

// how well an item's title and credits cover the typed words: all of them beats some, the exact title beats both, and a music video gives way to the song
// [known] holds the lowercase names of artists the listener already plays, [typing] lets a half typed last word count
internal fun matchScore(item: CatalogItem, words: List<String>, typed: String, known: Set<String> = emptySet(), typing: Boolean = false): Int {
    val title = searchWords(item.title)
    val credits = when (item) {
        is SongItem -> item.artists.flatMap { searchWords(it.name) }
        is AlbumItem -> item.artists.orEmpty().flatMap { searchWords(it.name) }
        is PlaylistItem -> item.author?.name?.let(::searchWords).orEmpty()
        else -> emptyList()
    }
    val named = (title + credits).toHashSet()
    // "skimask" still finds "Ski Mask", and one wrong letter in a longer word still counts
    val glued = title.joinToString("") + " " + credits.joinToString("")
    val found = words.withIndex().count { (at, word) ->
        word in named || (word.length >= 4 && glued.contains(word)) || named.any { closeEnough(word, it) } ||
            (typing && at == words.lastIndex && word.length >= 2 && named.any { it.startsWith(word) })
    }
    if (found == 0) return 0
    var score = found * 100 / words.size
    val plain = searchWords(FeaturedCredit.replace(item.title, "")).ifEmpty { title }
    score += when {
        found < words.size -> 0
        // "monster skillet" and "skillet monster" name the song and who it's by, which beats a song that is called that
        plain.all { it in words } && words.any { it !in plain } && words.all { it in plain || it in credits } -> 105
        title.joinToString(" ") == typed || plain.joinToString(" ") == typed -> 100
        else -> 40
    }
    if (item is SongItem && item.isVideoSong) score -= 5
    // a cover, live take or sped up copy nobody asked for goes under the song itself
    if (isOtherTakeOf(item.title, (item as? SongItem)?.album?.name, typed)) score -= 45
    if (item.looksAiGenerated() && !isAiGeneratedText(typed)) score -= 80
    // several songs share a name, and the one by somebody you play is most likely the one you mean
    if (item is SongItem && item.artists.any { it.name.trim().lowercase() in known }) score += 30
    return score.coerceAtLeast(1)
}

/** what the live results show for [query]: best match first, each song once, and nothing that has no typed word in it */
internal fun rankedSongs(songs: List<SongItem>, query: String, known: Set<String> = emptySet()): List<SongItem> {
    val words = searchWords(query)
    if (words.isEmpty()) return songs.distinctBy { it.id }
    val typed = words.joinToString(" ")
    val pool = songs.distinctBy { it.id }
    // with only an artist's name typed, their songs come before somebody else's song that is called the same
    fun SongItem.byTyped() = artists.any { searchWords(it.name).joinToString(" ") == typed }
    val artistNamed = pool.count { it.byTyped() } >= 3
    val scored = pool.map { it to matchScore(it, words, typed, known, typing = true) + if (artistNamed && it.byTyped()) 100 else 0 }
    // youtube also finds songs by a line of their lyrics, where no name matches; then its own order stands
    val matching = scored.filter { it.second > 1 }.ifEmpty { return songs.distinctBy { it.id } }
    return matching.sortedByDescending { it.second }.map { it.first }
        .distinctBy { song -> searchWords(song.title) to song.artists.firstOrNull()?.name?.trim()?.lowercase() }
}

/** the artist to show beside the live results: one whose whole name was typed, else whoever made the top song */
internal fun artistFor(query: String, artists: List<ArtistItem>, top: SongItem?): ArtistItem? {
    val words = searchWords(query)
    if (words.isEmpty() && artists.isNotEmpty()) return artists.first()
    val typed = words.joinToString(" ")
    fun named(name: String) = searchWords(name).let { it.isNotEmpty() && it.all(words::contains) && " ${it.joinToString(" ")} " in " $typed " }
    artists.firstOrNull { named(it.title) }?.let { return it }
    val credits = top?.artists.orEmpty().filter { !it.id.isNullOrBlank() }
    val credit = credits.firstOrNull { named(it.name) } ?: credits.firstOrNull() ?: return artists.firstOrNull()
    return artists.firstOrNull { it.id == credit.id } ?: ArtistItem(id = requireNotNull(credit.id), title = credit.name)
}

// "(feat. Someone)" isn't part of the name anybody types
private val FeaturedCredit = Regex("(?i)[(\\[]\\s*(?:feat|ft|featuring|with)\\b[^)\\]]*[)\\]]")

/** whether a title is another take of a song (live, cover, sped up…) while what was typed didn't ask for one */
internal fun isOtherTakeOf(title: String, album: String?, typed: String): Boolean {
    val takes = OtherTakes.findAll("$title ${album.orEmpty()}".lowercase()).map { it.value.replace(" ", "") }.toSet()
    if (takes.isEmpty()) return false
    val asked = typed.lowercase().replace(" ", "")
    // the words have to stand apart from the song's own name: "Live Forever" isn't a live take
    val marked = OtherTakeMark.containsMatchIn(title.lowercase()) || album?.lowercase()?.let(OtherTakeMark::containsMatchIn) == true
    return marked && takes.none { it in asked }
}

private const val TakeWords = "live|acoustic|karaoke|instrumental|cover|remix|sped ?up|slowed|reverb|nightcore|piano version|demo|8d(?: audio)?|tribute|hardtekk|hardstyle|phonk|bootleg|mashup|bass ?boosted"
private val OtherTakes = Regex("\\b(?:$TakeWords)\\b")
private val OtherTakeMark = Regex("[(\\[\\-–|].*\\b(?:$TakeWords)\\b|\\b(?:sped ?up|nightcore|karaoke|8d audio)\\b|\\b(?:$TakeWords) (?:version|by)\\b")

// one letter off (swapped, missing, extra or wrong) in a word of five letters or more
private fun closeEnough(a: String, b: String): Boolean {
    if (a.length < 5 || b.length < 5 || kotlin.math.abs(a.length - b.length) > 1) return false
    var i = 0
    var j = 0
    var edits = 0
    while (i < a.length && j < b.length) {
        if (a[i] == b[j]) { i++; j++; continue }
        if (++edits > 1) return false
        when {
            a.length > b.length -> i++
            a.length < b.length -> j++
            i + 1 < a.length && j + 1 < b.length && a[i] == b[j + 1] && a[i + 1] == b[j] -> { i += 2; j += 2 }
            else -> { i++; j++ }
        }
    }
    return edits + (a.length - i) + (b.length - j) <= 1
}

// lowercase words the way people type them, so "Beyoncé" and "beyonce", "I'm Yours" and "im yours", "A$AP" and "asap" match
internal fun searchWords(text: String): List<String> {
    val plain = AccentMarks.replace(java.text.Normalizer.normalize(text.lowercase(), java.text.Normalizer.Form.NFD), "")
        .replace(Apostrophes, "").replace(DollarS, "s").replace(ShoutI, "i").replace("&", " and ")
    val all = plain.split(WordBreaks).filter { it.isNotEmpty() }
    return all.filter { it != "and" }.ifEmpty { all }
}

private val Apostrophes = Regex("['\u2019\u2018`\u00b4]")
private val DollarS = Regex("(?<=\\p{L})\\$|\\$(?=\\p{L})")
private val ShoutI = Regex("(?<=\\p{L})!(?=\\p{L})")
private val AccentMarks = Regex("\\p{M}+")
private val WordBreaks = Regex("[^\\p{L}\\p{N}]+")
