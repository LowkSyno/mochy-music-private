// LockScreenSettingsScreen.kt
// settings > lock screen: the song on the phone's lock screen, what it looks like and what it shows

package com.mochyy.mochymusic.ui.screens.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.navigation.NavController
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.LockScreenAlwaysOnKey
import com.mochyy.mochymusic.constants.LockScreenCanvasKey
import com.mochyy.mochymusic.constants.LockScreenLargeClockKey
import com.mochyy.mochymusic.constants.LockScreenStyle
import com.mochyy.mochymusic.constants.LockScreenStyleKey
import com.mochyy.mochymusic.ui.component.SettingsItem
import com.mochyy.mochymusic.ui.component.SubSettingsScaffold
import com.mochyy.mochymusic.ui.player.lockscreen.FlagshipLockScreen
import com.mochyy.mochymusic.ui.player.lockscreen.LockScreenController
import com.mochyy.mochymusic.ui.player.lockscreen.TurntableLockScreen
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.rememberEnumPreference
import com.mochyy.mochymusic.modules.skin.ActiveSkin
import com.mochyy.mochymusic.utils.rememberPreference

const val LockScreenSettingsRoute = "lock_screen_settings"

@Composable
fun LockScreenSettingsScreen(navController: NavController) {
    val context = LocalContext.current
    val (style, onStyle) = rememberEnumPreference(LockScreenStyleKey, LockScreenStyle.OFF)
    val (largeClock, onLargeClock) = rememberPreference(LockScreenLargeClockKey, defaultValue = true)
    val (movingCovers, onMovingCovers) = rememberPreference(LockScreenCanvasKey, defaultValue = true)
    val (alwaysOn, onAlwaysOn) = rememberPreference(LockScreenAlwaysOnKey, defaultValue = false)
    var blocked by remember { mutableStateOf(LockScreenController.needsLockScreenPermission(context)) }
    // looked at again on the way back from android's own page
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { blocked = LockScreenController.needsLockScreenPermission(context) }
    val on = style != LockScreenStyle.OFF
    // the lock screens the looks that are on bring, like pearmochy's; with none on, that pick shows the full cover
    val moduleLocks = ActiveSkin.lockStyles
    val fullCover = style == LockScreenStyle.FLAGSHIP || (style == LockScreenStyle.MODULE && moduleLocks.isEmpty())

    SubSettingsScaffold(
        title = stringResource(R.string.lock_settings_title),
        onBack = { navController.navigateUp() },
    ) {
        if (LocalPlayerConnection.current != null && (fullCover || style == LockScreenStyle.TURNTABLE)) LockPreview(style)
        SettingsSection(
            null,
            listOf(
                switchItem(
                    key = "Song on the lock screen",
                    title = stringResource(R.string.lock_settings_on),
                    description = stringResource(R.string.lock_settings_on_note),
                    icon = painterResource(R.drawable.lock),
                    checked = on,
                    onCheckedChange = { want ->
                        onStyle(if (want) LockScreenStyle.FLAGSHIP else LockScreenStyle.OFF)
                        if (want && blocked) LockScreenController.openNeededPermission(context)
                    },
                ),
                linkItem(
                    key = "Allow over lock screen",
                    title = stringResource(R.string.ps_lock_allow_bg),
                    note = stringResource(R.string.lock_settings_allow_note),
                    icon = painterResource(R.drawable.security),
                    onClick = { LockScreenController.openNeededPermission(context) },
                    visible = on && blocked,
                    isSubOption = true,
                ),
            ).filter { it.isVisible != false },
        )
        if (on) SettingsSection(
            stringResource(R.string.lock_settings_look),
            listOf(
                lookItem("Full cover", R.string.lock_settings_full, R.string.lock_settings_full_note, R.drawable.smartphone, fullCover) { onStyle(LockScreenStyle.FLAGSHIP) },
                lookItem("Turntable", R.string.lock_settings_turntable, R.string.lock_settings_turntable_note, R.drawable.cached, style == LockScreenStyle.TURNTABLE) {
                    onStyle(LockScreenStyle.TURNTABLE)
                },
            ) + moduleLocks.map { lock ->
                lookItem(
                    key = "lock ${lock.key}", name = lock.title, note = stringResource(R.string.lock_settings_module_note, lock.skin.moduleName),
                    icon = R.drawable.library_add, picked = style == LockScreenStyle.MODULE && ActiveSkin.lockStyle?.key == lock.key,
                ) {
                    ActiveSkin.pickLock(lock.key)
                    onStyle(LockScreenStyle.MODULE)
                }
            },
        )
        if (on) SettingsSection(
            stringResource(R.string.lock_settings_shows),
            listOf(
                switchItem(
                    key = "Large clock",
                    title = stringResource(R.string.lock_settings_clock),
                    description = stringResource(R.string.lock_settings_clock_note),
                    icon = painterResource(R.drawable.timer),
                    checked = largeClock,
                    onCheckedChange = onLargeClock,
                    visible = fullCover,
                ),
                switchItem(
                    key = "Moving covers on the lock screen",
                    title = stringResource(R.string.lock_settings_moving),
                    description = stringResource(R.string.lock_settings_moving_note),
                    icon = painterResource(R.drawable.slow_motion_video),
                    checked = movingCovers,
                    onCheckedChange = onMovingCovers,
                    visible = fullCover,
                ),
                switchItem(
                    key = "Keep the lock screen on",
                    title = stringResource(R.string.ps_lock_always_on),
                    description = stringResource(R.string.ps_lock_always_on_desc),
                    icon = painterResource(R.drawable.lock_open),
                    checked = alwaysOn,
                    onCheckedChange = onAlwaysOn,
                ),
            ).filter { it.isVisible != false },
        )
        Spacer(Modifier.height(140.dp))
    }
}

@Composable
private fun lookItem(key: String, title: Int, note: Int, icon: Int, picked: Boolean, onPick: () -> Unit): SettingsItem =
    lookItem(key, stringResource(title), stringResource(note), icon, picked, onPick)

@Composable
private fun lookItem(key: String, name: String, note: String, icon: Int, picked: Boolean, onPick: () -> Unit): SettingsItem {
    return SettingsItem(
        title = { Text(name) },
        highlightKey = key,
        searchText = name,
        note = note,
        icon = painterResource(icon),
        iconShape = CircleShape,
        onClick = onPick,
        trailingContent = {
            Icon(
                painterResource(if (picked) R.drawable.radio_button_checked else R.drawable.radio_button_unchecked),
                contentDescription = null,
                tint = if (picked) Ink else Ink.copy(alpha = 0.4f),
                modifier = Modifier.size(22.dp),
            )
        },
    )
}

// the real page drawn small, with the song that's on right now
@Composable
private fun LockPreview(style: LockScreenStyle) {
    val density = LocalDensity.current
    val shape = remember { RoundedCornerShape(28.dp) }
    Box(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 22.dp), contentAlignment = Alignment.Center) {
        Box(Modifier.size(PreviewWidth, PreviewHeight).clip(shape).background(Color.Black).border(1.dp, Color.White.copy(alpha = 0.16f), shape)) {
            CompositionLocalProvider(LocalDensity provides Density(density.density * PreviewScale, 1f)) {
                if (style == LockScreenStyle.TURNTABLE) TurntableLockScreen(preview = true, modifier = Modifier.fillMaxSize())
                else FlagshipLockScreen(preview = true, modifier = Modifier.fillMaxSize())
            }
        }
    }
}

private const val PreviewScale = 0.46f
private val PreviewWidth = 184.dp
private val PreviewHeight = 392.dp
