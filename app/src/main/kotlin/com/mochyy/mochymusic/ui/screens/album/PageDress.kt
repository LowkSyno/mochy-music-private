// PageDress.kt
// everything a page needs to wear its look from the ReEditor, worked out in one place, so an artist's page and every kind
// of playlist can be dressed up the way an album can. a page without a look gets nothing from here and stays as it was
package com.mochyy.mochymusic.ui.screens.album

import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import com.mochyy.mochymusic.ui.component.detail.CoverFx
import com.mochyy.mochymusic.ui.component.detail.DetailDressing
import com.mochyy.mochymusic.ui.component.detail.LocalDetailFont
import com.mochyy.mochymusic.ui.component.detail.LocalDetailInk
import com.mochyy.mochymusic.ui.component.detail.LocalDetailLook
import com.mochyy.mochymusic.ui.component.detail.LocalDetailMuted
import com.mochyy.mochymusic.ui.component.detail.LocalDetailPlayTint
import java.io.File

/** the keys pages other than albums keep their looks under */
internal fun artistPageKey(id: String) = "artist:$id"
internal fun playlistPageKey(id: String) = "playlist:$id"

class PageDress internal constructor(
    val key: String?,
    val look: AlbumLook?,
    /** the page's light: its own artwork's, or the cover's */
    val ambient: AlbumAmbient?,
    /** a picture or gif of its own, in place of the cover */
    val cover: (@Composable (Modifier) -> Unit)?,
    /** the moving cover: a clip of its own, a song's loop, or the page's usual one */
    val motion: String?,
    val dressing: DetailDressing?,
    internal val font: FontFamily?,
    private val onFrames: (AlbumAmbient) -> Unit,
    /** the moving cover is one someone picked */
    val ownMotion: Boolean,
) {
    val on: Boolean get() = look != null
    val page: Color? get() = if (look == null) null else look.background?.let { Color(it) } ?: ambient?.page
    val accent: Color? get() = if (look == null) null else look.tertiary?.let { Color(it) } ?: ambient?.accent
    val fx: CoverFx? get() = look?.coverFx
    val blend: Float? get() = look?.blend?.takeIf { look.dressed || it != 0.5f }
    val fullPage: Boolean get() = look?.fullPage == true
    val whole: Boolean get() = ownMotion && look?.artFill != true
    val onMotionColors: ((List<Color>) -> Unit)? = if (!ownMotion) null else { tones -> AlbumAmbientLight.fromTones(tones)?.let(onFrames) }

    fun titleArt(title: String): (@Composable () -> Unit)? = albumTitleArt(title, look)
}

/** the look kept under [key] and what it makes of the page. [coverUrl] and [motionUrl] are the page's own */
@Composable
internal fun rememberPageDress(key: String?, coverUrl: String?, motionUrl: String? = null): PageDress {
    val context = LocalContext.current
    LaunchedEffect(Unit) {
        AlbumLooks.load(context)
        ReFonts.load(context)
    }
    val looks by AlbumLooks.all.collectAsState()
    val fonts by ReFonts.all.collectAsState()
    val look = key?.let { looks[it] }
    val art = look?.artFile
    val video = art != null && look.artKind == MediaKind.VIDEO
    // only a dressed page asks for its light; the others keep the colour they always had
    val source = when {
        look == null -> null
        art != null && !video -> "file://$art"
        else -> coverUrl
    }
    val still by produceState(source?.let { AlbumAmbientLight.cached(it) }, source) {
        value = source?.let { AlbumAmbientLight.cached(it) ?: AlbumAmbientLight.extract(context, it) }
    }
    val own = look?.artLoop != null || video
    var frames by remember(key, own, look?.artLoop, art) { mutableStateOf<AlbumAmbient?>(null) }
    val ambient = frames?.takeIf { own } ?: still
    return remember(key, look, ambient, motionUrl, fonts) {
        PageDress(
            key = key,
            look = look,
            ambient = ambient,
            cover = if (art != null && !video) { mod -> ReArtwork(look, mod) } else null,
            motion = when {
                video -> Uri.fromFile(File(art!!)).toString()
                art != null -> null
                look?.artLoop != null -> look.artLoop
                look?.motion == false -> null
                else -> motionUrl
            },
            dressing = look?.dressing,
            font = ReFonts.family(look?.bodyFont),
            onFrames = { frames = it },
            ownMotion = own,
        )
    }
}

/** the page's pieces inside wear the look's colours, font and layout */
@Composable
internal fun DressedPage(dress: PageDress, content: @Composable () -> Unit) {
    val look = dress.look
    CompositionLocalProvider(
        LocalDetailInk provides (look?.primary?.let { Color(it) } ?: LocalDetailInk.current),
        LocalDetailMuted provides (look?.mutedInk ?: LocalDetailMuted.current),
        LocalDetailFont provides (dress.font ?: LocalDetailFont.current),
        LocalDetailLook provides (look?.detail ?: LocalDetailLook.current),
        LocalDetailPlayTint provides (dress.accent ?: LocalDetailPlayTint.current),
        content = content,
    )
    // a clip used as the artwork plays its own sound beside the picture
    if (look?.clipSound == true && look.artKind == MediaKind.VIDEO) look.artFile?.let { ReClipSound(it) }
}

/** the page's theme song, started once per visit: over silence, or over anything when the look says so */
@Composable
internal fun PageThemeSong(dress: PageDress, songs: List<String>, playing: () -> String?, busy: () -> Boolean, start: (Int) -> Unit) {
    var started by rememberSaveable(dress.key) { mutableStateOf(false) }
    val theme = dress.look?.themeSongId
    LaunchedEffect(theme, songs.size) {
        if (started || theme == null) return@LaunchedEffect
        val at = songs.indexOf(theme)
        if (at < 0) return@LaunchedEffect
        started = true
        if (playing() == theme || (busy() && dress.look?.themeOverMusic != true)) return@LaunchedEffect
        start(at)
    }
}

/** the quiet text's colour: its own, or a softer copy of the main ink, so it never disappears into a light page */
internal val AlbumLook.mutedInk: Color?
    get() = secondary?.let { Color(it) } ?: primary?.let { Color(it).copy(alpha = 0.62f) }
