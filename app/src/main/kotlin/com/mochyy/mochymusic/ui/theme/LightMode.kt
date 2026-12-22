// mochy's light mode: the pages drawn for it opt in with ThemedUi and read Ink and Paper instead of white and black, everything that hasn't been redrawn yet stays dark exactly as it was made, so a half done light mode never shows white text on a white page

package com.mochyy.mochymusic.ui.theme

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

/** mochy's light palette: a soft silver paper, white cards and near black ink, the dark look turned over rather than a new one */
object LightUi {
    val Paper = Color(0xFFF2F2F4)
    val Card = Color.White
    val Ink = Color(0xFF111113)
    val Muted = Color(0xFF6E6E76)
    val Chrome = Color(0xFFF8F8FA)
}

/** whether the app is set to light right now, after the phone and the look had their say; given once at the root */
val LocalAppLight = staticCompositionLocalOf { false }

/** whether the page being drawn right now is drawn light: only true inside ThemedUi while the app is light */
val LocalLightUi = staticCompositionLocalOf { false }

// the root's dark scheme, kept so a dark island inside a light page can go back to it
private val LocalDarkScheme = staticCompositionLocalOf<ColorScheme?> { null }

/** text, icons, hairlines and glass fills: white on mochy's dark, near black on its light */
val Ink: Color
    @Composable @ReadOnlyComposable
    get() = if (LocalLightUi.current) LightUi.Ink else Color.White

/** the simple look's own dark for the page being drawn (see CalmPage); null keeps it black */
val LocalCalmPaper = androidx.compose.runtime.compositionLocalOf<Color?> { null }

/** a page's own background: black on mochy's dark, silver paper on its light */
val Paper: Color
    @Composable @ReadOnlyComposable
    get() = if (LocalLightUi.current) LightUi.Paper else LocalCalmPaper.current ?: Color.Black

/** true while drawing light */
val isLightUi: Boolean
    @Composable @ReadOnlyComposable
    get() = LocalLightUi.current

/** [dark] as it was made, or [light] while drawing light */
@Composable
@ReadOnlyComposable
fun themed(dark: Color, light: Color): Color = if (LocalLightUi.current) light else dark

/** a page that was drawn for both: light while the app is light, as made otherwise */
@Composable
fun ThemedUi(content: @Composable () -> Unit) {
    val light = LocalAppLight.current
    val base = MaterialTheme.colorScheme
    val dark = LocalDarkScheme.current ?: base
    val scheme = remember(dark, light) { if (light) dark.toLight() else dark }
    // the providers are always there and only their values change, so flipping the theme keeps every scroll and state underneath
    CompositionLocalProvider(LocalLightUi provides light, LocalDarkScheme provides dark) {
        MaterialTheme(colorScheme = scheme, typography = MaterialTheme.typography, shapes = MaterialTheme.shapes) {
            CompositionLocalProvider(
                LocalContentColor provides if (light) LightUi.Ink else LocalContentColor.current,
                content = content,
            )
        }
    }
}

/** a whole page drawn for both: ThemedUi with the silver paper laid behind it while light, nothing behind it while dark so a look's own background still shows */
@Composable
fun ThemedPage(content: @Composable () -> Unit) {
    ThemedUi {
        val paper = if (LocalLightUi.current) LightUi.Paper else Color.Transparent
        androidx.compose.foundation.layout.Box(
            androidx.compose.ui.Modifier
                .fillMaxSize()
                .background(paper),
        ) { content() }
    }
}

/** a part of a light page that stays dark, like a cover's own scrim: back to the dark scheme and white ink */
@Composable
fun DarkUi(content: @Composable () -> Unit) {
    val dark = LocalDarkScheme.current ?: MaterialTheme.colorScheme
    CompositionLocalProvider(LocalLightUi provides false) {
        MaterialTheme(colorScheme = dark, typography = MaterialTheme.typography, shapes = MaterialTheme.shapes) {
            CompositionLocalProvider(LocalContentColor provides Color.White, content = content)
        }
    }
}

// mochy's dark scheme turned light, the accent kept where the user picked one
private fun ColorScheme.toLight(): ColorScheme = lightColorScheme(
    primary = LightUi.Ink,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFE4E4E8),
    onPrimaryContainer = LightUi.Ink,
    secondary = Color(0xFF3A3A40),
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFE4E4E8),
    onSecondaryContainer = LightUi.Ink,
    tertiary = tertiary,
    background = LightUi.Paper,
    onBackground = LightUi.Ink,
    surface = LightUi.Paper,
    onSurface = LightUi.Ink,
    surfaceVariant = Color(0xFFE8E8EC),
    onSurfaceVariant = LightUi.Muted,
    surfaceTint = LightUi.Paper,
    inverseSurface = Color(0xFF1C1C1E),
    inverseOnSurface = Color.White,
    error = Color(0xFFD92D20),
    onError = Color.White,
    outline = Color(0xFFC7C7CC),
    outlineVariant = Color(0xFFDCDCE0),
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color(0xFFF7F7F9),
    surfaceContainer = Color.White,
    surfaceContainerHigh = Color(0xFFEDEDF0),
    surfaceContainerHighest = Color(0xFFE6E6EA),
)

/** the pages drawn for light, by route, so the status bar knows when its icons should go dark */
object LightPages {
    private val routes = setOf("home", "search_input", "library", "mochy_settings", "customisation_settings", "search/{query}")

    fun has(route: String?): Boolean = route != null && route.substringBefore('?') in routes

    /** home's dark cover hero is still under the status bar, so its icons stay light even on a light page */
    var heroUnderStatusBar by mutableStateOf(false)

    /** true while a light page sits under the status bar, so player styles that tint the icons hand back dark ones */
    var statusIconsDark by mutableStateOf(false)
}
