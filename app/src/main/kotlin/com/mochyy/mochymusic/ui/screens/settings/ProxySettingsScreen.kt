// settings > app behaviour > proxy: youtube through another server, for blocked networks and countries youtube music skips

package com.mochyy.mochymusic.ui.screens.settings

import android.text.format.Formatter
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.ProxyCoversDirectKey
import com.mochyy.mochymusic.constants.ProxyDirectWhenDownKey
import com.mochyy.mochymusic.constants.ProxyFailoverKey
import com.mochyy.mochymusic.constants.ProxyLimitGbKey
import com.mochyy.mochymusic.constants.ProxyStopAtLimitKey
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.ui.component.DefaultDialog
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.LocalZoomOutOverlayState
import com.mochyy.mochymusic.ui.component.LookDropdownMenu
import com.mochyy.mochymusic.ui.component.LookDropdownMenuItem
import com.mochyy.mochymusic.ui.component.PopupSheetHandle
import com.mochyy.mochymusic.ui.component.PopupSheetState
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.SubSettingsScaffold
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.damageBoundary
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.component.sheetHandleRoom
import com.mochyy.mochymusic.ui.screens.audiolab.LabCard
import com.mochyy.mochymusic.ui.screens.audiolab.LabColors
import com.mochyy.mochymusic.ui.screens.audiolab.LabSegmented
import com.mochyy.mochymusic.ui.screens.audiolab.LabToggleRow
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.AppProxy
import com.mochyy.mochymusic.utils.ProxyHealth
import com.mochyy.mochymusic.utils.ProxyHub
import com.mochyy.mochymusic.utils.ProxyHubState
import com.mochyy.mochymusic.utils.ProxyMeter
import com.mochyy.mochymusic.utils.ProxyRefusedException
import com.mochyy.mochymusic.utils.ProxyRest
import com.mochyy.mochymusic.utils.SavedProxy
import com.mochyy.mochymusic.utils.readProxyLink
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.launch
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.Proxy
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.time.LocalDate
import java.util.Locale
import kotlin.math.PI
import kotlin.math.sin

// the route the app behaviour row opens
const val ProxySettingsRoute = "proxy_settings"

@Composable
fun ProxySettingsScreen(navController: NavController) {
    val hub by ProxyHub.state.collectAsState()
    // fresh numbers when you open the page
    LaunchedEffect(Unit) {
        ProxyMeter.refresh()
        if (hub.on) ProxyHub.checkAll()
    }
    SubSettingsScaffold(title = stringResource(R.string.proxy), onBack = { navController.navigateUp() }) {
        ProxyPage(hub)
        Spacer(Modifier.height(140.dp))
    }
}

/** the page itself, apart from its bar */
@Composable
internal fun ProxyPage(hub: ProxyHubState) {
    val popup = LocalZoomOutOverlayState.current
    Column(verticalArrangement = Arrangement.spacedBy(26.dp)) {
        RouteCard(hub)
        YourProxies(hub) { popup.showProxyEditor(it) }
        WhatGoesThrough(hub)
        WhenDown(hub)
        DataUsed(hub)
    }
}

// ---- how a proxy is doing, as a colour and a word ------------------------------------------------------------------

private val Good = Color(0xFF34E089)
private val Slow = Color(0xFFFFCF4A)
private val Resting = Color(0xFFFF9F43)
private val Bad = Color(0xFFFF6161)
private val Quiet = Color(0xFF8E8E96)

private fun ProxyHealth.color(): Color = when (this) {
    is ProxyHealth.Up -> if (millis < 500) Good else if (millis < 1300) Slow else Resting
    is ProxyHealth.Down -> Bad
    else -> Quiet
}

@Composable
private fun ProxyHealth.word(): String = when (this) {
    ProxyHealth.Unknown -> stringResource(R.string.proxy_mood_unknown)
    ProxyHealth.Checking -> stringResource(R.string.proxy_mood_checking)
    is ProxyHealth.Up -> stringResource(R.string.proxy_mood_ms, millis.toInt())
    is ProxyHealth.Down -> stringResource(R.string.proxy_mood_down)
}

/** "US" as its flag */
private fun flag(code: String): String = code.map { String(Character.toChars(0x1F1E6 + (it - 'A'))) }.joinToString("")

private fun country(code: String): String = Locale("", code).displayCountry.ifBlank { code }

@Composable
private fun Words(
    text: String,
    size: Int,
    color: Color,
    modifier: Modifier = Modifier,
    weight: FontWeight = FontWeight.Medium,
    lines: Int = Int.MAX_VALUE,
) = Text(
    text,
    modifier = modifier,
    color = color,
    fontFamily = InterFontFamily,
    fontSize = size.sp,
    lineHeight = (size * 1.3f).sp,
    fontWeight = weight,
    letterSpacing = if (size > 17) (-0.04).em else (-0.015).em,
    maxLines = lines,
    overflow = TextOverflow.Ellipsis,
)

// ---- the route -----------------------------------------------------------------------------------------------------

/**
 * The big card up top: your phone, the proxy and YouTube with the music travelling between them, and the switch.
 * The dots take the way things really go right now: up through the proxy, or straight past it while it's resting.
 */
@Composable
private fun RouteCard(hub: ProxyHubState) {
    val haptics = LocalMochyHaptics.current
    val scope = rememberCoroutineScope()
    val needOne = stringResource(R.string.proxy_toast_add_first)
    val (smooth) = rememberPreference(SmoothModeKey, defaultValue = false)
    val through = hub.on && hub.rest == ProxyRest.None
    val health = hub.healthOf(hub.activeId)
    val color by animateColorAsState(
        when {
            !hub.on -> Quiet
            hub.rest != ProxyRest.None -> Resting
            else -> health.color()
        },
        tween(500), label = "route",
    )
    val shape = RoundedCornerShape(32.dp)
    Column(
        Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Color(0xFF101013))
            .drawBehind {
                drawRect(
                    Brush.radialGradient(
                        listOf(color.copy(alpha = if (hub.on) 0.42f else 0.12f), Color.Transparent),
                        center = Offset(size.width / 2f, size.height * 0.16f),
                        radius = size.width * 0.78f,
                    )
                )
            }
            .border(1.dp, Color.White.copy(alpha = 0.1f), shape)
            .damageBoundary()
            .padding(20.dp),
    ) {
        Route(hub, through, color, moving = hub.on && !smooth)
        Spacer(Modifier.height(18.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Words(
                    when {
                        hub.proxies.isEmpty() -> stringResource(R.string.proxy_hero_none)
                        !hub.on -> stringResource(R.string.proxy_hero_off)
                        hub.rest == ProxyRest.Down -> stringResource(R.string.proxy_hero_direct)
                        hub.rest == ProxyRest.Limit -> stringResource(R.string.proxy_hero_limit)
                        hub.rest == ProxyRest.Waiting -> stringResource(R.string.proxy_hero_waiting)
                        else -> hub.active?.name.orEmpty()
                    },
                    23, Color.White, weight = FontWeight.Black, lines = 1,
                )
                Spacer(Modifier.height(2.dp))
                Words(
                    when {
                        !hub.on -> stringResource(R.string.proxy_hero_off_note)
                        hub.rest == ProxyRest.Down -> stringResource(R.string.proxy_hero_direct_note)
                        hub.rest == ProxyRest.Limit -> stringResource(R.string.proxy_hero_limit_note)
                        hub.rest == ProxyRest.Waiting -> stringResource(R.string.proxy_hero_waiting_note)
                        else -> listOfNotNull(hub.places[hub.activeId]?.let(::country), health.word()).joinToString(" · ")
                    },
                    13, Color.White.copy(alpha = 0.65f), lines = 2,
                )
            }
            Spacer(Modifier.width(14.dp))
            PowerButton(hub.on, color) {
                if (hub.proxies.isEmpty()) {
                    haptics.play(HapticCue.REJECT)
                    TopToaster.show(needOne, iconRes = R.drawable.wifi_proxy)
                } else {
                    haptics.play(if (hub.on) HapticCue.TOGGLE_OFF else HapticCue.TOGGLE_ON)
                    scope.launch { ProxyHub.setOn(!hub.on) }
                }
            }
        }
    }
}

@Composable
private fun Route(hub: ProxyHubState, through: Boolean, color: Color, moving: Boolean) {
    // read while drawing only, so the dots never recompose the page
    val along = if (moving) {
        rememberInfiniteTransition(label = "route").animateFloat(0f, 1f, infiniteRepeatable(tween(3200, easing = LinearEasing)), label = "dots")
    } else remember { mutableFloatStateOf(0.1f) }
    // up over the proxy, or a flat line straight across
    val bend by animateFloatAsState(if (through || !hub.on) 1f else 0f, spring(0.7f, 220f), label = "bend")
    Box(Modifier.fillMaxWidth().height(122.dp)) {
        Canvas(Modifier.fillMaxSize()) {
            val y = 76.dp.toPx()
            val from = Offset(26.dp.toPx(), y)
            val to = Offset(size.width - 26.dp.toPx(), y)
            val top = Offset(size.width / 2f, y - 100.dp.toPx() * bend)
            fun at(t: Float): Offset {
                val s = 1f - t
                return Offset(
                    s * s * from.x + 2f * s * t * top.x + t * t * to.x,
                    s * s * from.y + 2f * s * t * top.y + t * t * to.y,
                )
            }
            val line = androidx.compose.ui.graphics.Path().apply {
                moveTo(from.x, from.y)
                quadraticTo(top.x, top.y, to.x, to.y)
            }
            drawPath(
                line, Color.White.copy(alpha = 0.18f),
                style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 7.dp.toPx()))),
            )
            if (!hub.on) return@Canvas
            repeat(5) { i ->
                val t = (along.value + i / 5f) % 1f
                // bright in the middle of the trip, gone at both ends
                val glow = sin(t * PI).toFloat()
                drawCircle(color, 9.dp.toPx(), at(t), alpha = 0.28f * glow)
                drawCircle(Color.White, 3.5.dp.toPx(), at(t), alpha = glow)
            }
        }
        Stop(R.drawable.smartphone, stringResource(R.string.proxy_stop_you), Modifier.align(Alignment.BottomStart))
        Stop(R.drawable.play, stringResource(R.string.proxy_stop_youtube), Modifier.align(Alignment.BottomEnd))
        Box(
            Modifier
                .align(Alignment.TopCenter)
                .graphicsLayer { alpha = if (through) 1f else 0.4f }
                .size(56.dp)
                .clip(CircleShape)
                .background(Color(0xFF1C1C21))
                .border(2.dp, color, CircleShape),
            contentAlignment = Alignment.Center,
        ) { Place(hub.places[hub.activeId], 26, Color.White) }
    }
}

/** the country's flag, or a plain globe until it's known */
@Composable
private fun Place(code: String?, size: Int, tint: Color) {
    if (code != null) Text(flag(code), fontSize = size.sp)
    else Icon(painterResource(R.drawable.globe), contentDescription = null, tint = tint, modifier = Modifier.size((size * 0.85f).dp))
}

@Composable
private fun Stop(icon: Int, name: String, modifier: Modifier) {
    Column(modifier.width(52.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(50.dp).clip(CircleShape).background(Color(0xFF26262C)), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), contentDescription = null, tint = Color.White, modifier = Modifier.size(21.dp))
        }
        Spacer(Modifier.height(3.dp))
        Words(name, 11, Color.White.copy(alpha = 0.6f), weight = FontWeight.Bold, lines = 1)
    }
}

@Composable
private fun PowerButton(on: Boolean, glow: Color, onClick: () -> Unit) {
    val press = remember { MutableInteractionSource() }
    val lit by animateFloatAsState(if (on) 1f else 0f, tween(300), label = "power")
    val label = stringResource(R.string.proxy_switch)
    Box(
        Modifier
            .drawBehind {
                if (lit > 0f) drawCircle(
                    Brush.radialGradient(listOf(glow.copy(alpha = 0.75f * lit), Color.Transparent), radius = size.width * 0.82f),
                    radius = size.width * 0.82f,
                )
            }
            .pressBounce(press)
            .size(64.dp)
            .clip(CircleShape)
            .background(androidx.compose.ui.graphics.lerp(Color(0xFF2C2C33), Color.White, lit))
            .semantics { contentDescription = label }
            .toggleable(value = on, interactionSource = press, indication = RemoteFocus, role = Role.Switch) { onClick() },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(24.dp)) {
            val ink = androidx.compose.ui.graphics.lerp(Color.White, Color.Black, lit)
            val line = Stroke(3.dp.toPx(), cap = StrokeCap.Round)
            drawArc(ink, -52f, 284f, false, Offset(2.dp.toPx(), 3.dp.toPx()), Size(size.width - 4.dp.toPx(), size.height - 4.dp.toPx()), style = line)
            drawLine(ink, Offset(center.x, 0f), Offset(center.x, size.height * 0.46f), 3.dp.toPx(), StrokeCap.Round)
        }
    }
}

// ---- your list -----------------------------------------------------------------------------------------------------

@Composable
private fun Section(title: String, action: (@Composable () -> Unit)? = null, content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().height(36.dp).padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Words(title, 18, LabColors.primary, Modifier.weight(1f), FontWeight.Bold, 1)
            action?.invoke()
        }
        Spacer(Modifier.height(8.dp))
        content()
    }
}

@Composable
private fun YourProxies(hub: ProxyHubState, onEdit: (SavedProxy) -> Unit) {
    val scope = rememberCoroutineScope()
    val haptics = LocalMochyHaptics.current
    var testing by remember { mutableStateOf(false) }
    Section(
        stringResource(R.string.proxy_yours),
        action = if (hub.proxies.isEmpty()) null else ({
            Row(
                Modifier
                    .height(34.dp)
                    .clip(CircleShape)
                    .background(LabColors.card)
                    .clickable(enabled = !testing) {
                        haptics.play(HapticCue.TAP)
                        testing = true
                        scope.launch {
                            ProxyHub.checkAll()
                            testing = false
                        }
                    }
                    .padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (testing) CircularProgressIndicator(Modifier.size(13.dp), color = LabColors.primary, strokeWidth = 2.dp)
                else Icon(painterResource(R.drawable.speed), contentDescription = null, tint = LabColors.primary, modifier = Modifier.size(15.dp))
                Spacer(Modifier.width(7.dp))
                Words(stringResource(if (testing) R.string.proxy_mood_checking else R.string.proxy_test_all), 13, LabColors.primary, weight = FontWeight.Bold)
            }
        }),
    ) {
        Column(Modifier.animateContentSize(spring(0.85f, 380f)), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            hub.proxies.forEach { proxy -> androidx.compose.runtime.key(proxy.id) { ProxyCard(proxy, hub, onEdit) } }
            val line = LabColors.primary.copy(alpha = 0.28f)
            val press = remember { MutableInteractionSource() }
            Row(
                Modifier
                    .pressBounce(press)
                    .fillMaxWidth()
                    .height(56.dp)
                    .clip(RoundedCornerShape(24.dp))
                    .drawBehind {
                        val w = 1.5.dp.toPx()
                        drawRoundRect(
                            line, Offset(w, w), Size(size.width - w * 2, size.height - w * 2), CornerRadius(23.dp.toPx()),
                            style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))),
                        )
                    }
                    .clickable(interactionSource = press, indication = RemoteFocus) {
                        haptics.play(HapticCue.TAP)
                        onEdit(SavedProxy())
                    },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
            ) {
                Icon(painterResource(R.drawable.add), contentDescription = null, tint = LabColors.primary, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(8.dp))
                Words(stringResource(if (hub.proxies.isEmpty()) R.string.proxy_add_first else R.string.proxy_add_more), 15, LabColors.primary, weight = FontWeight.Bold)
            }
            if (hub.proxies.isEmpty()) Words(stringResource(R.string.proxy_add_note), 13, LabColors.secondary, Modifier.padding(horizontal = 8.dp))
        }
    }
}

/** one saved proxy: tap to use it, the menu to change, test or remove it */
@Composable
private fun ProxyCard(proxy: SavedProxy, hub: ProxyHubState, onEdit: (SavedProxy) -> Unit) {
    val scope = rememberCoroutineScope()
    val haptics = LocalMochyHaptics.current
    val picked = proxy.id == hub.activeId
    val health = hub.healthOf(proxy.id)
    val ring by animateColorAsState(LabColors.primary.copy(alpha = if (picked) 0.5f else 0f), tween(250), label = "picked")
    var menu by remember { mutableStateOf(false) }
    var asking by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(26.dp)
    Row(
        Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(LabColors.card)
            .border(1.5.dp, ring, shape)
            .selectable(picked, role = Role.RadioButton) {
                if (!picked) {
                    haptics.play(HapticCue.CONFIRM)
                    scope.launch {
                        ProxyHub.use(proxy.id)
                        ProxyHub.check(proxy)
                    }
                }
            }
            .padding(start = 14.dp, top = 12.dp, bottom = 12.dp, end = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(46.dp).clip(CircleShape).background(LabColors.row), contentAlignment = Alignment.Center) {
            Place(hub.places[proxy.id], 23, LabColors.primary)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Words(proxy.name, 16, LabColors.primary, Modifier.weight(1f, fill = false), FontWeight.Bold, 1)
                if (picked) {
                    Spacer(Modifier.width(7.dp))
                    Box(Modifier.clip(CircleShape).background(LabColors.primary).padding(horizontal = 8.dp, vertical = 2.dp)) {
                        Words(stringResource(R.string.proxy_in_use), 10, LabColors.card, weight = FontWeight.Black, lines = 1)
                    }
                }
            }
            Words(
                "${stringResource(if (proxy.socks) R.string.proxy_type_socks else R.string.proxy_type_http)} · ${proxy.address}",
                12, LabColors.secondary, lines = 1,
            )
            Spacer(Modifier.height(3.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (health == ProxyHealth.Checking) CircularProgressIndicator(Modifier.size(9.dp), color = LabColors.secondary, strokeWidth = 1.5.dp)
                else Box(Modifier.size(8.dp).clip(CircleShape).background(health.color()))
                Spacer(Modifier.width(6.dp))
                Words(
                    if (health is ProxyHealth.Down) stringResource(health.error.checkReason()) else health.word(),
                    12, LabColors.secondary, weight = FontWeight.SemiBold, lines = 2,
                )
            }
        }
        Box {
            val more = stringResource(R.string.proxy_menu_more, proxy.name)
            Box(
                Modifier.size(44.dp).clip(CircleShape).clickable { menu = true }.semantics { contentDescription = more },
                contentAlignment = Alignment.Center,
            ) { Icon(painterResource(R.drawable.more_vert), contentDescription = null, tint = LabColors.primary, modifier = Modifier.size(20.dp)) }
            LookDropdownMenu(menu, { menu = false }) {
                MenuLine(R.drawable.edit, R.string.proxy_menu_change) { menu = false; onEdit(proxy) }
                MenuLine(R.drawable.speed, R.string.proxy_menu_test) { menu = false; scope.launch { ProxyHub.check(proxy) } }
                MenuLine(R.drawable.delete, R.string.proxy_menu_remove) { menu = false; asking = true }
            }
        }
    }
    if (asking) DefaultDialog(
        onDismiss = { asking = false },
        title = { Text(stringResource(R.string.proxy_remove_title, proxy.name)) },
        buttons = {
            TextButton(onClick = { asking = false }) { Text(stringResource(android.R.string.cancel)) }
            TextButton(onClick = {
                asking = false
                scope.launch { ProxyHub.remove(proxy.id) }
            }) { Text(stringResource(R.string.proxy_menu_remove), color = Bad) }
        },
    ) { Words("${proxy.address}", 14, LabColors.secondary) }
}

@Composable
private fun MenuLine(icon: Int, text: Int, onClick: () -> Unit) = LookDropdownMenuItem(
    text = { Text(stringResource(text)) },
    onClick = onClick,
    leadingIcon = { Icon(painterResource(icon), contentDescription = null, modifier = Modifier.size(18.dp)) },
)

// ---- what, when and how much ---------------------------------------------------------------------------------------

@Composable
private fun WhatGoesThrough(hub: ProxyHubState) {
    var coversDirect by rememberPreference(ProxyCoversDirectKey, defaultValue = false)
    var onlyBlocked by rememberPreference(com.mochyy.mochymusic.constants.ProxyOnlyBlockedKey, defaultValue = false)
    Section(stringResource(R.string.proxy_what)) {
        LabCard(padding = 8.dp) {
            Choice(R.drawable.globe, R.string.proxy_what_all, R.string.proxy_what_all_note, !coversDirect && !onlyBlocked) { coversDirect = false; onlyBlocked = false }
            Spacer(Modifier.height(4.dp))
            Choice(R.drawable.image, R.string.proxy_what_covers, R.string.proxy_what_covers_note, coversDirect && !onlyBlocked) { coversDirect = true; onlyBlocked = false }
            Spacer(Modifier.height(4.dp))
            Choice(R.drawable.lock_open, R.string.proxy_what_blocked, R.string.proxy_what_blocked_note, onlyBlocked) { onlyBlocked = true; coversDirect = true }
        }
        val active = hub.active
        if (active != null && !active.socks && (active.username.isNotEmpty() || active.password.isNotEmpty())) {
            Words(stringResource(R.string.proxy_http_login_note), 13, LabColors.secondary, Modifier.padding(start = 8.dp, end = 8.dp, top = 10.dp))
        }
    }
}

@Composable
private fun Choice(icon: Int, title: Int, note: Int, on: Boolean, onPick: () -> Unit) {
    val haptics = LocalMochyHaptics.current
    val lit by animateFloatAsState(if (on) 1f else 0f, tween(220), label = "choice")
    val ink = LabColors.primary
    val shape = RoundedCornerShape(20.dp)
    Row(
        Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(ink.copy(alpha = 0.08f * lit))
            .border(1.5.dp, ink.copy(alpha = 0.4f * lit), shape)
            .selectable(on, role = Role.RadioButton) {
                haptics.play(HapticCue.TICK)
                onPick()
            }
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(40.dp).clip(CircleShape).background(if (on) ink else LabColors.row),
            contentAlignment = Alignment.Center,
        ) { Icon(painterResource(icon), contentDescription = null, tint = if (on) LabColors.card else ink, modifier = Modifier.size(19.dp)) }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Words(stringResource(title), 15, ink, weight = FontWeight.Bold)
            Words(stringResource(note), 12, LabColors.secondary)
        }
    }
}

@Composable
private fun WhenDown(hub: ProxyHubState) {
    var failover by rememberPreference(ProxyFailoverKey, defaultValue = true)
    var direct by rememberPreference(ProxyDirectWhenDownKey, defaultValue = true)
    Section(stringResource(R.string.proxy_when_down)) {
        LabCard {
            LabToggleRow(
                stringResource(R.string.proxy_failover),
                stringResource(if (hub.proxies.size > 1) R.string.proxy_failover_note else R.string.proxy_failover_need),
                failover, { failover = it },
            )
            LabToggleRow(stringResource(R.string.proxy_direct), stringResource(R.string.proxy_direct_note), direct, { direct = it })
        }
    }
}

private val Limits = listOf(0, 1, 2, 5, 10, 25, 50, 100)

@Composable
private fun DataUsed(hub: ProxyHubState) {
    var limit by rememberPreference(ProxyLimitGbKey, defaultValue = 0)
    var stop by rememberPreference(ProxyStopAtLimitKey, defaultValue = false)
    val month by ProxyMeter.month.collectAsState()
    var menu by remember { mutableStateOf(false) }
    Section(stringResource(R.string.proxy_data)) {
        LabCard(padding = 18.dp) {
            DataPicture(month, limit)
            Spacer(Modifier.height(16.dp))
            Box {
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(LabColors.row).clickable { menu = true }
                        .padding(horizontal = 14.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Words(stringResource(R.string.proxy_data_limit), 15, LabColors.primary, Modifier.weight(1f), FontWeight.SemiBold)
                    Words(if (limit == 0) stringResource(R.string.proxy_data_none) else stringResource(R.string.proxy_data_gb, limit), 15, LabColors.secondary, weight = FontWeight.Bold)
                }
                LookDropdownMenu(menu, { menu = false }) {
                    Limits.forEach { gb ->
                        LookDropdownMenuItem(
                            text = { Text(if (gb == 0) stringResource(R.string.proxy_data_none) else stringResource(R.string.proxy_data_gb, gb)) },
                            onClick = { limit = gb; menu = false },
                            trailingIcon = { if (gb == limit) Icon(painterResource(R.drawable.check), contentDescription = null, modifier = Modifier.size(16.dp)) },
                        )
                    }
                }
            }
            AnimatedVisibility(limit > 0) {
                LabToggleRow(stringResource(R.string.proxy_data_stop), stringResource(R.string.proxy_data_stop_note), stop, { stop = it }, Modifier.padding(top = 6.dp))
            }
            Row(
                Modifier.padding(top = 8.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable { ProxyHub.resetMeter() }.padding(horizontal = 6.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(painterResource(R.drawable.refresh), contentDescription = null, tint = LabColors.secondary, modifier = Modifier.size(17.dp))
                Spacer(Modifier.width(10.dp))
                Words(stringResource(R.string.proxy_data_reset), 14, LabColors.secondary, weight = FontWeight.SemiBold)
            }
        }
        Words(stringResource(R.string.proxy_data_note), 13, LabColors.secondary, Modifier.padding(start = 8.dp, end = 8.dp, top = 10.dp))
    }
}

/** this month's data: a ring when there's a limit, and the last two weeks as bars */
@Composable
private fun DataPicture(month: Long, limitGb: Int) {
    val context = LocalContext.current
    val days = remember(month) { ProxyMeter.lastDays(14) }
    val most = days.maxOf { it.second }.coerceAtLeast(1)
    val used = if (limitGb > 0) (month / (limitGb * 1_000_000_000.0)).toFloat() else 0f
    val part by animateFloatAsState(used.coerceIn(0f, 1f), spring(0.85f, 200f), label = "used")
    val ink = LabColors.primary
    val soft = LabColors.row
    Row(Modifier.fillMaxWidth().height(66.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Words(Formatter.formatShortFileSize(context, month), 32, ink, weight = FontWeight.Black, lines = 1)
            Words(if (limitGb > 0) stringResource(R.string.proxy_data_of, limitGb) else stringResource(R.string.proxy_data_month), 13, LabColors.secondary)
        }
        if (limitGb > 0) Box(Modifier.size(64.dp), contentAlignment = Alignment.Center) {
            val arc = if (used >= 1f) Bad else if (used >= 0.8f) Resting else ink
            Canvas(Modifier.fillMaxSize()) {
                val line = Stroke(7.dp.toPx(), cap = StrokeCap.Round)
                val inset = 3.5.dp.toPx()
                val box = Size(size.width - inset * 2, size.height - inset * 2)
                drawArc(soft, 0f, 360f, false, Offset(inset, inset), box, style = line)
                if (part > 0f) drawArc(arc, -90f, 360f * part, false, Offset(inset, inset), box, style = line)
            }
            Words("${(used * 100).toInt().coerceAtMost(999)}%", 13, ink, weight = FontWeight.Black)
        }
    }
    Spacer(Modifier.height(16.dp))
    val today = LocalDate.now()
    Row(Modifier.fillMaxWidth().height(76.dp), horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.Bottom) {
        days.forEach { (day, bytes) ->
            val label = "$day: ${Formatter.formatShortFileSize(context, bytes)}"
            Column(
                Modifier.weight(1f).semantics(mergeDescendants = true) { contentDescription = label },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height((54f * bytes / most).coerceAtLeast(4f).dp)
                        .clip(RoundedCornerShape(4.dp))
                        .background(if (bytes == 0L) soft else if (day == today) ink else ink.copy(alpha = 0.45f)),
                )
                Spacer(Modifier.height(4.dp))
                Words("${day.dayOfMonth}", 9, LabColors.secondary, lines = 1)
            }
        }
    }
}

// ---- adding one ----------------------------------------------------------------------------------------------------

private fun PopupSheetState.showProxyEditor(proxy: SavedProxy) {
    var sheet: PopupSheetHandle? = null
    sheet = showWithHandle(fullBleed = true, surface = SheetPage) { ProxyEditor(proxy) { sheet?.dismiss() } }
}

private val SheetPage = Color(0xFF131316)
private val SheetCard = Color(0xFF212126)
private val SheetNote = Color.White.copy(alpha = 0.55f)

/** adding a proxy or changing one; pasting the link your provider gave you fills everything in */
@Composable
internal fun ProxyEditor(proxy: SavedProxy, onDone: () -> Unit) {
    val scope = rememberCoroutineScope()
    val haptics = LocalMochyHaptics.current
    val saved = ProxyHub.state.collectAsState().value.proxies
    val isNew = remember { saved.none { it.id == proxy.id } }
    var now by remember { mutableStateOf(proxy) }
    var pasted by remember { mutableStateOf("") }
    var testing by remember { mutableStateOf(false) }
    // what the last test said, and whether it went well
    var answer by remember { mutableStateOf<Pair<Boolean, @Composable () -> String>?>(null) }
    val valid = AppProxy.parseAddress(now.address) != null
    val fallbackName = stringResource(R.string.proxy_edit_number, saved.size + if (isNew) 1 else 0)

    fun change(next: SavedProxy) {
        now = next
        answer = null
    }

    fun paste(text: String) {
        pasted = text
        val link = readProxyLink(text)?.takeIf { "://" in text || '@' in text || text.count { c -> c == ':' } >= 3 } ?: return
        change(
            now.copy(
                address = link.address,
                socks = link.type?.let { it == Proxy.Type.SOCKS } ?: now.socks,
                username = link.username ?: now.username,
                password = link.password ?: now.password,
            )
        )
        pasted = ""
        haptics.play(HapticCue.CONFIRM)
    }

    Column(
        Modifier
            .fillMaxWidth()
            .background(SheetPage)
            .verticalScroll(rememberScrollState())
            .imePadding()
            .padding(horizontal = 20.dp)
            .padding(top = sheetHandleRoom() + 12.dp, bottom = 30.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Words(stringResource(if (isNew) R.string.proxy_edit_add else R.string.proxy_edit_change), 30, Color.White, weight = FontWeight.Black)
        Block { Field(R.drawable.link, R.string.proxy_edit_paste, pasted, KeyboardType.Uri, onChange = ::paste) }
        Words(stringResource(R.string.proxy_edit_paste_note), 13, SheetNote, Modifier.padding(horizontal = 6.dp))
        Block {
            Field(R.drawable.edit, R.string.proxy_edit_name, now.name) { change(now.copy(name = it.take(30))) }
            Line()
            Field(R.drawable.network_node, R.string.proxy_edit_address, now.address, KeyboardType.Uri) { change(now.copy(address = it)) }
            LabSegmented(
                listOf(stringResource(R.string.proxy_type_http), stringResource(R.string.proxy_type_socks)),
                if (now.socks) 1 else 0,
                { change(now.copy(socks = it == 1)) },
                Modifier.padding(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 14.dp),
                height = 44.dp,
            )
        }
        Block {
            Field(R.drawable.person, R.string.proxy_edit_user, now.username, KeyboardType.Email) { change(now.copy(username = it.trim())) }
            Line()
            Field(R.drawable.key, R.string.proxy_edit_password, now.password, KeyboardType.Password, hidden = true) { change(now.copy(password = it)) }
        }
        Words(stringResource(R.string.proxy_edit_safe), 13, SheetNote, Modifier.padding(horizontal = 6.dp))
        answer?.let { (worked, words) ->
            Row(Modifier.padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(if (worked) R.drawable.check else R.drawable.close), contentDescription = null, tint = if (worked) Good else Bad, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Words(words(), 14, if (worked) Good else Bad, weight = FontWeight.Bold)
            }
        }
        Row(Modifier.padding(top = 6.dp).graphicsLayer { alpha = if (valid) 1f else 0.35f }, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            BigButton(stringResource(if (testing) R.string.proxy_mood_checking else R.string.proxy_menu_test), SheetCard, Color.White, valid && !testing, Modifier.weight(1f), busy = testing) {
                val target = now.config() ?: return@BigButton
                testing = true
                answer = null
                scope.launch {
                    val result = AppProxy.check(target)
                    val place = if (result.isSuccess) AppProxy.countryOf(target) else null
                    testing = false
                    answer = result.fold(
                        onSuccess = { ms ->
                            true to {
                                if (place == null) stringResource(R.string.proxy_edit_works, ms.toInt())
                                else stringResource(R.string.proxy_edit_works_from, country(place), ms.toInt())
                            }
                        },
                        onFailure = { false to { stringResource(it.checkReason()) } },
                    )
                    haptics.play(if (result.isSuccess) HapticCue.CONFIRM else HapticCue.REJECT)
                }
            }
            BigButton(stringResource(R.string.proxy_edit_save), Color.White, Color.Black, valid && !testing, Modifier.weight(1f)) {
                haptics.play(HapticCue.CONFIRM)
                val clean = now.copy(
                    name = now.name.trim().ifEmpty { fallbackName },
                    address = AppProxy.parseAddress(now.address)?.let(AppProxy::addressLabel) ?: now.address,
                )
                scope.launch {
                    ProxyHub.save(clean)
                    onDone()
                }
            }
        }
    }
}

@Composable
private fun Block(content: @Composable () -> Unit) = Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(SheetCard)) { content() }

@Composable
private fun Line() = Box(Modifier.padding(start = 52.dp).fillMaxWidth().height(1.dp).background(Color.White.copy(alpha = 0.07f)))

@Composable
private fun Field(icon: Int, hint: Int, value: String, keyboard: KeyboardType = KeyboardType.Text, hidden: Boolean = false, onChange: (String) -> Unit) {
    val label = stringResource(hint)
    Row(Modifier.fillMaxWidth().height(56.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(icon), contentDescription = null, tint = Color.White.copy(alpha = 0.6f), modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(16.dp))
        BasicTextField(
            value = value,
            onValueChange = onChange,
            singleLine = true,
            textStyle = TextStyle(color = Color.White, fontFamily = InterFontFamily, fontSize = 16.sp, fontWeight = FontWeight.Medium),
            cursorBrush = SolidColor(Color.White),
            keyboardOptions = KeyboardOptions(keyboardType = keyboard, autoCorrectEnabled = false),
            visualTransformation = if (hidden) PasswordVisualTransformation() else VisualTransformation.None,
            modifier = Modifier.weight(1f).semantics { contentDescription = label },
            decorationBox = { inner ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (value.isEmpty()) Words(label, 16, Color.White.copy(alpha = 0.38f), lines = 1)
                    inner()
                }
            },
        )
    }
}

@Composable
private fun BigButton(text: String, fill: Color, ink: Color, enabled: Boolean, modifier: Modifier, busy: Boolean = false, onClick: () -> Unit) {
    val press = remember { MutableInteractionSource() }
    Row(
        modifier
            .pressBounce(press)
            .height(56.dp)
            .clip(CircleShape)
            .background(fill)
            .clickable(interactionSource = press, indication = RemoteFocus, enabled = enabled, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        if (busy) {
            CircularProgressIndicator(Modifier.size(16.dp), color = ink, strokeWidth = 2.dp)
            Spacer(Modifier.width(8.dp))
        }
        Words(text, 16, ink, weight = FontWeight.Bold)
    }
}

// the line that says what to fix, from what the check ran into
private fun Throwable.checkReason(): Int = when (this) {
    is UnknownHostException -> R.string.proxy_check_not_found
    is ProxyRefusedException -> if (code == 407) R.string.proxy_check_login else R.string.proxy_check_failed
    is ConnectException, is SocketTimeoutException, is NoRouteToHostException -> R.string.proxy_check_no_answer
    else -> R.string.proxy_check_failed
}
