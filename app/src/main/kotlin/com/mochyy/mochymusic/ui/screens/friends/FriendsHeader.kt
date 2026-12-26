// the friends tab's top: its three pages as big words that stay put while you scroll, and the way to add someone

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HomeTitleStyle
import com.mochyy.mochymusic.ui.component.pressBounce

internal enum class FriendsTab(val label: String) { People("Friends"), Together("Together"), You("You") }

/** how much room the header takes under the status bar, for pages that start below it */
internal val FriendsHeaderHeight = 60.dp

/** [lift] is 0 at the top of a page and 1 once it's scrolled, when the header gets a dark backing of its own */
@Composable
internal fun FriendsHeader(
    tab: FriendsTab,
    waiting: Int,
    lift: () -> Float,
    onClose: (() -> Unit)?,
    onAdd: () -> Unit,
    onSelect: (FriendsTab) -> Unit,
) {
    val haptics = LocalHapticFeedback.current
    val shade = remember { Brush.verticalGradient(0f to Color.Black, 0.72f to Color.Black.copy(alpha = 0.97f), 1f to Color.Transparent) }
    // smaller words where all three wouldn't fit next to the buttons
    val room = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp - (if (onClose != null) 52 else 0)
    val word = when { room < 320 -> 16.sp; room < 380 -> 18.sp; else -> 22.sp }
    val gap = when { room < 320 -> 10.dp; room < 380 -> 14.dp; else -> 18.dp }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .drawBehind { drawRect(shade, size = size.copy(height = size.height + 22.dp.toPx()), alpha = lift().coerceIn(0f, 1f)) }
            .windowInsetsPadding(WindowInsets.statusBars)
            .height(FriendsHeaderHeight)
            .padding(horizontal = FriendsEdge),
    ) {
        if (onClose != null) {
            GlassButton(R.drawable.arrow_back, "Back", size = 38.dp, onClick = onClose)
            Spacer(Modifier.width(14.dp))
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(gap),
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.weight(1f).horizontalScroll(rememberScrollState()),
        ) {
            FriendsTab.entries.forEach { item ->
                val on = item == tab
                val ink by animateColorAsState(Color.White.copy(alpha = if (on) 1f else 0.45f), label = "friendsTabInk")
                val mark by animateFloatAsState(if (on) 1f else 0f, spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessMediumLow), label = "friendsTabMark")
                Column(
                    Modifier
                        .semantics { selected = on }
                        .clickable(interactionSource = null, indication = null, role = Role.Tab) {
                            if (!on) haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                            onSelect(item)
                        }
                        .padding(vertical = 8.dp),
                ) {
                    Row(verticalAlignment = Alignment.Top) {
                        Text(item.label, style = HomeTitleStyle.copy(fontSize = word, lineHeight = 26.sp), color = ink, maxLines = 1, softWrap = false)
                        if (item == FriendsTab.People && waiting > 0) {
                            Spacer(Modifier.width(4.dp))
                            Box(Modifier.size(17.dp).clip(CircleShape).background(Color(0xFFFF4D8D)), contentAlignment = Alignment.Center) {
                                Text(if (waiting > 9) "9+" else "$waiting", color = Color.White, fontSize = 10.sp, lineHeight = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                    Spacer(Modifier.height(3.dp))
                    Box(
                        Modifier
                            .width(18.dp)
                            .height(3.dp)
                            .graphicsLayer {
                                scaleX = mark
                                alpha = mark.coerceIn(0f, 1f)
                                transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0f, 0.5f)
                            }
                            .background(Color.White, CircleShape),
                    )
                }
            }
        }
        Spacer(Modifier.width(10.dp))
        GlassButton(R.drawable.group_add, "Add a friend", size = 42.dp, onClick = onAdd)
    }
}

/** a round see-through button for on top of pictures */
@Composable
internal fun GlassButton(icon: Int, label: String, size: androidx.compose.ui.unit.Dp = 48.dp, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    Box(
        Modifier
            .pressBounce(interaction, pressedScale = 0.86f)
            .size(size)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.16f))
            .clickable(interactionSource = interaction, indication = null, role = Role.Button) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onClick()
            },
        contentAlignment = Alignment.Center,
    ) { Icon(painterResource(icon), contentDescription = label, tint = Color.White, modifier = Modifier.size(size * 0.46f)) }
}
