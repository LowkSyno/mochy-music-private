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
     * the album's moving cover: Apple Music's motion art, or Tidal's video cover, from the canvas sources in their set
     * order. Never Spotify's, that one is a single song's. Null when animated canvas is off, on data saver, in battery
     * saver, or on mobile data with "Wi-Fi only" set.
     */
    suspend fun motion(context: Context, album: String, artist: String, firstSong: String?, durationSec: Int?): CanvasArtwork? {
        if (CanvasBackend.providers.isEmpty()) return null
        if (!context.dataStore.get(CanvasThumbnailAnimationKey, true)) return null
        if (DataSaver.isActive(context)) return null
        val network = context.getSystemService(android.net.ConnectivityManager::class.java)
        if (context.dataStore.get(CanvasWifiOnlyKey, true) && network?.isActiveNetworkMetered == true) return null
        val power = context.getSystemService(android.os.PowerManager::class.java)
        if (power?.isPowerSaveMode == true) return null
        val order = canvasSources(context).filter { it != SlotItems.CanvasSpotify }
        if (order.isEmpty()) return null
        val lead = normalizeCanvasArtistName(artist)
        if (lead.isBlank() || album.isBlank()) return null
        val title = normalizeCanvasSongTitle(firstSong ?: album).ifBlank { album }
        val storefront = Locale.getDefault().country.takeIf { it.length == 2 }?.lowercase(Locale.ROOT) ?: "us"
        val query = TrackQuery(
            title = title,
            artists = listOf(lead),
            album = album,
            durationMs = durationSec?.takeIf { it > 0 }?.times(1000L),
        )
        return CanvasBackend.canvasForTrack(
            track = query,
            preferredOrder = order,
            allowSpotify = false,
            storefront = storefront,
        )?.takeIf { !it.preferredAnimationUrl.isNullOrBlank() }
    }
}
