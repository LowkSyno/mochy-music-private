// the podcast part of the player's ⋯ menu: stop at the end of this episode, and jump between its chapters

package com.mochyy.mochymusic.ui.player.menu

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.podcasts.Podcasts
import com.mochyy.mochymusic.ui.component.AppSwitch
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.screens.podcast.PodcastLilac
import com.mochyy.mochymusic.ui.screens.podcast.chapterStamp

@Composable
internal fun PodcastMenuBlock(episodeId: String, onDismiss: () -> Unit) {
    val playerConnection = LocalPlayerConnection.current ?: return
    val data by Podcasts.data.collectAsState()
    val episode = data.episodes[episodeId] ?: return
    val sleepTimer = playerConnection.service.sleepTimer
    val stopAfter = sleepTimer.pauseWhenSongEnd

    fun toggleStop() {
        if (stopAfter) {
            sleepTimer.clear()
        } else {
            sleepTimer.start(-1)
            TopToaster.show("Stopping after this episode", thumbnail = episode.cover, iconRes = R.drawable.bedtime)
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        MenuRow(
            icon = R.drawable.bedtime,
            title = "Stop after this episode",
            onClick = ::toggleStop,
            trailing = { AppSwitch(checked = stopAfter, onCheckedChange = { toggleStop() }) },
        )

        if (episode.chapters.isNotEmpty()) {
            // the chapter you're in, read once as the menu opens
            val at = remember(episodeId) { playerConnection.player.currentPosition }
            val current = episode.chapters.indexOfLast { it.startMs <= at }.coerceAtLeast(0)
            val listState = rememberLazyListState(initialFirstVisibleItemIndex = (current - 1).coerceAtLeast(0))
            Text(
                text = "CHAPTERS",
                color = Color.White.copy(alpha = 0.55f),
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 1.4.sp,
                modifier = Modifier.padding(start = 4.dp, top = 6.dp),
            )
            LazyRow(
                state = listState,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                contentPadding = PaddingValues(end = 8.dp),
            ) {
                itemsIndexed(episode.chapters, key = { index, _ -> index }) { index, chapter ->
                    val here = index == current
                    Column(
                        modifier = Modifier
                            .widthIn(min = 96.dp, max = 180.dp)
                            .clip(RoundedCornerShape(16.dp))
                            .background(if (here) PodcastLilac.copy(alpha = 0.22f) else MenuRowSurface)
                            .clickable {
                                playerConnection.player.seekTo(chapter.startMs)
                                if (!playerConnection.player.playWhenReady) playerConnection.player.play()
                                onDismiss()
                            }
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                    ) {
                        Text(
                            text = chapterStamp(chapter.startMs),
                            color = if (here) PodcastLilac else Color.White.copy(alpha = 0.55f),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            fontFamily = FontFamily.Monospace,
                        )
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = chapter.title,
                            color = Color.White,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            lineHeight = 16.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}
