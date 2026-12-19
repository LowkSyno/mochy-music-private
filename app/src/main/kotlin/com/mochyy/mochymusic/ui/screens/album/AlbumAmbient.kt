// AlbumAmbient.kt

package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import android.graphics.Bitmap
import android.util.LruCache
import androidx.compose.ui.graphics.Color
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import com.mochyy.mochymusic.backend.CanvasBackend
import com.mochyy.mochymusic.constants.CanvasThumbnailAnimationKey
import com.mochyy.mochymusic.constants.CanvasWifiOnlyKey
import com.mochyy.mochymusic.module.TrackQuery
import com.mochyy.mochymusic.module.catalog.CanvasArtwork
import com.mochyy.mochymusic.modules.graph.SlotItems
import com.mochyy.mochymusic.ui.player.canvasSources
import com.mochyy.mochymusic.ui.player.normalizeCanvasArtistName
import com.mochyy.mochymusic.ui.player.normalizeCanvasSongTitle
import com.mochyy.mochymusic.utils.DataSaver
import com.mochyy.mochymusic.utils.OfflineMode
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale

/** an album page's ambient light, the same as the iPhone app's: [page] is the colour along the bottom of the cover, so the cover melts into the page with no edge, kept dark enough for white text, and [accent] is a soft greyed version of the cover's main colour for Play */
data class AlbumAmbient(val page: Color, val accent: Color)

object AlbumAmbientLight {
    private val cache = LruCache<String, AlbumAmbient>(48)

    /** instantly, for a cover seen before */
    fun cached(url: String?): AlbumAmbient? = url?.let { cache.get(it) }

    suspend fun extract(context: Context, url: String): AlbumAmbient? {
        cache.get(url)?.let { return it }
        return try {
            withContext(Dispatchers.IO) {
                val request = ImageRequest.Builder(context)
                    .data(url)
                    .size(96, 96)
                    .allowHardware(false)
                    .memoryCachePolicy(coil3.request.CachePolicy.DISABLED)
                    .build()
                val bitmap = context.imageLoader.execute(request).image?.toBitmap() ?: return@withContext null
                val found = withContext(Dispatchers.Default) { from(bitmap) } ?: return@withContext null
                cache.put(url, found)
                found
            }
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            null
        }
    }

    internal fun from(bitmap: Bitmap): AlbumAmbient? {
        val width = bitmap.width
        val height = bitmap.height
        if (width < 6 || height < 6) return null
        val pixels = IntArray(width * height)
        bitmap.getPixels(pixels, 0, width, 0, 0, width, height)

        // the bottom rows, middle part only: the page shows the cover cut down to its middle
        var r = 0L
        var g = 0L
        var b = 0L
        var count = 0L
        for (y in (height - height / 6) until height) {
            for (x in (width / 6) until (width - width / 6)) {
                val pixel = pixels[y * width + x]
                r += (pixel shr 16) and 0xFF
                g += (pixel shr 8) and 0xFF
                b += pixel and 0xFF
                count++
            }
        }
        if (count == 0L) return null
        val bottom = FloatArray(3)
        android.graphics.Color.RGBToHSV((r / count).toInt(), (g / count).toInt(), (b / count).toInt(), bottom)
        bottom[1] = bottom[1].coerceAtMost(0.6f)
        bottom[2] = bottom[2].coerceIn(0.05f, 0.3f)
        val page = Color(android.graphics.Color.HSVToColor(bottom))

        // the whole cover's main colour, colourful pixels counting more, made soft for Play
        var mr = 0.0
        var mg = 0.0
        var mb = 0.0
        var total = 0.0
        for (pixel in pixels) {
            val pr = ((pixel shr 16) and 0xFF) / 255.0
            val pg = ((pixel shr 8) and 0xFF) / 255.0
            val pb = (pixel and 0xFF) / 255.0
            val high = maxOf(pr, pg, pb)
            val low = minOf(pr, pg, pb)
            val weight = 0.15 + (high - low) * 2 + high * 0.3
            mr += pr * weight
            mg += pg * weight
            mb += pb * weight
            total += weight
        }
        val main = FloatArray(3)
        android.graphics.Color.RGBToHSV(
            (mr / total * 255).toInt().coerceIn(0, 255),
            (mg / total * 255).toInt().coerceIn(0, 255),
            (mb / total * 255).toInt().coerceIn(0, 255),
            main,
        )
        main[1] = (main[1] * 0.7f).coerceAtMost(0.34f)
        main[2] = 0.5f
        return AlbumAmbient(page, Color(android.graphics.Color.HSVToColor(main)))
    }

    /**
     * the page's light from a playing video's frame colours (the canvas player's tones: the bottom left and bottom right
     * first, then the whole frame, then the top): the bottom's colour for the page, kept dark for white text, and the
     * top's softened for Play
     */
    fun fromTones(tones: List<Color>): AlbumAmbient? {
        if (tones.size < 4) return null
        val a = tones[0]
        val b = tones[1]
        val bottom = FloatArray(3)
        android.graphics.Color.RGBToHSV(
            (((a.red + b.red) / 2f) * 255).toInt().coerceIn(0, 255),
            (((a.green + b.green) / 2f) * 255).toInt().coerceIn(0, 255),
            (((a.blue + b.blue) / 2f) * 255).toInt().coerceIn(0, 255),
            bottom,
        )
        bottom[1] = bottom[1].coerceAtMost(0.6f)
        bottom[2] = bottom[2].coerceIn(0.05f, 0.3f)
        val top = FloatArray(3)
        android.graphics.Color.RGBToHSV((tones[3].red * 255).toInt(), (tones[3].green * 255).toInt(), (tones[3].blue * 255).toInt(), top)
        top[1] = (top[1] * 0.7f).coerceAtMost(0.34f)
        top[2] = 0.5f
        return AlbumAmbient(Color(android.graphics.Color.HSVToColor(bottom)), Color(android.graphics.Color.HSVToColor(top)))
    }

    // album → its moving cover link, or "" when it has none, so going back to an album doesn't ask again
    private val motionCache = LruCache<String, String>(64)

    private val http by lazy {
        okhttp3.OkHttpClient.Builder()
            .connectTimeout(8, java.util.concurrent.TimeUnit.SECONDS)
            .readTimeout(10, java.util.concurrent.TimeUnit.SECONDS)
            .build()
    }

    /**
     * the album's moving cover: Apple Music's motion art through artwork.boidu.dev like the iPhone, else Apple Music's or
     * Tidal's from the canvas sources in their set order. Never Spotify's, that one is a single song's. Null when
     * animated canvas is off, offline, on data saver, in battery saver, or on mobile data with "Wi-Fi only" set.
     */
    suspend fun motion(context: Context, album: String, artist: String, firstSong: String?, durationSec: Int?): CanvasArtwork? {
        if (OfflineMode.isOn) return null
        if (!context.dataStore.get(CanvasThumbnailAnimationKey, true)) return null
        if (DataSaver.isActive(context)) return null
        val network = context.getSystemService(android.net.ConnectivityManager::class.java)
        if (context.dataStore.get(CanvasWifiOnlyKey, true) && network?.isActiveNetworkMetered == true) return null
        val power = context.getSystemService(android.os.PowerManager::class.java)
        if (power?.isPowerSaveMode == true) return null
        if (artist.isBlank() || album.isBlank()) return null
        val key = "${artist.lowercase(Locale.ROOT)}|${album.lowercase(Locale.ROOT)}"
        motionCache.get(key)?.let { return if (it.isEmpty()) null else CanvasArtwork(albumName = album, artist = artist, animated = it) }
        // the album's own moving cover by album and artist, the way the iPhone asks; then the canvas sources by its first song
        val found = albumLoop(album, artist)?.let { CanvasArtwork(albumName = album, artist = artist, animated = it) }
            ?: fromCanvasSources(context, album, artist, firstSong, durationSec)
        val link = found?.preferredAnimationUrl
        motionCache.put(key, link.orEmpty())
        return found?.takeIf { !link.isNullOrBlank() }
    }

    // artwork.boidu.dev answers an album and artist with the album's moving cover from Apple Music, when it has one
    private suspend fun albumLoop(album: String, artist: String): String? = withContext(Dispatchers.IO) {
        try {
            val url = okhttp3.HttpUrl.Builder()
                .scheme("https")
                .host("artwork.boidu.dev")
                .addQueryParameter("s", album)
                .addQueryParameter("a", artist)
                .build()
            http.newCall(okhttp3.Request.Builder().url(url).build()).execute().use { response ->
                if (!response.isSuccessful) return@use null
                val body = response.body.string()
                // the old android canvas read both: the video, or the animated cover when there's no video
                val answer = org.json.JSONObject(body)
                val link = answer.optString("videoUrl").ifBlank { answer.optString("animated") }
                link.takeIf { it.startsWith("https://") }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            null
        }
    }

    private suspend fun fromCanvasSources(context: Context, album: String, artist: String, firstSong: String?, durationSec: Int?): CanvasArtwork? {
        if (CanvasBackend.providers.isEmpty()) return null
        // spotify's canvas belongs to one song, not the album, so it stays on the player
        val order = canvasSources(context).filter { it != SlotItems.CanvasSpotify }
        if (order.isEmpty()) return null
        val lead = normalizeCanvasArtistName(artist)
        if (lead.isBlank()) return null
        val title = normalizeCanvasSongTitle(firstSong ?: album).ifBlank { album }
        val storefront = Locale.getDefault().country.takeIf { it.length == 2 }?.lowercase(Locale.ROOT) ?: "us"
        val durationMs = durationSec?.takeIf { it > 0 }?.times(1000L)
        // with the album first, then without it the way the player asks, since a source can miss on the album's spelling
        for (withAlbum in listOf(album, null)) {
            val query = TrackQuery(title = title, artists = listOf(lead), album = withAlbum, durationMs = durationMs)
            val found = CanvasBackend.canvasForTrack(
                track = query,
                preferredOrder = order,
                allowSpotify = false,
                storefront = storefront,
            )
            if (!found?.preferredAnimationUrl.isNullOrBlank()) return found
        }
        return null
    }
}
