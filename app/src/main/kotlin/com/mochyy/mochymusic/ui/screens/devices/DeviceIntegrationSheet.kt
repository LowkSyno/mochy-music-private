// DeviceIntegrationSheet.kt

package com.mochyy.mochymusic.ui.screens.devices

import android.text.format.DateUtils
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.CastConnected
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Notifications
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.link.DeviceKind
import com.mochyy.mochymusic.link.LinkPlayer
import com.mochyy.mochymusic.link.phone.LiveDevice
import com.mochyy.mochymusic.link.phone.PairedDevice
import com.mochyy.mochymusic.link.phone.PhoneLinkHost
import com.mochyy.mochymusic.link.remote.RemoteNow
import com.mochyy.mochymusic.link.remote.RemoteTarget
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.ui.component.LocalZoomOutOverlayState
import com.mochyy.mochymusic.ui.component.PopupSheetHandle
import com.mochyy.mochymusic.ui.component.PopupSheetState
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.component.sheetHandleRoom
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow

// settings, the import page and the link's notification all open this; it isn't a page of its own any more
const val DeviceIntegrationRoute = "device_integration"

// the phone's paired devices with a way to steer each, a way to add more, and how the link behaves
fun PopupSheetState.showDeviceIntegration(link: DevicesLink) {
    var sheet: PopupSheetHandle? = null
    sheet = showWithHandle(
        buttonBar = { SheetButton(stringResource(R.string.tv_done), Modifier.fillMaxWidth()) { sheet?.dismiss() } },
        tag = DeviceIntegrationRoute,
    ) {
        DeviceIntegrationContent(link)
    }
}

// opens the sheet whenever requests goes up, for the link's notification
@Composable
fun DeviceIntegrationOpener(requests: Int) {
    if (requests <= 0) return
    val sheets = LocalZoomOutOverlayState.current
    val link = rememberDevicesLink()
    LaunchedEffect(requests) {
        sheets.showDeviceIntegration(link)
    }
}

// all the sheet shows, read in one place so the page itself only draws
@Immutable
internal data class DevicesLook(
    val devices: List<PairedDevice> = emptyList(),
    val around: Map<String, LiveDevice> = emptyMap(),
    // the device this phone steers and what it plays
    val target: RemoteTarget? = null,
    val there: RemoteNow? = null,
    val reachable: Boolean = true,
    // what this phone plays
    val here: MediaMetadata? = null,
    val playing: Boolean = false,
    val now: Long = 0L,
    val stays: Boolean = false,
    val notify: Boolean = true,
    val inMenu: Boolean = true,
)

// what can be done on the sheet
internal class DevicesDo(
    val add: (DeviceKind?) -> Unit = {},
    val control: (PairedDevice) -> Unit = {},
    val open: (String) -> Unit = {},
    val stays: (Boolean) -> Unit = {},
    val notify: (Boolean) -> Unit = {},
    val inMenu: (Boolean) -> Unit = {},
    val remote: RemoteDo = RemoteDo(),
)

private val NoSong = MutableStateFlow<MediaMetadata?>(null)
private val NotPlaying = MutableStateFlow(false)

@Composable
private fun ColumnScope.DeviceIntegrationContent(link: DevicesLink) {
    val sheets = LocalZoomOutOverlayState.current
    val devices by link.host.devices.collectAsState()
    val live by link.host.live.collectAsState()
    val target by link.remote.target.collectAsState()
    val there by link.remote.now.collectAsState()
    val reachable by link.remote.reachable.collectAsState()
    val notify by link.host.notifyShown.collectAsState()
    val menuShown by link.host.menuShown.collectAsState()
    val connection = LinkPlayer.connection
    val here by (connection?.mediaMetadata ?: NoSong).collectAsState()
    val playing by (connection?.isPlaying ?: NotPlaying).collectAsState()
    var stays by remember { mutableStateOf(link.host.staysReachable) }
    // pairing and finding devices both need the wi-fi, which android 17 asks about first
    com.mochyy.mochymusic.link.AskForLocalNetwork(onGranted = { link.host.advertiseAgain() })
    // a device drops to "not around" on its own, so the list looks at the clock only while on screen
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            link.host.checkPeersNow()
            while (true) {
                delay(15_000)
                now = System.currentTimeMillis()
            }
        }
    }
    val around = remember(live, now) { link.host.liveDevices(now).associateBy { it.id } }
    val actions = remember(link, sheets) {
        DevicesDo(
            add = { sheets.showAddDevice(link, it) },
            control = { device ->
                if (link.remote.isSteering(device.id)) link.remote.stop() else link.remote.start(device, handOver = true)
            },
            open = { sheets.showDeviceSheet(link, it) },
            stays = {
                link.host.staysReachable = it
                stays = it
            },
            notify = { link.host.notifySync = it },
            inMenu = { link.host.showInPlayerMenu = it },
            remote = RemoteDo(
                toggle = link.remote::toggle,
                next = link.remote::next,
                previous = link.remote::previous,
                seek = link.remote::seek,
                volume = link.remote::setVolume,
                bringHere = link.remote::bringPlaybackHere,
                stop = link.remote::stop,
            ),
        )
    }
    DevicesPage(
        DevicesLook(devices, around, target, there, reachable, here, playing, now, stays, notify, menuShown),
        actions,
    )
}

@Composable
internal fun DevicesPage(look: DevicesLook, actions: DevicesDo) {
    val hereSong = rememberScreenSong(look.here?.thumbnailUrl, look.here?.title, look.here?.artists?.joinToString { it.name })
    val thereSong = rememberScreenSong(look.there?.song?.thumbnailUrl, look.there?.song?.title, look.there?.song?.artists?.joinToString { it.name })
    val full = look.devices.size >= PhoneLinkHost.MaxDevices

    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(top = sheetHandleRoom())) {
        SheetTitle(stringResource(R.string.devices_title))
        Spacer(Modifier.height(16.dp))
        // the top is a picture of what this is for, and turns into a real remote while a device is steered
        AnimatedContent(
            targetState = look.target,
            contentKey = { it?.id },
            transitionSpec = {
                (fadeIn(tween(320, 90)) + scaleIn(tween(320, 90), 0.96f)) togetherWith fadeOut(tween(140)) using SizeTransform(clip = false)
            },
            label = "devicesTop",
        ) { target ->
            if (target == null) {
                DevicesStage(hereSong, look.playing)
            } else {
                RemoteStage(target, look.there, thereSong, look.reachable, actions.remote)
            }
        }

        if (look.devices.isNotEmpty()) {
            Spacer(Modifier.height(26.dp))
            SectionHead(stringResource(R.string.devices_mine), stringResource(R.string.devices_count, look.devices.size, PhoneLinkHost.MaxDevices))
            Column(Modifier.animateContentSize(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                look.devices.forEach { device ->
                    val steering = look.target?.id == device.id
                    DeviceRow(
                        device = device,
                        live = look.around[device.id],
                        steering = steering,
                        now = look.now,
                        song = if (steering) thereSong else null,
                        moves = look.here != null,
                        onControl = { actions.control(device) },
                        onOpen = { actions.open(device.id) },
                    )
                }
            }
        }

        Spacer(Modifier.height(26.dp))
        when {
            full -> {
                SectionHead(stringResource(R.string.devices_add_another))
                Text(
                    stringResource(R.string.devices_full),
                    fontFamily = InterFontFamily,
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    color = Muted,
                    modifier = Modifier.padding(horizontal = 2.dp),
                )
            }
            look.devices.isEmpty() -> {
                SectionHead(stringResource(R.string.devices_add_first))
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(Modifier.height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        KindTile(DeviceKind.Tv, R.string.devices_kind_tv, R.string.devices_tv_use, Modifier.weight(1f)) { actions.add(DeviceKind.Tv) }
                        KindTile(DeviceKind.Phone, R.string.devices_phone_or_tablet, R.string.devices_phone_use, Modifier.weight(1f)) { actions.add(DeviceKind.Phone) }
                    }
                    Row(Modifier.height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        KindTile(DeviceKind.Desktop, R.string.devices_kind_computer, R.string.devices_coming_soon, Modifier.weight(1f), onClick = null)
                        KindTile(DeviceKind.Car, R.string.devices_kind_car, R.string.devices_car_use, Modifier.weight(1f)) { actions.add(DeviceKind.Car) }
                    }
                }
            }
            // once something is linked the devices matter more, so adding shrinks to one line of them
            else -> {
                SectionHead(stringResource(R.string.devices_add_another))
                Row(Modifier.height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SmallKind(DeviceKind.Tv, R.string.devices_kind_tv, Modifier.weight(1f)) { actions.add(DeviceKind.Tv) }
                    SmallKind(DeviceKind.Phone, R.string.devices_kind_phone, Modifier.weight(1f)) { actions.add(DeviceKind.Phone) }
                    SmallKind(DeviceKind.Desktop, R.string.devices_kind_computer, Modifier.weight(1f), onClick = null)
                    SmallKind(DeviceKind.Car, R.string.devices_kind_car, Modifier.weight(1f)) { actions.add(DeviceKind.Car) }
                }
            }
        }

        Spacer(Modifier.height(26.dp))
        SectionHead(stringResource(R.string.devices_options))
        Column(Modifier.fillMaxWidth().clip(CardShape).background(TileGrey).padding(vertical = 4.dp)) {
            ToggleRow(
                icon = Icons.Rounded.CastConnected,
                title = stringResource(R.string.devices_keep_linked),
                detail = stringResource(R.string.devices_keep_linked_detail),
                checked = look.stays,
                onChange = actions.stays,
            )
            ToggleRow(
                icon = Icons.Rounded.Notifications,
                title = stringResource(R.string.tv_link_notify),
                detail = stringResource(R.string.tv_link_notify_detail),
                checked = look.notify,
                onChange = actions.notify,
            )
            ToggleRow(
                icon = Icons.AutoMirrored.Rounded.QueueMusic,
                title = stringResource(R.string.devices_in_player_menu),
                detail = stringResource(R.string.devices_in_player_menu_detail),
                checked = look.inMenu,
                onChange = actions.inMenu,
            )
        }
        Spacer(Modifier.height(16.dp))
    }
}

// a part's name, with a small count at the other end when it has one
@Composable
private fun SectionHead(text: String, side: String? = null) {
    Row(Modifier.fillMaxWidth().padding(start = 2.dp, end = 2.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f), fontFamily = InterFontFamily, fontWeight = FontWeight.Bold, fontSize = 19.sp, letterSpacing = (-0.4).sp, color = Color.White)
        if (side != null) Text(side, fontFamily = InterFontFamily, fontWeight = FontWeight.Medium, fontSize = 13.sp, color = Muted)
    }
}

// one paired device: its picture, whether it's around, a button to steer it and one for its own settings
@Composable
private fun DeviceRow(
    device: PairedDevice,
    live: LiveDevice?,
    steering: Boolean,
    now: Long,
    song: ScreenSong?,
    // something plays here, so taking control moves it there
    moves: Boolean,
    onControl: () -> Unit,
    onOpen: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val here = live != null || steering
    Row(
        Modifier
            .fillMaxWidth()
            .pressBounce(interaction, pressedScale = 0.98f)
            .clip(CardShape)
            .background(if (steering) Color.White.copy(alpha = 0.13f) else TileGrey)
            .clickable(interactionSource = interaction, indication = null, role = Role.Button, onClick = onOpen)
            .padding(start = 8.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        DevicePicture(device.kind, Modifier.size(76.dp), song = song, away = !here)
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(
                device.name,
                fontFamily = InterFontFamily,
                fontWeight = FontWeight.SemiBold,
                fontSize = 16.sp,
                letterSpacing = (-0.2).sp,
                color = Color.White.copy(alpha = if (here) 1f else 0.7f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(3.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(7.dp).clip(CircleShape).background(if (live != null) LiveGreen else Color.White.copy(alpha = 0.3f)))
                Spacer(Modifier.width(6.dp))
                Text(
                    statusOf(device, live, steering, now),
                    fontFamily = InterFontFamily,
                    fontSize = 12.sp,
                    lineHeight = 15.sp,
                    color = Muted,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        // only offered while it can work: the steered one has its buttons up top, a sleeping one can't answer
        if (device.remoteControl && live != null && !steering) {
            Spacer(Modifier.width(8.dp))
            PillButton(stringResource(if (moves) R.string.devices_play_there else R.string.devices_control), bright = true, onClick = onControl)
        }
        Spacer(Modifier.width(8.dp))
        Box(
            Modifier
                .size(34.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.12f))
                .clickable(onClick = onOpen),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Rounded.MoreHoriz, contentDescription = stringResource(R.string.devices_device_settings), tint = Color.White, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
internal fun statusOf(device: PairedDevice, live: LiveDevice?, steering: Boolean, now: Long): String {
    val synced = device.lastSyncAt.takeIf { it > 0 && device.kind.isTv && device.mirrorLibrary }
        ?.let { DateUtils.getRelativeTimeSpanString(it, now, DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE).toString() }
    return when {
        steering && live != null -> stringResource(R.string.devices_status_controlling)
        live != null && synced != null -> stringResource(R.string.tv_link_status_open_synced, synced)
        live != null -> stringResource(R.string.tv_link_status_open)
        device.lastSeenAt > 0 -> stringResource(R.string.tv_link_status_seen, DateUtils.getRelativeTimeSpanString(device.lastSeenAt, now, DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE).toString())
        else -> stringResource(R.string.tv_link_status_waiting)
    }
}

// a kind of device to add: its picture, its name and what you get from it; without a click it's greyed out, for one that's still to come
@Composable
private fun KindTile(kind: DeviceKind, name: Int, use: Int, modifier: Modifier, onClick: (() -> Unit)?) {
    val soon = onClick == null
    val interaction = remember { MutableInteractionSource() }
    Box(
        modifier
            .fillMaxHeight()
            .pressBounce(interaction, pressedScale = 0.96f)
            .clip(CardShape)
            .background(TileGrey)
            .clickable(interactionSource = interaction, indication = null, role = Role.Button, enabled = !soon, onClick = { onClick?.invoke() }),
    ) {
        Column(Modifier.fillMaxWidth().heightIn(min = 176.dp).padding(start = 14.dp, end = 12.dp, bottom = 14.dp, top = 8.dp)) {
            DevicePicture(kind, Modifier.offset(x = if (kind == DeviceKind.Phone) (-24).dp else (-6).dp).size(94.dp), away = soon)
            Spacer(Modifier.height(6.dp))
            Text(stringResource(name), fontFamily = InterFontFamily, fontWeight = FontWeight.Bold, fontSize = 15.sp, letterSpacing = (-0.2).sp, color = Color.White.copy(alpha = if (soon) 0.5f else 1f))
            Spacer(Modifier.height(2.dp))
            Text(stringResource(use), fontFamily = InterFontFamily, fontSize = 12.sp, lineHeight = 16.sp, color = Muted)
        }
        if (!soon) Box(
            Modifier.align(Alignment.TopEnd).padding(12.dp).size(26.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Rounded.Add, contentDescription = null, tint = Color.White, modifier = Modifier.size(17.dp))
        }
    }
}

@Composable
private fun SmallKind(kind: DeviceKind, name: Int, modifier: Modifier, onClick: (() -> Unit)?) {
    val soon = onClick == null
    val interaction = remember { MutableInteractionSource() }
    Column(
        modifier
            .fillMaxHeight()
            .pressBounce(interaction, pressedScale = 0.94f)
            .clip(CardShape)
            .background(TileGrey)
            .clickable(interactionSource = interaction, indication = null, role = Role.Button, enabled = !soon, onClick = { onClick?.invoke() })
            .padding(top = 8.dp, bottom = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        DevicePicture(kind, Modifier.size(56.dp), away = soon)
        Spacer(Modifier.height(4.dp))
        Text(stringResource(name), fontFamily = InterFontFamily, fontWeight = FontWeight.SemiBold, fontSize = 12.sp, color = Color.White.copy(alpha = if (soon) 0.5f else 1f), maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
        if (soon) Text(stringResource(R.string.devices_soon), fontFamily = InterFontFamily, fontSize = 11.sp, lineHeight = 13.sp, color = Muted)
    }
}
