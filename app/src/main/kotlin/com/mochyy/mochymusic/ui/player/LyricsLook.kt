// LyricsLook.kt
// the font and sung colour the lyrics are drawn with: the one picked in settings, or the album's own from the
// ReEditor while a song from a dressed-up album plays
package com.mochyy.mochymusic.ui.player

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.constants.LyricsFontKey
import com.mochyy.mochymusic.ui.screens.album.AlbumLooks
import com.mochyy.mochymusic.ui.screens.album.ReFonts
import com.mochyy.mochymusic.utils.rememberPreference

@Immutable
data class LyricsLook(
    /** null keeps the app's own lyric font */
    val font: FontFamily? = null,
    /** the weight a built-in font is drawn at; null for a font from files, which draws as it is */
    val weight: FontWeight? = null,
    /** the colour of the line being sung; null keeps white */
    val sung: Color? = null,
) {
    /** the weight a line is drawn at: the app's bold steps with its own font, or the picked font's own weight */
    fun weightFor(appWeight: FontWeight): FontWeight = if (font == null) appWeight else weight ?: FontWeight.Normal

    fun applyTo(style: TextStyle): TextStyle = if (font == null) style else style.copy(fontFamily = font)
}

val LocalLyricsLook = staticCompositionLocalOf { LyricsLook() }

/** the look for whatever's playing now */
@Composable
fun rememberLyricsLook(): LyricsLook {
    val context = LocalContext.current
    LaunchedEffect(Unit) {
        ReFonts.load(context)
        AlbumLooks.load(context)
    }
    val (picked) = rememberPreference(LyricsFontKey, defaultValue = "")
    val connection = LocalPlayerConnection.current
    val metadata = connection?.mediaMetadata?.collectAsState()?.value
    val looks by AlbumLooks.all.collectAsState()
    // read so an added font that finishes loading redraws the lyrics in it
    val fonts by ReFonts.all.collectAsState()
    // the album's own look first, then its artist's
    val album = metadata?.album?.id?.let { looks[it] } ?: metadata?.artists?.firstNotNullOfOrNull { a -> a.id?.let { looks["artist:$it"] } }
    val key = album?.lyricsFont ?: picked.takeIf { it.isNotEmpty() }
    return remember(key, album?.lyrics, fonts) {
        val family = ReFonts.family(key)
        LyricsLook(
            font = family,
            weight = if (family == null) null else ReFonts.weight(key),
            sung = album?.lyrics?.let { Color(it) },
        )
    }
}

@Composable
fun ProvideLyricsLook(content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalLyricsLook provides rememberLyricsLook(), content = content)
}
