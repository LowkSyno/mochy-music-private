// podcasts on home: the episodes you're halfway through, and what's new from the shows you follow; nothing at all until you've listened to or followed one

package com.mochyy.mochymusic.ui.screens.podcast

import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.unit.dp
import androidx.navigation.NavController
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.podcasts.PodcastEpisode
import com.mochyy.mochymusic.podcasts.Podcasts
import com.mochyy.mochymusic.ui.component.HomeCardHighlight
import com.mochyy.mochymusic.ui.component.HomeCardSpacing
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.HomeCoverCard
import com.mochyy.mochymusic.ui.component.HomeSectionTitle
import com.mochyy.mochymusic.ui.component.ItemThumbnail
import com.mochyy.mochymusic.ui.component.LocalMenuState

/** the podcasts shelf in the library */
const val PodcastLibraryRoute = "library/podcasts"

private const val RowMax = 12

@Composable
fun PodcastHomeRows(navController: NavController) {
    val playerConnection = LocalPlayerConnection.current ?: return
    val menuState = LocalMenuState.current
    val haptic = LocalHapticFeedback.current
    val data by Podcasts.data.collectAsState()

    // home opening is when followed shows get checked for new episodes, at most every few hours each
    LaunchedEffect(Unit) { runCatching { Podcasts.refreshFollows() } }

    val continuing = remember(data) { Podcasts.continueListening(data).take(RowMax) }
    val fresh = remember(data) { Podcasts.newEpisodes(data).take(RowMax) }
    if (continuing.isEmpty() && fresh.isEmpty()) return

    val mediaMetadata by playerConnection.mediaMetadata.collectAsState()
    val isPlaying by playerConnection.isEffectivelyPlaying.collectAsState()

    fun openMenu(id: String) {
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        menuState.show {
            PodcastEpisodeMenu(episodeId = id, navController = navController, onDismiss = menuState::dismiss)
        }
    }

    Column {
        if (continuing.isNotEmpty()) {
            Column(Modifier.padding(bottom = 18.dp)) {
                HomeSectionTitle(title = "Continue listening", label = "Podcasts")
                LazyRow(
                    contentPadding = PaddingValues(horizontal = HomeContentInset),
                    horizontalArrangement = Arrangement.spacedBy(HomeCardSpacing),
                ) {
                    items(continuing, key = { it.id }) { episode ->
                        val active = mediaMetadata?.id == episode.id
                        HomeCoverCard(
                            title = episode.title,
                            subtitle = "${episode.minutesLeft} min left",
                            thumbnailUrl = episode.cover ?: episode.thumbnail,
                            isActive = active,
                            isPlaying = { active && isPlaying },
                            cover = { _ ->
                                Box(Modifier.fillMaxSize()) {
                                    ItemThumbnail(
                                        thumbnailUrl = episode.cover ?: episode.thumbnail,
                                        isActive = active,
                                        isPlaying = active && isPlaying,
                                        shape = RoundedCornerShape(0.dp),
                                        modifier = Modifier.fillMaxSize(),
                                    )
                                    // how far you got, along the bottom of the cover
                                    Box(
                                        Modifier
                                            .align(Alignment.BottomStart)
                                            .fillMaxWidth()
                                            .height(4.dp)
                                            .background(Color.Black.copy(alpha = 0.5f)),
                                    )
                                    Box(
                                        Modifier
                                            .align(Alignment.BottomStart)
                                            .fillMaxWidth(episode.progress.coerceIn(0.05f, 1f))
                                            .height(4.dp)
                                            .background(PodcastLilac),
                                    )
                                }
                            },
                            modifier = Modifier
                                .animateItem()
                                .combinedClickable(
                                    interactionSource = null,
                                    indication = HomeCardHighlight,
                                    onClick = { playKnownEpisodes(playerConnection, episode.showTitle, listOf(episode.id)) },
                                    onLongClick = { openMenu(episode.id) },
                                ),
                        )
                    }
                }
            }
        }

        if (fresh.isNotEmpty()) {
            Column(Modifier.padding(bottom = 18.dp)) {
                HomeSectionTitle(
                    title = "New episodes",
                    label = "From shows you follow",
                    onClick = { navController.navigate(PodcastLibraryRoute) },
                )
                LazyRow(
                    contentPadding = PaddingValues(horizontal = HomeContentInset),
                    horizontalArrangement = Arrangement.spacedBy(HomeCardSpacing),
                ) {
                    items(fresh, key = { (_, f) -> f.id }) { (show, f) ->
                        val active = mediaMetadata?.id == f.id
                        val isNew = Podcasts.isNew(f)
                        HomeCoverCard(
                            title = f.title,
                            subtitle = show.title,
                            thumbnailUrl = show.thumbnail ?: f.thumbnail,
                            isActive = active,
                            isPlaying = { active && isPlaying },
                            badges = {
                                if (isNew) {
                                    NewTag()
                                    Spacer(Modifier.width(5.dp))
                                }
                            },
                            modifier = Modifier
                                .animateItem()
                                .combinedClickable(
                                    interactionSource = null,
                                    indication = HomeCardHighlight,
                                    onClick = { playFresh(playerConnection, show, f) },
                                    onLongClick = {
                                        Podcasts.remember(
                                            show,
                                            listOf(PodcastEpisode(f.id, f.title, f.thumbnail, null, null, f.durationSec, f.chapters)),
                                        )
                                        openMenu(f.id)
                                    },
                                ),
                        )
                    }
                }
            }
        }
    }
}
