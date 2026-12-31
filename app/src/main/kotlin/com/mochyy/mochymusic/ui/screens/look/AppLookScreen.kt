// AppLookScreen.kt

package com.mochyy.mochymusic.ui.screens.look

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.navigation.NavController
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.SubSettingsScaffold
import com.mochyy.mochymusic.ui.component.damageBoundary
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.audiolab.LabCard
import com.mochyy.mochymusic.ui.screens.audiolab.LabSectionLabel
import com.mochyy.mochymusic.ui.screens.audiolab.LabToggleRow
import com.mochyy.mochymusic.ui.screens.settings.modules.moduleRoute
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.utils.AppLook
import com.mochyy.mochymusic.ui.utils.rememberSimpleAreas
import kotlinx.coroutines.launch

const val AppLookRoute = "app_look_settings"

@Composable
fun AppLookScreen(navController: NavController) {
    val pear: PearLookViewModel = hiltViewModel()
    val state by pear.state.collectAsState()
    SubSettingsScaffold(title = stringResource(R.string.look_title), onBack = { navController.navigateUp() }) {
        AppLookPage(
            pear = state,
            onPear = pear::use,
            onLook = pear::leaveFor,
            onPearSettings = { navController.navigate(moduleRoute(PearLookViewModel.ModuleId)) },
        )
        Spacer(Modifier.height(140.dp))
    }
}

/** Re:Play or Simple for the whole app, then for each part of it */
@Composable
internal fun AppLookPage(
    pear: PearState,
    onPear: () -> Unit,
    onLook: (simple: Boolean) -> Unit,
    onPearSettings: () -> Unit,
) {
    val context = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    val simple = rememberSimpleAreas()
    // fewer effects can be on by itself on an older phone, which doesn't make the app simple
    val parts = simple - AppLook.Area.EFFECTS
    val whole = when {
        pear.on -> null
        parts.isEmpty() -> false
        parts.size == AppLook.Area.entries.size - 1 -> true
        else -> null
    }
    val clock = rememberLookClock()
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(20.dp),
            modifier = Modifier.widthIn(max = 420.dp).fillMaxWidth().padding(horizontal = 10.dp).damageBoundary().selectableGroup(),
        ) {
            listOf(false, true).forEach { isSimple ->
                LookChoice(isSimple, whole == isSimple, clock, Modifier.weight(1f)) {
                    onLook(isSimple)
                }
            }
        }
        Spacer(Modifier.height(14.dp))
        Text(
            stringResource(
                if (pear.on) R.string.look_pear_on_note else when (whole) {
                    false -> R.string.look_replay_note
                    true -> R.string.look_simple_note
                    null -> R.string.look_mix_note
                },
            ),
            color = Color.White.copy(alpha = 0.6f),
            fontFamily = InterFontFamily,
            fontSize = 14.sp,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(22.dp))
        PearCard(pear, onPear, onPearSettings)
        // each part belongs to pearmochy while it's on, so its switches wait
        if (pear.on) return@Column
        Spacer(Modifier.height(26.dp))
        LabSectionLabel(stringResource(R.string.look_each))
        Spacer(Modifier.height(8.dp))
        LabCard {
            AppLook.Area.entries.forEachIndexed { index, area ->
                if (index > 0) Spacer(Modifier.height(6.dp))
                LabToggleRow(
                    title = stringResource(area.title),
                    subtitle = stringResource(area.note),
                    checked = area in simple,
                    onCheckedChange = { on -> scope.launch { AppLook.set(context, area, on) } },
                )
            }
        }
    }
}

@Composable
private fun LookChoice(simple: Boolean, picked: Boolean, clock: () -> Float, modifier: Modifier, onPick: () -> Unit) {
    val haptics = LocalMochyHaptics.current
    val press = remember { MutableInteractionSource() }
    val lit by animateFloatAsState(if (picked) 1f else 0f, spring(dampingRatio = 0.7f, stiffness = 380f), label = "lookChoice")
    val shape = RoundedCornerShape(26.dp)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier
            .pressBounce(press, pressedScale = 0.97f)
            .clip(shape)
            .border(1.5.dp, Color.White.copy(alpha = 0.1f + 0.8f * lit.coerceIn(0f, 1f)), shape)
            .clickable(interactionSource = press, indication = RemoteFocus, role = Role.RadioButton) {
                haptics.play(HapticCue.CONFIRM)
                onPick()
            }
            .semantics { selected = picked }
            .padding(14.dp),
    ) {
        LookPhone(
            simple, clock,
            Modifier.fillMaxWidth().graphicsLayer {
                val s = 0.94f + 0.06f * lit
                scaleX = s
                scaleY = s
                alpha = 0.6f + 0.4f * lit.coerceIn(0f, 1f)
            },
        )
        Spacer(Modifier.height(12.dp))
        Text(
            stringResource(if (simple) R.string.look_simple else R.string.look_replay),
            color = Color.White,
            fontFamily = InterFontFamily,
            fontWeight = FontWeight.Bold,
            fontSize = 17.sp,
            letterSpacing = (-0.03).em,
        )
    }
}
