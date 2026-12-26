// DeviceArt.kt

package com.mochyy.mochymusic.ui.screens.devices

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.text.TextPaint
import android.text.TextUtils
import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.core.content.res.ResourcesCompat
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.link.DeviceKind
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// where a drawn device's screen sits in its picture: its four corners from the top left going round, 0 to 1, and its real shape
private class ScreenSpot(val corners: FloatArray, val aspect: Float)

private val TvSpot = ScreenSpot(floatArrayOf(0.0697f, 0.1515f, 0.9635f, 0.1835f, 0.9434f, 0.6861f, 0.0623f, 0.7098f), 1.23f / 0.70f)
private val DesktopSpot = ScreenSpot(floatArrayOf(0.2581f, 0.1796f, 0.9224f, 0.1472f, 0.9335f, 0.6047f, 0.2805f, 0.5961f), 1.05f / 0.66f)
private val TabletSpot = ScreenSpot(floatArrayOf(0.1283f, 0.1520f, 0.7285f, 0.0589f, 0.8345f, 0.9382f, 0.2411f, 0.9510f), 0.82f / 1.06f)
private val PhoneSpot = ScreenSpot(floatArrayOf(0.3952f, 0.0443f, 0.7798f, 0.1135f, 0.6322f, 0.9658f, 0.2546f, 0.9533f), 0.545f / 1.165f)

@get:DrawableRes
private val DeviceKind.art: Int
    get() = when (this) {
        DeviceKind.Tv -> R.drawable.device_tv
        DeviceKind.Desktop -> R.drawable.device_desktop
        DeviceKind.Tablet -> R.drawable.device_tablet
        DeviceKind.Phone -> R.drawable.device_phone
        DeviceKind.Car -> R.drawable.device_car
    }

private val DeviceKind.spot: ScreenSpot?
    get() = when (this) {
        DeviceKind.Tv -> TvSpot
        DeviceKind.Desktop -> DesktopSpot
        DeviceKind.Tablet -> TabletSpot
        DeviceKind.Phone -> PhoneSpot
        // a car has no screen to see from outside
        DeviceKind.Car -> null
    }

// a song as the drawn screens show it: its cover, that cover melted down to a few soft colours, and its words
@Immutable
internal class ScreenSong(val cover: Bitmap, val haze: Bitmap, val title: String, val artist: String)

// down to a handful of pixels, then doubled back up a step at a time so no edges are left
private fun melted(cover: Bitmap): Bitmap {
    var soft = Bitmap.createScaledBitmap(Bitmap.createScaledBitmap(cover, 24, 24, true), 4, 4, true)
    repeat(5) { soft = Bitmap.createScaledBitmap(soft, soft.width * 2, soft.height * 2, true) }
    return soft
}

// loads the cover once for every screen on the page; null while there's no song or no picture for it
@Composable
internal fun rememberScreenSong(url: String?, title: String?, artist: String?): ScreenSong? {
    val context = LocalContext.current
    var song by remember { mutableStateOf<ScreenSong?>(null) }
    LaunchedEffect(url, title, artist) {
        if (url == null || title == null) {
            song = null
            return@LaunchedEffect
        }
        song = withContext(Dispatchers.IO) {
            val request = ImageRequest.Builder(context).data(url).size(480).allowHardware(false).build()
            val cover = runCatching { context.imageLoader.execute(request).image?.toBitmap() }.getOrNull() ?: return@withContext null
            ScreenSong(cover, melted(cover), title, artist.orEmpty())
        }
    }
    return song
}

// one device in 3d, with what's playing laid onto its screen; a device that isn't around loses its colour
@Composable
internal fun DevicePicture(kind: DeviceKind, modifier: Modifier, song: ScreenSong? = null, away: Boolean = false) {
    val spot = kind.spot
    val context = LocalContext.current
    val pen = remember { ScreenPen(runCatching { ResourcesCompat.getFont(context, R.font.inter_bold) }.getOrNull()) }
    val shown = remember { Animatable(0f) }
    LaunchedEffect(song != null) { shown.animateTo(if (song != null) 1f else 0f, tween(500)) }
    // the last song stays on the screen while it fades away
    var last by remember { mutableStateOf(song) }
    if (song != null) last = song
    Box(modifier, contentAlignment = Alignment.Center) {
        Image(
            painterResource(kind.art),
            contentDescription = null,
            alpha = if (away) 0.6f else 1f,
            colorFilter = if (away) AwayFilter else null,
            modifier = Modifier
                .aspectRatio(1f)
                .fillMaxSize()
                .drawWithContent {
                    drawContent()
                    val on = last
                    if (spot != null && on != null && !away && shown.value > 0f) with(pen) { draw(spot, on, shown.value) }
                },
        )
    }
}

private val AwayFilter = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0.1f) })

// draws a little player flat, then leans it onto the screen by the screen's own four corners
private class ScreenPen(font: android.graphics.Typeface?) {
    private val lean = Matrix()
    private val fit = Matrix()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val words = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply { typeface = font }

    fun DrawScope.draw(spot: ScreenSpot, song: ScreenSong, alpha: Float) {
        val high = 400f
        val wide = high * spot.aspect
        val at = FloatArray(8) { spot.corners[it] * if (it % 2 == 0) size.width else size.height }
        lean.setPolyToPoly(floatArrayOf(0f, 0f, wide, 0f, wide, high, 0f, high), 0, at, 0, 4)
        drawIntoCanvas { canvas ->
            val c = canvas.nativeCanvas
            c.save()
            c.concat(lean)
            val round = 26f * minOf(1f, spot.aspect)
            picture(c, song.haze, 0f, 0f, wide, high, round, alpha)
            flat(0x66000000, alpha)
            c.drawRoundRect(0f, 0f, wide, high, round, round, paint)
            if (spot.aspect > 1f) {
                val side = high * 0.58f
                val left = high * 0.14f
                picture(c, song.cover, left, (high - side) / 2, side, side, 18f, alpha)
                val from = left + side + high * 0.1f
                text(c, song.title, from, high * 0.5f, wide - from - high * 0.1f, high * 0.115f, 0xFF, alpha)
                text(c, song.artist, from, high * 0.62f, wide - from - high * 0.1f, high * 0.08f, 0xA6, alpha)
            } else {
                // the cover and its two lines sit in the middle together, small enough that a wide tablet fits them too
                val side = minOf(wide * 0.8f, high * 0.54f)
                val left = (wide - side) / 2
                val top = (high - side * 1.42f) / 2
                picture(c, song.cover, left, top, side, side, 14f, alpha)
                text(c, song.title, left, top + side * 1.23f, side, side * 0.15f, 0xFF, alpha)
                text(c, song.artist, left, top + side * 1.4f, side, side * 0.115f, 0xA6, alpha)
            }
            // the glass catching the light over it all
            paint.shader = LinearGradient(0f, 0f, wide * 0.7f, high * 0.8f, intArrayOf(0x3DFFFFFF, 0x0DFFFFFF, 0), floatArrayOf(0f, 0.45f, 0.46f), Shader.TileMode.CLAMP)
            paint.alpha = (alpha * 255).toInt()
            c.drawRoundRect(0f, 0f, wide, high, round, round, paint)
            paint.shader = null
            c.restore()
        }
    }

    private fun flat(color: Int, alpha: Float) {
        paint.shader = null
        paint.color = color
        paint.alpha = ((color ushr 24) * alpha).toInt()
    }

    // a picture filling a rounded box, cut at the sides that don't fit
    private fun picture(c: android.graphics.Canvas, bitmap: Bitmap, x: Float, y: Float, w: Float, h: Float, round: Float, alpha: Float) {
        val scale = maxOf(w / bitmap.width, h / bitmap.height)
        fit.setScale(scale, scale)
        fit.postTranslate(x + (w - bitmap.width * scale) / 2, y + (h - bitmap.height * scale) / 2)
        paint.shader = BitmapShader(bitmap, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(fit) }
        paint.alpha = (alpha * 255).toInt()
        c.drawRoundRect(x, y, x + w, y + h, round, round, paint)
        paint.shader = null
    }

    private fun text(c: android.graphics.Canvas, words: String, x: Float, y: Float, room: Float, size: Float, strength: Int, alpha: Float) {
        val pen = this.words
        pen.textSize = size
        pen.color = android.graphics.Color.WHITE
        pen.alpha = (strength * alpha).toInt()
        c.drawText(TextUtils.ellipsize(words, pen, room, TextUtils.TruncateAt.END).toString(), x, y, pen)
    }
}
