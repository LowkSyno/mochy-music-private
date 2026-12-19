// YouTubeClipSearch.kt
// a search of all of youtube, not just youtube music, for the ReEditor's Find on YouTube: animated logos, intros and
// visualizers are ordinary uploads that youtube music's search never shows. it asks youtube's own web search the way
// the podcasts page asks youtube music, no key and no sign-in, and only reads ids, titles, lengths and thumbnails

package com.mochyy.mochymusic.ui.screens.album

import com.mochyy.mochymusic.utils.AppProxy
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale
import java.util.concurrent.TimeUnit

/** one video youtube's search turned up; [seconds] is null when it didn't say (shorts don't) */
internal data class YouTubeHit(val videoId: String, val title: String, val thumbnail: String, val seconds: Int?)

internal object YouTubeClipSearch {
    private const val ClientName = "WEB"
    private const val ClientVersion = "2.20251208.01.00"
    // youtube's own search filters: videos only, and videos under 4 minutes
    private const val VideosOnly = "EgIQAQ%3D%3D"
    private const val ShortVideos = "EgQQARgB"

    // the api host first, the site's own as a fallback, like the podcasts page
    private val Hosts = listOf(
        "https://youtubei.googleapis.com/youtubei/v1/search",
        "https://www.youtube.com/youtubei/v1/search",
    )

    private val http by lazy {
        AppProxy.sharedClient.newBuilder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .build()
    }

    /** youtube's results for [query] in its own order; [short] keeps to videos under 4 minutes. null when it couldn't be asked */
    suspend fun search(query: String, short: Boolean): List<YouTubeHit>? = withContext(Dispatchers.IO) {
        val locale = Locale.getDefault()
        val body = JSONObject()
            .put("context", JSONObject().put("client", JSONObject()
                .put("clientName", ClientName)
                .put("clientVersion", ClientVersion)
                .put("hl", locale.language.ifBlank { "en" })
                .put("gl", locale.country.takeIf { it.length == 2 } ?: "US")))
            .put("query", query)
            .put("params", if (short) ShortVideos else VideosOnly)
            .toString()
            .toRequestBody("application/json".toMediaType())
        for (host in Hosts) {
            try {
                val request = okhttp3.Request.Builder()
                    .url("$host?prettyPrint=false")
                    .post(body)
                    .header("X-YouTube-Client-Name", "1")
                    .header("X-YouTube-Client-Version", ClientVersion)
                    .apply {
                        if (host.contains("www.youtube.com")) {
                            header("Origin", "https://www.youtube.com")
                            header("Referer", "https://www.youtube.com/")
                        }
                    }
                    .build()
                val text = http.newCall(request).execute().use { r -> if (r.isSuccessful) r.body.string() else null } ?: continue
                val hits = LinkedHashMap<String, YouTubeHit>()
                collect(JSONObject(text), hits)
                return@withContext hits.values.toList()
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                // the next host
            }
        }
        null
    }

    // walks the whole answer: youtube moves its shelves around, but a video is always a videoRenderer, and a short a shortsLockupViewModel
    private fun collect(node: Any?, into: MutableMap<String, YouTubeHit>) {
        when (node) {
            is JSONObject -> {
                node.optJSONObject("videoRenderer")?.let { video(it) }?.let { into.putIfAbsent(it.videoId, it) }
                node.optJSONObject("shortsLockupViewModel")?.let { short(it) }?.let { into.putIfAbsent(it.videoId, it) }
                val keys = node.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    if (key == "videoRenderer" || key == "shortsLockupViewModel") continue
                    collect(node.opt(key), into)
                }
            }
            is JSONArray -> for (i in 0 until node.length()) collect(node.opt(i), into)
        }
    }

    private fun video(v: JSONObject): YouTubeHit? {
        val id = v.optString("videoId").takeIf { it.length == 11 } ?: return null
        val title = v.optJSONObject("title")?.let { t ->
            t.optJSONArray("runs")?.let { runs -> (0 until runs.length()).joinToString("") { runs.optJSONObject(it)?.optString("text").orEmpty() } }
                ?: t.optString("simpleText")
        }.orEmpty().ifBlank { "Video" }
        // a live stream has no length and can't be saved
        val length = v.optJSONObject("lengthText")?.optString("simpleText")?.takeIf { it.isNotBlank() } ?: return null
        return YouTubeHit(id, title, "https://i.ytimg.com/vi/$id/hqdefault.jpg", seconds(length))
    }

    private fun short(s: JSONObject): YouTubeHit? {
        val id = s.optJSONObject("onTap")?.optJSONObject("innertubeCommand")?.optJSONObject("reelWatchEndpoint")?.optString("videoId")
            ?.takeIf { it.length == 11 }
            ?: s.optString("entityId").removePrefix("shorts-shelf-item-").takeIf { it.length == 11 }
            ?: return null
        val title = s.optJSONObject("overlayMetadata")?.optJSONObject("primaryText")?.optString("content").orEmpty().ifBlank { "Short" }
        return YouTubeHit(id, title, "https://i.ytimg.com/vi/$id/hqdefault.jpg", null)
    }

    // "0:45", "3:12" or "1:02:03" in seconds
    private fun seconds(text: String): Int? {
        val parts = text.trim().split(':').map { it.toIntOrNull() ?: return null }
        return parts.fold(0) { total, n -> total * 60 + n }
    }
}
