// ShakeToReport.kt
// shake the phone while the app is open and a "report a bug" sheet rises: type what happened and send it,
// with the phone, app version and recent errors attached so it can actually be fixed

package com.mochyy.mochymusic.report

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.ShakeToReportKey
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.audiolab.LabToggleRow
import com.mochyy.mochymusic.ui.screens.friends.RisingSheet
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.launch
import kotlin.math.sqrt

/** opens the same sheet from a button */
object ReportButton {
    internal var asked by mutableStateOf(false)
    fun open() { asked = true }
}

/** listens for a shake while the app is on screen, and opens the report sheet when it gets one */
@Composable
fun ShakeToReportHost() {
    val context = LocalContext.current
    val haptics = LocalHapticFeedback.current
    val (enabled) = rememberPreference(ShakeToReportKey, defaultValue = true)
    var open by remember { mutableStateOf(false) }
    val currentOpen by rememberUpdatedState(open)

    if (enabled) {
        // only while the app is in front: the sensor is let go the moment it isn't, so it costs no battery in the background
        LifecycleResumeEffect(Unit) {
            val manager = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
            val sensor = manager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
            val main = Handler(Looper.getMainLooper())
            val detector = ShakeDetector {
                main.post {
                    if (!currentOpen) {
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        open = true
                    }
                }
            }
            // the readings arrive on a thread of their own, so the main thread never stops drawing to look at them
            if (sensor != null) manager.registerListener(detector, sensor, SensorManager.SENSOR_DELAY_UI, ShakeSensorThread.handler)
            onPauseOrDispose { manager?.unregisterListener(detector) }
        }
    }
    if (open || ReportButton.asked) ReportSheet {
        open = false
        ReportButton.asked = false
    }
}

// one quiet background thread for the accelerometer, started the first time it's needed
private object ShakeSensorThread {
    val handler: Handler by lazy {
        val thread = HandlerThread("MochyShake", android.os.Process.THREAD_PRIORITY_BACKGROUND).apply { start() }
        Handler(thread.looper)
    }
}

/** three hard jolts within a second is a shake; walking, a bus or a phone dropped on a bed isn't */
private class ShakeDetector(private val onShake: () -> Unit) : SensorEventListener {
    private val jolts = ArrayDeque<Long>()
    private var lastShake = 0L

    override fun onSensorChanged(event: SensorEvent) {
        val x = event.values[0]
        val y = event.values[1]
        val z = event.values[2]
        val g = sqrt(x * x + y * y + z * z) / SensorManager.GRAVITY_EARTH
        if (g < 2.6f) return
        val now = System.currentTimeMillis()
        // one jolt is a single spike, so readings close together count once
        if (jolts.isNotEmpty() && now - jolts.last() < 120) return
        jolts.addLast(now)
        while (jolts.isNotEmpty() && now - jolts.first() > 1_000) jolts.removeFirst()
        if (jolts.size >= 3 && now - lastShake > 4_000) {
            lastShake = now
            jolts.clear()
            onShake()
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}

@Composable
private fun ReportSheet(onDismiss: () -> Unit) {
    val context = LocalContext.current
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val (_, setEnabled) = rememberPreference(ShakeToReportKey, defaultValue = true)
    var message by remember { mutableStateOf("") }
    var withLog by remember { mutableStateOf(true) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val canSend = remember { BugReports.canSend() }
    val ready = message.isNotBlank() && !busy

    RisingSheet(onDismiss) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 14.dp, bottom = 12.dp)) {
            Box(Modifier.size(38.dp).clip(CircleShape).background(Color(0xFFFF5DA2).copy(alpha = 0.18f)), contentAlignment = Alignment.Center) {
                Icon(painterResource(R.drawable.bug_report), contentDescription = null, tint = Color(0xFFFF8FC0), modifier = Modifier.size(20.dp))
            }
            Spacer(Modifier.width(12.dp))
            Column {
                Text("Report a bug", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 20.sp)
                Text("You shook your phone. Tell us what went wrong", color = Color.White.copy(alpha = 0.55f), fontSize = 12.sp)
            }
        }

        Box(
            Modifier
                .padding(horizontal = 4.dp)
                .fillMaxWidth()
                .heightIn(min = 110.dp)
                .clip(RoundedCornerShape(20.dp))
                .background(Color(0xFF2F2F2F))
                .padding(16.dp),
        ) {
            if (message.isEmpty()) {
                Text("What happened, and what were you doing right before?", color = Color.White.copy(alpha = 0.4f), fontSize = 15.sp)
            }
            BasicTextField(
                value = message,
                onValueChange = { message = it.take(2000); error = null },
                textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                cursorBrush = SolidColor(Color.White),
                modifier = Modifier.fillMaxWidth(),
            )
        }

        LabToggleRow(
            title = "Include app info",
            subtitle = "Phone model, app version and recent errors. Never passwords or accounts",
            checked = withLog,
            onCheckedChange = { withLog = it },
            modifier = Modifier.padding(top = 6.dp),
        )

        AnimatedVisibility(error != null) {
            Text(error.orEmpty(), color = Color(0xFFF23F43), fontSize = 13.sp, modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 4.dp))
        }

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(start = 4.dp, end = 4.dp, top = 12.dp)) {
            if (canSend) {
                SheetPill(if (busy) "Sending…" else "Send", primary = true, enabled = ready, modifier = Modifier.weight(1f)) {
                    busy = true
                    scope.launch {
                        val report = BugReport.build(context, message, withLog)
                        val failed = BugReports.send(report)
                        busy = false
                        if (failed == null) {
                            haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                            TopToaster.show("Thanks! Report sent 🙏", iconRes = R.drawable.bug_report)
                            onDismiss()
                        } else {
                            haptics.performHapticFeedback(HapticFeedbackType.Reject)
                            error = "$failed. You can share it instead."
                        }
                    }
                }
            }
            SheetPill("Share", primary = !canSend, enabled = ready, modifier = if (canSend) Modifier else Modifier.weight(1f)) {
                BugReports.share(context, BugReport.build(context, message, withLog))
                onDismiss()
            }
        }

        Text(
            "Turn off shake to report",
            color = Color.White.copy(alpha = 0.45f),
            fontSize = 13.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .padding(top = 10.dp)
                .fillMaxWidth()
                .clip(CircleShape)
                .clickable {
                    setEnabled(false)
                    TopToaster.show("Shake to report is off. Turn it back on in Settings → App behaviour", iconRes = R.drawable.bug_report, durationMs = 4500)
                    onDismiss()
                }
                .padding(vertical = 10.dp),
        )
    }
}

@Composable
private fun SheetPill(text: String, primary: Boolean, enabled: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    Box(
        modifier
            .pressBounce(interaction, pressedScale = 0.92f)
            .height(48.dp)
            .clip(CircleShape)
            .background(if (primary) Color.White.copy(alpha = if (enabled) 1f else 0.35f) else Color(0xFF2F2F2F))
            .clickable(interactionSource = interaction, indication = null, enabled = enabled) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onClick()
            }
            .padding(horizontal = 22.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text,
            color = if (primary) Color.Black else Color.White.copy(alpha = if (enabled) 1f else 0.5f),
            fontWeight = FontWeight.SemiBold,
            fontSize = 15.sp,
            fontFamily = FontFamily.Default,
        )
    }
}
