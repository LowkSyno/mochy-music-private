// AlbumScreen.kt

package com.mochyy.mochymusic.ui.screens

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import com.mochyy.mochymusic.ui.screens.album.AlbumLyricsPanel
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBarScrollBehavior
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.toMutableStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.fastForEachReversed
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.navigation.NavController
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.LocalSyncUtils
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.HideExplicitKey
import com.mochyy.mochymusic.constants.HideVideoSongsKey
import com.mochyy.mochymusic.db.entities.Album
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.playback.queues.LocalAlbumRadio
import com.mochyy.mochymusic.ui.component.HomeCardHighlight
import com.mochyy.mochymusic.ui.component.HomeCardSpacing
import com.mochyy.mochymusic.ui.component.HomeCoverCard
import com.mochyy.mochymusic.ui.component.LocalMenuState
import com.mochyy.mochymusic.ui.component.SongSwipeBox
import com.mochyy.mochymusic.ui.screens.album.mutedInk
import com.mochyy.mochymusic.ui.component.detail.CreatorUi
import com.mochyy.mochymusic.ui.component.detail.FeaturedArtistsRow
import com.mochyy.mochymusic.ui.component.detail.PlaylistDetailScaffold
import com.mochyy.mochymusic.ui.component.detail.PlaylistEndOfLine
import com.mochyy.mochymusic.ui.component.detail.PlaylistHeader
import com.mochyy.mochymusic.ui.component.detail.PlaylistInset
import com.mochyy.mochymusic.ui.component.detail.PlaylistSectionTitle
import com.mochyy.mochymusic.ui.component.detail.PlaylistStatsStyle
import com.mochyy.mochymusic.ui.component.detail.PlaylistTrackBones
import com.mochyy.mochymusic.ui.component.detail.PlaylistModeBar
import com.mochyy.mochymusic.ui.component.detail.PlaylistSearchBar
import com.mochyy.mochymusic.ui.component.detail.PlaylistSelectTick
import com.mochyy.mochymusic.ui.component.detail.PlaylistTrackRow
import com.mochyy.mochymusic.ui.component.detail.rememberFeaturedArtists
import com.mochyy.mochymusic.ui.component.detail.playlistCoverHeight
import com.mochyy.mochymusic.ui.component.librarySwipeAction
import com.mochyy.mochymusic.ui.component.queueSwipeAction
import com.mochyy.mochymusic.ui.component.rememberRevealSeenState
import com.mochyy.mochymusic.ui.component.revealOnAppear
import com.mochyy.mochymusic.ui.menu.AlbumMenu
import com.mochyy.mochymusic.ui.menu.SelectionSongMenu
import com.mochyy.mochymusic.ui.menu.SongMenu
import com.mochyy.mochymusic.ui.menu.YouTubeAlbumMenu
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.utils.backToMain
import com.mochyy.mochymusic.utils.makeTimeString
import com.mochyy.mochymusic.utils.rememberPreference
import com.mochyy.mochymusic.viewmodels.AlbumViewModel
import com.mochyy.mochymusic.module.catalog.AlbumItem

@OptIn(ExperimentalFoundationApi::class, ExperimentalMaterial3Api::class)
@Composable
fun AlbumScreen(
    navController: NavController,
    @Suppress("UNUSED_PARAMETER") scrollBehavior: TopAppBarScrollBehavior,
    viewModel: AlbumViewModel = hiltViewModel(),
) {
    val menuState = LocalMenuState.current
    val database = LocalDatabase.current
    val syncUtils = LocalSyncUtils.current
    val haptic = LocalHapticFeedback.current
    val playerConnection = LocalPlayerConnection.current ?: return

    // keep playback flows as state holders so track changes only recompose the header and matching row
    val isPlayingState = playerConnection.isEffectivelyPlaying.collectAsState()
    val mediaMetadataState = playerConnection.mediaMetadata.collectAsState()

    val playlistId by viewModel.playlistId.collectAsState()
    val albumWithSongs by viewModel.albumWithSongs.collectAsState()
    val otherVersions by viewModel.otherVersions.collectAsState()
    val releasesForYou by viewModel.releasesForYou.collectAsState()
    val moreByArtist by viewModel.moreByArtist.collectAsState()
    val description by viewModel.description.collectAsState()
    val loadFailed by viewModel.loadFailed.collectAsState()
    val hideExplicit by rememberPreference(key = HideExplicitKey, defaultValue = false)
    val hideVideoSongs by rememberPreference(key = HideVideoSongsKey, defaultValue = false)

    val filteredSongs = remember(albumWithSongs, hideExplicit, hideVideoSongs) {
        var songs = albumWithSongs?.songs ?: emptyList()
        if (hideExplicit) songs = songs.filter { !it.song.explicit }
        if (hideVideoSongs) songs = songs.filter { !it.song.isVideo }
        songs
    }

    // the album's own song search, from the round button beside shuffle
    var isSearching by rememberSaveable { mutableStateOf(false) }
    var query by rememberSaveable(stateSaver = TextFieldValue.Saver) { mutableStateOf(TextFieldValue()) }
    val focusRequester = remember { FocusRequester() }
    val shownSongs = remember(filteredSongs, isSearching, query.text) {
        val typed = query.text.trim()
        if (!isSearching || typed.isEmpty()) {
            filteredSongs
        } else {
            filteredSongs.filter { song ->
                song.song.title.contains(typed, ignoreCase = true) ||
                    song.artists.any { it.name.contains(typed, ignoreCase = true) }
            }
        }
    }
    val closeSearch = {
        isSearching = false
        query = TextFieldValue()
    }
    if (isSearching) {
        BackHandler(onBack = closeSearch)
    }

    var inSelectMode by rememberSaveable { mutableStateOf(false) }
    val selection = rememberSaveable(
        saver = listSaver<MutableList<String>, String>(
            save = { it.toList() },
            restore = { it.toMutableStateList() }
        )
    ) { mutableStateListOf() }
    val onExitSelectionMode = {
        inSelectMode = false
        selection.clear()
    }
    if (inSelectMode) {
        BackHandler(onBack = onExitSelectionMode)
    }

    LaunchedEffect(filteredSongs) {
        selection.fastForEachReversed { songId ->
            if (filteredSongs.find { it.id == songId } == null) selection.remove(songId)
        }
    }

    val representativeSongId = filteredSongs.firstOrNull()?.id
    val format by remember(representativeSongId) {
        representativeSongId?.let { database.format(it) } ?: kotlinx.coroutines.flow.flowOf(null)
    }.collectAsState(initial = null)

    val lazyListState = rememberLazyListState()
    com.mochyy.mochymusic.ui.component.RingFollows(lazyListState)
    val revealSeen = rememberRevealSeenState()
    var tracksReady by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (!tracksReady) {
            androidx.compose.runtime.withFrameNanos { }
            tracksReady = true
        }
    }
    val album = albumWithSongs

    // ambient light, like the iPhone: the page takes the colour along the bottom of the cover, Play a soft one from it
    val context = LocalContext.current
    val coverUrl = album?.album?.thumbnailUrl
    var ambient by remember(coverUrl) { mutableStateOf(com.mochyy.mochymusic.ui.screens.album.AlbumAmbientLight.cached(coverUrl)) }
    LaunchedEffect(coverUrl) {
        if (coverUrl != null && ambient == null) {
            ambient = com.mochyy.mochymusic.ui.screens.album.AlbumAmbientLight.extract(context, coverUrl)
        }
    }
    // the album's moving cover, and the colours of its still, used once it shows so it melts into the page too
    val albumKey = album?.album?.id
    var motion by remember(albumKey) { mutableStateOf<com.mochyy.mochymusic.module.catalog.CanvasArtwork?>(null) }
    var motionAmbient by remember(albumKey) { mutableStateOf<com.mochyy.mochymusic.ui.screens.album.AlbumAmbient?>(null) }
    var motionShowing by remember(albumKey) { mutableStateOf(false) }
    LaunchedEffect(albumKey) {
        val current = album ?: return@LaunchedEffect
        val artist = current.artists.firstOrNull()?.name ?: return@LaunchedEffect
        val first = current.songs.firstOrNull()?.song
        val found = com.mochyy.mochymusic.ui.screens.album.AlbumAmbientLight.motion(
            context = context,
            album = current.album.title,
            artist = artist,
            firstSong = first?.title,
            durationSec = first?.duration,
        ) ?: return@LaunchedEffect
        motionAmbient = found.static?.takeIf { it.isNotBlank() }?.let {
            com.mochyy.mochymusic.ui.screens.album.AlbumAmbientLight.extract(context, it)
        }
        motion = found
    }
    val shownAmbient = if (motionShowing) motionAmbient ?: ambient else ambient
    val totalSeconds = remember(filteredSongs) { filteredSongs.sumOf { it.song.duration } }
    val featuredArtists = rememberFeaturedArtists(filteredSongs, { filteredSongs.flatMap { it.artists } }, id = { it.id }, name = { it.name })
    val mainArtistName = album?.artists?.firstOrNull()?.name
    // the shelves are built outside composition, so their titles are read here first
    val moreByArtistTitle = if (mainArtistName != null) {
        stringResource(R.string.album_more_by_artist, mainArtistName)
    } else {
        stringResource(R.string.album_more_by_this_artist)
    }
    val otherVersionsTitle = stringResource(R.string.album_other_versions)
    val releasesForYouTitle = stringResource(R.string.album_releases_for_you)

    fun play(startIndex: Int = 0, shuffled: Boolean = false) {
        val current = album ?: return
        playerConnection.service.getAutomix(playlistId)
        playerConnection.playQueue(
            if (shuffled) {
                LocalAlbumRadio(current.copy(songs = current.songs.shuffled()))
            } else {
                LocalAlbumRadio(current, startIndex = startIndex)
            }
        )
    }

    // the page's extras: its title look, star ratings, the customize panel and the lyrics panel
    val pageContext = androidx.compose.ui.platform.LocalContext.current
    LaunchedEffect(Unit) {
        com.mochyy.mochymusic.ui.screens.album.AlbumLooks.load(pageContext)
        com.mochyy.mochymusic.ui.screens.album.SongRatings.load(pageContext)
    }
    val albumLooks by com.mochyy.mochymusic.ui.screens.album.AlbumLooks.all.collectAsState()
    val reFonts by com.mochyy.mochymusic.ui.screens.album.ReFonts.all.collectAsState()
    LaunchedEffect(Unit) { com.mochyy.mochymusic.ui.screens.album.ReFonts.load(pageContext) }
    // the page's look from the ReEditor: its own artwork, colours, fonts and sound
    val look = album?.album?.id?.let { albumLooks[it] }
    val lookArt = look?.artFile
    var lookAmbient by remember(lookArt) { mutableStateOf<com.mochyy.mochymusic.ui.screens.album.AlbumAmbient?>(null) }
    LaunchedEffect(lookArt) {
        if (lookArt != null && look?.artKind != com.mochyy.mochymusic.ui.screens.album.MediaKind.VIDEO) {
            lookAmbient = com.mochyy.mochymusic.ui.screens.album.AlbumAmbientLight.extract(pageContext, "file://$lookArt")
        }
    }
    // a video, a song loop or a youtube clip of your own: the page takes its colours from the frames as they play, so it
    // melts into the picture that's actually showing instead of the album's still cover
    val ownMotion = look?.artLoop != null || (lookArt != null && look?.artKind == com.mochyy.mochymusic.ui.screens.album.MediaKind.VIDEO)
    var framePage by remember(albumKey, ownMotion, look?.artLoop, lookArt) { mutableStateOf<com.mochyy.mochymusic.ui.screens.album.AlbumAmbient?>(null) }
    val pageAmbient = lookAmbient ?: framePage?.takeIf { ownMotion } ?: shownAmbient
    val pageColor = look?.background?.let { Color(it) } ?: pageAmbient?.page
    val pageAccent = look?.tertiary?.let { Color(it) } ?: pageAmbient?.accent
    val pageInk = look?.primary?.let { Color(it) }
    val pageMuted = look?.mutedInk
    val pageFont = remember(look?.bodyFont, reFonts) { com.mochyy.mochymusic.ui.screens.album.ReFonts.family(look?.bodyFont) }
    // a picture or gif of your own fills the band; a video of your own plays where the moving cover would
    val lookCover: (@Composable (Modifier) -> Unit)? = if (lookArt != null && look?.artKind != com.mochyy.mochymusic.ui.screens.album.MediaKind.VIDEO) {
        { mod -> look?.let { com.mochyy.mochymusic.ui.screens.album.ReArtwork(it, mod) } }
    } else null
    val lookMotion = when {
        lookArt != null && look?.artKind == com.mochyy.mochymusic.ui.screens.album.MediaKind.VIDEO -> android.net.Uri.fromFile(java.io.File(lookArt)).toString()
        lookArt != null -> null
        // a song's moving background picked in the ReEditor
        look?.artLoop != null -> look.artLoop
        look?.motion == false -> null
        else -> motion?.preferredAnimationUrl
    }
    // the theme song starts once per visit, over silence, or over anything when the look says so
    var themeStarted by rememberSaveable(album?.album?.id) { mutableStateOf(false) }
    LaunchedEffect(album?.album?.id, look?.themeSongId, album?.songs?.size) {
        val current = album ?: return@LaunchedEffect
        val theme = look?.themeSongId ?: return@LaunchedEffect
        if (themeStarted) return@LaunchedEffect
        val index = current.songs.indexOfFirst { it.id == theme }
        if (index < 0) return@LaunchedEffect
        themeStarted = true
        val player = playerConnection.player
        if (mediaMetadataState.value?.id == theme) return@LaunchedEffect
        if (player.isPlaying && look?.themeOverMusic != true) return@LaunchedEffect
        play(startIndex = index)
    }
    // a video artwork with its sound on plays the sound beside the picture, which the moving cover keeps muted
    if (lookArt != null && look?.artKind == com.mochyy.mochymusic.ui.screens.album.MediaKind.VIDEO && look?.clipSound == true) {
        com.mochyy.mochymusic.ui.screens.album.ReClipSound(lookArt)
    }
    val songRatings by com.mochyy.mochymusic.ui.screens.album.SongRatings.all.collectAsState()
    var customizing by remember { mutableStateOf(false) }
    var lyricsOpen by remember { mutableStateOf(false) }

    Box(Modifier.fillMaxSize()) {
    androidx.compose.runtime.CompositionLocalProvider(
        com.mochyy.mochymusic.ui.component.detail.LocalDetailInk provides pageInk,
        com.mochyy.mochymusic.ui.component.detail.LocalDetailMuted provides pageMuted,
        com.mochyy.mochymusic.ui.component.detail.LocalDetailFont provides pageFont,
        com.mochyy.mochymusic.ui.component.detail.LocalDetailLook provides look?.detail,
    ) {
    PlaylistDetailScaffold(
        sharedElementKey = "album-${viewModel.albumId}",
        coverUrl = album?.album?.thumbnailUrl,
        cover = lookCover,
        coverThemeColor = pageColor,
        motionUrl = lookMotion,
        onMotionReady = { motionShowing = it && lookArt == null && look?.artLoop == null },
        coverBlend = look?.blend?.takeIf { look?.dressed == true || it != 0.5f },
        coverFx = look?.coverFx,
        // the logo or lettering rides up with the page and docks in the top bar
        titleDockArt = album?.let { com.mochyy.mochymusic.ui.screens.album.albumTitleArt(it.album.title, look) },
        onMotionColors = if (ownMotion) { tones -> com.mochyy.mochymusic.ui.screens.album.AlbumAmbientLight.fromTones(tones)?.let { framePage = it } } else null,
        fullPageCover = look?.fullPage == true,
        motionWhole = ownMotion && look?.artFill != true,
        dressing = remember(look) { look?.dressing },
        lazyListState = lazyListState,
        onBackClick = { navController.navigateUp() },
        onBackLongClick = { navController.backToMain() },
        contentPadding = LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues(),
        onMoreClick = album?.let { current ->
            {
                menuState.show {
                    AlbumMenu(
                        originalAlbum = Album(current.album, current.artists),
                        navController = navController,
                        onDismiss = menuState::dismiss,
                    )
                }
            }
        },
        topBarOverride = if (isSearching) {
            {
                PlaylistSearchBar(
                    query = query,
                    onQueryChange = { query = it },
                    placeholder = stringResource(R.string.search_in_album),
                    focusRequester = focusRequester,
                    onClose = closeSearch,
                )
            }
        } else null,
        modeBar = if (inSelectMode) {
            PlaylistModeBar.Select(
                count = selection.size,
                allSelected = selection.size == filteredSongs.size && selection.isNotEmpty(),
                onToggleAll = {
                    val selectAll = selection.size != filteredSongs.size
                    selection.clear()
                    if (selectAll) selection.addAll(filteredSongs.map { it.id })
                },
                onMore = {
                    menuState.show {
                        SelectionSongMenu(
                            songSelection = selection.mapNotNull { id -> filteredSongs.find { it.id == id } },
                            onDismiss = menuState::dismiss,
                            clearAction = onExitSelectionMode,
                        )
                    }
                },
                onClose = onExitSelectionMode,
            )
        } else null,
    ) {
        if (album == null || album.songs.isEmpty()) {
            item(key = "loading_header") {
                Spacer(Modifier.height(playlistCoverHeight() * 0.975f))
            }
            item(key = "loading_tracks") {
                if (loadFailed) AlbumRetry(onRetry = viewModel::retry) else PlaylistTrackBones()
            }
            return@PlaylistDetailScaffold
        }

        if (!isSearching) item(key = "album_header", contentType = "header") {
            val isThisAlbum = mediaMetadataState.value?.album?.id == album.album.id
            val isPlaying = isPlayingState.value
            androidx.compose.runtime.CompositionLocalProvider(
                com.mochyy.mochymusic.ui.component.detail.LocalDetailPlayTint provides pageAccent,
            ) {
            PlaylistHeader(
                onSearchClick = { isSearching = true },
                title = album.album.title,
                creators = album.artists.map { CreatorUi(name = it.name, avatarUrl = it.thumbnailUrl, artistId = it.id) },
                description = description?.takeIf { it.isNotBlank() },
                stats = albumStats(
                    year = album.album.year,
                    songCountText = pluralStringResource(R.plurals.n_song, filteredSongs.size, filteredSongs.size),
                    totalSeconds = totalSeconds,
                    explicit = album.album.explicit,
                    explicitTag = stringResource(R.string.album_explicit_tag),
                    format = format?.let { f ->
                        val codec = f.codecs.substringBefore('.').uppercase().ifBlank { null }
                        listOfNotNull(codec, (f.bitrate / 1000).takeIf { it > 0 }?.let { "$it kbps" }).joinToString(" ")
                    },
                ),
                isPlaying = isThisAlbum && isPlaying,
                onPlayClick = {
                    when {
                        isThisAlbum && isPlayingState.value -> playerConnection.player.pause()
                        isThisAlbum -> playerConnection.player.play()
                        else -> play()
                    }
                },
                onShuffleClick = { play(shuffled = true) },
                isSaved = album.album.bookmarkedAt != null,
                onSaveClick = { database.query { update(album.album.toggleLike()) } },
                onCreatorClick = { creator -> creator.artistId?.let { navController.navigate("artist/$it") } },
                titleArt = com.mochyy.mochymusic.ui.screens.album.albumTitleArt(album.album.title, look),
                chips = albumChips(
                    year = album.album.year,
                    songCountText = pluralStringResource(R.plurals.n_song, filteredSongs.size, filteredSongs.size),
                    totalSeconds = totalSeconds,
                    explicit = album.album.explicit,
                    explicitTag = stringResource(R.string.album_explicit_tag),
                ),
                actionsEnd = {
                    Row {
                        // the live lyrics, while a song of this album plays
                        if (isThisAlbum) {
                            com.mochyy.mochymusic.ui.component.detail.CircleAction(
                                icon = R.drawable.lyrics,
                                contentDescription = stringResource(R.string.album_lyrics_panel),
                                onClick = { lyricsOpen = true },
                            )
                        }
                        com.mochyy.mochymusic.ui.component.detail.CircleAction(
                            icon = R.drawable.tune,
                            contentDescription = stringResource(R.string.album_customize_title),
                            onClick = { customizing = true },
                        )
                    }
                },
            )
            }
        }

        if (!tracksReady) return@PlaylistDetailScaffold

        itemsIndexed(
            items = shownSongs,
            key = { _, song -> song.id },
            contentType = { _, _ -> "track" },
        ) { position, song ->
            val onCheckedChange: (Boolean) -> Unit = {
                if (it) selection.add(song.id) else selection.remove(song.id)
            }
            val subtitle = remember(song.id, song.artists, song.song.duration) {
                "${song.artists.joinToString { it.name }} • ${makeTimeString(song.song.duration * 1000L)}"
            }
            SongSwipeBox(
                modifier = Modifier.animateItem(),
                enabled = !inSelectMode,
                library = { librarySwipeAction(song.song) },
                queue = { queueSwipeAction { song.toMediaItem() } },
            ) {
                val active by remember(song.id) { derivedStateOf { song.id == mediaMetadataState.value?.id } }
                PlaylistTrackRow(
                    thumbnailUrl = song.song.thumbnailUrl,
                    songId = song.id,
                    title = song.song.title,
                    subtitle = subtitle,
                    isActive = active,
                    isPlaying = active && isPlayingState.value,
                    modifier = Modifier.revealOnAppear(
                        key = "track_${song.id}",
                        seenState = revealSeen,
                        delayMillis = if (position < 9) position * 28 else 0,
                        skipNow = { lazyListState.isScrollInProgress },
                    ),
                    onClick = {
                        if (inSelectMode) {
                            onCheckedChange(song.id !in selection)
                        } else if (song.id == mediaMetadataState.value?.id) {
                            playerConnection.togglePlayPause()
                        } else {
                            // the index in the whole album, which hidden songs may have shifted
                            play(startIndex = album.songs.indexOfFirst { it.id == song.id }.coerceAtLeast(0))
                        }
                    },
                    onLongClick = {
                        if (!inSelectMode) {
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            inSelectMode = true
                            onCheckedChange(true)
                        }
                    },
                    onMenuClick = {
                        menuState.show {
                            SongMenu(originalSong = song, navController = navController, onDismiss = menuState::dismiss)
                        }
                    },
                    selected = inSelectMode && song.id in selection,
                    liked = song.song.liked,
                    onLikeClick = {
                        val updated = song.song.toggleLike()
                        database.query { update(updated) }
                        syncUtils.likeSong(updated)
                    },
                    beforeLike = {
                        com.mochyy.mochymusic.ui.screens.album.StarRating(songId = song.id, stars = songRatings[song.id] ?: 0)
                    },
                    trailing = if (inSelectMode) {
                        { PlaylistSelectTick(checked = song.id in selection) }
                    } else null,
                    number = position + 1,
                )
            }
        }

        // while searching only the matching songs show, as on a playlist
        if (isSearching) {
            item(key = "bottom_spacer") {
                Spacer(Modifier.height(50.dp))
            }
            return@PlaylistDetailScaffold
        }

        item(key = "end_of_line") {
            PlaylistEndOfLine(songCount = filteredSongs.size, totalSeconds = totalSeconds)
        }

        if (featuredArtists.isNotEmpty()) {
            item(key = "featured_artists") {
                FeaturedArtistsRow(
                    artists = featuredArtists,
                    onArtistClick = { navController.navigate("artist/${it.id}") },
                    modifier = Modifier
                        .padding(top = 25.dp)
                        .revealOnAppear(key = "featured_artists", seenState = revealSeen),
                )
            }
        }

        albumShelf(
            key = "more_by_artist",
            title = moreByArtistTitle,
            albums = moreByArtist,
            onTitleClick = album.artists.firstOrNull()?.id?.let { id -> { navController.navigate("artist/$id") } },
            navController = navController,
            onLongClick = { item ->
                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                menuState.show {
                    YouTubeAlbumMenu(albumItem = item, navController = navController, onDismiss = menuState::dismiss)
                }
            },
        )
        albumShelf(
            key = "other_versions",
            title = otherVersionsTitle,
            albums = otherVersions,
            navController = navController,
            onLongClick = { item ->
                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                menuState.show {
                    YouTubeAlbumMenu(albumItem = item, navController = navController, onDismiss = menuState::dismiss)
                }
            },
        )
        albumShelf(
            key = "releases_for_you",
            title = releasesForYouTitle,
            albums = releasesForYou,
            navController = navController,
            onLongClick = { item ->
                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                menuState.show {
                    YouTubeAlbumMenu(albumItem = item, navController = navController, onDismiss = menuState::dismiss)
                }
            },
        )

        item(key = "bottom_spacer") {
            Spacer(Modifier.height(50.dp))
        }
    }
    }
    AlbumLyricsPanel(open = lyricsOpen, onClose = { lyricsOpen = false })
    }
    androidx.activity.compose.BackHandler(enabled = lyricsOpen) { lyricsOpen = false }
    if (customizing && album != null) {
        val chips = albumChips(
            year = album.album.year,
            songCountText = pluralStringResource(R.plurals.n_song, album.songs.size, album.songs.size),
            totalSeconds = totalSeconds,
            explicit = album.album.explicit,
            explicitTag = stringResource(R.string.album_explicit_tag),
        )
        val editing = remember(album, motion, chips) {
            com.mochyy.mochymusic.ui.screens.album.ReAlbum(
                id = album.album.id,
                title = album.album.title,
                artist = album.artists.joinToString { it.name },
                cover = album.album.thumbnailUrl,
                tracks = album.songs.map { com.mochyy.mochymusic.ui.screens.album.ReTrack(it.id, it.song.title, it.artists.firstOrNull()?.name.orEmpty(), it.song.duration.takeIf { d -> d > 0 }, it.song.thumbnailUrl) },
                motion = motion?.preferredAnimationUrl,
                creators = album.artists.map { CreatorUi(name = it.name, avatarUrl = it.thumbnailUrl, artistId = it.id) },
                chips = chips,
                route = "album/${album.album.id}",
            )
        }
        com.mochyy.mochymusic.ui.screens.album.ReEditor(
            album = editing,
            ambient = shownAmbient,
            onPages = { navController.navigate(com.mochyy.mochymusic.ui.screens.album.MyPagesRoute) },
            onDismiss = { customizing = false },
        )
    }
}

/** the album's facts as small tags: year, songs, length, explicit */
private fun albumChips(year: Int?, songCountText: String, totalSeconds: Int, explicit: Boolean, explicitTag: String): List<com.mochyy.mochymusic.ui.component.detail.HeaderChip> {
    val hours = totalSeconds / 3600
    val minutes = (totalSeconds % 3600) / 60
    val length = if (hours > 0) "${hours}h ${minutes}m" else "${minutes}m"
    return listOfNotNull(
        year?.let { com.mochyy.mochymusic.ui.component.detail.HeaderChip(it.toString()) },
        com.mochyy.mochymusic.ui.component.detail.HeaderChip(songCountText, R.drawable.music_note),
        com.mochyy.mochymusic.ui.component.detail.HeaderChip(length, R.drawable.timer).takeIf { totalSeconds > 0 },
        com.mochyy.mochymusic.ui.component.detail.HeaderChip(explicitTag, R.drawable.explicit).takeIf { explicit },
    )
}

/** "2016 · 14 songs · 52m · Explicit · OPUS 160 kbps" */
private fun albumStats(year: Int?, songCountText: String, totalSeconds: Int, explicit: Boolean, explicitTag: String, format: String?): String {
    val hours = totalSeconds / 3600
    val minutes = (totalSeconds % 3600) / 60
    return listOfNotNull(
        year?.toString(),
        songCountText,
        (if (hours > 0) "${hours}h ${minutes}m" else "${minutes}m").takeIf { totalSeconds > 0 },
        explicitTag.takeIf { explicit },
        format?.ifBlank { null },
    ).joinToString(" · ")
}

/** a titled row of Home's square cards: more by the artist, other versions, releases for you */
private fun LazyListScope.albumShelf(
    key: String,
    title: String,
    albums: List<AlbumItem>,
    navController: NavController,
    onLongClick: (AlbumItem) -> Unit,
    onTitleClick: (() -> Unit)? = null,
) {
    val distinct = albums.distinctBy { it.id }
    if (distinct.isEmpty()) return
    item(key = "${key}_title") {
        PlaylistSectionTitle(
            title = title,
            onClick = onTitleClick,
            modifier = Modifier.padding(top = 28.dp, bottom = 8.dp),
        )
    }
    item(key = "${key}_row") {
        LazyRow(
            contentPadding = PaddingValues(horizontal = PlaylistInset),
            horizontalArrangement = Arrangement.spacedBy(HomeCardSpacing),
            modifier = Modifier.fillMaxWidth(),
        ) {
            items(items = distinct, key = { it.id }) { item ->
                HomeCoverCard(
                    title = item.title,
                    subtitle = listOfNotNull(
                        item.artists?.joinToString { it.name }?.ifBlank { null },
                        item.year?.toString(),
                    ).joinToString(" · ").ifBlank { null },
                    thumbnailUrl = item.thumbnail,
                    sharedElementKey = "album-${item.id}",
                    modifier = Modifier.combinedClickable(
                        interactionSource = null,
                        indication = HomeCardHighlight,
                        onClick = { navController.navigate("album/${item.id}") },
                        onLongClick = { onLongClick(item) },
                    ),
                )
            }
        }
    }
}

@Composable
private fun AlbumRetry(onRetry: () -> Unit) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 24.dp)
    ) {
        Text(
            text = stringResource(R.string.album_load_failed),
            style = PlaylistStatsStyle,
            color = Color.White.copy(alpha = 0.7f),
            modifier = Modifier
                .clip(RoundedCornerShape(50))
                .clickable(onClick = onRetry)
                .padding(horizontal = 16.dp, vertical = 10.dp),
        )
    }
}
