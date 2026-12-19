// the flagship friend profile: their card floating in over a soft glow, their name big, what they're playing on a
// spinning record, and a ring that fills up to how alike your music is. every motion here settles to a stop on its
// own (and stays still in smooth mode), so an open profile doesn't keep the screen busy

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.social.BoardEntry

private val ProfileGlass = Color.White.copy(alpha = 0.07f)

/** the top of the profile: a glow in [colors] behind their card, which tilts and floats in when the profile opens */
@Composable
internal fun ProfileHero(colors: List<Color>, artwork: String?, key: Any?, card: @Composable () -> Unit) {
    val smooth = rememberSmooth()
    val enter = remember(key) { Animatable(if (smooth) 1f else 0f) }
    LaunchedEffect(key) { if (!smooth) enter.animateTo(1f, spring(dampingRatio = 0.62f, stiffness = Spring.StiffnessLow)) }
    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(30.dp)),
        contentAlignment = Alignment.Center,
    ) {
        AuroraBackdrop(colors, Modifier.matchParentSize(), key = key)
        // while they listen, their song's cover glows in under the card too
        if (artwork != null && android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
            AsyncImage(
                model = artwork,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .matchParentSize()
                    .graphicsLayer { alpha = 0.55f }
                    .blur(60.dp),
            )
        }
        // a sheen across the top, like glass
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(0f to Color.White.copy(alpha = 0.08f), 0.5f to Color.Transparent)))
        Box(
            Modifier
                .padding(horizontal = 14.dp, vertical = 18.dp)
                .graphicsLayer {
                    val t = enter.value
                    rotationX = (1f - t) * 28f
                    rotationZ = (1f - t) * -6f
                    translationY = (1f - t) * 60f * density
                    scaleX = 0.86f + 0.14f * t
                    scaleY = 0.86f + 0.14f * t
                    alpha = t.coerceIn(0f, 1f)
                    cameraDistance = 14f * density
                },
        ) { card() }
    }
}

/** their name big in a gradient, the handle under it, and a status chip */
@Composable
internal fun ProfileName(name: String, handle: String, statusText: String, statusColor: Color, colors: List<Color>) {
    Column(Modifier.fillMaxWidth().padding(start = 8.dp, end = 8.dp, top = 14.dp)) {
        Text(
            name,
            style = androidx.compose.ui.text.TextStyle(
                brush = Brush.linearGradient(listOf(Color.White) + colors.take(2)),
                fontSize = 30.sp,
                fontWeight = FontWeight.Black,
                letterSpacing = (-0.8).sp,
            ),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
            Text("@$handle", fontSize = 13.sp, color = Color.White.copy(alpha = 0.55f), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
            Spacer(Modifier.width(8.dp))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(statusColor.copy(alpha = 0.16f))
                    .padding(horizontal = 9.dp, vertical = 4.dp),
            ) {
                Box(Modifier.size(7.dp).clip(CircleShape).background(statusColor))
                Spacer(Modifier.width(5.dp))
                Text(statusText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = statusColor, maxLines = 1)
            }
        }
    }
}

/** what they're playing right now: the cover with a record sliding out of it and spinning, play along and join */
@Composable
internal fun ProfileLiveCard(
    title: String,
    artist: String?,
    artwork: String?,
    canJoin: Boolean,
    onPlayAlong: () -> Unit,
    onJoin: () -> Unit,
) {
    val spin = rememberSettlingSpin(title, turns = 4f, millis = 12_000)
    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(26.dp))
            .background(ProfileGlass),
    ) {
        if (artwork != null && android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
            AsyncImage(
                model = artwork,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.matchParentSize().graphicsLayer { alpha = 0.4f }.blur(44.dp),
            )
        }
        Box(Modifier.matchParentSize().background(Brush.horizontalGradient(listOf(Color.Black.copy(alpha = 0.25f), Color.Transparent))))
        Column(Modifier.padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(width = 112.dp, height = 84.dp)) {
                    Vinyl(FriendsFx.Live.take(3), spin, Modifier.size(80.dp).align(Alignment.CenterEnd).offset(x = 6.dp))
                    AsyncImage(
                        model = artwork,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(84.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(Color.White.copy(alpha = 0.08f)),
                    )
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(7.dp).clip(CircleShape).background(Color(0xFF34E089)))
                        Spacer(Modifier.width(6.dp))
                        Text("LISTENING NOW", fontSize = 10.sp, fontWeight = FontWeight.Black, letterSpacing = 1.2.sp, color = Color(0xFF34E089))
                    }
                    Spacer(Modifier.height(6.dp))
                    Text(title, fontSize = 17.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (!artist.isNullOrBlank()) {
                        Text(artist, fontSize = 13.sp, color = Color.White.copy(alpha = 0.6f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            Spacer(Modifier.height(14.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                GradientPill("▶  Play along", FriendsFx.Live.take(2), Modifier.weight(1f), onPlayAlong)
                if (canJoin) GradientPill("Join room", FriendsFx.Room, Modifier.weight(1f), onJoin)
            }
        }
    }
}

@Composable
private fun GradientPill(text: String, colors: List<Color>, modifier: Modifier, onClick: () -> Unit) {
    Box(
        modifier
            .height(44.dp)
            .clip(CircleShape)
            .background(Brush.horizontalGradient(colors))
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { Text(text, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1) }
}

/** how alike your music is as a ring that fills up, with this week and how long you've been friends beside it */
@Composable
internal fun ProfileMatch(match: Int?, week: BoardEntry?, sinceText: String?, sharedCount: Int, key: Any?) {
    val smooth = rememberSmooth()
    val fill = remember(key) { Animatable(0f) }
    LaunchedEffect(key, match) {
        val target = (match ?: 0) / 100f
        if (smooth) fill.snapTo(target) else fill.animateTo(target, tween(1400, easing = FastOutSlowInEasing))
    }
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(26.dp))
            .background(ProfileGlass)
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(104.dp), contentAlignment = Alignment.Center) {
            val ring = FriendsFx.Blend + FriendsFx.Room
            Canvas(Modifier.size(104.dp)) {
                val stroke = 10.dp.toPx()
                val inset = stroke / 2f
                val arcSize = Size(size.width - stroke, size.height - stroke)
                drawArc(Color.White.copy(alpha = 0.08f), 0f, 360f, false, Offset(inset, inset), arcSize, style = Stroke(stroke))
                drawArc(
                    Brush.sweepGradient(ring + ring.first()),
                    -90f,
                    360f * fill.value,
                    false,
                    Offset(inset, inset),
                    arcSize,
                    style = Stroke(stroke, cap = StrokeCap.Round),
                )
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    if (match == null) "–" else "${(fill.value * 100).toInt()}%",
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Black,
                    color = Color.White,
                )
                Text("MATCH", fontSize = 9.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Color.White.copy(alpha = 0.5f))
            }
        }
        Spacer(Modifier.width(16.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(
                when {
                    match == null -> "Working out your match…"
                    match >= 80 -> "Basically music twins 🥹"
                    match >= 60 -> "Your taste lines up a lot 🔥"
                    match >= 35 -> "Some overlap, lots to swap 🤝"
                    else -> "Total opposites, perfect for a Blend 😭"
                },
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                color = Color.White,
            )
            val minutes = week?.minutes?.takeIf { it > 0 }
            MiniStat("This week", if (minutes != null) "#${week.rank} · ${minutes} min" else "Nothing yet")
            MiniStat("Friends since", sinceText ?: "Just now 🤝")
            if (sharedCount > 0) MiniStat("Artists in common", "$sharedCount")
        }
    }
}

@Composable
private fun MiniStat(label: String, value: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, fontSize = 12.sp, color = Color.White.copy(alpha = 0.5f), modifier = Modifier.weight(1f), maxLines = 1)
        Text(value, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1)
    }
}
