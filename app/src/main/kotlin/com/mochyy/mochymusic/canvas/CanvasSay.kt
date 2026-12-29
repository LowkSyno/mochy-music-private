// what one source of moving covers answered, and the plain web requests they all use

package com.mochyy.mochymusic.canvas

import com.mochyy.mochymusic.importer.account.DESKTOP_USER_AGENT
import com.mochyy.mochymusic.module.catalog.CanvasArtwork
import com.mochyy.mochymusic.utils.AppProxy
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

/** why a source has nothing to say about a song */
enum class CanvasTrouble { SignedOut, LoginExpired, LoginStuck, NoAnswer }

/** [artwork], or none: with [trouble] the source never got to look, without it the song really has none there. [code] is the web's own error number */
class CanvasSay(val artwork: CanvasArtwork?, val trouble: CanvasTrouble? = null, val code: Int? = null) {
    companion object {
        val None = CanvasSay(null)
    }
}

/** the web said no; -1 when nothing answered at all */
internal class CanvasWebException(val code: Int) : IOException("http $code")

internal val CanvasJson = Json { ignoreUnknownKeys = true; isLenient = true }

private val client: OkHttpClient by lazy {
    AppProxy.sharedClient.newBuilder()
        .connectTimeout(8, TimeUnit.SECONDS)
        .readTimeout(10, TimeUnit.SECONDS)
        .callTimeout(15, TimeUnit.SECONDS)
        .build()
}

internal fun canvasRequest(url: String, headers: Map<String, String> = emptyMap()): Request.Builder =
    Request.Builder().url(url).header("User-Agent", DESKTOP_USER_AGENT).apply { headers.forEach { (name, value) -> header(name, value) } }

/** the answer's bytes; anything but a yes is a [CanvasWebException] */
internal fun canvasBytes(request: Request): ByteArray {
    val response = try {
        client.newCall(request).execute()
    } catch (e: IOException) {
        throw CanvasWebException(-1).apply { initCause(e) }
    }
    return response.use { if (it.isSuccessful) it.body.bytes() else throw CanvasWebException(it.code) }
}

internal fun canvasText(url: String, headers: Map<String, String> = emptyMap()): String =
    canvasBytes(canvasRequest(url, headers).build()).decodeToString()

// bytes and not text: okhttp adds a charset to text, which spotify's servers turn down
internal fun canvasPost(url: String, json: String, headers: Map<String, String>): String =
    canvasBytes(canvasRequest(url, headers).post(json.encodeToByteArray().toRequestBody("application/json".toMediaType())).build()).decodeToString()

internal fun parseCanvasJson(text: String): JsonObject? = runCatching { CanvasJson.parseToJsonElement(text) as? JsonObject }.getOrNull()

internal fun JsonObject?.obj(name: String): JsonObject? = this?.get(name) as? JsonObject
internal fun JsonObject?.list(name: String): List<JsonElement> = (this?.get(name) as? JsonArray).orEmpty()
internal fun JsonObject?.text(name: String): String? = (this?.get(name) as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }

// ---- the tall version ----

private const val TallMark = "#tall"

/** a square moving cover, with the taller cut of the same clip beside it for a player with room for it */
internal fun canvasOf(square: String, tall: String?, title: String?, artist: String?, album: String?) = CanvasArtwork(
    name = title, artist = artist, albumName = album, animated = square, videoUrl = tall?.takeIf { it != square }?.plus(TallMark),
)

/** the tall cut kept by [canvasOf]; null for any other cover, whose second link can be anything */
internal val CanvasArtwork.tallUrl: String? get() = videoUrl?.takeIf { it.endsWith(TallMark) }?.removeSuffix(TallMark)
