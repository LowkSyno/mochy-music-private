// which kinds of music go together, so what follows a song stays near it. a few kinds are worlds of their own, like gospel or nursery rhymes: they only ever follow their own (the iphone's is in Taste.swift)

package com.mochyy.mochymusic.playback.queues

object TasteRules {

    enum class Family(private val words: List<String>, val apart: Boolean = false) {
        // read from the top, so "christian rap" is faith before it's rap
        Faith(listOf("christian", "gospel", "devotional", "worship", "religious"), apart = true),
        Kids(listOf("children", "kids", "lullab"), apart = true),
        Spoken(listOf("spoken", "comedy", "audiobook", "podcast"), apart = true),
        Wellness(listOf("fitness", "new age", "meditation", "healing", "karaoke"), apart = true),
        Caribbean(listOf("reggae", "dancehall", "soca", "calypso", "caribbean", "ska", "dub")),
        Latin(listOf("latin", "reggaeton", "salsa", "bachata", "urbano", "brazil", "sertanejo", "mpb", "samba", "cumbia")),
        Asian(listOf("k-pop", "j-pop", "anime", "mandopop", "cantopop", "c-pop")),
        Indian(listOf("bollywood", "indian", "hindi", "punjabi", "tamil", "telugu", "chutney")),
        African(listOf("afro", "african", "amapiano")),
        HipHop(listOf("hip-hop", "hip hop", "rap")),
        Rnb(listOf("r&b", "soul", "funk")),
        Electronic(listOf("electronic", "dance", "house", "techno", "trance", "dubstep")),
        Classical(listOf("classical", "opera", "chamber", "choral"), apart = true),
        Jazz(listOf("jazz", "blues")),
        Country(listOf("country", "folk", "americana", "singer/songwriter")),
        Rock(listOf("rock", "metal", "punk", "alternative", "indie", "grunge")),
        Pop(listOf("pop"));

        internal fun reads(genre: String) = words.any { it in genre }
    }

    private val near: Map<Family, Set<Family>> = mapOf(
        Family.Caribbean to setOf(Family.HipHop, Family.African, Family.Rnb, Family.Latin),
        Family.HipHop to setOf(Family.Rnb, Family.Caribbean, Family.African, Family.Pop, Family.Electronic),
        Family.Rnb to setOf(Family.HipHop, Family.Pop, Family.African, Family.Caribbean, Family.Jazz),
        Family.African to setOf(Family.Caribbean, Family.HipHop, Family.Rnb, Family.Electronic),
        Family.Latin to setOf(Family.Pop, Family.Caribbean, Family.HipHop),
        Family.Electronic to setOf(Family.Pop, Family.HipHop, Family.African),
        Family.Pop to setOf(Family.Rnb, Family.HipHop, Family.Electronic, Family.Rock, Family.Latin, Family.Asian),
        Family.Rock to setOf(Family.Pop, Family.Country),
        Family.Country to setOf(Family.Rock, Family.Pop),
        Family.Jazz to setOf(Family.Rnb),
        Family.Indian to setOf(Family.Pop, Family.HipHop),
        Family.Asian to setOf(Family.Pop, Family.HipHop),
    )

    private val faithNames = listOf("gospel", "worship", "ministries", "tabernacle", "church choir", "hymns", "praise team")
    private val faithTitles = listOf("worship", "hymn", "gospel mix", "gospel medley", "praise medley")
    private val kidsNames = listOf("nursery rhymes", "kids songs", "cocomelon")

    fun family(genre: String?): Family? {
        val name = genre?.trim()?.lowercase()?.takeIf { it.isNotEmpty() } ?: return null
        // these two hold another family's word inside them
        if ("reggaeton" in name) return Family.Latin
        if ("dubstep" in name) return Family.Electronic
        return Family.entries.firstOrNull { it.reads(name) }
    }

    // what the names alone give away, for songs whose artist nobody has filed under anything
    fun marked(title: String, artists: List<String>, album: String?): Family? {
        val by = (artists + listOfNotNull(album)).joinToString(" ").lowercase()
        val name = title.lowercase()
        return when {
            faithNames.any { it in by } || faithTitles.any { it in name } -> Family.Faith
            kidsNames.any { it in by || it in name } -> Family.Kids
            else -> null
        }
    }

    // [other] has no business after songs from [started]; with nothing known about those, the worlds of their own stay out
    fun clash(started: Set<Family>, other: Family?): Boolean = when {
        other == null -> false
        other.apart -> other !in started
        else -> started.isNotEmpty() && started.all { it.apart }
    }

    // a little up for the same kind of music, down for something far off
    fun pull(started: Set<Family>, other: Family?): Double = when {
        other == null || started.isEmpty() -> 0.0
        other in started -> 0.8
        started.any { other in near[it].orEmpty() } -> 0.2
        else -> -1.2
    }

    // nobody knows what the first song is but its station is mostly one of those worlds: then that's what it is
    fun worldOf(station: List<Family?>): Family? {
        val known = station.filterNotNull()
        if (known.size < 6) return null
        return known.firstOrNull { one -> one.apart && known.count { it == one } * 2 > known.size }
    }
}
