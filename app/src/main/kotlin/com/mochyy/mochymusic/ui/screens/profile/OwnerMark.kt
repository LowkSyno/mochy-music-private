// the owner's seal: a holographic rosette with a check, only for the account the server marks as re:play's owner.
// unlike the gold check (a switch anyone can flip on their own phone) this one comes from the database, where
// nobody can give it to themselves, so friends see it next to the real owner only

package com.mochyy.mochymusic.ui.screens.profile

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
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
import com.mochyy.mochymusic.social.SocialBadgeKey
import com.mochyy.mochymusic.ui.component.damageBoundary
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
    val spin = rememberInfiniteTransition(label = "ownerMark")
    val turn by spin.animateFloat(0f, 360f, infiniteRepeatable(tween(7_000, easing = LinearEasing)), label = "ownerTurn")
    val glint by spin.animateFloat(0.55f, 1f, infiniteRepeatable(tween(1_600), RepeatMode.Reverse), label = "ownerGlint")
    // its own repaint boundary: the seal turns forever, and without one every frame would redraw the window and its glass
    Canvas(modifier.size(size).damageBoundary().semantics { contentDescription = "Re:Play owner" }) {
        val c = center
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
        rotate(turn) {
            drawPath(seal, Brush.sweepGradient(Holo, c))
            drawPath(seal, Brush.sweepGradient(Holo, c), style = Stroke(width = outer * 0.08f, join = StrokeJoin.Round))
        }
        // a light sheen across the top, breathing a little
        drawCircle(
            Brush.radialGradient(listOf(Color.White.copy(alpha = 0.45f * glint), Color.Transparent), Offset(c.x - outer * 0.3f, c.y - outer * 0.35f), outer),
            radius = outer * 0.82f,
        )
        val check = Path().apply {
            moveTo(c.x - outer * 0.36f, c.y + outer * 0.02f)
            lineTo(c.x - outer * 0.09f, c.y + outer * 0.28f)
            lineTo(c.x + outer * 0.38f, c.y - outer * 0.24f)
        }
        drawPath(check, Color(0xFF15121C), style = Stroke(width = outer * 0.2f, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}
