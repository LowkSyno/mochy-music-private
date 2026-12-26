// how settings are found: word by word and in any order, so "stop moving covers" and "covers move" both get there
package com.mochyy.mochymusic.ui.screens.settings

// words people type that say nothing about which setting they mean
private val Fillers = setOf(
    "a", "an", "the", "i", "my", "me", "it", "its", "is", "are", "to", "do", "does", "how", "what", "where", "why", "when", "can", "cant",
    "of", "for", "in", "on", "off", "and", "or", "with", "from", "this", "that", "turn", "change", "set", "setting", "settings", "make",
    "enable", "disable", "stop", "want", "wont", "dont", "doesnt", "isnt", "not", "please", "get", "app",
)

private fun String.settingWords(): List<String> =
    lowercase().replace("'", "").replace("’", "").split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() }

// "covers" and "cover" are the same word here
private fun String.stem(): String = if (length > 3 && endsWith("s") && !endsWith("ss")) dropLast(1) else this

/** the words of a search that matter, or all of them when none seem to */
internal fun searchWords(query: String): List<String> {
    val words = query.settingWords()
    return words.filter { it !in Fillers }.ifEmpty { words }.map { it.stem() }.distinct()
}

/** true when every word that matters is somewhere in the texts, or the search is in one of them as typed */
internal fun settingMatches(query: String, vararg texts: String?): Boolean {
    val typed = query.trim()
    if (typed.isEmpty() || texts.any { it?.contains(typed, ignoreCase = true) == true }) return true
    val all = texts.filterNotNull().joinToString(" ").settingWords()
    val words = searchWords(query)
    return words.isNotEmpty() && words.all { word -> all.any { it.startsWith(word) } }
}

/** what a setting is searched by, split into words once */
internal class SearchableSetting(val titles: List<String>, keywords: String, note: String, page: String) {
    val titleWords = titles.flatMap { it.settingWords() }
    val keywordWords = keywords.settingWords()
    val noteWords = note.settingWords()
    val pageWords = page.settingWords()
    val keywords = keywords.lowercase()
}

/** how well a setting answers a search, 0 when it doesn't; a word in the name counts most, then in its search words, its sentence and its page */
internal fun settingScore(setting: SearchableSetting, query: String): Int {
    val typed = query.trim().lowercase()
    if (typed.isEmpty()) return 0
    val words = searchWords(typed)
    var score = 0
    var found = 0
    for (word in words) {
        val worth = when {
            setting.titleWords.any { it.stem() == word } -> 12
            setting.titleWords.any { it.startsWith(word) } -> 10
            setting.keywordWords.any { it.stem() == word } -> 6
            setting.keywordWords.any { it.startsWith(word) } -> 5
            setting.noteWords.any { it.stem() == word } -> 4
            setting.noteWords.any { it.startsWith(word) } -> 3
            // the middle of a word only counts for long words, or "load" finds every download; languages without spaces need it from two letters
            (word.length > 4 || word.length > 1 && word.any { it.code >= 0x2E80 }) && setting.titles.any { it.contains(word, ignoreCase = true) } -> 3
            word.length > 4 && setting.keywords.contains(word) -> 2
            setting.pageWords.any { it.startsWith(word) } -> 1
            else -> 0
        }
        if (worth > 0) found++
        score += worth
    }
    if (found == 0) return 0
    if (setting.titles.any { it.equals(typed, ignoreCase = true) }) score += 40
    else if (setting.titles.any { it.startsWith(typed, ignoreCase = true) }) score += 20
    else if (setting.titles.any { it.contains(typed, ignoreCase = true) }) score += 12
    // a setting that only knows some of the words comes after every one that knows them all
    return if (found == words.size) score + FullMatch else if (found * 2 >= words.size) score else 0
}

internal const val FullMatch = 1000

/** every full match, best first; when there is none, the closest few */
internal fun <T> rankSettings(settings: List<T>, query: String, searchable: (T) -> SearchableSetting): List<T> {
    val scored = settings.map { it to settingScore(searchable(it), query) }.filter { it.second > 0 }.sortedByDescending { it.second }
    val full = scored.filter { it.second >= FullMatch }
    return (full.ifEmpty { scored.take(8) }).map { it.first }
}
