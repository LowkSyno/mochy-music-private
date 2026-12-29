// CoverSheet.kt

package com.mochyy.mochymusic.ui.player.menu

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.Shader
import android.widget.Toast
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import coil3.compose.AsyncImage
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.size.Size
import coil3.toBitmap
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.sheetHandleRoom
import com.mochyy.mochymusic.ui.player.boxBlurPixels
import com.mochyy.mochymusic.ui.screens.album.saveReWallpaper
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.utils.resize
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** the cover, from the player's menu: keep the picture, or make it the phone's wallpaper */
@Composable
fun CoverSheet(onDismiss: () -> Unit) {
    val context = LocalContext.current
    val connection = LocalPlayerConnection.current ?: return
    val track by connection.uiState.trackInfo.collectAsState()
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    val saved = stringResource(R.string.melt_cover_saved)
    val failed = stringResource(R.string.melt_cover_failed)
    fun say(text: String) = Toast.makeText(context, text, Toast.LENGTH_SHORT).show()

    // the sheet stays up until the picture is there, so a slow one isn't cut off by closing it
    fun run(work: suspend (Bitmap) -> Boolean) {
        val url = track.thumbnailUrl
        if (busy) return
        busy = true
        scope.launch {
            try {
                val cover = url?.let { fullCover(context, it) }
                if (cover == null || !work(cover)) say(failed) else onDismiss()
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                say(failed)
            } finally {
                busy = false
            }
        }
    }

    MenuSheetSurface(onDismiss = onDismiss, wrapHeight = true) { _ ->
        Column(Modifier.padding(top = sheetHandleRoom()).padding(horizontal = 20.dp).padding(top = 10.dp, bottom = 28.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                AsyncImage(
                    model = track.thumbnailUrl, contentDescription = null, contentScale = ContentScale.Crop,
                    modifier = Modifier.size(64.dp).clip(RoundedCornerShape(12.dp)),
                )
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text(track.title, color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(track.artist, color = Color.White.copy(alpha = 0.6f), fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (busy) CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
            }
            Spacer(Modifier.height(18.dp))
            MenuRow(
                icon = R.drawable.save_cover, title = stringResource(R.string.melt_cover_save), note = stringResource(R.string.melt_cover_save_note), enabled = !busy,
                onClick = {
                    run { cover ->
                        when (saveReWallpaper(context, cover.asImageBitmap(), "${track.artist} ${track.title}")) {
                            true -> true.also { say(saved) }
                            // android 9 and older were asked where to put it instead
                            false -> true
                            null -> false
                        }
                    }
                },
            )
            Spacer(Modifier.height(8.dp))
            MenuRow(
                icon = R.drawable.out_phone, title = stringResource(R.string.melt_cover_wallpaper), note = stringResource(R.string.melt_cover_wallpaper_note), enabled = !busy,
                onClick = { run { cover -> offerWallpaper(context, cover) } },
            )
        }
    }
}

private suspend fun fullCover(context: Context, url: String): Bitmap? {
    // not every song has the biggest size, so the one on screen is the fallback
    for (link in listOf(url.resize(1200, 1200), url).distinct()) {
        val request = ImageRequest.Builder(context).data(link).size(Size.ORIGINAL).allowHardware(false).build()
        context.imageLoader.execute(request).image?.toBitmap()?.let { return it }
    }
    return null
}

// android's own "use as" page asks home screen, lock screen or both, so the app never needs the right to change it by itself
private suspend fun offerWallpaper(context: Context, cover: Bitmap): Boolean {
    val screen = context.resources.displayMetrics
    val width = minOf(screen.widthPixels, screen.heightPixels).coerceIn(720, 1440)
    val height = maxOf(screen.widthPixels, screen.heightPixels).coerceIn(width, width * 5 / 2)
    val file = withContext(Dispatchers.Default) {
        val page = coverWallpaper(cover, width, height)
        val dir = File(context.cacheDir, "images").apply { mkdirs() }
        File(dir, "wallpaper.png").also { file -> file.outputStream().use { page.compress(Bitmap.CompressFormat.PNG, 100, it) } }
    }
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.FileProvider", file)
    val use = Intent(Intent.ACTION_ATTACH_DATA)
        .setDataAndType(uri, "image/png")
        .putExtra("mimeType", "image/png")
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    context.startActivity(Intent.createChooser(use, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION))
    return true
}

/** the whole cover across the middle of a phone-shaped page, its top and bottom melting into its own colours */
internal fun coverWallpaper(cover: Bitmap, width: Int, height: Int): Bitmap {
    val page = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(page)
    val smooth = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
    val small = Bitmap.createScaledBitmap(cover, SoftPx, SoftPx, true).copy(Bitmap.Config.ARGB_8888, true)
    val pixels = IntArray(SoftPx * SoftPx)
    small.getPixels(pixels, 0, SoftPx, 0, 0, SoftPx, SoftPx)
    boxBlurPixels(pixels, SoftPx, SoftPx, SoftPx / 6)
    small.setPixels(pixels, 0, SoftPx, 0, 0, SoftPx, SoftPx)
    canvas.drawBitmap(small, null, Rect(0, 0, width, height), smooth)
    canvas.drawColor(0x33000000)
    val top = (height - width) / 2
    val layer = canvas.saveLayer(null, null)
    canvas.drawBitmap(cover, null, Rect(0, top, width, top + width), smooth)
    val fade = Paint().apply {
        xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN)
        shader = LinearGradient(
            0f, top.toFloat(), 0f, (top + width).toFloat(),
            intArrayOf(0, -0x1000000, -0x1000000, 0), floatArrayOf(0f, 0.2f, 0.8f, 1f), Shader.TileMode.CLAMP,
        )
    }
    canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), fade)
    canvas.restoreToCount(layer)
    return page
}

private const val SoftPx = 72
