// flagship themes: re:play's own colour looks. a big preview of the one that's on, a row of little phones to pick
// from (mochy's own black first), and how strong the glow behind the pages is. picking one puts it on straight away

package com.mochyy.mochymusic.ui.screens.gesture

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.modules.skin.ActiveSkin
import com.mochyy.mochymusic.ui.screens.audiolab.LabColors
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.ReplayTheme
import com.mochyy.mochymusic.ui.theme.ReplayThemeBackdrop
import com.mochyy.mochymusic.ui.theme.ReplayThemeGlowKey
import com.mochyy.mochymusic.ui.theme.ReplayThemeKey
import com.mochyy.mochymusic.ui.theme.ReplayThemes
import com.mochyy.mochymusic.utils.rememberPreference

/** what a search for themes scrolls to */
internal const val FlagshipThemesHighlightKey = "Flagship themes"

// mochy's own look, shown as the first choice so there's always a way back
private val MochyBlack = ReplayTheme(
    id = "", name = "Mochy", tagline = "The original black",
    background = Color(0xFF000000), surface = Color(0xFF1A1A1A), ink = Color.White, muted = Color(0xFF9A9A9A),
    accent = Color.White, glow = listOf(Color(0xFF3A3A3A), Color(0xFF1F1F1F), Color(0xFF2C2C2C)),
)

private val PhoneShape = RoundedCornerShape(24.dp)
private val PhoneWidth = 118.dp
private val PhoneHeight = 210.dp
private val GlowNames = listOf("Off", "Soft", "Rich")

@Composable
internal fun FlagshipThemesSection(modifier: Modifier = Modifier, rowModifier: Modifier = Modifier) {
    val haptic = LocalHapticFeedback.current
    val (themeId, setThemeId) = rememberPreference(ReplayThemeKey, "")
    val (glow, setGlow) = rememberPreference(ReplayThemeGlowKey, 2)
    val current = ReplayThemes.byId(themeId) ?: MochyBlack
    val choices = remember { listOf(MochyBlack) + ReplayThemes.all }
    // a look module with its own colours sits on top of these, so say so instead of looking broken
    val moduleWins = ActiveSkin.theme?.skin?.let { ReplayThemes.ofSkin(it) == null } == true ||
        (ActiveSkin.appBackground?.skin?.let { ReplayThemes.ofSkin(it) == null } == true)

    val pick: (ReplayTheme) -> Unit = { t ->
        if (t.id != themeId) {
            haptic.performHapticFeedback(HapticFeedbackType.Confirm)
            setThemeId(t.id)
            // on at once, not on the next frame the main screen gets round to it
            ReplayThemes.apply(t.id)
        }
    }

    Column(modifier.fillMaxWidth()) {
        HeroCard(current, glow, moduleWins)
        Spacer(Modifier.height(11.dp))

        val listState = rememberLazyListState()
        LaunchedEffect(Unit) {
            val at = choices.indexOfFirst { it.id == themeId }
            if (at > 0) listState.scrollToItem((at - 1).coerceAtLeast(0))
        }
        LazyRow(
            state = listState,
            modifier = rowModifier.fillMaxWidth(),
            contentPadding = PaddingValues(horizontal = CustomisePageMargin),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            items(choices, key = { it.id.ifEmpty { "mochy" } }) { t ->
                ThemePhone(theme = t, glow = glow, selected = t.id == themeId, onClick = { pick(t) })
            }
        }

        Spacer(Modifier.height(11.dp))
        GlowCard(
            glow = glow,
            accent = current.accent,
            enabled = current.id.isNotEmpty(),
            onGlow = { g ->
                if (g != glow) {
                    haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
                    setGlow(g)
                }
            },
        )
    }
}

// the big card up top: the theme that's on, drawn in its own colours and glow
@Composable
private fun HeroCard(theme: ReplayTheme, glow: Int, moduleWins: Boolean) {
    val accent by animateColorAsState(theme.accent, label = "heroAccent")
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(StyleCardHeight + 24.dp)
            .clip(CardShape)
            .background(LabColors.card),
    ) {
        ReplayThemeBackdrop(theme, if (theme.id.isEmpty()) 2 else glow.coerceAtLeast(1), Modifier.matchParentSize())
        // a sheen across the top so it reads as glass
        Box(
            Modifier
                .matchParentSize()
                .background(Brush.verticalGradient(0f to Color.White.copy(alpha = 0.07f), 0.45f to Color.Transparent)),
        )
        Column(Modifier.padding(start = CardTextInset, top = CardTextInset, end = CardTextInset)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Flagship themes", style = CardLabelStyle, color = theme.ink.copy(alpha = 0.9f))
                Spacer(Modifier.width(8.dp))
                Text(
                    "RE:PLAY",
                    fontSize = 9.sp,
                    fontWeight = FontWeight.Black,
                    letterSpacing = 1.2.sp,
                    color = theme.background,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(accent)
                        .padding(horizontal = 7.dp, vertical = 2.dp),
                )
            }
            Spacer(Modifier.height(6.dp))
            Text(
                text = if (moduleWins) "A look module with its own colours is on, it wins over these. Turn it off in Modules to see them" else theme.tagline,
                style = CaptionStyle,
                color = theme.ink.copy(alpha = 0.6f),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        // the theme's colours as little dots, accent first
        Row(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(top = 58.dp, end = CardTextInset),
            horizontalArrangement = Arrangement.spacedBy((-6).dp),
        ) {
            (listOf(theme.accent) + theme.glow).forEach { c ->
                Box(
                    Modifier
                        .size(22.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.35f))
                        .padding(2.dp)
                        .clip(CircleShape)
                        .background(c),
                )
            }
        }
        Text(
            text = theme.name,
            style = CardValueStyle.copy(color = theme.ink),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .align(Alignment.BottomStart)
                .padding(start = CardTextInset, end = CardTextInset, bottom = 24.dp),
        )
    }
}

// one choice: a little phone showing the theme on a fake home page, with its name under it
@Composable
private fun ThemePhone(theme: ReplayTheme, glow: Int, selected: Boolean, onClick: () -> Unit) {
    val lift by animateFloatAsState(if (selected) 1f else 0.94f, spring(dampingRatio = 0.6f, stiffness = 500f), label = "phoneLift")
    val ring by animateColorAsState(if (selected) theme.accent else Color.White.copy(alpha = 0.08f), label = "phoneRing")
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(PhoneWidth)) {
        Box(
            modifier = Modifier
                .scale(lift)
                .size(PhoneWidth, PhoneHeight)
                .clip(PhoneShape)
                .border(if (selected) 2.5.dp else 1.dp, ring, PhoneShape)
                .clickable(onClick = onClick),
        ) {
            ReplayThemeBackdrop(theme, if (theme.id.isEmpty()) 2 else glow.coerceAtLeast(1), Modifier.fillMaxSize())
            Column(Modifier.padding(10.dp)) {
                // the status bar's pill
                Box(
                    Modifier
                        .align(Alignment.CenterHorizontally)
                        .size(34.dp, 8.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.7f)),
                )
                Spacer(Modifier.height(10.dp))
                // a hero cover in the theme's glow
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(62.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(Brush.linearGradient(theme.glow.map { it.copy(alpha = 0.95f) })),
                ) {
                    Box(
                        Modifier
                            .align(Alignment.BottomStart)
                            .padding(7.dp)
                            .size(40.dp, 6.dp)
                            .clip(CircleShape)
                            .background(Color.White.copy(alpha = 0.85f)),
                    )
                }
                Spacer(Modifier.height(8.dp))
                Bar(theme.ink, 0.7f, 7.dp)
                Spacer(Modifier.height(4.dp))
                Bar(theme.muted, 0.45f, 5.dp)
                Spacer(Modifier.height(9.dp))
                // two cards in the theme's surface colour
                repeat(2) {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(9.dp))
                            .background(theme.surface)
                            .padding(5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier
                                .size(18.dp)
                                .clip(RoundedCornerShape(5.dp))
                                .background(theme.glow.getOrElse(it + 1) { theme.accent }.copy(alpha = 0.9f)),
                        )
                        Spacer(Modifier.width(5.dp))
                        Column(Modifier.weight(1f)) {
                            Bar(theme.ink.copy(alpha = 0.85f), 0.8f, 4.dp)
                            Spacer(Modifier.height(3.dp))
                            Bar(theme.muted, 0.5f, 3.dp)
                        }
                    }
                    Spacer(Modifier.height(5.dp))
                }
            }
            // the accent's play button
            Box(
                Modifier
                    .align(Alignment.BottomCenter)
                    .padding(bottom = 10.dp)
                    .size(64.dp, 18.dp)
                    .clip(CircleShape)
                    .background(theme.accent),
            )
            if (selected) {
                Box(
                    Modifier
                        .align(Alignment.TopEnd)
                        .offset(x = (-8).dp, y = 8.dp)
                        .size(20.dp)
                        .clip(CircleShape)
                        .background(theme.accent),
                    contentAlignment = Alignment.Center,
                ) {
                    androidx.compose.material3.Icon(androidx.compose.ui.res.painterResource(com.mochyy.mochymusic.R.drawable.check), contentDescription = null, tint = theme.background, modifier = Modifier.size(13.dp))
                }
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(
            theme.name,
            fontSize = 12.sp,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
            color = Ink.copy(alpha = if (selected) 0.95f else 0.6f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun Bar(color: Color, fraction: Float, height: androidx.compose.ui.unit.Dp) {
    Box(
        Modifier
            .fillMaxWidth(fraction)
            .height(height)
            .clip(CircleShape)
            .background(color),
    )
}

// how strong the glow behind every page is: off, soft or rich
@Composable
private fun GlowCard(glow: Int, accent: Color, enabled: Boolean, onGlow: (Int) -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(LabColors.card)
            .padding(CardTextInset),
    ) {
        Text("Glow", style = CardLabelStyle, color = Ink.copy(alpha = 0.9f))
        Spacer(Modifier.height(4.dp))
        Text(
            if (enabled) "The soft light of the theme's colours behind every page. It's a still picture, so it costs no battery"
            else "Pick a theme to light up the pages behind everything",
            style = CaptionStyle,
            color = Ink.copy(alpha = 0.5f),
        )
        Spacer(Modifier.height(14.dp))
        Row(
            Modifier
                .fillMaxWidth()
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.06f))
                .padding(4.dp),
        ) {
            GlowNames.forEachIndexed { i, name ->
                val on = i == glow
                val fill by animateColorAsState(if (on && enabled) accent else Color.Transparent, label = "glowFill")
                Box(
                    Modifier
                        .weight(1f)
                        .height(36.dp)
                        .clip(CircleShape)
                        .background(fill)
                        .clickable(enabled = enabled) { onGlow(i) },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        name,
                        fontSize = 13.sp,
                        fontWeight = if (on) FontWeight.Bold else FontWeight.Medium,
                        color = when {
                            !enabled -> Ink.copy(alpha = 0.3f)
                            on -> if (accent.luminanceish() > 0.6f) Color.Black else Color.White
                            else -> Ink.copy(alpha = 0.7f)
                        },
                    )
                }
            }
        }
    }
}

// rough brightness, enough to pick black or white words on the accent
private fun Color.luminanceish(): Float = 0.299f * red + 0.587f * green + 0.114f * blue
