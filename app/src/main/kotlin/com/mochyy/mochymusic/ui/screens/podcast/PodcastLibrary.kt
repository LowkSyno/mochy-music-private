// the shows you follow, in the library: a card on the library's front page and a grid of covers behind it

package com.mochyy.mochymusic.ui.screens.podcast

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.navigation.NavController
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.podcasts.PodcastEpisode
import com.mochyy.mochymusic.podcasts.Podcasts
import com.mochyy.mochymusic.ui.screens.library.LibraryGridEntry
import com.mochyy.mochymusic.ui.screens.library.LibraryGridScreen
import com.mochyy.mochymusic.ui.screens.library.LibraryWideCard

/** the library front page's podcasts card; nothing until you follow a show */
@Composable
fun LibraryPodcastsCard(navController: NavController, modifier: Modifier = Modifier) {
    val data by Podcasts.data.collectAsState()
    if (data.follows.isEmpty()) return
    val newShows = remember(data) { data.follows.count { Podcasts.hasNew(data, it.id) } }
    Column {
        Spacer(Modifier.height(10.dp))
        LibraryWideCard(
            title = if (newShows > 0) "Podcasts • $newShows new" else "Podcasts",
            count = data.follows.size,
            covers = data.follows.take(4).map { it.thumbnail },
            onClick = { navController.navigate(PodcastLibraryRoute) },
            modifier = modifier,
        )
    }
}

@Composable
fun PodcastLibraryScreen(navController: NavController) {
    val playerConnection = LocalPlayerConnection.current ?: return
    val data by Podcasts.data.collectAsState()

    // opening the shelf is a good moment to look for new episodes too
    LaunchedEffect(Unit) { runCatching { Podcasts.refreshFollows() } }

    val entries = remember(data) {
        data.follows.map { show ->
            LibraryGridEntry(
                id = show.id,
                title = show.title,
                subtitle = if (Podcasts.hasNew(data, show.id)) "New episode" else show.author,
                thumbnailUrl = show.thumbnail,
                sharedElementKey = "podcast-${show.id}",
            )
        }
    }

    // play and shuffle go through what's new from every show you follow
    fun playNew(shuffle: Boolean) {
        val fresh = Podcasts.newEpisodes(data, perShow = 3).let { if (shuffle) it.shuffled() else it }
        if (fresh.isEmpty()) return
        fresh.forEach { (show, f) ->
            Podcasts.remember(show, listOf(PodcastEpisode(f.id, f.title, f.thumbnail, null, null, f.durationSec, f.chapters)))
        }
        playKnownEpisodes(playerConnection, "New episodes", fresh.map { it.second.id })
    }

    LibraryGridScreen(
        title = "Podcasts",
        subtitle = when (data.follows.size) {
            0 -> "Follow a show from search to see it here"
            1 -> "1 show you follow"
            else -> "${data.follows.size} shows you follow"
        },
        searchPlaceholder = "Search your shows",
        entries = entries,
        onOpen = { navController.navigate(podcastRoute(it.id)) },
        onPlay = { playNew(shuffle = false) },
        onShuffle = { playNew(shuffle = true) },
    )
}
