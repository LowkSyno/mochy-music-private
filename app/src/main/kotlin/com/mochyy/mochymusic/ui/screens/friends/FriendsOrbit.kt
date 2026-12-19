// FriendsOrbit.kt
// "your circle": you in the middle and your friends going round you on three rings, listening now closest with a
// glow and their song's cover, then whoever's online, then the rest. the turning is drawn, it never recomposes
package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.utils.resize
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

private const val MaxInOrbit = 15
private val OrbitShape = RoundedCornerShape(30.dp)

private enum class Ring(val fraction: Float, val secondsPerTurn: Int, val avatar: Dp) {
    Listening(0.47f, 46, 44.dp),
    Online(0.66f, 70, 38.dp),
    Away(0.86f, 110, 32.dp),
}

private fun Friend.ring(): Ring = when {
    shownStatus != "offline" && presence?.songTitle != null -> Ring.Listening
    shownStatus != "offline" -> Ring.Online
    else -> Ring.Away
}

@Composable
internal fun FriendsOrbit(friends: List<Friend>, myName: String, myPhoto: Any?, onOpen: (Friend) -> Unit) {
    if (friends.isEmpty()) return
    // the closest rings fill first, and nobody past the cap so the circle never turns into a crowd
    val shown = remember(friends) { friends.sortedBy { it.ring().ordinal }.take(MaxInOrbit) }
    val byRing = remember(shown) { shown.groupBy { it.ring() } }
    val listening = byRing[Ring.Listening].orEmpty().size
    val online = byRing[Ring.Online].orEmpty().size
    val transition = rememberInfiniteTransition(label = "orbit")
    // one shared clock in seconds, each ring turns at its own speed from it
    val clock = transition.animateFloat(0f, 3_600f, infiniteRepeatable(tween(3_600_000, easing = LinearEasing)), label = "orbitClock")
    val pulse = transition.animateFloat(0f, 1f, infiniteRepeatable(tween(1_800, easing = FastOutSlowInEasing), RepeatMode.Restart), label = "orbitPulse")

    Column(Modifier.fillMaxWidth().padding(bottom = 6.dp)) {
        SectionLabel("Your circle", trailing = buildString {
            if (listening > 0) append("$listening listening")
            if (online > 0) { if (isNotEmpty()) append(" · "); append("$online online") }
            if (isEmpty()) append("${friends.size} friends")
        })
        BoxWithConstraints(
            Modifier
                .padding(horizontal = HomeContentInset - 12.dp)
                .fillMaxWidth()
                .height(320.dp)
                .clip(OrbitShape)
                .background(Brush.radialGradient(listOf(Color(0xFF1A1728), Color(0xFF0B0B0E)), radius = 900f))
                .border(1.dp, Color.White.copy(alpha = 0.08f), OrbitShape),
            contentAlignment = Alignment.Center,
        ) {
            val half = minOf(maxWidth, maxHeight) / 2f - 4.dp
            // the three rings, faint, with a glow at the centre where you are
            Canvas(Modifier.fillMaxSize()) {
                val c = center
                val r = half.toPx()
                drawCircle(Brush.radialGradient(listOf(Color(0xFFB3A6EC).copy(alpha = 0.32f), Color.Transparent), center = c, radius = r * 0.5f), r * 0.5f, c)
                Ring.entries.forEach { ring ->
                    drawCircle(Color.White.copy(alpha = if (ring == Ring.Listening) 0.12f else 0.06f), r * ring.fraction, c, style = Stroke(1.dp.toPx()))
                }
            }
            // you
            Box(
                Modifier
                    .size(70.dp)
                    .clip(CircleShape)
                    .background(Brush.linearGradient(listOf(Color(0xFFB3A6EC), Color(0xFFFF8FB8))))
                    .padding(3.dp)
                    .clip(CircleShape)
                    .background(Color(0xFF16151C)),
                contentAlignment = Alignment.Center,
            ) {
                if (myPhoto != null) {
                    AsyncImage(model = myPhoto, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().clip(CircleShape))
                } else {
                    Text((myName.firstOrNull() ?: 'Y').uppercase(), color = Color.White, fontWeight = FontWeight.Black, fontSize = 26.sp)
                }
            }
            Ring.entries.forEach { ring ->
                val people = byRing[ring].orEmpty()
                people.forEachIndexed { i, friend ->
                    // spread evenly round the ring, each ring starting at its own angle so they don't line up
                    val start = (i / people.size.toFloat()) * 2f * PI.toFloat() + ring.ordinal * 0.9f
                    OrbitingFriend(
                        friend = friend,
                        ring = ring,
                        radius = half * ring.fraction,
                        startAngle = start,
                        clock = clock,
                        pulse = pulse,
                        onClick = { onOpen(friend) },
                    )
                }
            }
        }
    }
}

@Composable
private fun OrbitingFriend(friend: Friend, ring: Ring, radius: Dp, startAngle: Float, clock: State<Float>, pulse: State<Float>, onClick: () -> Unit) {
    val name = friend.profile.displayName.ifBlank { friend.profile.username }
    val live = ring == Ring.Listening
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .graphicsLayer {
                val angle = startAngle + clock.value / ring.secondsPerTurn * 2f * PI.toFloat()
                translationX = cos(angle) * radius.toPx()
                translationY = sin(angle) * radius.toPx()
                alpha = if (ring == Ring.Away) 0.55f else 1f
            }
            .size(ring.avatar + 16.dp)
            .clickable(remember { MutableInteractionSource() }, indication = null, onClick = onClick),
    ) {
        if (live) {
            // a ring of light breathing out of anyone listening right now
            Canvas(Modifier.fillMaxSize()) {
                val p = pulse.value
                drawCircle(StatusOnline.copy(alpha = 0.5f * (1f - p)), radius = size.minDimension / 2f * (0.75f + 0.3f * p), style = Stroke(2.dp.toPx()))
            }
        }
        Box(
            Modifier
                .size(ring.avatar)
                .then(if (live) Modifier.border(2.dp, StatusOnline, CircleShape) else Modifier),
            contentAlignment = Alignment.Center,
        ) {
            Avatar(name = name, status = null, size = ring.avatar, userId = friend.profile.id)
        }
        // what they're on, as a tiny cover tucked under their face
        val art = friend.presence?.songArtwork
        if (live && art != null) {
            AsyncImage(
                model = art.resize(120, 120),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .size(18.dp)
                    .clip(RoundedCornerShape(5.dp))
                    .border(1.5.dp, Color(0xFF0B0B0E), RoundedCornerShape(5.dp)),
            )
        }
    }
}
