/*
 * The showcase's big pieces: the trophy case, the wall of favorites and the profile song's record. The editor and a
 * friend's page draw the same ones, so what you build is what they see.
 * Re:Play grew out of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
 */
package com.mochyy.mochymusic.ui.screens.profile

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.Achievement
import com.mochyy.mochymusic.social.Achievements
import com.mochyy.mochymusic.social.Medallion
import com.mochyy.mochymusic.social.ProfileStats
import com.mochyy.mochymusic.social.ShowcaseSong
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.friends.FriendsFx
import com.mochyy.mochymusic.ui.screens.friends.Vinyl
import com.mochyy.mochymusic.ui.screens.friends.rememberSmooth
import com.mochyy.mochymusic.ui.theme.CircleShape
import java.text.NumberFormat
import kotlin.math.roundToInt

private val Soft = Color.White.copy(alpha = 0.6f)
private val Panel = Color.White.copy(alpha = 0.07f)
private val PanelShape = RoundedCornerShape(26.dp)

// ---- the trophy case -----------------------------------------------------------------------------------------------

/**
 * One medal on a lit stand with what it's for, and the rest on shelves under it; tap one to put it on the stand.
 * [stats] are your own numbers, so a locked one shows how far you are; without them only [earned] ones are there.
 */
@Composable
internal fun TrophyCase(earned: Set<String>, stats: ProfileStats?, start: String? = null, action: (@Composable (Achievement) -> Unit)? = null) {
    // the shiniest first, then the locked ones in the order they come
    val shelf = remember(earned, stats == null) {
        val got = Achievements.all.filter { it.id in earned }.sortedByDescending { it.tier.ordinal }
        if (stats == null) got else got + Achievements.all.filter { it.id !in earned }
    }
    if (shelf.isEmpty()) return
    var picked by remember { mutableStateOf<String?>(null) }
    val shown = shelf.firstOrNull { it.id == picked } ?: shelf.firstOrNull { it.id == start } ?: shelf.first()
    val glow = shown.tier.colors[1].copy(alpha = if (shown.id in earned) 0.4f else 0.08f)
    Column(
        Modifier
            .fillMaxWidth()
            .clip(PanelShape)
            .background(Panel)
            .drawBehind {
                val at = Offset(66.dp.toPx(), 66.dp.toPx())
                drawCircle(Brush.radialGradient(listOf(glow, Color.Transparent), at, 190.dp.toPx()), 190.dp.toPx(), at)
            }
            .padding(16.dp),
    ) {
        AnimatedContent(shown, transitionSpec = { fadeIn(tween(220)) togetherWith fadeOut(tween(120)) }, label = "stand") { a ->
            val got = a.id in earned
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                Medallion(a, got, size = 100.dp)
                Spacer(Modifier.width(16.dp))
                Column(Modifier.weight(1f)) {
                    Text(if (got) a.tier.label.uppercase() else "LOCKED", color = if (got) a.tier.colors[0] else Soft, fontSize = 10.sp, fontWeight = FontWeight.Black, letterSpacing = 1.3.sp)
                    Text(a.title, color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Black, letterSpacing = (-0.6).sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(a.how, color = Soft, fontSize = 13.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    // one step goals have nothing to count
                    if (!got && stats != null && a.goal > 1) {
                        Spacer(Modifier.height(9.dp))
                        Box(Modifier.fillMaxWidth().height(6.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.12f))) {
                            Box(Modifier.fillMaxWidth(a.progress(stats)).fillMaxHeight().clip(CircleShape).background(a.tier.colors[1]))
                        }
                        val number = remember { NumberFormat.getIntegerInstance() }
                        Text("${number.format(a.value(stats).coerceAtMost(a.goal))} of ${number.format(a.goal)}${if (a.icon == R.drawable.timer) " min" else ""}", color = Soft, fontSize = 11.sp, modifier = Modifier.padding(top = 4.dp))
                    } else if (got && action != null) {
                        Spacer(Modifier.height(9.dp))
                        action(a)
                    }
                }
            }
        }
        if (shelf.size > 1) {
            Spacer(Modifier.height(14.dp))
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                shelf.chunked(5).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
                        row.forEach { a ->
                            val on = a.id == shown.id
                            val press = remember { MutableInteractionSource() }
                            Box(
                                Modifier
                                    .weight(1f)
                                    .pressBounce(press, pressedScale = 0.9f)
                                    .clip(RoundedCornerShape(18.dp))
                                    .background(if (on) Color.White.copy(alpha = 0.14f) else Color.Transparent)
                                    .clickable(interactionSource = press, indication = RemoteFocus) { picked = a.id }
                                    .padding(vertical = 7.dp),
                                contentAlignment = Alignment.Center,
                            ) { Medallion(a, a.id in earned, size = 44.dp) }
                        }
                        repeat(5 - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
        }
    }
}

// ---- the wall of favorites -----------------------------------------------------------------------------------------

/** the top three as a wall of covers, number one the biggest, and the rest in a row under it */
@Composable
internal fun FavoritesWall(songs: List<ShowcaseSong>, onOpen: (Int) -> Unit) {
    if (songs.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        when (songs.size) {
            1 -> Cover(songs[0], 1, Modifier.fillMaxWidth().aspectRatio(1.7f), big = true) { onOpen(0) }
            2 -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                repeat(2) { i -> Cover(songs[i], i + 1, Modifier.weight(1f).aspectRatio(0.86f), big = true) { onOpen(i) } }
            }
            else -> Row(Modifier.fillMaxWidth().aspectRatio(1.52f), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Cover(songs[0], 1, Modifier.weight(2f).fillMaxHeight(), big = true) { onOpen(0) }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Cover(songs[1], 2, Modifier.weight(1f).fillMaxWidth()) { onOpen(1) }
                    Cover(songs[2], 3, Modifier.weight(1f).fillMaxWidth()) { onOpen(2) }
                }
            }
        }
        if (songs.size > 3) Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (i in 3 until songs.size) Cover(songs[i], i + 1, Modifier.size(108.dp)) { onOpen(i) }
        }
    }
}

@Composable
private fun Cover(song: ShowcaseSong, rank: Int, modifier: Modifier, big: Boolean = false, onClick: () -> Unit) {
    val press = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(if (big) 24.dp else 18.dp)
    Box(
        modifier
            .pressBounce(press, pressedScale = 0.96f)
            .clip(shape)
            .background(Panel)
            .clickable(interactionSource = press, indication = RemoteFocus, onClickLabel = "Play ${song.title}", onClick = onClick),
    ) {
        AsyncImage(model = song.art, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to Color.Black.copy(alpha = 0.15f), 0.4f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.82f))))
        Column(Modifier.align(Alignment.BottomStart).padding(if (big) 14.dp else 9.dp)) {
            Text(
                "$rank",
                color = Color.White,
                fontSize = if (big) 58.sp else 24.sp,
                lineHeight = if (big) 58.sp else 24.sp,
                fontWeight = FontWeight.Black,
                letterSpacing = (-2).sp,
            )
            Text(song.title, color = Color.White, fontSize = if (big) 17.sp else 12.sp, lineHeight = if (big) 20.sp else 14.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (big && song.artist.isNotBlank()) Text(song.artist, color = Color.White.copy(alpha = 0.7f), fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (big) Box(
            Modifier.align(Alignment.TopEnd).padding(12.dp).size(38.dp).clip(CircleShape).background(Color.White),
            contentAlignment = Alignment.Center,
        ) { Icon(painterResource(R.drawable.play), contentDescription = null, tint = Color.Black, modifier = Modifier.size(17.dp)) }
    }
}

// ---- the profile song's record -------------------------------------------------------------------------------------

/** the cover with its record sliding out and spinning while the clip plays, and a button with the clip's time round it */
@Composable
internal fun RecordCard(song: ShowcaseSong, note: String, playing: Boolean, progress: () -> Float, onToggle: () -> Unit, modifier: Modifier = Modifier) {
    val smooth = rememberSmooth()
    val angle = remember { Animatable(0f) }
    LaunchedEffect(playing, smooth) {
        if (playing && !smooth) while (true) angle.animateTo(angle.value + 360f, tween(3_400, easing = LinearEasing))
    }
    val out by animateFloatAsState(if (playing) 1f else 0.35f, spring(0.7f, 160f), label = "record")
    val label = remember(song.id) { listOf(FriendsFx.Guess, FriendsFx.Blend, FriendsFx.Room, FriendsFx.Add).let { it[song.id.hashCode().mod(it.size)] } }
    val press = remember { MutableInteractionSource() }
    Row(
        modifier
            .fillMaxWidth()
            .pressBounce(press, pressedScale = 0.98f)
            .clip(PanelShape)
            .background(Brush.horizontalGradient(listOf(label[0].copy(alpha = 0.32f), label[1].copy(alpha = 0.12f))))
            .clickable(interactionSource = press, indication = RemoteFocus, onClickLabel = if (playing) "Stop" else "Play", onClick = onToggle)
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(width = 112.dp, height = 76.dp)) {
            Vinyl(label, { angle.value }, Modifier.size(72.dp).align(Alignment.CenterStart).graphicsLayer { translationX = 40.dp.toPx() * out })
            AsyncImage(
                model = song.art,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.size(76.dp).clip(RoundedCornerShape(16.dp)).background(Color(0xFF26262C)),
            )
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(note.uppercase(), color = Color.White.copy(alpha = 0.7f), fontSize = 10.sp, fontWeight = FontWeight.Black, letterSpacing = 1.2.sp, maxLines = 1)
            Spacer(Modifier.height(3.dp))
            Text(song.title, color = Color.White, fontSize = 17.sp, lineHeight = 20.sp, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (song.artist.isNotBlank()) Text(song.artist, color = Color.White.copy(alpha = 0.65f), fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(10.dp))
        Box(Modifier.size(46.dp), contentAlignment = Alignment.Center) {
            Canvas(Modifier.fillMaxSize()) {
                drawCircle(Color.White.copy(alpha = 0.16f))
                val line = 3.dp.toPx()
                if (playing) drawArc(Color.White, -90f, 360f * progress(), false, Offset(line / 2, line / 2), Size(size.width - line, size.height - line), style = Stroke(line, cap = StrokeCap.Round))
            }
            Icon(painterResource(if (playing) R.drawable.pause else R.drawable.play), contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
        }
    }
}

/** where the clip sits in the song: drag the bright window, or tap where it should start */
@Composable
internal fun ClipRuler(start: Int, length: Int, max: Int, onMove: (Int) -> Unit, onDone: () -> Unit) {
    val now by rememberUpdatedState(start)
    val move by rememberUpdatedState(onMove)
    val done by rememberUpdatedState(onDone)
    val total = max + 30
    Column {
        Canvas(
            Modifier
                .fillMaxWidth()
                .height(58.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(Panel)
                .semantics {
                    contentDescription = "Clip start"
                    progressBarRangeInfo = ProgressBarRangeInfo(start.toFloat(), 0f..max.toFloat())
                    setProgress { move(it.roundToInt().coerceIn(0, max)); done(); true }
                }
                .pointerInput(max, length) {
                    detectTapGestures { at ->
                        move((at.x / size.width * total - length / 2f).roundToInt().coerceIn(0, max))
                        done()
                    }
                }
                .pointerInput(max) {
                    var at = 0f
                    detectHorizontalDragGestures(onDragStart = { at = now.toFloat() }, onDragEnd = { done() }, onDragCancel = { done() }) { change, by ->
                        change.consume()
                        at = (at + by / size.width * total).coerceIn(0f, max.toFloat())
                        move(at.roundToInt())
                    }
                },
        ) {
            val unit = size.width / total
            // a tick every five seconds, a tall one every minute
            for (s in 5 until total step 5) {
                val inside = s in start..(start + length)
                val h = size.height * if (s % 60 == 0) 0.5f else if (s % 30 == 0) 0.32f else 0.18f
                drawLine(Color.White.copy(alpha = if (inside) 0.95f else 0.28f), Offset(s * unit, (size.height - h) / 2), Offset(s * unit, (size.height + h) / 2), 2.dp.toPx(), StrokeCap.Round)
            }
            val r = CornerRadius(12.dp.toPx())
            val at = Offset(start * unit, 4.dp.toPx())
            val box = Size((length * unit).coerceAtLeast(14.dp.toPx()), size.height - 8.dp.toPx())
            drawRoundRect(Color.White.copy(alpha = 0.2f), at, box, r)
            drawRoundRect(Color.White, at, box, r, style = Stroke(2.dp.toPx()))
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp)) {
            Text("Starts at ${clock(start)}", color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            Text("to ${clock(start + length)}", color = Soft, fontSize = 13.sp)
        }
    }
}

private fun clock(s: Int) = "${s / 60}:${(s % 60).toString().padStart(2, '0')}"

/** covers fanned out like a hand of cards, the first in front */
@Composable
internal fun BoxScope.CoverFan(songs: List<ShowcaseSong>) {
    val hand = songs.take(5)
    val middle = (hand.size - 1) / 2f
    hand.withIndex().reversed().forEach { (i, song) ->
        val away = i - middle
        AsyncImage(
            model = song.art,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .align(Alignment.Center)
                .offset(x = (away * 44).dp, y = (away * away * 3).dp)
                .graphicsLayer { rotationZ = away * 7f }
                .size(82.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(Color(0xFF26262C))
                .border(1.5.dp, Color.White.copy(alpha = 0.22f), RoundedCornerShape(16.dp)),
        )
    }
}
