// how spotify's web player asks for a song's canvas, and reads the answer; nothing here touches the network.
// ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord

package com.mochyy.mochymusic.canvas

import com.google.protobuf.CodedInputStream
import com.google.protobuf.CodedOutputStream
import java.io.ByteArrayOutputStream
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject

internal object SpotifyCanvasQuery {
    const val Address = "https://api-partner.spotify.com/pathfinder/v2/query"
    const val Canvas = "canvas"
    const val Search = "searchTracks"

    // the questions' ids in early 2026; the ones the player uses today are read from its own scripts
    val KnownIds = mapOf(
        Canvas to "575138ab27cd5c1b3e54da54d0a7cc8d85485402de26340c2145f0f6bb5e7a9f",
        Search to "bc1ca2fcd0ba1013a0fc88e6cc4f190af501851e3dafd3e1ef85840297694428",
    )

    sealed interface Answer {
        data class Found(val url: String) : Answer
        /** the song has none, or one that isn't a plain video */
        data object None : Answer
        /** the question itself didn't work; [oldId] when spotify no longer knows its id */
        data class Failed(val oldId: Boolean) : Answer
    }

    fun canvasBody(track: String, id: String): String = body(Canvas, id) { put("trackUri", track) }

    fun searchBody(words: String, id: String): String = body(Search, id) {
        put("searchTerm", words)
        put("offset", 0)
        put("limit", 10)
        put("numberOfTopResults", 5)
        put("includeAudiobooks", false)
        put("includePreReleases", false)
        put("includeAuthors", false)
    }

    private fun body(name: String, id: String, variables: kotlinx.serialization.json.JsonObjectBuilder.() -> Unit): String = buildJsonObject {
        put("operationName", name)
        putJsonObject("variables", variables)
        putJsonObject("extensions") {
            putJsonObject("persistedQuery") {
                put("version", 1)
                put("sha256Hash", id)
            }
        }
    }.toString()

    fun idIsOld(text: String): Boolean = text.contains("PersistedQueryNotFound", ignoreCase = true)

    fun canvasIn(text: String): Answer {
        val data = parseCanvasJson(text).obj("data") ?: return Answer.Failed(oldId = idIsOld(text))
        val url = data.obj("trackUnion").obj("canvas").text("url") ?: return Answer.None
        return if (url.startsWith("https://") && VideoLink.containsMatchIn(url)) Answer.Found(url) else Answer.None
    }

    private val VideoLink = Regex("""\.mp4(?:[?#]|$)""", RegexOption.IGNORE_CASE)

    /** the song among search's answers; one without names in it is trusted to spotify's own ranking */
    fun trackIn(text: String, title: String, artist: String): String? {
        val hits = parseCanvasJson(text).obj("data").obj("searchV2").obj("tracksV2").list("items")
            .mapNotNull { (it as? JsonObject).obj("item").obj("data") }
        val named = hits.filter { it.text("name") != null }
        if (named.isEmpty()) return hits.firstOrNull()?.let(::uriOf)
        return named.firstOrNull { hit ->
            val artists = hit.obj("artists").list("items").mapNotNull { (it as? JsonObject).obj("profile").text("name") }
            sameSong(hit.text("name").orEmpty(), artists.ifEmpty { listOf(artist) }, title, artist)
        }?.let(::uriOf)
    }

    private fun uriOf(hit: JsonObject): String? = hit.text("uri") ?: hit.text("id")?.let { "spotify:track:$it" }

    /** the same out of spotify's public search */
    fun trackInPublic(text: String, title: String, artist: String): String? =
        parseCanvasJson(text).obj("tracks").list("items").filterIsInstance<JsonObject>().firstOrNull { hit ->
            sameSong(hit.text("name").orEmpty(), hit.list("artists").mapNotNull { (it as? JsonObject).text("name") }, title, artist)
        }?.text("uri")

    // ---- the ids in use today ----

    private val Declared = Regex("""["'](\w+)["']\s*,\s*["']query["']\s*,\s*["']([0-9a-f]{64})["']""")
    private val PlayerScript = Regex("""https://open(?:-exp)?\.spotifycdn\.com/cdn/build/(?:web-player|mobile-web-player)/[A-Za-z0-9._~-]+\.js""")

    fun idsIn(script: String): Map<String, String> = Declared.findAll(script).map { it.groupValues[1] to it.groupValues[2] }
        .filter { it.first == Canvas || it.first == Search }.toMap()

    fun scriptsIn(page: String): List<String> = PlayerScript.findAll(page).map { it.value }.distinct().toList()

    // ---- the older way, still answering for some songs ----

    fun oldRequest(track: String): ByteArray = message { writeByteArray(1, message { writeString(1, track) }) }

    private fun message(write: CodedOutputStream.() -> Unit): ByteArray {
        val bytes = ByteArrayOutputStream()
        CodedOutputStream.newInstance(bytes).apply(write).flush()
        return bytes.toByteArray()
    }

    fun canvasInOld(bytes: ByteArray, track: String): String? {
        val found = runCatching {
            val input = CodedInputStream.newInstance(bytes)
            buildList {
                while (true) {
                    val tag = input.readTag()
                    if (tag == 0) break
                    if (tag ushr 3 == 1) add(oneOld(input.readByteArray())) else input.skipField(tag)
                }
            }
        }.getOrDefault(emptyList()).filter { it.first?.let(VideoLink::containsMatchIn) == true }
        return found.firstOrNull { it.second == track }?.first ?: found.firstOrNull { it.second == null }?.first
    }

    // field 2 is the link, field 5 the song it's for
    private fun oneOld(bytes: ByteArray): Pair<String?, String?> {
        var url: String? = null
        var track: String? = null
        val input = CodedInputStream.newInstance(bytes)
        while (true) {
            val tag = input.readTag()
            if (tag == 0) break
            when (tag ushr 3) {
                2 -> url = input.readString()
                5 -> track = input.readString()
                else -> input.skipField(tag)
            }
        }
        return url to track
    }
}
