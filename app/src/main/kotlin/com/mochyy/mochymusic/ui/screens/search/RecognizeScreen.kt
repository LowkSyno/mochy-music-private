// "what's this song?": listens through the mic for ten seconds and names what's playing around you, then plays it here.
// the listening and matching were already in recognition/; this is the page mochy took out, back in re:play's look

package com.mochyy.mochymusic.ui.screens.search

import android.Manifest
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.models.toMediaMetadata
import com.mochyy.mochymusic.module.catalog.SearchFilter
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import com.mochyy.mochymusic.recognition.MusicRecognitionService
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.music.shazamkit.models.RecognitionResult
import com.music.shazamkit.models.RecognitionStatus
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

const val RecognizeRoute = "recognize"

private val RSurface = Color(0xFF1C1C1E)
private val RSurfaceHi = Color(0xFF2F2F2F)
private val RMuted = Color(0xFFB5B5B5)
private val RMono = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 12.sp, color = RMuted, letterSpacing = 0.6.sp)

@Composable
fun RecognizeScreen(navController: NavController) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val playerConnection = LocalPlayerConnection.current
    val status by MusicRecognitionService.recognitionStatus.collectAsState()
    var job by remember { mutableStateOf<Job?>(null) }
    var finding by remember { mutableStateOf(false) }

    fun listen() {
        if (job?.isActive == true) return
        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
        job = scope.launch {
            val done = MusicRecognitionService.recognize(context)
            haptics.performHapticFeedback(if (done is RecognitionStatus.Success) HapticFeedbackType.Confirm else HapticFeedbackType.Reject)
        }
    }
    val askMic = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) listen() else TopToaster.show("Re:Play needs the microphone to hear the song", iconRes = R.drawable.mic)
    }
    fun start() {
        if (MusicRecognitionService.hasRecordPermission(context)) listen() else askMic.launch(Manifest.permission.RECORD_AUDIO)
    }
    // leaving mid-listen stops the mic, and the page opens fresh next time
    DisposableEffect(Unit) {
        onDispose {
            job?.cancel()
            MusicRecognitionService.reset()
        }
    }

    fun play(result: RecognitionResult) {
        val connection = playerConnection ?: return
        if (finding) return
        finding = true
        scope.launch {
            val direct = result.youtubeVideoId?.takeIf { it.isNotBlank() }
            val song = if (direct == null) {
                CatalogBackend.search("${result.title} ${result.artist}", SearchFilter.FILTER_SONG).getOrNull()
                    ?.items?.filterIsInstance<SongItem>()?.firstOrNull()
            } else null
            finding = false
            when {
                song != null -> connection.playQueue(YouTubeQueue(song.endpoint ?: WatchEndpoint(videoId = song.id), song.toMediaMetadata()))
                direct != null -> connection.playQueue(YouTubeQueue(WatchEndpoint(videoId = direct)))
                else -> TopToaster.show("Couldn't find it on YouTube Music", iconRes = R.drawable.music_note)
            }
        }
    }

    Column(
        Modifier
            .fillMaxSize()
            .background(Color.Black)
            .windowInsetsPadding(WindowInsets.statusBars)
            .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues()),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().padding(start = HomeContentInset - 20.dp, top = 8.dp),
        ) {
            val interaction = remember { MutableInteractionSource() }
            Box(
                Modifier
                    .pressBounce(interaction)
                    .size(44.dp)
                    .clip(CircleShape)
                    .background(RSurfaceHi)
                    .clickable(interactionSource = interaction, indication = null) { navController.popBackStack() },
                contentAlignment = Alignment.Center,
            ) {
                Icon(painterResource(R.drawable.arrow_back), contentDescription = "Back", tint = Color.White, modifier = Modifier.size(20.dp))
            }
            Spacer(Modifier.width(14.dp))
            Text("WHAT'S THIS SONG?", style = RMono)
        }

        AnimatedContent(
            targetState = status,
            contentKey = { it::class },
            transitionSpec = { (fadeIn(tween(240)) + scaleIn(tween(300), initialScale = 0.95f)) togetherWith fadeOut(tween(160)) },
            label = "recognize",
            modifier = Modifier.weight(1f).fillMaxWidth(),
        ) { s ->
            when (s) {
                is RecognitionStatus.Success -> ResultCard(
                    result = s.result,
                    finding = finding,
                    onPlay = { play(s.result) },
                    onSearch = { navController.navigate("search/${Uri.encode("${s.result.title} ${s.result.artist}")}") },
                    onAgain = { MusicRecognitionService.reset(); start() },
                )
                else -> ListenPad(s, onTap = ::start)
            }
        }
    }
}

@Composable
private fun ListenPad(status: RecognitionStatus, onTap: () -> Unit) {
    val listening = status is RecognitionStatus.Listening
    val working = status is RecognitionStatus.Processing
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Box(Modifier.size(260.dp), contentAlignment = Alignment.Center) {
            if (listening) Ripples()
            val interaction = remember { MutableInteractionSource() }
            val breathe = rememberInfiniteTransition(label = "breathe")
            val scale by breathe.animateFloat(1f, if (listening) 1.06f else 1f, infiniteRepeatable(tween(700), RepeatMode.Reverse), label = "breatheScale")
            Box(
                Modifier
                    .scale(scale)
                    .pressBounce(interaction, pressedScale = 0.92f)
                    .size(132.dp)
                    .clip(CircleShape)
                    .background(Color.White)
                    .clickable(interactionSource = interaction, indication = null, enabled = !listening && !working, onClick = onTap),
                contentAlignment = Alignment.Center,
            ) {
                if (working) {
                    CircularProgressIndicator(color = Color.Black, strokeWidth = 3.dp, modifier = Modifier.size(40.dp))
                } else {
                    Icon(painterResource(R.drawable.mic), contentDescription = "Listen", tint = Color.Black, modifier = Modifier.size(52.dp))
                }
            }
        }
        Spacer(Modifier.height(20.dp))
        Text(
            when (status) {
                is RecognitionStatus.Listening -> "Listening…"
                is RecognitionStatus.Processing -> "Finding it…"
                is RecognitionStatus.NoMatch -> "Couldn't name that one"
                is RecognitionStatus.Error -> "Something went wrong"
                else -> "Tap to name what's playing"
            },
            style = TextStyle(fontWeight = FontWeight.Bold, fontSize = 23.sp, letterSpacing = (-0.6).sp, color = Color.White),
        )
        Spacer(Modifier.height(6.dp))
        Text(
            when (status) {
                is RecognitionStatus.Listening -> "Hold your phone near the music"
                is RecognitionStatus.NoMatch -> "Get closer to the music and tap again"
                is RecognitionStatus.Error -> status.message.take(120)
                is RecognitionStatus.Processing -> ""
                else -> "Re:Play listens for about ten seconds"
            },
            style = TextStyle(fontSize = 14.sp, color = RMuted),
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(horizontal = HomeContentInset),
        )
    }
}

// soft rings spreading out from the button while the mic is on
@Composable
private fun Ripples() {
    val t = rememberInfiniteTransition(label = "ripples")
    val waves = (0 until 3).map { i ->
        t.animateFloat(0f, 1f, infiniteRepeatable(tween(2100, delayMillis = i * 700, easing = LinearEasing)), label = "ripple$i")
    }
    Canvas(Modifier.fillMaxSize()) {
        val base = 66.dp.toPx()
        val reach = size.minDimension / 2f
        waves.forEach { w ->
            val p = w.value
            drawCircle(
                color = Color.White.copy(alpha = (1f - p) * 0.35f),
                radius = base + (reach - base) * p,
                style = Stroke(width = 2.dp.toPx()),
            )
        }
    }
}

@Composable
private fun ResultCard(result: RecognitionResult, finding: Boolean, onPlay: () -> Unit, onSearch: () -> Unit, onAgain: () -> Unit) {
    Column(
        Modifier.fillMaxSize().padding(horizontal = HomeContentInset - 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        AsyncImage(
            model = result.coverArtHqUrl ?: result.coverArtUrl,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.size(240.dp).clip(RoundedCornerShape(28.dp)).background(RSurfaceHi),
        )
        Spacer(Modifier.height(22.dp))
        Text(
            result.title,
            style = TextStyle(fontWeight = FontWeight.Bold, fontSize = 26.sp, letterSpacing = (-0.8).sp, color = Color.White),
            textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis,
        )
        Text(result.artist, style = TextStyle(fontSize = 16.sp, color = RMuted), textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis)
        val extra = listOfNotNull(result.album, result.releaseDate?.take(4), result.genre).filter { it.isNotBlank() }.joinToString("  ·  ")
        if (extra.isNotBlank()) {
            Spacer(Modifier.height(6.dp))
            Text(extra.uppercase(), style = RMono.copy(fontSize = 10.sp), textAlign = TextAlign.Center, maxLines = 2)
        }
        Spacer(Modifier.height(26.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            ResultPill(if (finding) "Finding…" else "Play", R.drawable.play, primary = true, modifier = Modifier.weight(1f), onClick = onPlay)
            ResultPill("Search", R.drawable.search_outline, modifier = Modifier.weight(1f), onClick = onSearch)
        }
        Spacer(Modifier.height(8.dp))
        ResultPill("Listen again", R.drawable.mic, modifier = Modifier.fillMaxWidth(), onClick = onAgain)
    }
}

@Composable
private fun ResultPill(text: String, icon: Int, modifier: Modifier = Modifier, primary: Boolean = false, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val ink = if (primary) Color.Black else Color.White
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        modifier = modifier
            .pressBounce(interaction, pressedScale = 0.94f)
            .height(48.dp)
            .clip(CircleShape)
            .background(if (primary) Color.White else RSurface)
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onClick()
            }
            .padding(horizontal = 18.dp),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(8.dp))
        Text(text, style = TextStyle(color = ink, fontWeight = FontWeight.SemiBold, fontSize = 14.sp))
    }
}
