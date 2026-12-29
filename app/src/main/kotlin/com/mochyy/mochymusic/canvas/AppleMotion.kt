// apple music's moving album covers, read the way its own web player reads them, without an account.
// ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord

package com.mochyy.mochymusic.canvas

import com.mochyy.mochymusic.module.catalog.CanvasArtwork
import java.util.Base64
import java.util.Locale
import kotlin.math.abs
import kotlinx.serialization.json.JsonObject
import okhttp3.HttpUrl.Companion.toHttpUrl

internal object AppleMotion {
    private const val Catalog = "https://amp-api.music.apple.com/v1/catalog"
    private const val WebPlayer = "https://music.apple.com"
    private const val TokenRetryMs = 5L * 60 * 1000

    // an exact artist and title reach 25; the same artist with another song stays at 0
    private const val MinScore = 12

    fun find(title: String, artist: String, album: String?, durationMs: Long?, storefront: String): CanvasArtwork? {
        val term = buildString {
            if (!title.contains(artist, ignoreCase = true)) append(artist).append(' ')
            append(title)
            if (!album.isNullOrBlank() && !title.contains(album, ignoreCase = true)) append(' ').append(album)
        }
        val answer = catalog("$storefront/search", mapOf("term" to term, "types" to "songs", "limit" to "10", "extend" to "editorialVideo", "include" to "albums"))
        for (song in rank(answer, title, artist, album, durationMs)) {
            val attributes = song.obj("attributes")
            coverOf(attributes.obj("editorialVideo"), attributes.text("name"), attributes.text("artistName"), attributes.text("albumName"))?.let { return it }
            val id = albumId(song) ?: continue
            val record = catalog("$storefront/albums/$id", mapOf("extend" to "editorialVideo")).list("data").firstOrNull() as? JsonObject
            val about = record.obj("attributes")
            if (isCompilation(about.text("name").orEmpty())) continue
            coverOf(about.obj("editorialVideo"), attributes.text("name"), attributes.text("artistName"), about.text("name"))?.let { return it }
        }
        return null
    }

    // ---- picking the right song ----

    internal fun rank(answer: JsonObject?, title: String, artist: String, album: String?, durationMs: Long?): List<JsonObject> =
        answer.obj("results").obj("songs").list("data").filterIsInstance<JsonObject>()
            .mapNotNull { song -> score(song.obj("attributes"), title, artist, album, durationMs)?.let { it to song } }
            .filter { it.first >= MinScore }
            .sortedByDescending { it.first }
            .map { it.second }
            // two albums at most: the ones after are the same song on a sampler
            .take(3)

    private fun score(song: JsonObject?, title: String, artist: String, album: String?, durationMs: Long?): Int? {
        val name = song.text("name") ?: return null
        val record = song.text("albumName").orEmpty()
        if (isCompilation(name) || isCompilation(record)) return null
        val wanted = splitArtists(artist)
        val credited = splitArtists(song.text("artistName").orEmpty())
        // someone else's clip is never the right one, however well the title reads
        if (wanted.isEmpty() || !wanted.all { it in credited }) return null
        var score = 10
        val want = title.titleForMatch()
        val got = name.titleForMatch()
        score += when {
            got == want -> 15
            got.contains(want) || want.contains(got) -> 7
            else -> -10
        }
        if (!album.isNullOrBlank() && record.isNotBlank()) {
            val wantAlbum = album.forMatch()
            val gotAlbum = record.forMatch()
            score += when {
                gotAlbum == wantAlbum -> 20
                gotAlbum.contains(wantAlbum) || wantAlbum.contains(gotAlbum) -> 10
                else -> 0
            }
        }
        for (word in Editions) {
            val inHit = name.contains(word, ignoreCase = true)
            if (inHit) score += if (title.contains(word, ignoreCase = true)) 5 else -3
        }
        // the length tells the studio recording from a live one with the same name
        val length = song.text("durationInMillis")?.toLongOrNull()
        if (length != null && durationMs != null && durationMs > 0) {
            val off = abs(length - durationMs)
            score += if (off < 4_000) 3 else if (off > 20_000) -3 else 0
        }
        return score
    }

    private val Editions = listOf("deluxe", "expanded", "remastered", "remix", "version", "edit", "mix", "bonus")

    // playlists and radio mixes have clips of their own, which belong to them and not to the song
    private val Compilations = listOf("playlist", "set list", "essentials", "dj mix", "mixed", "apple music", "today's hits", "session")

    private fun isCompilation(name: String): Boolean = name.lowercase(Locale.ROOT).let { lower -> Compilations.any(lower::contains) }

    internal fun albumId(song: JsonObject): String? {
        val related = (song.obj("relationships").obj("albums").list("data").firstOrNull() as? JsonObject).text("id")
        if (related != null) return related.takeUnless { it.startsWith("pl.") }
        return song.obj("attributes").text("url")?.substringAfter("/album/", "")?.substringBefore('?')?.substringAfterLast('/')
            ?.takeIf { it.isNotBlank() && it.all(Char::isDigit) }
    }

    internal fun coverOf(video: JsonObject?, title: String?, artist: String?, album: String?): CanvasArtwork? {
        fun link(vararg names: String) = names.firstNotNullOfOrNull { name ->
            video.obj(name)?.let { it.text("video") ?: it.text("videoUrl") ?: it.text("hlsUrl") ?: it.text("url") }
        }
        val tall = link("motionDetailTall", "motionTallVideo3x4")
        val square = link("motionDetailSquare", "motionSquareVideo1x1") ?: link("motionDetailRaw") ?: tall ?: return null
        return canvasOf(square, tall, title, artist, album)
    }

    // ---- the web player's own read-only pass ----

    @Volatile private var pass: String? = null
    @Volatile private var passUntil = 0L
    @Volatile private var retryAt = 0L
    private val refused = HashSet<String>()

    private fun catalog(path: String, query: Map<String, String>): JsonObject? {
        val url = "$Catalog/$path".toHttpUrl().newBuilder().apply { query.forEach { (name, value) -> addQueryParameter(name, value) } }.build().toString()
        repeat(2) { attempt ->
            val bearer = pass()
            try {
                return parseCanvasJson(canvasText(url, mapOf("Authorization" to "Bearer $bearer", "Origin" to WebPlayer, "Referer" to "$WebPlayer/")))
            } catch (e: CanvasWebException) {
                if (e.code != 401) throw e
                synchronized(this) {
                    refused += bearer
                    if (pass == bearer) pass = null
                }
                if (attempt == 1) throw e
            }
        }
        return null
    }

    // every visitor's browser gets one inside the player's script; it changes every few weeks, so it's read fresh and never kept in the app
    @Synchronized
    private fun pass(): String {
        val now = System.currentTimeMillis()
        pass?.let { if (now < passUntil - 60_000) return it }
        if (now < retryAt) throw CanvasWebException(-1)
        // held back until it works, so skipping through songs doesn't ask for the page over and over
        retryAt = now + TokenRetryMs
        val page = canvasText("$WebPlayer/us/browse")
        for (script in scriptsOf(page)) {
            val (found, until) = passIn(canvasText(WebPlayer + script), now, refused) ?: continue
            pass = found
            passUntil = until
            retryAt = 0L
            return found
        }
        throw CanvasWebException(-1)
    }

    internal fun scriptsOf(page: String): List<String> =
        Regex("""/assets/index(?:-legacy)?[~-][A-Za-z0-9_~-]+\.js""").findAll(page).map { it.value }.distinct().toList()

    internal fun passIn(script: String, now: Long, refused: Set<String>): Pair<String, Long>? {
        val live = Regex("""ey[A-Za-z0-9_-]+\.ey[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+""").findAll(script).map { it.value }.distinct()
            .filter { it !in refused }
            .mapNotNull { token -> expiry(token)?.let { token to it } }
            .filter { it.second > now }
            .toList()
        // the script carries a few; the player's own names itself
        return live.firstOrNull { (token, _) -> part(token, 0).contains("WebPlayKid") || part(token, 1).contains("AMPWebPlay") } ?: live.firstOrNull()
    }

    private fun part(token: String, at: Int): String =
        runCatching { Base64.getUrlDecoder().decode(token.split('.')[at]).decodeToString() }.getOrDefault("")

    private fun expiry(token: String): Long? = Regex("\"exp\"\\s*:\\s*(\\d+)").find(part(token, 1))?.groupValues?.get(1)?.toLongOrNull()?.times(1000)
}
