// LibraryPlain.kt

package com.mochyy.mochymusic.ui.screens.library

import androidx.annotation.StringRes
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.db.entities.Album
import com.mochyy.mochymusic.db.entities.Artist
import com.mochyy.mochymusic.db.entities.LocalItem
import com.mochyy.mochymusic.db.entities.Playlist
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LikedCover
import com.mochyy.mochymusic.ui.component.LocalMenuState
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.PlaylistThumbnail
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.menu.AlbumMenu
import com.mochyy.mochymusic.ui.menu.ArtistMenu
import com.mochyy.mochymusic.ui.menu.PlaylistMenu
import com.mochyy.mochymusic.ui.screens.search.SearchColors
import com.mochyy.mochymusic.ui.screens.search.SearchHorizontalPadding
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import java.time.LocalDateTime

/** what the simple library can be narrowed down to */
internal enum class PlainKind(@StringRes val label: Int) {
    Playlists(R.string.playlists), Albums(R.string.albums), Artists(R.string.artists),
}

/**
 * everything in one list, the newest first. All together only shows the albums and artists you saved yourself, since the rest
 * only come along with your songs and would bury your playlists; picking one kind shows every one of it
 */
internal fun plainLibraryRows(playlists: List<Playlist>, albums: List<Album>, artists: List<Artist>, kind: PlainKind?): List<LocalItem> {
    fun added(item: LocalItem): LocalDateTime = when (item) {
        is Playlist -> item.playlist.createdAt
        is Album -> item.album.bookmarkedAt ?: item.album.inLibrary
        is Artist -> item.artist.bookmarkedAt
        else -> null
    } ?: LocalDateTime.MIN
    return when (kind) {
        PlainKind.Playlists -> playlists
        PlainKind.Albums -> albums
        PlainKind.Artists -> artists
        null -> (playlists + albums.filter { it.album.bookmarkedAt != null } + artists.filter { it.artist.bookmarkedAt != null })
            .sortedByDescending(::added)
    }.distinctBy { "${it.javaClass.simpleName}_${it.id}" }
}

/** the same menus these have everywhere else, for a long press */
@Composable
internal fun rememberPlainLibraryMenu(navController: NavController): (LocalItem) -> Unit {
    val menuState = LocalMenuState.current
    val scope = rememberCoroutineScope()
    return remember(menuState, scope, navController) {
        { item ->
            menuState.show {
                when (item) {
                    is Playlist -> PlaylistMenu(playlist = item, coroutineScope = scope, onDismiss = menuState::dismiss, navController = navController)
                    is Album -> AlbumMenu(originalAlbum = item, navController = navController, onDismiss = menuState::dismiss)
                    is Artist -> ArtistMenu(originalArtist = item, coroutineScope = scope, onDismiss = menuState::dismiss)
                    else -> Unit
                }
            }
        }
    }
}

/** the simple library: the chips, your liked songs, all your songs, then the list */
internal fun LazyListScope.libraryPlainTab(
    rows: List<LocalItem>,
    kind: PlainKind?,
    onKindChange: (PlainKind?) -> Unit,
    songs: Int,
    liked: Int,
    empty: Boolean,
    importBanner: (@Composable () -> Unit)?,
    onMenu: (LocalItem) -> Unit,
    navController: NavController,
) {
    if (importBanner != null) {
        item(key = "plain_import") {
            importBanner()
            Spacer(Modifier.height(16.dp))
        }
    }
    if (empty) {
        item(key = "plain_empty") { LibraryEmptyState(text = stringResource(R.string.library_empty_import)) }
    } else {
        item(key = "plain_kinds") {
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.padding(horizontal = SearchHorizontalPadding).padding(bottom = 10.dp),
            ) {
                PlainKind.entries.forEach { PlainChip(stringResource(it.label), it == kind) { onKindChange(if (it == kind) null else it) } }
            }
        }
        if (kind == null) {
            item(key = "plain_liked", contentType = "plainRow") {
                PlainRow(
                    stringResource(R.string.liked_songs), pluralStringResource(R.plurals.n_song, liked, liked),
                    onClick = { navController.navigate("auto_playlist/liked") },
                ) { LikedCover(Modifier.fillMaxSize()) }
            }
            if (songs > 0) item(key = "plain_songs", contentType = "plainRow") {
                PlainRow(
                    stringResource(R.string.queue_all_songs), pluralStringResource(R.plurals.n_song, songs, songs),
                    onClick = { navController.navigate("library/songs") },
                ) { Icon(painterResource(R.drawable.library_music), null, tint = Ink.copy(alpha = 0.8f), modifier = Modifier.size(24.dp)) }
            }
        }
    }
    items(rows, key = { "plain_${it.javaClass.simpleName}_${it.id}" }, contentType = { "plainRow" }) { item ->
        val type = stringResource(
            when (item) {
                is Playlist -> R.string.lib_playlist
                is Album -> R.string.lib_album
                else -> R.string.lib_artist
            },
        )
        val detail = when (item) {
            is Playlist -> pluralStringResource(R.plurals.n_song, item.songCount, item.songCount)
            is Album -> item.artists.joinToString { it.name }
            else -> ""
        }
        PlainRow(
            title = item.title,
            subtitle = if (detail.isBlank()) type else "$type · $detail",
            shape = if (item is Artist) CircleShape else PlainCoverShape,
            onLongClick = { onMenu(item) },
            onClick = {
                navController.navigate(
                    when (item) {
                        is Playlist -> "local_playlist/${item.id}"
                        is Album -> "album/${item.id}"
                        else -> "artist/${item.id}"
                    },
                )
            },
            modifier = Modifier.animateItem(),
        ) {
            if (item is Playlist) {
                PlaylistThumbnail(
                    thumbnails = item.thumbnails, size = PlainCover, shape = PlainCoverShape,
                    placeHolder = { Icon(painterResource(R.drawable.queue_music), null, tint = Ink.copy(alpha = 0.6f), modifier = Modifier.size(22.dp)) },
                )
            } else {
                AsyncImage(item.thumbnailUrl, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            }
        }
    }
    // the shows you follow; takes no room until you follow one
    if (kind == null) item(key = "podcasts") {
        com.mochyy.mochymusic.ui.screens.podcast.LibraryPodcastsCard(navController, Modifier.padding(horizontal = SearchHorizontalPadding))
    }
}

private val PlainCover = 56.dp
private val PlainCoverShape = RoundedCornerShape(5.dp)

@Composable
private fun PlainChip(text: String, on: Boolean, onClick: () -> Unit) {
    val haptics = LocalMochyHaptics.current
    Text(
        text,
        color = if (on) com.mochyy.mochymusic.ui.theme.Paper else Ink,
        fontFamily = InterFontFamily,
        fontSize = 13.sp,
        fontWeight = FontWeight.Medium,
        maxLines = 1,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (on) Ink else Ink.copy(alpha = 0.09f))
            .clickable(role = Role.Checkbox) {
                haptics.play(HapticCue.TAP)
                onClick()
            }
            .padding(horizontal = 14.dp, vertical = 7.dp),
    )
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PlainRow(
    title: String,
    subtitle: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    onLongClick: (() -> Unit)? = null,
    shape: Shape = PlainCoverShape,
    cover: @Composable () -> Unit,
) {
    val haptics = LocalMochyHaptics.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .combinedClickable(
                interactionSource = null,
                indication = RemoteFocus,
                onClick = {
                    haptics.play(HapticCue.TAP)
                    onClick()
                },
                onLongClick = onLongClick?.let {
                    {
                        haptics.play(HapticCue.LONG_PRESS)
                        it()
                    }
                },
            )
            .padding(horizontal = SearchHorizontalPadding, vertical = 6.dp),
    ) {
        Box(Modifier.size(PlainCover).clip(shape).background(Ink.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) { cover() }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = SearchColors.Primary, fontFamily = InterFontFamily, fontSize = 16.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Spacer(Modifier.height(2.dp))
            Text(subtitle, color = SearchColors.Secondary, fontFamily = InterFontFamily, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}
