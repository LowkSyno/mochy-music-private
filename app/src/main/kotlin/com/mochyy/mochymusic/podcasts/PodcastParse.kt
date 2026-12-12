// reads youtube music's podcast pages (search, a show and its episodes) out of the raw json, kept apart from the network so it can be tested on saved answers

package com.mochyy.mochymusic.podcasts

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/** a podcast show, id is youtube music's browse id for its page (MPSPP… or MPSPO…) */
@Serializable
data class PodcastShow(
    val id: String,
    val title: String,
    val author: String? = null,
    val thumbnail: String? = null,
)

data class PodcastEpisode(
    val videoId: String,
    val title: String,
    val thumbnail: String?,
    val description: String?,
    /** as youtube words it, "1d ago" or "Nov 3, 2025" */
    val date: String?,
    val durationSec: Int?,
)

data class PodcastSearchPage(val shows: List<PodcastShow>, val continuation: String?)

data class PodcastShowPage(
    val show: PodcastShow,
    val description: String?,
    val episodes: List<PodcastEpisode>,
    val continuation: String?,
)

data class PodcastEpisodePage(val episodes: List<PodcastEpisode>, val continuation: String?)

object PodcastParse {
    private const val ShowPrefix = "MPSP"
    private val Separators = setOf("•", "·", "")
    private val NotAuthor = setOf("podcast", "episode")

    fun search(root: JsonElement): PodcastSearchPage {
        val shows = all(root, "musicResponsiveListItemRenderer").mapNotNull(::showFromRow).distinctBy { it.id }
        return PodcastSearchPage(shows, continuation(root))
    }

    fun showPage(id: String, root: JsonElement): PodcastShowPage? {
        val header = all(root, "musicResponsiveHeaderRenderer").firstOrNull()
        val episodes = episodes(root)
        val title = header?.let { text(it["title"]) }?.takeIf { it.isNotBlank() } ?: return null
        val show = PodcastShow(
            id = id,
            title = title,
            author = header.let { text(it["straplineTextOne"]) }?.takeIf { it.isNotBlank() },
            thumbnail = largest(header["thumbnail"]),
        )
        val description = header["description"]?.let { all(it, "musicDescriptionShelfRenderer").firstOrNull() }
            ?.let { text(it["description"]) }
            ?.takeIf { it.isNotBlank() }
        return PodcastShowPage(show, description, episodes.episodes, episodes.continuation)
    }

    /** the episodes on a show page or on one of its "more" pages */
    fun episodes(root: JsonElement): PodcastEpisodePage {
        val list = all(root, "musicMultiRowListItemRenderer").mapNotNull(::episode).distinctBy { it.videoId }
        return PodcastEpisodePage(list, continuation(root))
    }

    /** "35 min", "1 hr 5 min", "58 sec", "1:02:03" into seconds */
    fun durationSeconds(raw: String?): Int? {
        val text = raw?.replace("•", " ")?.trim()?.lowercase().orEmpty()
        if (text.isEmpty()) return null
        if (text.matches(Regex("\\d+(:\\d{1,2}){1,2}"))) {
            return text.split(":").fold(0) { acc, part -> acc * 60 + part.toInt() }
        }
        var total = 0
        var found = false
        Regex("(\\d+)\\s*(hr|hour|h\\b|min|m\\b|sec|s\\b)").findAll(text).forEach { m ->
            val n = m.groupValues[1].toInt()
            found = true
            total += when {
                m.groupValues[2].startsWith("h") -> n * 3600
                m.groupValues[2].startsWith("m") -> n * 60
                else -> n
            }
        }
        return total.takeIf { found }
    }

    private fun showFromRow(row: JsonObject): PodcastShow? {
        val browseId = row.path("navigationEndpoint", "browseEndpoint", "browseId")?.string()
            ?.takeIf { it.startsWith(ShowPrefix) } ?: return null
        val columns = (row["flexColumns"] as? JsonArray).orEmpty()
            .map { (it as? JsonObject)?.path("musicResponsiveListItemFlexColumnRenderer", "text") }
        val title = text(columns.getOrNull(0))?.takeIf { it.isNotBlank() } ?: return null
        return PodcastShow(
            id = browseId,
            title = title,
            author = author(columns.getOrNull(1)),
            thumbnail = largest(row["thumbnail"]),
        )
    }

    private fun episode(row: JsonObject): PodcastEpisode? {
        val videoId = row.path("onTap", "watchEndpoint", "videoId")?.string()
            ?: all(row, "watchEndpoint").firstNotNullOfOrNull { it["videoId"]?.string() }
            ?: return null
        val title = text(row["title"])?.takeIf { it.isNotBlank() } ?: return null
        val progress = row.path("playbackProgress", "musicPlaybackProgressRenderer")
        return PodcastEpisode(
            videoId = videoId,
            title = title,
            thumbnail = largest(row["thumbnail"]),
            description = text(row["description"])?.takeIf { it.isNotBlank() },
            date = date(row["subtitle"]),
            durationSec = durationSeconds(text((progress as? JsonObject)?.get("durationText"))),
        )
    }

    // "94K views • 1d ago": the last piece that isn't a view count
    private fun date(subtitle: JsonElement?): String? =
        runs(subtitle).map { it.trim() }
            .filter { it !in Separators && !it.contains("view", ignoreCase = true) }
            .lastOrNull()

    private fun author(column: JsonElement?): String? =
        runs(column).joinToString("").split("•", "·").map { it.trim() }
            .firstOrNull { it.isNotEmpty() && it.lowercase() !in NotAuthor }

    private fun continuation(root: JsonElement): String? =
        all(root, "nextContinuationData").firstNotNullOfOrNull { it["continuation"]?.string() }

    private fun largest(thumbnail: JsonElement?): String? =
        thumbnail?.let { all(it, "thumbnail") }.orEmpty()
            .firstNotNullOfOrNull { (it["thumbnails"] as? JsonArray)?.lastOrNull() as? JsonObject }
            ?.get("url")?.string()

    private fun runs(element: JsonElement?): List<String> =
        ((element as? JsonObject)?.get("runs") as? JsonArray).orEmpty()
            .mapNotNull { (it as? JsonObject)?.get("text")?.string() }

    private fun text(element: JsonElement?): String? =
        runs(element).takeIf { it.isNotEmpty() }?.joinToString("")?.trim()
            ?: ((element as? JsonObject)?.get("simpleText"))?.string()

    private fun JsonElement.path(vararg keys: String): JsonElement? {
        var at: JsonElement? = this
        for (key in keys) at = (at as? JsonObject)?.get(key) ?: return null
        return at
    }

    private fun JsonElement.string(): String? = (this as? JsonPrimitive)?.contentOrNull

    // every object under this key anywhere below, in document order: youtube moves its wrappers around, the inner renderers stay put
    private fun all(root: JsonElement, key: String): List<JsonObject> {
        val out = ArrayList<JsonObject>()
        fun walk(node: JsonElement) {
            when (node) {
                is JsonObject -> for ((k, v) in node) {
                    if (k == key && v is JsonObject) out += v
                    walk(v)
                }
                is JsonArray -> node.forEach(::walk)
                else -> Unit
            }
        }
        walk(root)
        return out
    }
}
