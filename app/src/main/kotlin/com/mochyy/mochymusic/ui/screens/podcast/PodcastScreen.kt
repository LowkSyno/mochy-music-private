// a podcast show's page on Mochy's own playlist look: the cover band, the glass top bar, the play and follow pills, then the episodes with how far you got in each and a ⋯ for each one

package com.mochyy.mochymusic.ui.screens.podcast

import android.net.Uri
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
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
import androidx.core.graphics.ColorUtils
import androidx.navigation.NavController
import androidx.palette.graphics.Palette
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.podcasts.PodcastApi
import com.mochyy.mochymusic.podcasts.PodcastEpisode
import com.mochyy.mochymusic.podcasts.PodcastParse
import com.mochyy.mochymusic.podcasts.PodcastShow
import com.mochyy.mochymusic.podcasts.Podcasts
import com.mochyy.mochymusic.ui.component.BoneColor
import com.mochyy.mochymusic.ui.component.ItemThumbnail
import com.mochyy.mochymusic.ui.component.LocalMenuState
import com.mochyy.mochymusic.ui.component.RoundedHighlight
import com.mochyy.mochymusic.ui.component.SheetPillButton
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.component.detail.CreatorUi
import com.mochyy.mochymusic.ui.component.detail.HeaderChip
import com.mochyy.mochymusic.ui.component.detail.PlaylistDetailScaffold
import com.mochyy.mochymusic.ui.component.detail.PlaylistHeader
import com.mochyy.mochymusic.ui.component.detail.PlaylistInset
import com.mochyy.mochymusic.ui.component.detail.PlaylistTitleStyle
import com.mochyy.mochymusic.ui.component.detail.PlaylistTrackBones
import com.mochyy.mochymusic.ui.component.detail.TrackShape
import com.mochyy.mochymusic.ui.component.detail.TrackSubtitleStyle
import com.mochyy.mochymusic.ui.component.detail.TrackTitleStyle
import com.mochyy.mochymusic.ui.component.detail.playlistCoverHeight
import com.mochyy.mochymusic.ui.utils.backToMain
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

const val PodcastRoutePattern = "podcast/{showId}"

fun podcastRoute(showId: String): String = "podcast/" + Uri.encode(showId)

/** re:play's lilac, the podcast accent until a cover gives its own */
internal val PodcastLilac = Color(0xFFB3A6EC)

// a pressed episode lights a pill from edge to edge, like a song row
private val EpisodeHighlight = RoundedHighlight(cornerRadius = 100.dp, spillX = (-10).dp)

@Composable
fun PodcastScreen(
    navController: NavController,
    showId: String,
) {
    val playerConnection = LocalPlayerConnection.current ?: return
    val menuState = LocalMenuState.current
    val haptic = LocalHapticFeedback.current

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

    // a followed show's page counts as a check for new episodes
    LaunchedEffect(page) {
        page?.let { Podcasts.noteLatest(it.show.copy(id = showId), it.episodes) }
    }

    val data by Podcasts.data.collectAsState()
    val mediaMetadata by playerConnection.mediaMetadata.collectAsState()
    val isPlaying by playerConnection.isEffectivelyPlaying.collectAsState()

    val show = page?.show?.copy(id = showId)
    val tints = rememberCoverTints(show?.thumbnail)
    val listState = rememberLazyListState()
    com.mochyy.mochymusic.ui.component.RingFollows(listState)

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

    fun openMenu(episode: PodcastEpisode) {
        val current = show ?: return
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        Podcasts.remember(current, listOf(episode))
        menuState.show {
            PodcastEpisodeMenu(
                episodeId = episode.videoId,
                navController = null,
                onDismiss = menuState::dismiss,
            )
        }
    }

    PlaylistDetailScaffold(
        sharedElementKey = "podcast-$showId",
        coverUrl = show?.thumbnail,
        lazyListState = listState,
        onBackClick = { navController.navigateUp() },
        onBackLongClick = { navController.backToMain() },
        contentPadding = LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues(),
        onMoreClick = show?.let { current ->
            {
                menuState.show {
                    PodcastShowMenu(show = current, episodes = episodes, onDismiss = menuState::dismiss)
                }
            }
        },
    ) {
        if (show == null) {
            item(key = "loading_header") {
                Spacer(Modifier.height(playlistCoverHeight() * 0.975f))
            }
            item(key = "loading") {
                if (failed) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = PlaylistInset, vertical = 24.dp),
                    ) {
                        Text(
                            text = "Couldn't tune into this show",
                            style = TrackTitleStyle,
                            color = Color.White.copy(alpha = 0.7f),
                        )
                        Spacer(Modifier.height(14.dp))
                        SheetPillButton(text = "Try again", onClick = { attempt++ })
                    }
                } else {
                    PlaylistTrackBones()
                }
            }
            return@PlaylistDetailScaffold
        }

        item(key = "header") {
            val following = data.follows.any { it.id == show.id }
            val playingHere = mediaMetadata?.id?.let { id -> episodes.any { it.videoId == id } } == true
            val resumeIndex = episodes.indexOfFirst { e -> data.episodes[e.videoId]?.inProgress == true }
            PlaylistHeader(
                title = show.title,
                creators = listOfNotNull(show.author?.let { CreatorUi(name = it, avatarUrl = show.thumbnail) }),
                stats = "",
                chips = listOfNotNull(
                    HeaderChip("Podcast", R.drawable.mic),
                    episodes.size.takeIf { it > 0 }?.let { n ->
                        HeaderChip(if (continuation != null) "$n+ episodes" else if (n == 1) "1 episode" else "$n episodes")
                    },
                    if (following && Podcasts.hasNew(data, show.id)) HeaderChip("New this week") else null,
                ),
                description = page?.description,
                isPlaying = playingHere && isPlaying,
                onPlayClick = {
                    if (playingHere) {
                        playerConnection.togglePlayPause()
                    } else {
                        playShowEpisodes(playerConnection, show, episodes, resumeIndex.coerceAtLeast(0))
                    }
                },
                onShuffleClick = {
                    val mixed = episodes.take(PodcastQueueMax * 2).shuffled().take(PodcastQueueMax)
                    if (mixed.isNotEmpty()) {
                        Podcasts.remember(show, mixed)
                        playKnownEpisodes(playerConnection, show.title, mixed.map { it.videoId })
                    }
                },
                isSaved = following,
                onSaveClick = {
                    haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                    Podcasts.toggleFollow(show, episodes)
                    TopToaster.show(
                        if (!following) "Following ${show.title}" else "Unfollowed ${show.title}",
                        thumbnail = show.thumbnail,
                        iconRes = R.drawable.mic,
                    )
                },
                titleArt = { GlidingTitle(show.title, tints) },
                below = episodes.getOrNull(resumeIndex)?.let { episode ->
                    val state = data.episodes[episode.videoId]
                    if (state == null || playingHere) null else {
                        {
                            ResumeCard(
                                episode = episode,
                                state = state,
                                accent = tints.first(),
                                onClick = { playShowEpisodes(playerConnection, show, episodes, resumeIndex) },
                            )
                        }
                    }
                },
            )
        }

        itemsIndexed(
            items = episodes,
            key = { _, e -> "ep_${e.videoId}" },
            contentType = { _, _ -> "episode" },
        ) { index, episode ->
            val active = mediaMetadata?.id == episode.videoId
            EpisodeRow(
                episode = episode,
                state = data.episodes[episode.videoId],
                accent = tints.first(),
                isActive = active,
                isPlaying = active && isPlaying,
                onClick = { playShowEpisodes(playerConnection, show, episodes, index) },
                onMenu = { openMenu(episode) },
            )
        }

        item(key = "end") {
            if (continuation != null) {
                PlaylistTrackBones(rows = 2)
            } else if (episodes.isNotEmpty()) {
                Text(
                    text = "THAT'S EVERY EPISODE",
                    color = Color.White.copy(alpha = 0.45f),
                    fontSize = 10.sp,
                    fontFamily = FontFamily.Monospace,
                    letterSpacing = 3.sp,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 22.dp, bottom = 12.dp),
                )
            }
        }
    }
}

// the show's name in its cover's colours, drifting slowly through the letters
@Composable
private fun GlidingTitle(text: String, colors: List<Color>) {
    val drift = rememberInfiniteTransition(label = "titleDrift")
    val shift by drift.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(7_000, easing = LinearEasing), RepeatMode.Reverse),
        label = "titleShift",
    )
    val stops = (listOf(Color.White) + colors).distinct()
    Text(
        text = text,
        maxLines = 2,
        overflow = TextOverflow.Ellipsis,
        style = PlaylistTitleStyle.merge(
            TextStyle(
                brush = Brush.linearGradient(
                    colors = stops + stops.first(),
                    start = Offset(-500f + shift * 500f, 0f),
                    end = Offset(500f + shift * 500f, 90f),
                    tileMode = TileMode.Mirror,
                ),
            ),
        ),
    )
}

// "pick up where you left off": the half-heard episode as a card under the buttons
@Composable
private fun ResumeCard(
    episode: PodcastEpisode,
    state: Podcasts.Episode,
    accent: Color,
    onClick: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(18.dp)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(horizontal = PlaylistInset - 10.dp)
            .fillMaxWidth()
            .pressBounce(interaction, pressedScale = 0.97f)
            .clip(shape)
            .background(Color.White.copy(alpha = 0.08f))
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .padding(10.dp),
    ) {
        EpisodeArt(
            url = episode.thumbnail,
            progress = state.progress,
            accent = accent,
            isActive = false,
            isPlaying = false,
            width = 78.dp,
        )
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = "PICK UP WHERE YOU LEFT OFF",
                color = accent.lighten(),
                fontSize = 9.5.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 1.2.sp,
                maxLines = 1,
            )
            Spacer(Modifier.height(2.dp))
            Text(
                text = episode.title,
                style = TrackTitleStyle,
                color = Color.White,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = "${state.minutesLeft} min left",
                style = TrackSubtitleStyle,
                color = Color.White.copy(alpha = 0.55f),
                maxLines = 1,
            )
        }
        Spacer(Modifier.width(8.dp))
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(34.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.9f)),
        ) {
            Icon(
                painter = painterResource(R.drawable.play),
                contentDescription = "Resume",
                tint = Color(0xFF2F2F2F),
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun EpisodeRow(
    episode: PodcastEpisode,
    state: Podcasts.Episode?,
    accent: Color,
    isActive: Boolean,
    isPlaying: Boolean,
    onClick: () -> Unit,
    onMenu: () -> Unit,
) {
    val played = state?.played == true
    val fade by animateFloatAsState(if (played && !isActive) 0.45f else 1f, label = "playedFade")
    val fresh = !played && (PodcastParse.ageDays(episode.date) ?: Int.MAX_VALUE) <= 7
    val status = when {
        played -> "Played"
        state?.inProgress == true -> "${state.minutesLeft} min left"
        else -> null
    }
    val subtitle = listOfNotNull(
        status,
        episode.date,
        episode.durationSec?.takeIf { status == null || played }?.let(::durationLabel),
    ).joinToString(" • ")

    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .combinedClickable(
                interactionSource = null,
                indication = EpisodeHighlight,
                onClick = onClick,
                onLongClick = onMenu,
            )
            .padding(start = PlaylistInset, end = 24.dp, top = 9.dp, bottom = 9.dp)
            .alpha(fade),
    ) {
        EpisodeArt(
            url = episode.thumbnail,
            progress = if (played) 0f else state?.progress ?: 0f,
            accent = accent,
            isActive = isActive,
            isPlaying = isPlaying,
            width = 69.dp,
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 11.dp),
        ) {
            Text(
                text = episode.title,
                style = TrackTitleStyle,
                color = if (isActive) accent.lighten() else Color.White.copy(alpha = 0.94f),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 2.dp)) {
                if (fresh) {
                    NewTag()
                    Spacer(Modifier.width(6.dp))
                }
                Text(
                    text = subtitle,
                    style = TrackSubtitleStyle,
                    color = if (status != null && !played) accent.lighten() else Color.White.copy(alpha = 0.55f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .clickable(onClick = onMenu),
        ) {
            Icon(
                painter = painterResource(R.drawable.more_horiz),
                contentDescription = "More",
                tint = Color.White.copy(alpha = 0.78f),
                modifier = Modifier.size(20.dp),
            )
        }
    }
}

/** an episode still, 16:9, with how far you got along its bottom edge */
@Composable
internal fun EpisodeArt(
    url: String?,
    progress: Float,
    accent: Color,
    isActive: Boolean,
    isPlaying: Boolean,
    width: androidx.compose.ui.unit.Dp,
) {
    Box(
        modifier = Modifier
            .width(width)
            .height(width * 9f / 16f)
            .clip(TrackShape)
            .background(BoneColor),
    ) {
        ItemThumbnail(
            thumbnailUrl = url,
            isActive = isActive,
            isPlaying = isPlaying,
            shape = TrackShape,
            imageSizePx = 320,
            modifier = Modifier.fillMaxSize(),
        )
        if (progress > 0f) {
            Box(
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .fillMaxWidth()
                    .height(3.dp)
                    .background(Color.Black.copy(alpha = 0.45f)),
            )
            Box(
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .fillMaxWidth(progress.coerceIn(0.05f, 1f))
                    .height(3.dp)
                    .background(accent.lighten()),
            )
        }
    }
}

/** the little lilac NEW tag on an episode out this week */
@Composable
internal fun NewTag(modifier: Modifier = Modifier) {
    Text(
        text = "NEW",
        color = Color(0xFF1E1A2E),
        fontSize = 8.5.sp,
        fontWeight = FontWeight.Black,
        letterSpacing = 0.6.sp,
        modifier = modifier
            .clip(RoundedCornerShape(5.dp))
            .background(PodcastLilac)
            .padding(horizontal = 5.dp, vertical = 1.dp),
    )
}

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
internal fun Color.lighten(): Color {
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
    var tints by remember(url) { mutableStateOf(listOf(PodcastLilac)) }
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
