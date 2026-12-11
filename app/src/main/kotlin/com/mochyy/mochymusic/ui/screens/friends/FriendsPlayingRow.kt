// FriendsPlayingRow.kt
// a row on home of what your friends are playing right now: their cover with their face on it.
// tap one to play the same song; the title opens the friends tab. Nothing shows when nobody's listening

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.HomeSectionTitle
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.Screens

private val CardSize = 132.dp

@Composable
fun FriendsPlayingRow(navController: NavController) {
    val friends by Social.friends.collectAsState()
    val listening = remember(friends) {
        friends.filter { it.shownStatus != "offline" && it.presence?.songTitle != null && it.presence?.songId != null }
    }
    if (listening.isEmpty()) return
    Column(Modifier.padding(bottom = 18.dp)) {
        HomeSectionTitle(
            title = "Friends are playing",
            onClick = { navController.navigate(Screens.Friends.route) { launchSingleTop = true } },
        )
        LazyRow(
            contentPadding = PaddingValues(horizontal = HomeContentInset),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            items(listening, key = { it.profile.id }) { friend -> FriendPlayingCard(friend, Modifier.animateItem()) }
        }
    }
}

@Composable
private fun FriendPlayingCard(friend: Friend, modifier: Modifier = Modifier) {
    val haptics = LocalHapticFeedback.current
    val playerConnection = LocalPlayerConnection.current
    val interaction = remember { MutableInteractionSource() }
    val p = friend.presence ?: return
    val name = friend.profile.displayName.ifBlank { friend.profile.username }
    Column(
        modifier
            .width(CardSize)
            .pressBounce(interaction, pressedScale = 0.94f)
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                playAlong(playerConnection, friend)
            },
    ) {
        Box {
            AsyncImage(
                model = p.songArtwork,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.size(CardSize).clip(RoundedCornerShape(14.dp)).background(Color(0xFF2F2F2F)),
            )
            // their face on the corner of the cover, ringed so it lifts off the art
            Box(
                Modifier
                    .align(Alignment.BottomStart)
                    .offset(x = 8.dp, y = 10.dp)
                    .border(2.5.dp, Color.Black, CircleShape),
            ) { Avatar(name, null, 34.dp, userId = friend.profile.id) }
            // the little level bars, so it reads as live
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(8.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(Color.Black.copy(alpha = 0.45f))
                    .padding(horizontal = 6.dp, vertical = 5.dp),
            ) { EqualizerBars(Modifier.size(width = 11.dp, height = 10.dp)) }
        }
        Spacer(Modifier.height(16.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(name, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Text(
            p.songTitle.orEmpty(),
            color = Color.White.copy(alpha = 0.6f),
            fontSize = 12.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
