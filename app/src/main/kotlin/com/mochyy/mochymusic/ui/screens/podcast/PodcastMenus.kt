// the ⋯ sheets for podcasts, built from the same pieces as a song's menu: an episode's (download, play next, send it to a friend, its chapters) and a show's (follow, share, mark all played)

package com.mochyy.mochymusic.ui.screens.podcast

import android.content.Intent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.media3.exoplayer.offline.DownloadRequest
import androidx.media3.exoplayer.offline.DownloadService
import androidx.navigation.NavController
import com.mochyy.mochymusic.LocalDownloadUtil
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.playback.ExoDownloadService
import com.mochyy.mochymusic.podcasts.Chapter
import com.mochyy.mochymusic.podcasts.PodcastEpisode
import com.mochyy.mochymusic.podcasts.PodcastShow
import com.mochyy.mochymusic.podcasts.Podcasts
import com.mochyy.mochymusic.social.Pings
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.TasteSong
import com.mochyy.mochymusic.ui.component.Material3MenuGroup
import com.mochyy.mochymusic.ui.component.Material3MenuItemData
import com.mochyy.mochymusic.ui.component.SheetActionCard
import com.mochyy.mochymusic.ui.component.SheetActionCardRow
import com.mochyy.mochymusic.ui.component.SheetDownloadCard
import com.mochyy.mochymusic.ui.component.SheetHeader
import com.mochyy.mochymusic.ui.component.SheetHeaderButton
import com.mochyy.mochymusic.ui.component.SheetHeaderGap
import com.mochyy.mochymusic.ui.component.SheetLabel
import com.mochyy.mochymusic.ui.component.SheetOptionRow
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.screens.friends.Avatar
import com.mochyy.mochymusic.utils.joinByBullet

/** an episode's sheet; the episode must already be known to [Podcasts] (the show page and home remember it before opening this) */
@Composable
fun PodcastEpisodeMenu(
    episodeId: String,
    navController: NavController?,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val playerConnection = LocalPlayerConnection.current ?: return
    val data by Podcasts.data.collectAsState()
    val episode = data.episodes[episodeId] ?: return
    val downloadUtil = LocalDownloadUtil.current
    val download by remember(downloadUtil, episodeId) { downloadUtil.getDownload(episodeId) }.collectAsState(initial = null)
    val friends by Social.friends.collectAsState()

    SheetHeader(
        thumbnailUrl = episode.thumbnail ?: episode.cover,
        title = episode.title,
        subtitle = joinByBullet(
            episode.showTitle.takeIf { it.isNotBlank() },
            when {
                episode.played -> "Played"
                episode.inProgress -> "${episode.minutesLeft} min left"
                episode.durationMs > 0 -> durationLabel((episode.durationMs / 1000).toInt())
                else -> null
            },
        ),
        trailing = {
            // the tick fills in once it's played, tap to flip it
            SheetHeaderButton(
                icon = if (episode.played) R.drawable.check else R.drawable.done,
                tint = if (episode.played) PodcastLilac else Color.White,
                onClick = {
                    haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                    Podcasts.setPlayed(episode.id, !episode.played)
                    TopToaster.show(
                        if (!episode.played) "Marked as played" else "Marked as unplayed",
                        thumbnail = episode.cover,
                        iconRes = R.drawable.check,
                    )
                },
            )
        },
    )

    Spacer(Modifier.height(SheetHeaderGap))

    LazyColumn(
        contentPadding = PaddingValues(bottom = 8.dp + WindowInsets.systemBars.asPaddingValues().calculateBottomPadding()),
    ) {
        item(key = "cards") {
            SheetActionCardRow {
                SheetDownloadCard(
                    downloadState = download?.state,
                    onDownload = {
                        // straight to the download service: an episode never goes in the song library, so it stays out of your songs and stats
                        val request = DownloadRequest.Builder(episode.id, episode.id.toUri())
                            .setCustomCacheKey(episode.id)
                            .setData(episode.title.toByteArray())
                            .build()
                        DownloadService.sendAddDownload(context, ExoDownloadService::class.java, request, false)
                        TopToaster.show("Downloading for later", thumbnail = episode.cover, iconRes = R.drawable.download)
                    },
                    onRemove = {
                        DownloadService.sendRemoveDownload(context, ExoDownloadService::class.java, episode.id, false)
                    },
                    modifier = Modifier.weight(1f),
                )
                SheetActionCard(
                    icon = R.drawable.playlist_play,
                    title = "Play next",
                    onClick = {
                        playerConnection.playNext(episode.toMediaItem())
                        TopToaster.show("Up next", thumbnail = episode.cover, iconRes = R.drawable.playlist_play)
                        onDismiss()
                    },
                    modifier = Modifier.weight(1f),
                )
            }
        }

        item(key = "gap1") { Spacer(Modifier.height(10.dp)) }

        item(key = "rows") {
            Material3MenuGroup(
                items = listOfNotNull(
                    Material3MenuItemData(
                        title = { Text("Add to queue") },
                        icon = { Icon(painterResource(R.drawable.queue_music), contentDescription = null) },
                        onClick = {
                            playerConnection.addToQueue(episode.toMediaItem())
                            TopToaster.show("Added to queue", thumbnail = episode.cover)
                            onDismiss()
                        },
                    ),
                    Material3MenuItemData(
                        title = { Text(if (episode.played) "Mark as unplayed" else "Mark as played") },
                        icon = { Icon(painterResource(R.drawable.check), contentDescription = null) },
                        onClick = {
                            Podcasts.setPlayed(episode.id, !episode.played)
                            onDismiss()
                        },
                    ),
                    Material3MenuItemData(
                        title = { Text("Share link") },
                        icon = { Icon(painterResource(R.drawable.share), contentDescription = null) },
                        onClick = {
                            onDismiss()
                            shareText(context, "${episode.title}\n${episodeLink(episode.id)}")
                        },
                    ),
                    episode.showId?.takeIf { it.isNotBlank() && navController != null }?.let { showId ->
                        Material3MenuItemData(
                            title = { Text("Go to show") },
                            icon = { Icon(painterResource(R.drawable.mic), contentDescription = null) },
                            onClick = {
                                onDismiss()
                                navController?.navigate(podcastRoute(showId))
                            },
                        )
                    },
                ),
            )
        }

        if (friends.isNotEmpty() && Pings.canSend(episode.id)) {
            item(key = "send_label") {
                SheetLabel("Send to a friend", modifier = Modifier.padding(top = 22.dp, bottom = 12.dp, start = 4.dp))
            }
            item(key = "send_row") {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    items(friends, key = { it.profile.id }) { friend ->
                        val name = friend.profile.displayName.ifBlank { friend.profile.username }
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier
                                .widthIn(max = 64.dp)
                                .clip(RoundedCornerShape(14.dp))
                                .clickable {
                                    val sent = Pings.send(
                                        friend,
                                        TasteSong(episode.id, episode.title, Podcasts.SentMark + episode.showTitle, episode.cover ?: episode.thumbnail),
                                    )
                                    haptic.performHapticFeedback(if (sent) HapticFeedbackType.Confirm else HapticFeedbackType.Reject)
                                    TopToaster.show(
                                        if (sent) "Sent to ${name.substringBefore(' ')}" else "Give it a sec before sending again",
                                        thumbnail = episode.cover,
                                        iconRes = R.drawable.send_chat,
                                    )
                                }
                                .padding(4.dp),
                        ) {
                            Avatar(name = name, status = null, size = 52.dp, userId = friend.profile.id)
                            Spacer(Modifier.height(6.dp))
                            Text(
                                text = name.substringBefore(' '),
                                color = Color.White.copy(alpha = 0.8f),
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                textAlign = TextAlign.Center,
                            )
                        }
                    }
                }
            }
        }

        if (episode.chapters.isNotEmpty()) {
            item(key = "chapters_label") {
                SheetLabel("Chapters", modifier = Modifier.padding(top = 22.dp, bottom = 12.dp, start = 4.dp))
            }
            item(key = "chapters") {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    episode.chapters.forEach { chapter ->
                        ChapterRow(chapter) {
                            playKnownEpisodes(playerConnection, episode.showTitle, listOf(episode.id), startAtMs = chapter.startMs)
                            onDismiss()
                        }
                    }
                }
            }
        }
    }
}

/** a show's sheet, from the ⋯ at the top of its page */
@Composable
fun PodcastShowMenu(
    show: PodcastShow,
    episodes: List<PodcastEpisode>,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val data by Podcasts.data.collectAsState()
    val following = data.follows.any { it.id == show.id }

    SheetHeader(
        thumbnailUrl = show.thumbnail,
        title = show.title,
        subtitle = joinByBullet("Podcast", show.author),
    )

    Spacer(Modifier.height(SheetHeaderGap))

    LazyColumn(
        contentPadding = PaddingValues(bottom = 8.dp + WindowInsets.systemBars.asPaddingValues().calculateBottomPadding()),
    ) {
        item(key = "cards") {
            SheetActionCardRow {
                SheetActionCard(
                    icon = if (following) R.drawable.library_add_check else R.drawable.library_add,
                    title = if (following) "Following" else "Follow",
                    onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                        Podcasts.toggleFollow(show, episodes)
                        TopToaster.show(
                            if (!following) "Following ${show.title}" else "Unfollowed ${show.title}",
                            thumbnail = show.thumbnail,
                            iconRes = R.drawable.mic,
                        )
                    },
                    modifier = Modifier.weight(1f),
                )
                SheetActionCard(
                    icon = R.drawable.share,
                    title = "Share",
                    onClick = {
                        onDismiss()
                        shareText(context, "${show.title}\nhttps://music.youtube.com/browse/${show.id}")
                    },
                    modifier = Modifier.weight(1f),
                )
            }
        }

        item(key = "gap") { Spacer(Modifier.height(10.dp)) }

        item(key = "rows") {
            val unplayed = episodes.filter { data.episodes[it.videoId]?.played != true }
            Material3MenuGroup(
                items = listOf(
                    Material3MenuItemData(
                        title = { Text("Mark all as played") },
                        icon = { Icon(painterResource(R.drawable.check), contentDescription = null) },
                        onClick = if (unplayed.isEmpty()) null else {
                            {
                                Podcasts.remember(show, unplayed)
                                unplayed.forEach { Podcasts.setPlayed(it.videoId, true) }
                                TopToaster.show("All caught up", thumbnail = show.thumbnail, iconRes = R.drawable.check)
                                onDismiss()
                            }
                        },
                    ),
                ),
            )
        }
    }
}

@Composable
private fun ChapterRow(chapter: Chapter, onClick: () -> Unit) {
    SheetOptionRow(
        title = chapter.title,
        onClick = onClick,
        leading = {
            Text(
                text = chapterStamp(chapter.startMs),
                color = PodcastLilac,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                fontFamily = FontFamily.Monospace,
                textAlign = TextAlign.End,
                modifier = Modifier.width(56.dp),
            )
        },
    )
}

/** "4:05" or "1:02:03" */
internal fun chapterStamp(ms: Long): String {
    val total = (ms / 1000).coerceAtLeast(0)
    val hours = total / 3600
    val minutes = (total % 3600) / 60
    val seconds = total % 60
    return if (hours > 0) "%d:%02d:%02d".format(hours, minutes, seconds) else "%d:%02d".format(minutes, seconds)
}

private fun shareText(context: android.content.Context, text: String) {
    val intent = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_TEXT, text)
    }
    context.startActivity(Intent.createChooser(intent, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
