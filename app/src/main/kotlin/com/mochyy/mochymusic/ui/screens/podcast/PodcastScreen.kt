// a podcast show's page: its cover glowing behind everything, the name gliding along in the cover's colours, follow and play pills that squish, and the episodes with how far you got in each

package com.mochyy.mochymusic.ui.screens.podcast

import android.net.Uri
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.ColorUtils
import androidx.navigation.NavController
import androidx.palette.graphics.Palette
import coil3.compose.AsyncImage
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.request.transformations
import coil3.toBitmap
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.extensions.togglePlayPause
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.playback.queues.ListQueue
import com.mochyy.mochymusic.podcasts.PodcastApi
import com.mochyy.mochymusic.podcasts.PodcastEpisode
import com.mochyy.mochymusic.podcasts.PodcastShow
import com.mochyy.mochymusic.podcasts.Podcasts
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.player.BackdropBlurTransformation
import com.mochyy.mochymusic.ui.theme.LookTheme
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

const val PodcastRoutePattern = "podcast/{showId}"

fun podcastRoute(showId: String): String = "podcast/" + Uri.encode(showId)

// a queue holds this many episodes from the one tapped on, older ones after it
private const val QueueMax = 50
private val ReplayLilac = Color(0xFFB3A6EC)

private val PageColor: Color get() = LookTheme.background ?: Color.Black
private val Ink: Color get() = LookTheme.ink ?: Color.White
private val Muted: Color get() = LookTheme.muted ?: Color(0xFF9A9AA0)

@Composable
fun PodcastScreen(
    navController: NavController,
    showId: String,
) {
    val playerConnection = LocalPlayerConnection.current ?: return
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()

    val cached = remember(showId) { PodcastApi.cachedShow(showId) }
    var page by remember(showId) { mutableStateOf(cached) }
    var episodes by remember(showId) { mutableStateOf(cached?.episodes.orEmpty()) }
    var continuation by remember(showId) { mutableStateOf(cached?.continuation) }
    var failed by remember(showId) { mutableStateOf(false) }
    var attempt by remember(showId) { mutableIntStateOf(0) }
    var loadingMore by remember(showId) { mutableStateOf(false) }

    LaunchedEffect(showId, attempt) {
        if (page != null) return@LaunchedEffect
        failed = false
        PodcastApi.show(showId)
            .onSuccess {
                page = it
                episodes = it.episodes
                continuation = it.continuation
            }
            .onFailure { failed = true }
    }

    val data by Podcasts.data.collectAsState()
    val mediaMetadata by playerConnection.mediaMetadata.collectAsState()
    val isPlaying by playerConnection.isEffectivelyPlaying.collectAsState()

    val show = page?.show
    val tints = rememberCoverTints(show?.thumbnail)
    val listState = rememberLazyListState()

    LaunchedEffect(listState, continuation) {
        snapshotFlow {
            val info = listState.layoutInfo
            (info.visibleItemsInfo.lastOrNull()?.index ?: 0) >= info.totalItemsCount - 4
        }.collect { nearEnd ->
            val token = continuation
            if (!nearEnd || token == null || loadingMore) return@collect
            loadingMore = true
            PodcastApi.moreEpisodes(token).onSuccess { more ->
                episodes = (episodes + more.episodes).distinctBy { it.videoId }
                continuation = more.continuation
            }
            loadingMore = false
        }
    }

    fun play(index: Int) {
        val current = page?.show ?: return
        val tapped = episodes.getOrNull(index) ?: return
        if (mediaMetadata?.id == tapped.videoId) {
            playerConnection.togglePlayPause()
            return
        }
        val list = episodes.drop(index).take(QueueMax)
        // marked as podcast episodes first, so the player treats them as such from the very first second
        Podcasts.remember(current, list)
        playerConnection.playQueue(
            ListQueue(
                title = current.title,
                items = list.map { it.toMediaMetadata(current).toMediaItem() },
            ),
        )
    }

    fun togglePlayed(episode: PodcastEpisode) {
        val current = page?.show ?: return
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        Podcasts.remember(current, listOf(episode))
        val nowPlayed = Podcasts.episode(episode.videoId)?.played != true
        Podcasts.setPlayed(episode.videoId, nowPlayed)
        TopToaster.show(
            if (nowPlayed) "Marked as played" else "Marked as unplayed",
            thumbnail = current.thumbnail,
        )
    }

    val bottomInset = LocalPlayerAwareWindowInsets.current.asPaddingValues().calculateBottomPadding()
    val statusTop = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(PageColor),
    ) {
        CoverGlow(url = show?.thumbnail, tint = tints.first())

        LazyColumn(
            state = listState,
            contentPadding = PaddingValues(top = statusTop + 64.dp, bottom = bottomInset + 32.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            if (show == null) {
                item(key = "status") {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(360.dp),
                    ) {
                        if (failed) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text("Couldn't load this show", color = Muted, fontSize = 15.sp)
                                Spacer(modifier = Modifier.height(12.dp))
                                SquishPill(
                                    label = "Try again",
                                    filled = true,
                                    fill = Color.White,
                                    onClick = { attempt++ },
                                )
                            }
                        } else {
                            Text("Tuning in…", color = Muted, fontSize = 15.sp)
                        }
                    }
                }
                return@LazyColumn
            }

            item(key = "header") {
                val following = data.follows.any { it.id == show.id }
                val resumeIndex = episodes.indexOfFirst { e ->
                    data.episodes[e.videoId]?.let { !it.played && it.positionMs > 15_000 } == true
                }
                ShowHeader(
                    show = show,
                    description = page?.description,
                    tints = tints,
                    following = following,
                    playLabel = if (resumeIndex >= 0) "Resume" else "Play latest",
                    onFollow = {
                        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                        Podcasts.toggleFollow(show)
                        TopToaster.show(
                            if (!following) "Following ${show.title}" else "Unfollowed ${show.title}",
                            thumbnail = show.thumbnail,
                        )
                    },
                    onPlay = { play(resumeIndex.coerceAtLeast(0)) },
                )
            }

            item(key = "episodes_label") {
                Row(
                    verticalAlignment = Alignment.Bottom,
                    modifier = Modifier.padding(start = 22.dp, end = 22.dp, top = 26.dp, bottom = 6.dp),
                ) {
                    Text(
                        text = "EPISODES",
                        color = Muted,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = 1.6.sp,
                    )
                    Spacer(modifier = Modifier.weight(1f))
                    Text(
                        text = "hold one to mark it played",
                        color = Muted.copy(alpha = 0.6f),
                        fontSize = 11.sp,
                    )
                }
            }

            itemsIndexed(episodes, key = { _, e -> "ep_${e.videoId}" }) { index, episode ->
                val state = data.episodes[episode.videoId]
                val current = mediaMetadata?.id == episode.videoId
                EpisodeRow(
                    episode = episode,
                    state = state,
                    accent = tints.first(),
                    isCurrent = current,
                    isPlaying = current && isPlaying,
                    onClick = { play(index) },
                    onLongClick = { togglePlayed(episode) },
                )
            }

            if (continuation != null) {
                item(key = "more") {
                    Text(
                        text = "more episodes…",
                        color = Muted,
                        fontSize = 13.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 18.dp),
                    )
                }
            }
        }

        // back, floating over the glow
        val backInteraction = remember { MutableInteractionSource() }
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .padding(start = 14.dp, top = statusTop + 10.dp)
                .size(42.dp)
                .pressBounce(backInteraction)
                .clip(CircleShape)
                .background(Color.Black.copy(alpha = 0.35f))
                .clickable(interactionSource = backInteraction, indication = null) {
                    scope.launch { navController.navigateUp() }
                },
        ) {
            Icon(
                painter = painterResource(R.drawable.arrow_back),
                contentDescription = "Back",
                tint = Color.White,
                modifier = Modifier.size(22.dp),
            )
        }
    }
}

// the cover blown up and blurred behind the top of the page, melting into the background
@Composable
private fun CoverGlow(url: String?, tint: Color) {
    val context = LocalContext.current
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(520.dp),
    ) {
        if (url != null) {
            AsyncImage(
                model = ImageRequest.Builder(context)
                    .data(url)
                    .size(48, 48)
                    .allowHardware(false)
                    .transformations(BackdropBlurTransformation(radiusPx = 4))
                    .build(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxSize()
                    .alpha(0.75f),
            )
        }
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        0f to tint.copy(alpha = 0.18f),
                        0.45f to PageColor.copy(alpha = 0.55f),
                        1f to PageColor,
                    ),
                ),
        )
    }
}

@Composable
private fun ShowHeader(
    show: PodcastShow,
    description: String?,
    tints: List<Color>,
    following: Boolean,
    playLabel: String,
    onFollow: () -> Unit,
    onPlay: () -> Unit,
) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.fillMaxWidth(),
    ) {
        AsyncImage(
            model = show.thumbnail,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .size(220.dp)
                .shadow(
                    elevation = 40.dp,
                    shape = RoundedCornerShape(32.dp),
                    ambientColor = tints.first(),
                    spotColor = tints.first(),
                )
                .clip(RoundedCornerShape(32.dp))
                .background(Color.White.copy(alpha = 0.06f)),
        )

        Spacer(modifier = Modifier.height(26.dp))

        GlidingTitle(text = show.title, colors = tints)

        show.author?.let { author ->
            Spacer(modifier = Modifier.height(4.dp))
            Text(
                text = author,
                color = Ink.copy(alpha = 0.78f),
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = 28.dp),
            )
        }

        Spacer(modifier = Modifier.height(20.dp))

        Row(
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SquishPill(
                label = if (following) "Following" else "Follow",
                icon = if (following) R.drawable.check else R.drawable.add,
                filled = following,
                fill = Color.White,
                onClick = onFollow,
            )
            SquishPill(
                label = playLabel,
                icon = R.drawable.play,
                filled = true,
                fill = tints.first(),
                onClick = onPlay,
            )
        }

        description?.let { text ->
            var open by remember(text) { mutableStateOf(false) }
            Spacer(modifier = Modifier.height(20.dp))
            Text(
                text = text,
                color = Muted,
                fontSize = 14.sp,
                lineHeight = 20.sp,
                maxLines = if (open) Int.MAX_VALUE else 3,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .padding(horizontal = 24.dp)
                    .animateContentSize(spring(dampingRatio = 0.85f, stiffness = 380f))
                    .clickable { open = !open },
            )
        }
    }
}

// the show's name slides along when it's too long, and its cover's colours drift slowly through the letters either way
@Composable
private fun GlidingTitle(text: String, colors: List<Color>) {
    val drift = rememberInfiniteTransition(label = "titleDrift")
    val shift by drift.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(6_000, easing = LinearEasing), RepeatMode.Reverse),
        label = "titleShift",
    )
    val stops = if (colors.size > 1) colors else listOf(colors.first(), Color.White)
    Text(
        text = text,
        maxLines = 1,
        style = TextStyle(
            brush = Brush.linearGradient(
                colors = stops + stops.first(),
                start = Offset(-400f + shift * 400f, 0f),
                end = Offset(400f + shift * 400f, 120f),
                tileMode = TileMode.Mirror,
            ),
            fontSize = 30.sp,
            fontWeight = FontWeight.Black,
            textAlign = TextAlign.Center,
        ),
        modifier = Modifier
            .padding(horizontal = 24.dp)
            .basicMarquee(iterations = Int.MAX_VALUE, initialDelayMillis = 1_600, velocity = 36.dp),
    )
}

@Composable
private fun SquishPill(
    label: String,
    filled: Boolean,
    fill: Color,
    onClick: () -> Unit,
    icon: Int? = null,
) {
    val interaction = remember { MutableInteractionSource() }
    val background by animateColorAsState(if (filled) fill else Color.White.copy(alpha = 0.12f), label = "pillFill")
    val ink by animateColorAsState(
        if (!filled) Color.White else if (ColorUtils.calculateLuminance(fill.toArgb()) > 0.45) Color.Black else Color.White,
        label = "pillInk",
    )
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .pressBounce(interaction, pressedScale = 0.86f)
            .clip(RoundedCornerShape(50))
            .background(background)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 11.dp),
    ) {
        if (icon != null) {
            AnimatedContent(
                targetState = icon,
                transitionSpec = { (scaleIn(spring(dampingRatio = 0.45f)) + fadeIn()) togetherWith (scaleOut() + fadeOut()) },
                label = "pillIcon",
            ) { res ->
                Icon(
                    painter = painterResource(res),
                    contentDescription = null,
                    tint = ink,
                    modifier = Modifier.size(18.dp),
                )
            }
            Spacer(modifier = Modifier.width(7.dp))
        }
        Text(
            text = label,
            color = ink,
            fontSize = 15.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun EpisodeRow(
    episode: PodcastEpisode,
    state: Podcasts.Episode?,
    accent: Color,
    isCurrent: Boolean,
    isPlaying: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
) {
    val played = state?.played == true
    val fade by animateFloatAsState(if (played && !isCurrent) 0.45f else 1f, label = "playedFade")
    val progress = state?.progress ?: 0f
    val left = state?.takeIf { !it.played && it.positionMs > 0 && it.durationMs > 0 }
        ?.let { ((it.durationMs - it.positionMs) / 60_000).coerceAtLeast(1) }

    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .combinedClickable(onClick = onClick, onLongClick = onLongClick)
            .alpha(fade)
            .padding(horizontal = 20.dp, vertical = 10.dp),
    ) {
        Box(
            modifier = Modifier
                .width(116.dp)
                .aspectRatio(16f / 9f)
                .clip(RoundedCornerShape(12.dp))
                .background(Color.White.copy(alpha = 0.06f)),
        ) {
            AsyncImage(
                model = episode.thumbnail,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
            if (progress > 0f && !played) {
                // how far you got, along the bottom of the picture
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .fillMaxWidth(progress.coerceIn(0.04f, 1f))
                        .height(3.dp)
                        .background(accent.lighten()),
                )
            }
        }

        Spacer(modifier = Modifier.width(14.dp))

        Column(modifier = Modifier.weight(1f)) {
            val meta = listOfNotNull(
                episode.date,
                episode.durationSec?.let(::durationLabel),
            ).joinToString(" · ")
            if (meta.isNotEmpty()) {
                Text(
                    text = meta.uppercase(),
                    color = Muted,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    letterSpacing = 0.6.sp,
                    maxLines = 1,
                )
            }
            Text(
                text = episode.title,
                color = if (isCurrent) accent.lighten() else Ink,
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                lineHeight = 19.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            when {
                played -> StatusText("Played", Muted)
                left != null -> StatusText("$left min left", accent.lighten())
            }
        }

        Spacer(modifier = Modifier.width(12.dp))

        ProgressRing(
            progress = progress,
            played = played,
            playing = isPlaying,
            accent = accent.lighten(),
            size = 42.dp,
        )
    }
}

@Composable
private fun StatusText(text: String, color: Color) {
    Text(
        text = text,
        color = color,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.padding(top = 3.dp),
    )
}

// a ring that fills as you listen, with play, pause or a tick in the middle
@Composable
private fun ProgressRing(progress: Float, played: Boolean, playing: Boolean, accent: Color, size: Dp) {
    val sweep by animateFloatAsState(progress, spring(dampingRatio = 0.9f, stiffness = 120f), label = "ring")
    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(size)) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val stroke = 3.dp.toPx()
            drawCircle(color = Color.White.copy(alpha = 0.14f), style = Stroke(stroke))
            if (sweep > 0f) {
                drawArc(
                    color = accent,
                    startAngle = -90f,
                    sweepAngle = 360f * sweep,
                    useCenter = false,
                    style = Stroke(stroke, cap = StrokeCap.Round),
                    topLeft = Offset(stroke / 2, stroke / 2),
                    size = androidx.compose.ui.geometry.Size(this.size.width - stroke, this.size.height - stroke),
                )
            }
        }
        AnimatedContent(
            targetState = when {
                playing -> R.drawable.pause
                played -> R.drawable.check
                else -> R.drawable.play
            },
            transitionSpec = { (scaleIn(spring(dampingRatio = 0.5f)) + fadeIn()) togetherWith (scaleOut() + fadeOut()) },
            label = "ringIcon",
        ) { res ->
            Icon(
                painter = painterResource(res),
                contentDescription = null,
                tint = if (played && !playing) Muted else Color.White,
                modifier = Modifier.size(size * 0.45f),
            )
        }
    }
}

private fun PodcastEpisode.toMediaMetadata(show: PodcastShow) = MediaMetadata(
    id = videoId,
    title = title,
    // the show stands in for the artist; it has no artist page, so no id
    artists = listOf(MediaMetadata.Artist(id = null, name = show.title)),
    duration = durationSec ?: -1,
    // the show's square cover reads better on the player than a video still
    thumbnailUrl = show.thumbnail ?: thumbnail,
)

internal fun durationLabel(seconds: Int): String {
    val hours = seconds / 3600
    val minutes = (seconds % 3600) / 60
    return when {
        hours > 0 && minutes > 0 -> "$hours hr $minutes min"
        hours > 0 -> "$hours hr"
        minutes > 0 -> "$minutes min"
        else -> "${seconds.coerceAtLeast(1)} sec"
    }
}

// a cover colour bright enough to read as text on the dark page
private fun Color.lighten(): Color {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(toArgb(), hsl)
    hsl[2] = hsl[2].coerceAtLeast(0.68f)
    hsl[1] = hsl[1].coerceAtMost(0.85f)
    return Color(ColorUtils.HSLToColor(hsl))
}

// the cover's liveliest colours, lifted so they glow on the dark page; re:play lilac until the cover is read
@Composable
private fun rememberCoverTints(url: String?): List<Color> {
    val context = LocalContext.current
    var tints by remember(url) { mutableStateOf(listOf(ReplayLilac, Color.White)) }
    LaunchedEffect(url) {
        if (url == null) return@LaunchedEffect
        val found = try {
            withContext(Dispatchers.IO) {
                val request = ImageRequest.Builder(context)
                    .data(url)
                    .size(128, 128)
                    .allowHardware(false)
                    .build()
                val bitmap = context.imageLoader.execute(request).image?.toBitmap() ?: return@withContext null
                val palette = Palette.from(bitmap).maximumColorCount(16).generate()
                listOfNotNull(
                    palette.vibrantSwatch,
                    palette.lightVibrantSwatch,
                    palette.mutedSwatch,
                    palette.dominantSwatch,
                ).map { Color(it.rgb).lighten() }.distinct().take(3)
            }
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            null
        }
        if (!found.isNullOrEmpty()) tints = found
    }
    return tints
}
