// the owner's seal: a holographic rosette with a check, only for the account the server marks as re:play's owner.
// unlike the gold check (a switch anyone can flip on their own phone) this one comes from the database, where
// nobody can give it to themselves, so friends see it next to the real owner only

package com.mochyy.mochymusic.ui.screens.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.social.SocialBadgeKey
import com.mochyy.mochymusic.ui.component.damageBoundary
import com.mochyy.mochymusic.ui.screens.audiolab.rememberLabTime
import com.mochyy.mochymusic.ui.screens.audiolab.rememberOnScreen
import com.mochyy.mochymusic.ui.screens.audiolab.rememberPicturesHeld
import com.mochyy.mochymusic.ui.screens.audiolab.trackOnScreen
import com.mochyy.mochymusic.utils.rememberPreference
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

// a slow rainbow that never looks cheap: violet, ice blue, mint, warm gold, back to violet
private val Holo = listOf(
    Color(0xFFB57BFF), Color(0xFF7FD4FF), Color(0xFF8CF5C8), Color(0xFFFFD27A), Color(0xFFFF9BD2), Color(0xFFB57BFF),
)

/** true when this phone's friends account is the one marked as owner */
@Composable
fun rememberIsOwner(): Boolean {
    val (badge) = rememberPreference(SocialBadgeKey, "")
    return badge == "owner"
}

/** the seal itself; pass owner = true for someone else's badge read from their profile */
@Composable
fun OwnerMark(size: Dp, modifier: Modifier = Modifier) {
    val (smooth) = rememberPreference(SmoothModeKey, defaultValue = false)
    // it only turns while it can be seen: off screen, under the player, mid page change or in smooth mode the clock
    // stops and it draws nothing new
    val onScreen = rememberOnScreen()
    val held = rememberPicturesHeld(onScreen)
    val currentSmooth by rememberUpdatedState(smooth)
    val clock = rememberLabTime(held) { !currentSmooth }
    // its own repaint boundary: the seal turns, and without one every frame would redraw the window and its glass
    Spacer(
        modifier
            .size(size)
            .trackOnScreen(onScreen)
            .damageBoundary()
            .semantics { contentDescription = "Re:Play owner" }
            .drawWithCache {
                // the shapes are built once per size, so turning only redraws them, it never rebuilds them
                val c = Offset(this.size.width / 2f, this.size.height / 2f)
                val outer = this.size.minDimension / 2f
                // a scalloped rosette: 24 points stepping between two radii, softened by the round stroke under it
                val seal = Path().apply {
                    val points = 24
                    for (i in 0 until points) {
                        val r = if (i % 2 == 0) outer * 0.98f else outer * 0.84f
                        val a = (i / points.toFloat()) * 2f * PI.toFloat() - PI.toFloat() / 2f
                        val p = Offset(c.x + cos(a) * r, c.y + sin(a) * r)
                        if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y)
                    }
                    close()
                }
                val holo = Brush.sweepGradient(Holo, c)
                val rim = Stroke(width = outer * 0.08f, join = StrokeJoin.Round)
                val check = Path().apply {
                    moveTo(c.x - outer * 0.36f, c.y + outer * 0.02f)
                    lineTo(c.x - outer * 0.09f, c.y + outer * 0.28f)
                    lineTo(c.x + outer * 0.38f, c.y - outer * 0.24f)
                }
                val tick = Stroke(width = outer * 0.2f, cap = StrokeCap.Round, join = StrokeJoin.Round)
                val sheenAt = Offset(c.x - outer * 0.3f, c.y - outer * 0.35f)
                onDrawBehind {
                    val t = clock.value
                    // a full turn every 7 seconds, and the sheen breathing in and out every 3.2
                    val turn = (t / 7f * 360f) % 360f
                    val glint = 0.775f - 0.225f * cos(t * 2f * PI.toFloat() / 3.2f)
                    rotate(turn) {
                        drawPath(seal, holo)
                        drawPath(seal, holo, style = rim)
                    }
                    // a light sheen across the top, breathing a little
                    drawCircle(
                        Brush.radialGradient(listOf(Color.White.copy(alpha = 0.45f * glint), Color.Transparent), sheenAt, outer),
                        radius = outer * 0.82f,
                    )
                    drawPath(check, Color(0xFF15121C), style = tick)
                }
            },
    )
}

/** the title friends see by the owner's name: the seal plus "Owner of Re:Play", in a little gold pill */
@Composable
fun OwnerTag(modifier: Modifier = Modifier) {
    val gold = Color(0xFFFFD36B)
    androidx.compose.foundation.layout.Row(
        verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
        modifier = modifier
            .then(Modifier.clip(androidx.compose.foundation.shape.CircleShape))
            .background(gold.copy(alpha = 0.14f))
            .padding(start = 4.dp, end = 9.dp, top = 3.dp, bottom = 3.dp),
    ) {
        OwnerMark(14.dp)
        Spacer(Modifier.width(5.dp))
        androidx.compose.material3.Text(
            "Owner of Re:Play",
            color = gold,
            fontSize = 11.sp,
            fontWeight = androidx.compose.ui.text.font.FontWeight.Bold,
            maxLines = 1,
        )
    }
}
