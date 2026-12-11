// FriendCard.kt
// the back of your friends card: a qr code of your add link, your @ and two quick buttons.
// tap the card on the friends tab and it flips over to this

package com.mochyy.mochymusic.ui.screens.friends

import android.content.ClipData
import android.content.Intent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.SocialProfile
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.screens.profile.cardFinish
import com.mochyy.mochymusic.ui.screens.profile.rememberCardFinish
import com.mochyy.mochymusic.ui.screens.audiolab.trackOnScreen
import com.mochyy.mochymusic.ui.screens.setup.onboarding.IdCardAspect
import io.nayuki.qrcodegen.QrCode
import kotlinx.coroutines.launch

/** the link a scan opens: re:play picks it up and sends the friend request */
internal fun addLink(me: SocialProfile): String = "replay://add/${me.friendCode}"

/** the card's back, the same size and finish as its front */
@Composable
internal fun IdCardBack(me: SocialProfile, sheen: () -> Float) {
    val context = LocalContext.current
    val clipboard = LocalClipboard.current
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val finish = rememberCardFinish()
    val custom = com.mochyy.mochymusic.ui.screens.profile.rememberCustomFinish()
    val onScreen = com.mochyy.mochymusic.ui.screens.audiolab.rememberOnScreen()
    val held = com.mochyy.mochymusic.ui.screens.audiolab.rememberPicturesHeld(onScreen)
    val finishTime = com.mochyy.mochymusic.ui.screens.profile.rememberFinishTime(finish.moves(custom), held)
    val ink = if (finish.darkText) Color(0xFF111114) else Color.White
    val muted = if (finish.darkText) Color(0xFF3A3A40) else Color(0xFFB5B5B5)
    val link = remember(me.friendCode) { addLink(me) }

    BoxWithConstraints(
        Modifier
            .fillMaxWidth()
            .aspectRatio(IdCardAspect)
            .trackOnScreen(onScreen)
            .clip(RoundedCornerShape(22.dp))
            .cardFinish(finish, sheen, { finishTime.value }, custom),
    ) {
        // sizes follow the card, like the front does
        val unit = maxWidth / 332f
        Row(Modifier.fillMaxSize().padding(unit * 16f), verticalAlignment = Alignment.CenterVertically) {
            // the code sits on its own white tile so any camera can read it, whatever the card's finish
            Box(
                Modifier
                    .fillMaxHeight()
                    .aspectRatio(1f)
                    .clip(RoundedCornerShape(unit * 16f))
                    .background(Color.White)
                    .padding(unit * 12f),
            ) {
                QrCode(link, Modifier.fillMaxSize().semantics { contentDescription = "QR code to add @${me.username}" })
            }
            Spacer(Modifier.width(unit * 16f))
            Column(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.Center) {
                Text("SCAN TO ADD ME", color = muted, fontFamily = FontFamily.Monospace, fontSize = (unit.value * 10f).sp, maxLines = 1)
                Spacer(Modifier.height(unit * 3f))
                Text(
                    "@${me.username}",
                    color = ink,
                    fontWeight = FontWeight.Bold,
                    fontSize = (unit.value * 21f).sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(me.friendCode, color = muted, fontFamily = FontFamily.Monospace, fontSize = (unit.value * 11f).sp, maxLines = 1)
                Spacer(Modifier.height(unit * 14f))
                Row(horizontalArrangement = Arrangement.spacedBy(unit * 6f)) {
                    BackChip("Copy link", R.drawable.content_copy, ink, unit.value) {
                        haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                        scope.launch { clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("Re:Play link", link))) }
                        TopToaster.show("Link copied, send it to a friend 🤝", iconRes = R.drawable.content_copy)
                    }
                    BackChip("Share", R.drawable.share, ink, unit.value) {
                        haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                        context.startActivity(
                            Intent.createChooser(
                                Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, Social.inviteText(me)),
                                "Invite a friend",
                            ),
                        )
                    }
                }
            }
        }
    }
}

/** a small see-through pill on the card's back */
@Composable
private fun BackChip(text: String, icon: Int, ink: Color, unit: Float, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .height((unit * 30f).dp)
            .clip(CircleShape)
            .background(ink.copy(alpha = 0.14f))
            .clickable(onClick = onClick)
            .padding(horizontal = (unit * 10f).dp),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink, modifier = Modifier.size((unit * 13f).dp))
        Spacer(Modifier.width((unit * 5f).dp))
        Text(text, color = ink, fontWeight = FontWeight.SemiBold, fontSize = (unit * 11f).sp, maxLines = 1)
    }
}

/**
 * A qr code drawn on a canvas: soft rounded dots for the data and rounded rings for the three corner squares,
 * dark on whatever light tile it sits on. Built once per text.
 */
@Composable
internal fun QrCode(text: String, modifier: Modifier = Modifier, ink: Color = Color(0xFF111114)) {
    val qr = remember(text) { runCatching { QrCode.encodeText(text, QrCode.Ecc.MEDIUM) }.getOrNull() } ?: return
    Canvas(modifier) {
        val n = qr.size
        val cell = size.minDimension / n
        val dot = cell * 0.86f
        val inset = (cell - dot) / 2f
        fun finder(x: Int, y: Int) = (x < 7 && y < 7) || (x >= n - 7 && y < 7) || (x < 7 && y >= n - 7)
        for (y in 0 until n) for (x in 0 until n) {
            if (finder(x, y) || !qr.getModule(x, y)) continue
            drawRoundRect(
                ink,
                topLeft = Offset(x * cell + inset, y * cell + inset),
                size = Size(dot, dot),
                cornerRadius = CornerRadius(dot * 0.32f),
            )
        }
        // the three corner squares: a ring and a solid centre, rounded to match
        listOf(Offset(0f, 0f), Offset((n - 7) * cell, 0f), Offset(0f, (n - 7) * cell)).forEach { at ->
            val ring = cell * 7f
            drawRoundRect(
                ink,
                topLeft = at + Offset(cell / 2f, cell / 2f),
                size = Size(ring - cell, ring - cell),
                cornerRadius = CornerRadius(cell * 1.8f),
                style = Stroke(width = cell),
            )
            drawRoundRect(
                ink,
                topLeft = at + Offset(cell * 2f, cell * 2f),
                size = Size(cell * 3f, cell * 3f),
                cornerRadius = CornerRadius(cell * 0.9f),
            )
        }
    }
}
