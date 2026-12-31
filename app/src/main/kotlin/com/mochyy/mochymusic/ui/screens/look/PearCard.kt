// the card that offers pearmochy under re:play and simple, with who made it and where it comes from

package com.mochyy.mochymusic.ui.screens.look

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.screens.settings.modules.ProblemText
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun PearCard(pear: PearState, onUse: () -> Unit, onSettings: () -> Unit) {
    val links = LocalUriHandler.current
    val shape = RoundedCornerShape(26.dp)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Color.White.copy(alpha = 0.05f))
            .border(1.5.dp, Color.White.copy(alpha = if (pear.on) 0.9f else 0.1f), shape)
            .padding(16.dp),
    ) {
        PearPhone(Modifier.width(84.dp))
        Spacer(Modifier.width(18.dp))
        Column(Modifier.weight(1f)) {
            Line(stringResource(R.string.look_pear), 19, 1f, FontWeight.Bold)
            Line(stringResource(R.string.look_pear_by, PearLookViewModel.Maker), 13, 0.55f)
            Spacer(Modifier.height(6.dp))
            Line(stringResource(R.string.look_pear_note), 14, 0.75f)
            pear.problem?.let { ProblemText(it) }
            Spacer(Modifier.height(12.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Pill(
                    stringResource(
                        when {
                            pear.busy -> R.string.look_pear_getting
                            pear.on -> R.string.look_pear_on
                            pear.here -> R.string.look_pear_use
                            else -> R.string.look_pear_get
                        },
                    ),
                    filled = !pear.on, enabled = !pear.busy && !pear.on, onClick = onUse,
                )
                if (pear.here) Pill(stringResource(R.string.look_pear_settings), onClick = onSettings)
                Pill(stringResource(R.string.look_pear_source)) { runCatching { links.openUri(PearLookViewModel.Page) } }
            }
        }
    }
}

@Composable
private fun Line(text: String, size: Int, alpha: Float, weight: FontWeight = FontWeight.Normal) =
    Text(text, color = Color.White.copy(alpha = alpha), fontFamily = InterFontFamily, fontWeight = weight, fontSize = size.sp, lineHeight = (size * 1.3f).sp, letterSpacing = (-0.02).em)

@Composable
private fun Pill(text: String, filled: Boolean = false, enabled: Boolean = true, onClick: () -> Unit) {
    val haptics = LocalMochyHaptics.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .heightIn(min = 40.dp)
            .clip(RoundedCornerShape(percent = 50))
            .background(Color.White.copy(alpha = if (filled) 1f else 0.12f))
            .clickable(enabled = enabled, role = Role.Button) {
                haptics.play(HapticCue.CONFIRM)
                onClick()
            }
            .padding(horizontal = 16.dp, vertical = 9.dp),
    ) {
        Text(text, color = if (filled) Color.Black else Color.White, fontFamily = InterFontFamily, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, maxLines = 1)
    }
}
