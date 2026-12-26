// SettingsHero.kt
// the card at the top of settings: you, the build you're on, and the three things people change most, on a slow
// glow in the colours of whatever's playing (lilac and pink when nothing is)
package com.mochyy.mochymusic.ui.screens.settings

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.TextFields
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.ColorUtils
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.BuildConfig
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.constants.ProfilePicUriKey
import com.mochyy.mochymusic.constants.UsernameKey
import com.mochyy.mochymusic.ui.component.SettingsHighlight
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
import com.mochyy.mochymusic.utils.rememberPreference

private val HeroShape = RoundedCornerShape(30.dp)
private val HeroPadding = 18.dp
private val HeroFallback = listOf(Color(0xFFB3A6EC), Color(0xFFFF8FB8))

@Composable
internal fun SettingsHero(open: (String) -> Unit, modifier: Modifier = Modifier) {
    val (name) = rememberPreference(UsernameKey, "")
    val (photoPref) = rememberPreference(ProfilePicUriKey, "")
    val photo: Any? = photoPref.takeIf { it.isNotBlank() }?.let { if (it.contains("://")) it else "file://$it" }
    val song = LocalPlayerConnection.current?.mediaMetadata?.collectAsState()?.value
    val base by rememberCoverThemeColor(song?.thumbnailUrl)
    val glow = remember(base) { base?.let(::lively) }
    val first by animateColorAsState(glow?.first ?: HeroFallback[0], tween(900), label = "heroA")
    val second by animateColorAsState(glow?.second ?: HeroFallback[1], tween(900), label = "heroB")
    val transition = rememberInfiniteTransition(label = "heroDrift")
    val drift by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(9000, easing = LinearEasing), RepeatMode.Reverse), label = "heroDriftT")
    val build = BuildConfig.VERSION_NAME.substringAfter("build#", "")
    val version = BuildConfig.VERSION_NAME.substringBefore(' ')

    Box(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp)
            .padding(bottom = 18.dp)
            .clip(HeroShape)
            .drawBehind {
                drawRect(Color(0xFF0E0D12))
                // two soft lights drifting across the card, only the card's own layer redraws
                drawCircle(
                    Brush.radialGradient(listOf(first.copy(alpha = 0.75f), Color.Transparent), center = Offset(size.width * (0.15f + 0.3f * drift), size.height * 0.1f), radius = size.width * 0.75f),
                    radius = size.width * 0.75f,
                    center = Offset(size.width * (0.15f + 0.3f * drift), size.height * 0.1f),
                )
                drawCircle(
                    Brush.radialGradient(listOf(second.copy(alpha = 0.6f), Color.Transparent), center = Offset(size.width * (0.95f - 0.25f * drift), size.height * 1.05f), radius = size.width * 0.7f),
                    radius = size.width * 0.7f,
                    center = Offset(size.width * (0.95f - 0.25f * drift), size.height * 1.05f),
                )
            }
            .border(1.dp, Brush.linearGradient(listOf(Color.White.copy(alpha = 0.28f), Color.White.copy(alpha = 0.04f), Color.White.copy(alpha = 0.18f))), HeroShape),
    ) {
        // the big faint name running off the card's edge, like the version sheet's band
        Text(
            "RE:PLAY",
            fontFamily = InterFontFamily,
            fontWeight = FontWeight.Black,
            fontSize = 92.sp,
            letterSpacing = (-4).sp,
            color = Color.White.copy(alpha = 0.07f),
            maxLines = 1,
            softWrap = false,
            modifier = Modifier.align(Alignment.TopEnd).padding(top = 2.dp).width(420.dp),
        )
        Column(Modifier.padding(HeroPadding)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier
                        .size(58.dp)
                        .clip(CircleShape)
                        .background(Brush.linearGradient(listOf(first, second)))
                        .padding(2.5.dp)
                        .clip(CircleShape)
                        .background(Color(0xFF1B1A21)),
                    contentAlignment = Alignment.Center,
                ) {
                    if (photo != null) {
                        AsyncImage(model = photo, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(53.dp).clip(CircleShape))
                    } else {
                        Text((name.firstOrNull() ?: 'R').uppercase(), fontFamily = InterFontFamily, fontWeight = FontWeight.Black, fontSize = 22.sp, color = Color.White)
                    }
                }
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        name.ifBlank { "Your Re:Play" },
                        fontFamily = InterFontFamily,
                        fontWeight = FontWeight.Bold,
                        fontSize = 22.sp,
                        letterSpacing = (-0.6).sp,
                        color = Color.White,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Spacer(Modifier.height(2.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(7.dp).clip(CircleShape).background(first))
                        Spacer(Modifier.width(6.dp))
                        Text(
                            if (build.isNotBlank()) "$version · build #$build" else version,
                            fontFamily = InterFontFamily,
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 12.sp,
                            color = Color.White.copy(alpha = 0.62f),
                        )
                    }
                }
            }
            Spacer(Modifier.height(16.dp))
            // each as wide as its word; when a small screen can't fit all three they slide off the card's own edge
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier
                    .layout { measurable, constraints ->
                        val edge = HeroPadding.roundToPx()
                        val width = constraints.maxWidth + edge * 2
                        val row = measurable.measure(constraints.copy(minWidth = width, maxWidth = width))
                        layout(constraints.maxWidth, row.height) { row.place(-edge, 0) }
                    }
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = HeroPadding),
            ) {
                HeroChip(Icons.Rounded.Palette, "Themes") {
                    SettingsHighlight.pending = "Re:Play themes"
                    open("customisation_settings")
                }
                HeroChip(Icons.Rounded.AutoAwesome, "Ambient") {
                    SettingsHighlight.pending = "Ambient light"
                    open("customisation_settings")
                }
                HeroChip(Icons.Rounded.TextFields, "Lyrics font") {
                    SettingsHighlight.pending = "Lyrics font"
                    open(NowPlayingSettingsRoute)
                }
            }
        }
    }
}

@Composable
private fun HeroChip(icon: ImageVector, text: String, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        modifier = Modifier
            .pressBounce(interaction, pressedScale = 0.95f)
            .height(40.dp)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.12f))
            .border(1.dp, Color.White.copy(alpha = 0.1f), CircleShape)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .padding(horizontal = 13.dp),
    ) {
        Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(6.dp))
        Text(text, fontFamily = InterFontFamily, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

// a cover's colour lifted into two glowing shades a little apart in hue
private fun lively(color: Color): Pair<Color, Color> {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(color.toArgb(), hsl)
    if (hsl[1] < 0.12f) return HeroFallback[0] to HeroFallback[1]
    fun at(shift: Float) = Color(ColorUtils.HSLToColor(floatArrayOf(((hsl[0] + shift) % 360f + 360f) % 360f, 0.78f, 0.6f)))
    return at(0f) to at(40f)
}
