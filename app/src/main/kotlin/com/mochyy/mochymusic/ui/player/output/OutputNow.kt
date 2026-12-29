// OutputNow.kt

package com.mochyy.mochymusic.ui.player.output

import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.OutputLooksKey
import com.mochyy.mochymusic.playback.audio.AudioOutputs
import com.mochyy.mochymusic.playback.audio.BluetoothFacts
import com.mochyy.mochymusic.playback.audio.OutputLook
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.screens.devices.rememberDevicesLink
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.withContext

/** where the song is coming out right now, as the player shows it; [name] is empty for the phone's own speaker */
@Immutable
data class OutputNow(@DrawableRes val icon: Int, val name: String, val battery: Int? = null) {
    val onPhone: Boolean get() = name.isEmpty()

    companion object {
        val Phone = OutputNow(OutputLook.PHONE.icon, "")
    }
}

// a battery moves slowly, and asking wakes the bluetooth service
private const val BatteryEveryMs = 90_000L

@Composable
fun rememberBluetoothFacts(name: String?): BluetoothFacts {
    val context = LocalContext.current
    val facts by produceState(BluetoothFacts.None, name) {
        value = BluetoothFacts.None
        if (name.isNullOrEmpty()) return@produceState
        while (true) {
            value = withContext(Dispatchers.IO) { BluetoothFacts.of(context, name) }
            delay(BatteryEveryMs)
        }
    }
    return facts
}

/** a device's icon: the one picked for it, else the one its name and kind suggest */
@Composable
fun rememberOutputLook(device: AudioOutputs.Device, facts: BluetoothFacts): OutputLook {
    val stored by rememberPreference(OutputLooksKey, "")
    return remember(stored, device.name, device.kind, device.type, facts.deviceClass) {
        OutputLook.picked(stored)[OutputLook.keyOf(device.name)]
            ?: OutputLook.guess(device.name, device.kind, device.type, facts.deviceClass)
    }
}

@Composable
fun rememberOutputNow(): OutputNow {
    val service = LocalPlayerConnection.current?.service ?: return OutputNow.Phone
    val cast = service.castConnectionHandler
    val casting by remember(cast) { cast?.isCasting ?: MutableStateFlow(false) }.collectAsState()
    val castName by remember(cast) { cast?.castDeviceName ?: MutableStateFlow(null) }.collectAsState()
    val link = rememberDevicesLink()
    val hostStarted by com.mochyy.mochymusic.link.phone.PhoneLinkHost.instantiated.collectAsState()
    val remote = remember(link, hostStarted) { link.remoteOrNull }
    val steering by remember(remote) { remote?.target ?: MutableStateFlow(null) }.collectAsState()
    val devices by service.audioOutputs.devices.collectAsState()
    val active = devices.firstOrNull { it.isActive }
    val facts = rememberBluetoothFacts(active?.takeIf { it.kind == AudioOutputs.Kind.BLUETOOTH }?.name)
    val look = if (active == null) OutputLook.PHONE else rememberOutputLook(active, facts)
    val wired = stringResource(R.string.ps_device_wired_headphones)
    val castFallback = stringResource(R.string.ps_device_cast_device)
    return when {
        steering != null -> OutputNow(R.drawable.cast_connected, steering?.name.orEmpty().ifBlank { castFallback })
        casting -> OutputNow(OutputLook.TV.icon, castName?.ifBlank { null } ?: castFallback)
        active == null || active.kind == AudioOutputs.Kind.PHONE -> OutputNow.Phone
        else -> OutputNow(look.icon, active.name.ifBlank { wired }, facts.battery)
    }
}

/** the icon, which springs in when something connects and swaps for the next one */
@Composable
fun OutputIcon(now: OutputNow, tint: Color, size: Dp, modifier: Modifier = Modifier) {
    val pop = remember { Animatable(1f) }
    val before = remember { arrayOf(now.name) }
    LaunchedEffect(now.name) {
        if (before[0] == now.name) return@LaunchedEffect
        before[0] = now.name
        if (now.onPhone) return@LaunchedEffect
        pop.snapTo(1.45f)
        pop.animateTo(1f, spring(dampingRatio = 0.38f, stiffness = Spring.StiffnessMediumLow))
    }
    AnimatedContent(
        targetState = now.icon,
        transitionSpec = { (fadeIn(tween(220)) + scaleIn(initialScale = 0.5f)) togetherWith (fadeOut(tween(140)) + scaleOut(targetScale = 0.6f)) },
        contentAlignment = Alignment.Center,
        label = "outputIcon",
        modifier = modifier.graphicsLayer {
            scaleX = pop.value
            scaleY = pop.value
        },
    ) { icon -> Icon(painterResource(icon), contentDescription = null, tint = tint, modifier = Modifier.size(size)) }
}

/** the row of drawings to pick from for one device, remembered under its name */
@Composable
fun OutputLookPicker(device: String, modifier: Modifier = Modifier) {
    val (stored, setStored) = rememberPreference(OutputLooksKey, "")
    val picked = remember(stored, device) { OutputLook.picked(stored)[OutputLook.keyOf(device)] }
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.White.copy(alpha = 0.06f)).padding(vertical = 14.dp)) {
        Text(
            stringResource(R.string.out_pick_title, device), color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = 14.dp),
        )
        Text(
            stringResource(R.string.out_pick_note), color = Color.White.copy(alpha = 0.55f), fontSize = 12.sp,
            modifier = Modifier.padding(horizontal = 14.dp),
        )
        Spacer(Modifier.height(12.dp))
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 10.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            LookChoice(null, picked == null) { setStored(OutputLook.pick(stored, device, null)) }
            OutputLook.entries.filter { it != OutputLook.PHONE }.forEach { look ->
                LookChoice(look, picked == look) { setStored(OutputLook.pick(stored, device, look)) }
            }
        }
    }
}

@Composable
private fun LookChoice(look: OutputLook?, on: Boolean, onClick: () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .width(76.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(if (on) Color.White.copy(alpha = 0.16f) else Color.Transparent)
            .clickable(interactionSource = null, indication = RemoteFocus, role = Role.RadioButton, onClick = onClick)
            .semantics { selected = on }
            .padding(vertical = 10.dp, horizontal = 4.dp),
    ) {
        Icon(painterResource(look?.icon ?: R.drawable.sparks), null, tint = Color.White, modifier = Modifier.size(26.dp))
        Spacer(Modifier.height(7.dp))
        Text(
            stringResource(look?.label ?: R.string.out_pick_auto), color = Color.White.copy(alpha = if (on) 1f else 0.65f),
            fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
    }
}
