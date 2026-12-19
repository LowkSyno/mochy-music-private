// HomeVibes.kt
// the greeting under the home hero, by the time of day and your name, and a row of glowing mood chips (the
// catalog's own moods, so they open the same pages search does) for when you know the vibe but not the song
package com.mochyy.mochymusic.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.constants.UsernameKey
import com.mochyy.mochymusic.module.catalog.MoodAndGenres
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.search.searchRoute
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.utils.rememberPreference
import com.mochyy.mochymusic.viewmodels.MoodAndGenresViewModel
import com.mochyy.mochymusic.viewmodels.coverKey
import java.time.LocalTime

private const val MaxVibes = 10

@Composable
internal fun HomeVibes(navController: NavController, modifier: Modifier = Modifier, showGreeting: Boolean = true) {
    val viewModel: MoodAndGenresViewModel = hiltViewModel()
    val sections by viewModel.moodAndGenres.collectAsState()
    val (name) = rememberPreference(UsernameKey, "")
    // the moods first (the section most catalogs put first), and only the first few so it stays one tidy row
    val vibes = remember(sections) { sections?.firstOrNull()?.items.orEmpty().take(MaxVibes) }
    val hour = remember { LocalTime.now().hour }
    val greeting = when (hour) {
        in 5..11 -> "Good morning"
        in 12..17 -> "Good afternoon"
        in 18..22 -> "Good evening"
        else -> "Up late"
    }
    val subtitle = when (hour) {
        in 5..11 -> "Something to start the day with?"
        in 12..17 -> "What's the vibe right now?"
        in 18..22 -> "Wind down or turn it up?"
        else -> "Night mode, pick a mood"
    }
    if (!showGreeting && vibes.isEmpty()) return
    Column(modifier.fillMaxWidth().padding(top = 6.dp, bottom = 14.dp)) {
        if (showGreeting) {
            Text(
                if (name.isNotBlank()) "$greeting, $name" else greeting,
                fontFamily = InterFontFamily,
                fontWeight = FontWeight.Black,
                fontSize = 26.sp,
                letterSpacing = (-0.8).sp,
                color = Ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = HomeContentInset),
            )
            Text(
                subtitle,
                fontFamily = InterFontFamily,
                fontWeight = FontWeight.SemiBold,
                fontSize = 14.sp,
                color = Ink.copy(alpha = 0.55f),
                modifier = Modifier.padding(horizontal = HomeContentInset).padding(top = 2.dp),
            )
        }
        if (vibes.isNotEmpty()) {
            if (showGreeting) Spacer(Modifier.height(14.dp))
            LazyRow(
                contentPadding = PaddingValues(horizontal = HomeContentInset),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                items(vibes, key = { coverKey(it.endpoint.browseId, it.endpoint.params) }) { item ->
                    LaunchedEffect(item.endpoint.browseId, item.endpoint.params) {
                        viewModel.requestCovers(item.endpoint.browseId, item.endpoint.params)
                    }
                    VibeChip(
                        item = item,
                        covers = viewModel.covers[coverKey(item.endpoint.browseId, item.endpoint.params)].orEmpty(),
                        onClick = {
                            if (item.endpoint.browseId.startsWith(com.mochyy.mochymusic.viewmodels.SERVICE_CATEGORY_PREFIX)) {
                                navController.navigate(searchRoute(com.mochyy.mochymusic.viewmodels.parseServiceCategoryQuery(item.endpoint.browseId, item.title)))
                            } else {
                                navController.navigate("genre/${item.endpoint.browseId}?params=${item.endpoint.params}")
                            }
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun VibeChip(item: MoodAndGenres.Item, covers: List<String>, onClick: () -> Unit) {
    val color = Color(item.stripeColor).copy(alpha = 1f)
    val interaction = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(22.dp)
    Box(
        modifier = Modifier
            .pressBounce(interaction, pressedScale = 0.95f)
            .size(width = 132.dp, height = 84.dp)
            .clip(shape)
            .background(Brush.linearGradient(listOf(color, color.copy(alpha = 0.55f).compositeOn(Color(0xFF101014)))))
            .border(1.dp, Color.White.copy(alpha = 0.16f), shape)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick),
    ) {
        // a cover tipped into the corner, like a record poking out of its sleeve
        covers.firstOrNull()?.let { url ->
            AsyncImage(
                model = url,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .offset(x = 14.dp, y = 12.dp)
                    .graphicsLayer { rotationZ = 18f }
                    .size(58.dp)
                    .clip(RoundedCornerShape(12.dp)),
            )
        }
        Text(
            item.title,
            fontFamily = InterFontFamily,
            fontWeight = FontWeight.Black,
            fontSize = 15.sp,
            lineHeight = 17.sp,
            color = Color.White,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(12.dp).padding(end = 30.dp),
        )
    }
}

private fun Color.compositeOn(bg: Color): Color {
    val a = alpha
    return Color(red * a + bg.red * (1 - a), green * a + bg.green * (1 - a), blue * a + bg.blue * (1 - a), 1f)
}
