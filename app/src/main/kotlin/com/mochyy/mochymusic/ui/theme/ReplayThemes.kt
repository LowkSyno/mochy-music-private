// re:play's own flagship themes: each one is a deep tinted black, cards in a matching shade, an accent colour, and a
// soft glow of its colours behind every page. they plug into mochy's look engine as a built-in look, so the whole
// app follows them the way it follows a theme module, without installing anything. a look module that brings its
// own theme or background still wins. the glow is a still picture, so it costs nothing per frame

package com.mochyy.mochymusic.ui.theme

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import com.mochyy.mochymusic.modules.skin.GradientKind
import com.mochyy.mochymusic.modules.skin.ModuleSkin
import com.mochyy.mochymusic.modules.skin.PageBackground
import com.mochyy.mochymusic.modules.skin.SkinAppBackground
import com.mochyy.mochymusic.modules.skin.SkinColor
import com.mochyy.mochymusic.modules.skin.SkinTheme
import com.mochyy.mochymusic.modules.skin.ThemeColors
import com.mochyy.mochymusic.modules.skin.ThemeCorners
import com.mochyy.mochymusic.modules.skin.ThemeMotion
import com.mochyy.mochymusic.modules.skin.ThemePress

/** which re:play theme is on, its id or empty for mochy's own black */
val ReplayThemeKey = stringPreferencesKey("replayTheme")

/** how strong the glow behind the pages is: 0 off, 1 soft, 2 rich */
val ReplayThemeGlowKey = intPreferencesKey("replayThemeGlow")

/** one flagship theme: the paper, the cards, the words, the accent, and the three colours of its glow */
data class ReplayTheme(
    val id: String,
    val name: String,
    val tagline: String,
    val background: Color,
    val surface: Color,
    val ink: Color,
    val muted: Color,
    val accent: Color,
    val glow: List<Color>,
)

object ReplayThemes {
    /** a built-in look's module id starts with this, so the background knows to draw the theme's glow */
    const val Prefix = "replay.theme."

    val all: List<ReplayTheme> = listOf(
        ReplayTheme(
            "aurora", "Aurora", "Northern lights over a midnight sky",
            background = Color(0xFF06070F), surface = Color(0xFF14162A), ink = Color(0xFFF4F3FF), muted = Color(0xFFA9A8C8),
            accent = Color(0xFF8B7BFF), glow = listOf(Color(0xFF6A5CFF), Color(0xFF00D3B5), Color(0xFF3AA0FF)),
        ),
        ReplayTheme(
            "sunset", "Sunset Boulevard", "Pink and orange, golden hour forever",
            background = Color(0xFF0F0607), surface = Color(0xFF241417), ink = Color(0xFFFFF4F1), muted = Color(0xFFCFA9A6),
            accent = Color(0xFFFF7A59), glow = listOf(Color(0xFFFF4D8D), Color(0xFFFF9A3C), Color(0xFFB5427A)),
        ),
        ReplayTheme(
            "gold", "Midnight Gold", "Black and gold, like a limited edition",
            background = Color(0xFF080705), surface = Color(0xFF1B1811), ink = Color(0xFFFFF8E8), muted = Color(0xFFBFB394),
            accent = Color(0xFFFFC94D), glow = listOf(Color(0xFFC99A2E), Color(0xFF5A4212), Color(0xFFFFC94D)),
        ),
        ReplayTheme(
            "ocean", "Ocean Depth", "Deep blue with light coming through",
            background = Color(0xFF030A12), surface = Color(0xFF0F1D2B), ink = Color(0xFFEFF8FF), muted = Color(0xFF9DB4C8),
            accent = Color(0xFF3AC8FF), glow = listOf(Color(0xFF0077FF), Color(0xFF00C6FF), Color(0xFF004E92)),
        ),
        ReplayTheme(
            "sakura", "Sakura", "Soft blossom pink and lilac",
            background = Color(0xFF0E070C), surface = Color(0xFF21141D), ink = Color(0xFFFFF2F7), muted = Color(0xFFC9A9BA),
            accent = Color(0xFFFF8FB1), glow = listOf(Color(0xFFFF8FB1), Color(0xFFB57BFF), Color(0xFFFFC2D6)),
        ),
        ReplayTheme(
            "neon", "Neon Tokyo", "Magenta and cyan, city at 2am",
            background = Color(0xFF07040E), surface = Color(0xFF180F27), ink = Color(0xFFFBF2FF), muted = Color(0xFFB4A4C9),
            accent = Color(0xFFFF3CAC), glow = listOf(Color(0xFFFF3CAC), Color(0xFF2B86C5), Color(0xFF784BA0)),
        ),
        ReplayTheme(
            "emerald", "Emerald", "Forest green with a mint glow",
            background = Color(0xFF030B07), surface = Color(0xFF0F2018), ink = Color(0xFFEFFFF7), muted = Color(0xFF9CC4AF),
            accent = Color(0xFF2EE59D), glow = listOf(Color(0xFF00D39A), Color(0xFF0B6E4F), Color(0xFF7CFFCB)),
        ),
        ReplayTheme(
            "titanium", "Titanium", "Brushed grey, quiet and premium",
            background = Color(0xFF0A0B0D), surface = Color(0xFF1B1D21), ink = Color(0xFFF2F4F7), muted = Color(0xFFA7ADB7),
            accent = Color(0xFFC9D1DC), glow = listOf(Color(0xFF8E9AAF), Color(0xFF4A5568), Color(0xFFD7DCE3)),
        ),
        ReplayTheme(
            "crimson", "Crimson", "Deep red, turned all the way up",
            background = Color(0xFF0D0405), surface = Color(0xFF210E11), ink = Color(0xFFFFF1F2), muted = Color(0xFFCCA2A7),
            accent = Color(0xFFFF4D5E), glow = listOf(Color(0xFFC81D3A), Color(0xFFFF6A3D), Color(0xFF5C0A1A)),
        ),
    )

    fun byId(id: String?): ReplayTheme? = all.firstOrNull { it.id == id }

    /** the theme a built-in look stands for, from its module id */
    fun ofSkin(skin: ModuleSkin): ReplayTheme? =
        if (skin.moduleId.startsWith(Prefix)) byId(skin.moduleId.removePrefix(Prefix)) else null

    // one look per theme, made once: the look engine compares looks by identity
    private val skins = HashMap<String, ModuleSkin>()

    private fun skinOf(t: ReplayTheme): ModuleSkin = skins.getOrPut(t.id) {
        ModuleSkin(
            moduleId = Prefix + t.id,
            moduleName = "Re:Play ${t.name}",
            players = emptyList(),
            font = null,
            pages = emptyList(),
            files = null,
            base = null,
            theme = SkinTheme(
                corners = ThemeCorners.Mochy,
                colors = ThemeColors(
                    background = SkinColor.Fixed(t.background),
                    surface = SkinColor.Fixed(t.surface),
                    ink = SkinColor.Fixed(t.ink),
                    muted = SkinColor.Fixed(t.muted),
                    accent = SkinColor.Fixed(t.accent),
                ),
                outline = 0.dp,
                press = ThemePress.Mochy,
                pressWhen = null,
                motion = ThemeMotion.Mochy,
                motionWhen = null,
                cover = emptyList(),
                screen = emptyList(),
                startup = null,
            ),
            // the background itself is drawn by ReplayThemeBackdrop; this fill only stands in where something reads it
            appBackground = SkinAppBackground(
                background = PageBackground.Fill(listOf(SkinColor.Fixed(t.background), SkinColor.Fixed(t.surface)), GradientKind.Vertical),
                dim = 0f,
            ),
        )
    }

    /** turns the theme with [id] on, or mochy's own black back for an unknown or empty id */
    fun apply(id: String?) {
        val t = byId(id)
        com.mochyy.mochymusic.modules.skin.ActiveSkin.useBuiltIn(t?.let(::skinOf))
    }
}

/** the theme's glow: its paper with three soft pools of its colours, strong or soft by [glow] (0 off, 1 soft, 2 rich) */
@Composable
fun ReplayThemeBackdrop(theme: ReplayTheme, glow: Int, modifier: Modifier = Modifier) {
    val strength = remember(glow) {
        when (glow) {
            0 -> 0f
            1 -> 0.28f
            else -> 0.5f
        }
    }
    Box(
        modifier
            .fillMaxSize()
            .background(theme.background)
            .drawWithCache {
                val r = size.maxDimension * 0.6f
                val pools = listOf(
                    Offset(size.width * 0.12f, size.height * 0.08f) to theme.glow[0],
                    Offset(size.width * 0.95f, size.height * 0.3f) to theme.glow.getOrElse(1) { theme.glow[0] },
                    Offset(size.width * 0.35f, size.height * 0.95f) to theme.glow.getOrElse(2) { theme.glow[0] },
                ).map { (c, color) ->
                    Brush.radialGradient(0f to color.copy(alpha = strength), 1f to Color.Transparent, center = c, radius = r)
                }
                val veil = Brush.verticalGradient(0f to Color.Transparent, 0.5f to theme.background.copy(alpha = 0.35f), 1f to Color.Transparent)
                onDrawBehind {
                    if (strength > 0f) pools.forEach { drawRect(it) }
                    drawRect(veil)
                }
            },
    )
}
