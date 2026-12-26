// the 3d pictures guess the song is dressed in, all modelled and rendered for re:play, and the small ways they're shown

package com.mochyy.mochymusic.ui.screens.friends

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import kotlin.math.PI
import kotlin.math.sin

/** one 3d picture, loaded off the main thread at the size it's shown */
@Composable
internal fun GameArt(@DrawableRes art: Int, modifier: Modifier = Modifier, label: String? = null) {
    AsyncImage(model = art, contentDescription = label, contentScale = ContentScale.Fit, modifier = modifier)
}

/** a small 3d picture with words next to it */
@Composable
internal fun ArtText(@DrawableRes art: Int, text: String, style: TextStyle, modifier: Modifier = Modifier, size: Dp = 24.dp) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        GameArt(art, Modifier.size(size))
        Spacer(Modifier.width(size * 0.3f))
        Text(text, style = style, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** the game's own picture: it pops in, floats for a while and then holds still, or just sits there in smooth mode */
@Composable
internal fun GuessHero(modifier: Modifier = Modifier) {
    val smooth = rememberSmooth()
    val pop = remember { Animatable(if (smooth) 1f else 0.7f) }
    val drift = remember { Animatable(0f) }
    LaunchedEffect(smooth) { if (smooth) pop.snapTo(1f) else pop.animateTo(1f, spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessLow)) }
    LaunchedEffect(smooth) { if (!smooth) drift.animateTo(1f, tween(16_000, easing = LinearEasing)) }
    GameArt(
        R.drawable.game_hero,
        modifier.graphicsLayer {
            val t = drift.value
            // smaller and smaller waves, so it settles instead of stopping dead
            val wave = sin(t * 8f * PI.toFloat()) * (1f - t)
            translationY = -5.dp.toPx() * wave
            rotationZ = 2.2f * wave
            scaleX = pop.value
            scaleY = pop.value
        },
    )
}
