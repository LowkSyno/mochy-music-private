// talks to youtube music for podcasts: the catalog pack only reads songs, albums and artists, so shows and episodes are asked for here

package com.mochyy.mochymusic.podcasts

import android.util.LruCache
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.contentType
import io.ktor.http.isSuccess
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import java.util.Locale

/** the podcasts chip on the search page */
val PodcastSearchFilter = com.mochyy.mochymusic.module.catalog.SearchFilter(PodcastApi.ShowsFilter)

object PodcastApi {
    // the youtube music web client, the only one that answers with podcast pages
    private const val ClientName = "WEB_REMIX"
    private const val ClientVersion = "1.20251208.03.00"
    /** youtube music's own search filter for podcast shows */
    const val ShowsFilter = "EgWKAQJQAWoKEAkQBRAKEAMQBA%3D%3D"

    // the api host first, the site's own as a fallback; neither needs a key
    private val Hosts = listOf(
        "https://youtubei.googleapis.com/youtubei/v1/",
        "https://music.youtube.com/youtubei/v1/",
    )
    private const val SiteOrigin = "https://music.youtube.com"

    private val json = Json { ignoreUnknownKeys = true }
    private val client by lazy {
        HttpClient(OkHttp) {
            expectSuccess = false
            install(HttpTimeout) {
                connectTimeoutMillis = 10_000
                requestTimeoutMillis = 20_000
            }
        }
    }

    // a show opened again (back from the player) shows at once
    private val shows = LruCache<String, PodcastShowPage>(24)

    fun cachedShow(id: String): PodcastShowPage? = shows.get(id)

    suspend fun search(query: String): Result<PodcastSearchPage> = call("search") {
        put("query", query)
        put("params", ShowsFilter)
    }.map(PodcastParse::search)

    suspend fun searchMore(continuation: String): Result<PodcastSearchPage> =
        call("search") { put("continuation", continuation) }.map(PodcastParse::search)

    suspend fun show(id: String): Result<PodcastShowPage> =
        call("browse") { put("browseId", id) }
            .mapCatching { PodcastParse.showPage(id, it) ?: error("not a podcast page") }
            .onSuccess { shows.put(id, it) }

    suspend fun moreEpisodes(continuation: String): Result<PodcastEpisodePage> =
        call("browse") { put("continuation", continuation) }.map(PodcastParse::episodes)

    private suspend fun call(
        endpoint: String,
        fill: kotlinx.serialization.json.JsonObjectBuilder.() -> Unit,
    ): Result<JsonElement> = withContext(Dispatchers.IO) {
        val body = buildJsonObject {
            putJsonObject("context") {
                putJsonObject("client") {
                    put("clientName", ClientName)
                    put("clientVersion", ClientVersion)
                    put("hl", Locale.getDefault().language.ifBlank { "en" })
                    put("gl", Locale.getDefault().country.takeIf { it.length == 2 } ?: "US")
                }
            }
            fill()
        }.toString()
        var failure: Throwable = IllegalStateException("no podcast host answered")
        for (host in Hosts) {
            try {
                val response = client.post(host + endpoint + "?prettyPrint=false") {
                    contentType(ContentType.Application.Json)
                    if (host.contains("music.youtube.com")) {
                        header("Origin", SiteOrigin)
                        header("Referer", "$SiteOrigin/")
                    }
                    setBody(body)
                }
                if (!response.status.isSuccess()) {
                    failure = IllegalStateException("podcast host said ${response.status.value}")
                    continue
                }
                val parsed = json.parseToJsonElement(response.bodyAsText())
                if (parsed !is JsonObject) continue
                return@withContext Result.success(parsed)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                failure = e
            }
        }
        Result.failure(failure)
    }
}
