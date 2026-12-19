// FriendsTabs.kt
// the friends page in three parts instead of one long scroll: your people, what you do together, and you
package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HomeContentInset

internal enum class FriendsTab(val label: String, val icon: Int) {
    People("People", R.drawable.group),
    Together("Together", R.drawable.music_note),
    You("You", R.drawable.person),
}

/**
 * a pill with the three parts; a lit bubble slides under the one you're on with a little spring,
 * and a small count sits on People when friend requests are waiting
 */
@Composable
internal fun FriendsTabBar(selected: FriendsTab, waiting: Int, onSelect: (FriendsTab) -> Unit) {
    val haptics = LocalHapticFeedback.current
    BoxWithConstraints(
        Modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .padding(top = 22.dp)
            .fillMaxWidth()
            .height(50.dp)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.06f))
            .border(1.dp, Color.White.copy(alpha = 0.08f), CircleShape)
            .padding(4.dp),
    ) {
        val tabs = FriendsTab.entries
        val each = maxWidth / tabs.size
        val x by animateDpAsState(
            each * selected.ordinal,
            spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMediumLow),
            label = "friendsTab",
        )
        Box(
            Modifier
                .offset(x = x)
                .width(each)
                .fillMaxHeight()
                .clip(CircleShape)
                .background(Brush.linearGradient(listOf(Color.White, Color(0xFFE6E2FF)))),
        )
        Row(Modifier.fillMaxWidth().fillMaxHeight()) {
            tabs.forEach { tab ->
                val on = tab == selected
                val ink = if (on) Color.Black else Color.White.copy(alpha = 0.75f)
                val interaction = remember { MutableInteractionSource() }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = androidx.compose.foundation.layout.Arrangement.Center,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(CircleShape)
                        .clickable(interactionSource = interaction, indication = null) {
                            if (!on) {
                                haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                                onSelect(tab)
                            }
                        },
                ) {
                    Icon(painterResource(tab.icon), contentDescription = null, tint = ink, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(tab.label, color = ink, fontSize = 14.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium, maxLines = 1)
                    if (tab == FriendsTab.People && waiting > 0) {
                        Spacer(Modifier.width(6.dp))
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .size(18.dp)
                                .clip(CircleShape)
                                .background(Color(0xFFFF4D8D)),
                        ) {
                            Text(if (waiting > 9) "9+" else waiting.toString(), color = Color.White, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        }
    }
}
