// a banner of your own behind the id card on the profile page: a picture, or a gif or animated webp that keeps moving

package com.mochyy.mochymusic.ui.screens.profile

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.edit
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.ProfileBannerKey
import com.mochyy.mochymusic.constants.ProfileBannerOwnKey
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.screens.setup.onboarding.Onb
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbButton
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbButtonStyle
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.ChristmasBanner
import com.mochyy.mochymusic.utils.ChristmasDrop
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import timber.log.Timber
import java.io.File

object ProfileBanner {
    const val Prefix = "profile_banner_"
    /** a moving banner is kept as it is, so it has to stay small enough to play smoothly */
    const val MaxMovingBytes = 10L * 1024 * 1024
    /** a still picture is shrunk anyway, this only keeps huge files from stalling the phone while they're read */
    const val MaxStillBytes = 25L * 1024 * 1024
    /** a still banner is saved at most this wide */
    private const val MaxStillWidth = 1600

    /** where the banner was saved, null when the file was too big (or couldn't be read) */
    fun keep(context: Context, uri: Uri): String? = runCatching {
        val size = context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: -1L
        val moving = AvatarLoop.movingType(context, uri, MaxMovingBytes)
        val stamp = System.currentTimeMillis()
        if (moving != null) {
            val file = File(context.filesDir, "$Prefix$stamp.$moving")
            context.contentResolver.openInputStream(uri)!!.use { input -> file.outputStream().use { input.copyTo(it) } }
            return@runCatching file.absolutePath
        }
        if (size > MaxStillBytes) return@runCatching null
        // a still: shrunk to a sensible size, a png keeps its see-through parts
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it, null, bounds) }
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= MaxStillWidth) sample *= 2
        val decoded = context.contentResolver.openInputStream(uri)!!.use {
            BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
        } ?: return@runCatching null
        val scaled = if (decoded.width > MaxStillWidth) {
            Bitmap.createScaledBitmap(decoded, MaxStillWidth, (decoded.height * MaxStillWidth.toFloat() / decoded.width).toInt().coerceAtLeast(1), true)
        } else decoded
        val png = scaled.hasAlpha()
        val file = File(context.filesDir, "$Prefix$stamp.${if (png) "png" else "jpg"}")
        file.outputStream().use { scaled.compress(if (png) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG, 90, it) }
        file.absolutePath
    }.onFailure { Timber.w(it, "Couldn't keep the profile banner") }.getOrNull()

    /** sets (or with null removes) the banner, deleting the old file; taking a christmas one off brings your own back */
    suspend fun set(context: Context, path: String?) {
        val done = mutableListOf<String>()
        context.dataStore.edit { prefs ->
            done.clear()
            val old = prefs[ProfileBannerKey]
            val own = prefs[ProfileBannerOwnKey]
            val next = path ?: own?.takeIf { christmasOn(old) != null && File(it).exists() }
            if (next == null) prefs.remove(ProfileBannerKey) else prefs[ProfileBannerKey] = next
            prefs.remove(ProfileBannerOwnKey)
            listOfNotNull(old, own).filterTo(done) { it != next }
        }
        done.forEach { drop(context, it) }
    }

    private const val ChristmasPrefix = "${Prefix}xmas_"

    /** the christmas banner in [path], null for one of your own */
    fun christmasOn(path: String?): ChristmasBanner? {
        val name = path?.let { File(it).name }?.takeIf { it.startsWith(ChristmasPrefix) } ?: return null
        return ChristmasBanner.entries.firstOrNull { name.startsWith("$ChristmasPrefix${it.name}_") }
    }

    /** puts a christmas banner on and keeps your own one for afterwards; false when it couldn't be saved */
    suspend fun wearChristmas(context: Context, banner: ChristmasBanner): Boolean {
        // moving pictures play on android 9+, older ones get the still
        val moves = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P
        val file = File(context.filesDir, "$ChristmasPrefix${banner.name}_${System.currentTimeMillis()}.${if (moves) "webp" else "jpg"}")
        val saved = withContext(Dispatchers.IO) {
            runCatching {
                context.resources.openRawResource(if (moves) banner.loop else banner.still).use { input -> file.outputStream().use { input.copyTo(it) } }
            }.onFailure {
                Timber.w(it, "Couldn't save the christmas banner")
                file.delete()
            }.isSuccess
        }
        if (!saved) return false
        var last: String? = null
        context.dataStore.edit { prefs ->
            val old = prefs[ProfileBannerKey]?.takeIf { it.isNotBlank() }
            last = old?.takeIf { christmasOn(it) != null }
            if (old != null && last == null) prefs[ProfileBannerOwnKey] = old
            prefs[ProfileBannerKey] = file.absolutePath
        }
        last?.let { drop(context, it) }
        ChristmasDrop.keep(context, ChristmasDrop.bannerId(banner))
        return true
    }

    private fun drop(context: Context, path: String) {
        File(path).takeIf { it.parentFile == context.filesDir && it.name.startsWith(Prefix) }?.delete()
    }
}

/** the banner part of edit profile: a wide preview to tap, and remove once there is one */
@Composable
internal fun ProfileBannerPicker() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val banner by rememberPreference(ProfileBannerKey, "")
    var saving by remember { mutableStateOf(false) }
    val tooBig = stringResource(R.string.profile_banner_too_big)
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { picked ->
        if (picked == null) return@rememberLauncherForActivityResult
        saving = true
        scope.launch {
            val path = withContext(Dispatchers.IO) { ProfileBanner.keep(context.applicationContext, picked) }
            if (path == null) Toast.makeText(context, tooBig, Toast.LENGTH_LONG).show()
            else ProfileBanner.set(context.applicationContext, path)
            saving = false
        }
    }
    Column {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(16f / 7f)
                .clip(RoundedCornerShape(20.dp))
                .background(Color(0xFF4F4F4F))
                .clickable(indication = RemoteFocus, interactionSource = null, enabled = !saving) {
                    picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                },
        ) {
            if (banner.isNotBlank()) {
                AsyncImage(
                    model = File(banner),
                    contentDescription = stringResource(R.string.profile_banner_label),
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
            } else {
                Icon(
                    painterResource(R.drawable.add),
                    contentDescription = stringResource(R.string.profile_banner_label),
                    tint = Color.White.copy(alpha = 0.7f),
                    modifier = Modifier.size(34.dp),
                )
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(stringResource(R.string.profile_banner_hint), color = Onb.Faint, fontSize = 12.sp)
        if (banner.isNotBlank()) {
            Spacer(Modifier.height(10.dp))
            OnbButton(
                stringResource(R.string.profile_banner_remove),
                onClick = { scope.launch { ProfileBanner.set(context.applicationContext, null) } },
                style = OnbButtonStyle.Secondary,
            )
        }
    }
}

/** the banner as a painter, for drawing it behind something that isn't laid out for an image; null without a banner */
@Composable
internal fun rememberBannerPainter(): androidx.compose.ui.graphics.painter.Painter? {
    val banner by rememberPreference(ProfileBannerKey, "")
    if (banner.isBlank()) return null
    return coil3.compose.rememberAsyncImagePainter(File(banner))
}

/** draws [painter] filling the area like ContentScale.Crop, then a shade so white text on it stays readable */
internal fun androidx.compose.ui.graphics.drawscope.DrawScope.drawBanner(painter: androidx.compose.ui.graphics.painter.Painter) {
    val src = painter.intrinsicSize
    if (src == androidx.compose.ui.geometry.Size.Unspecified || src.width <= 0f || src.height <= 0f) {
        with(painter) { draw(size) }
    } else {
        val scale = maxOf(size.width / src.width, size.height / src.height)
        val w = src.width * scale
        val h = src.height * scale
        translate((size.width - w) / 2f, (size.height - h) / 2f) {
            with(painter) { draw(androidx.compose.ui.geometry.Size(w, h)) }
        }
    }
    drawRect(androidx.compose.ui.graphics.Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.3f), Color.Black.copy(alpha = 0.7f))))
}

/** the gold check beside your own name, when it's switched on in edit profile */
@Composable
internal fun ProfileVerifiedMark(size: androidx.compose.ui.unit.Dp, modifier: Modifier = Modifier) {
    val on by rememberPreference(com.mochyy.mochymusic.constants.ProfileVerifiedKey, false)
    // the owner gets the server-given seal instead of the self-given gold check
    if (rememberIsOwner()) {
        OwnerMark(size, modifier)
        return
    }
    if (!on) return
    androidx.compose.foundation.Image(
        painter = painterResource(R.drawable.profile_verified),
        contentDescription = null,
        modifier = modifier.size(size),
    )
}

/** edit profile's switch for the gold check */
@Composable
internal fun ProfileVerifiedSwitch() {
    val (on, setOn) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.ProfileVerifiedKey, false)
    androidx.compose.foundation.layout.Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Color(0xFF2C2C2C))
            .clickable { setOn(!on) }
            .padding(horizontal = 16.dp, vertical = 10.dp),
    ) {
        androidx.compose.foundation.Image(painterResource(R.drawable.profile_verified), contentDescription = null, modifier = Modifier.size(24.dp))
        androidx.compose.foundation.layout.Spacer(Modifier.size(12.dp))
        Text(stringResource(R.string.profile_verified_label), color = Color.White, fontSize = 15.sp, modifier = Modifier.weight(1f))
        com.mochyy.mochymusic.ui.component.AppSwitch(checked = on, onCheckedChange = setOn)
    }
}
