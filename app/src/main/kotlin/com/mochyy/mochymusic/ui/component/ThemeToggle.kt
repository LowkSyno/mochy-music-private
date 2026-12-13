// the light and dark switch: a glass pill with a lens that slides between a small sun and a small moon, squeezing round as it moves while the moon inside it is eclipsed and comes out the other side as the sun, and the screen it changes washes over from where it sits

package com.mochyy.mochymusic.ui.component

import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import android.view.View
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.ui.player.findActivity
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin

private val ToggleWidth = 124.dp
private val ToggleHeight = 56.dp
private val TogglePad = 5.dp

// how the lens settles after a drag lets go part way: unhurried, with a little give, like glass that has weight
private val LensSpring = spring<Float>(dampingRatio = 0.8f, stiffness = 110f)

// a full run from one end: eases in, drifts slowly through the eclipse so it can be seen, then carries on and
// presses a touch past the end before settling
private fun lensMotion(from: Float, to: Float): AnimationSpec<Float> =
    if (abs(to - from) < 0.9f) LensSpring
    else keyframes {
        durationMillis = 880
        fun at(p: Float) = from + (to - from) * p
        from at 0 using CubicBezierEasing(0.4f, 0f, 0.6f, 1f)
        at(0.45f) at 330 using LinearEasing
        at(0.57f) at 520 using CubicBezierEasing(0.3f, 0f, 0.25f, 1f)
        at(1.03f) at 760 using FastOutSlowInEasing
    }

/**
 * The light and dark switch. [light] is what the app is now; [onFlip] is called once the lens has been sent to the
 * other side, with where the switch sits in the window so the new theme can wash out from it.
 */
@Composable
fun ThemeToggle(
    light: Boolean,
    onFlip: (light: Boolean, origin: Offset) -> Unit,
    modifier: Modifier = Modifier,
) {
    // 0 is dark with the lens on the moon at the right, 1 is light with it on the sun at the left
    val t = remember { Animatable(if (light) 1f else 0f) }
    val scope = rememberCoroutineScope()
    val haptic = LocalHapticFeedback.current
    val flip by rememberUpdatedState(onFlip)
    val currentLight by rememberUpdatedState(light)
    var bounds by remember { mutableStateOf(Rect.Zero) }
    var dragging by remember { mutableStateOf(false) }

    // the app turned on its own, the phone going dark while following it: the lens goes along
    LaunchedEffect(light) {
        if (!dragging) { val to = if (light) 1f else 0f; t.animateTo(to, lensMotion(t.value, to)) }
    }

    fun commit(toLight: Boolean) {
        haptic.performHapticFeedback(if (toLight) HapticFeedbackType.ToggleOn else HapticFeedbackType.ToggleOff)
        scope.launch { val to = if (toLight) 1f else 0f; t.animateTo(to, lensMotion(t.value, to)) }
        if (toLight != currentLight) flip(toLight, bounds.center)
    }

    val label = if (light) "Light" else "Dark"
    Canvas(
        modifier = modifier
            .size(ToggleWidth, ToggleHeight)
            .onGloballyPositioned { bounds = it.boundsInWindow() }
            .semantics {
                role = Role.Switch
                contentDescription = "Light or dark"
                stateDescription = label
                toggleableState = ToggleableState(light)
                onClick { commit(!light); true }
            }
            .pointerInput(Unit) {
                detectTapGestures { commit(t.targetValue < 0.5f) }
            }
            .pointerInput(Unit) {
                // dragging the lens: it follows the finger, and lets go to whichever side it's nearer, or the side it was flung to
                var travel = 0f
                var lastDx = 0f
                detectHorizontalDragGestures(
                    onDragStart = {
                        dragging = true
                        travel = (size.width - TogglePad.toPx() * 2f) * 0.46f
                        lastDx = 0f
                    },
                    onDragEnd = {
                        dragging = false
                        val toLight = when {
                            lastDx < -6f -> true
                            lastDx > 6f -> false
                            else -> t.value >= 0.5f
                        }
                        commit(toLight)
                    },
                    onDragCancel = {
                        dragging = false
                        scope.launch { t.animateTo(if (currentLight) 1f else 0f, LensSpring) }
                    },
                ) { change, dx ->
                    change.consume()
                    lastDx = dx
                    // the sun is on the left, so moving left goes toward light
                    scope.launch { t.snapTo((t.value - dx / travel.coerceAtLeast(1f)).coerceIn(0f, 1f)) }
                }
            },
    ) {
        drawToggle(t.value)
    }
}

// the whole switch in one pass, every colour taken from where the lens is rather than from the theme so it moves without a jump when the page underneath turns
private fun DrawScope.drawToggle(raw: Float) {
    // the spring's overshoot never carries the lens out of the pill, it presses it a little flatter against the end instead
    val t = raw.coerceIn(0f, 1f)
    val press = (max(raw - 1f, -raw)).coerceIn(0f, 0.2f)
    // the glass stays dark through the eclipse and only clears to silver once the sun is coming out
    val lit = smooth((t - 0.5f) / 0.42f)
    val pad = TogglePad.toPx()
    val h = size.height
    val w = size.width
    val track = RoundRect(0f, 0f, w, h, CornerRadius(h / 2f))

    // the pill: clear glass on the dark, frosted silver on the light, with a thin bevel
    val trackFill = lerp(Color.White.copy(alpha = 0.06f), Color.Black.copy(alpha = 0.045f), lit)
    val trackPath = Path().apply { addRoundRect(track) }
    drawPath(trackPath, trackFill)
    clipPath(trackPath) {
        // a little shade pooled at the top inside edge, the pill reads as pressed in
        drawRect(
            Brush.verticalGradient(
                0f to lerp(Color.Black.copy(alpha = 0.35f), Color.Black.copy(alpha = 0.07f), lit),
                0.45f to Color.Transparent,
            ),
        )
    }
    drawPath(
        trackPath,
        Brush.verticalGradient(
            0f to lerp(Color.White.copy(alpha = 0.20f), Color.Black.copy(alpha = 0.07f), lit),
            1f to lerp(Color.White.copy(alpha = 0.07f), Color.White.copy(alpha = 0.95f), lit),
        ),
        style = Stroke(width = 1.dp.toPx()),
    )

    // the lens: wide at either end, squeezed to a round drop in the middle of its run
    val innerH = h - pad * 2f
    val innerW = w - pad * 2f
    val restW = innerW * 0.54f
    val squeeze = 4f * t * (1f - t)
    val lensW = (restW + (innerH - restW) * squeeze) * (1f - press * 0.35f)
    val lensH = innerH * (1f + 0.03f * squeeze + press * 0.06f)
    val leftCx = pad + restW / 2f
    val rightCx = w - pad - restW / 2f
    val sunX = pad + innerW * 0.25f
    val moonX = w - pad - innerW * 0.25f
    val cx = rightCx + (leftCx - rightCx) * t
    val cy = h / 2f

    // the small sun and moon on the pill, fading as the lens comes over them
    val faint = lerp(Color.White.copy(alpha = 0.5f), Color.Black.copy(alpha = 0.38f), lit)
    val iconR = innerH * 0.13f
    // each one comes back only once the lens's edge has cleared it, so it never ghosts through the glass
    val clear = lensW / 2f + iconR * 1.4f
    val sunShown = ((abs(cx - sunX) - clear) / (restW * 0.22f)).coerceIn(0f, 1f)
    val moonShown = ((abs(cx - moonX) - clear) / (restW * 0.22f)).coerceIn(0f, 1f)
    if (sunShown > 0.01f) drawSmallSun(Offset(sunX, cy), iconR, faint.copy(alpha = faint.alpha * sunShown))
    if (moonShown > 0.01f) drawSmallMoon(Offset(moonX, cy), iconR, faint.copy(alpha = faint.alpha * moonShown))

    val lens = RoundRect(cx - lensW / 2f, cy - lensH / 2f, cx + lensW / 2f, cy + lensH / 2f, CornerRadius(lensH / 2f))
    val lensPath = Path().apply { addRoundRect(lens) }

    // its shadow, soft and a touch low, only round the outside so the glass stays clear
    clipPath(lensPath, clipOp = ClipOp.Difference) { drawIntoNative { canvas ->
        val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
            color = android.graphics.Color.TRANSPARENT
            setShadowLayer(7.dp.toPx(), 0f, 2.5.dp.toPx(), lerp(Color.Black.copy(alpha = 0.55f), Color.Black.copy(alpha = 0.16f), lit).toArgb())
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            canvas.drawRoundRect(lens.left, lens.top, lens.right, lens.bottom, lensH / 2f, lensH / 2f, paint)
        }
    } }

    // the glass body: clearer in the middle, brighter toward the rim, like a thick drop
    drawPath(
        lensPath,
        Brush.radialGradient(
            0f to lerp(Color.White.copy(alpha = 0.025f), Color.White.copy(alpha = 0.72f), lit),
            1f to lerp(Color.White.copy(alpha = 0.10f), Color.White.copy(alpha = 0.97f), lit),
            center = Offset(cx, cy),
            radius = max(lensW, lensH) * 0.62f,
        ),
    )
    // a warm glow behind the eclipse, strongest halfway
    val glow = squeeze * squeeze
    if (glow > 0.02f) {
        clipPath(lensPath) {
            drawCircle(
                Brush.radialGradient(
                    0f to Color(0xFFFFE3B3).copy(alpha = 0.55f * glow),
                    1f to Color.Transparent,
                    center = Offset(cx, cy),
                    radius = innerH * 0.62f,
                ),
                radius = innerH * 0.62f,
                center = Offset(cx, cy),
            )
        }
    }
    // the sheen across its top
    clipPath(lensPath) {
        drawOval(
            Brush.verticalGradient(
                0f to Color.White.copy(alpha = mix(0.14f, 0.9f, lit)),
                1f to Color.Transparent,
                startY = lens.top,
                endY = lens.top + lensH * 0.5f,
            ),
            topLeft = Offset(lens.left + lensW * 0.14f, lens.top + lensH * 0.04f),
            size = Size(lensW * 0.72f, lensH * 0.42f),
        )
    }
    // the thick rim: lit top left and bottom right, the way light runs round a lens
    drawPath(
        lensPath,
        Brush.linearGradient(
            0f to Color.White.copy(alpha = 0.9f),
            0.35f to Color.White.copy(alpha = mix(0.22f, 0.5f, lit)),
            0.7f to lerp(Color.White.copy(alpha = 0.12f), Color.Black.copy(alpha = 0.10f), lit),
            1f to Color.White.copy(alpha = 0.7f),
            start = Offset(lens.left, lens.top),
            end = Offset(lens.right, lens.bottom),
        ),
        style = Stroke(width = 2.2.dp.toPx()),
    )
    // and the inner edge of the glass, a thinner line a little way in
    val inset = 3.2.dp.toPx()
    drawRoundRect(
        color = lerp(Color.White.copy(alpha = 0.16f), Color.Black.copy(alpha = 0.06f), lit),
        topLeft = Offset(lens.left + inset, lens.top + inset),
        size = Size(lensW - inset * 2f, lensH - inset * 2f),
        cornerRadius = CornerRadius((lensH - inset * 2f) / 2f),
        style = Stroke(width = 0.8.dp.toPx()),
    )

    // the moon becoming the sun
    drawCelestial(Offset(cx, cy), innerH * 0.21f, t, lit)
}

private inline fun DrawScope.drawIntoNative(block: (android.graphics.Canvas) -> Unit) {
    drawContext.canvas.nativeCanvas.let(block)
}

// crescent at 0, a thin eclipse ring halfway, a dark sun with its rays at 1
private fun DrawScope.drawCelestial(center: Offset, r: Float, t: Float, lit: Float) {
    // white on the dark glass, turning dark only once the glass has mostly cleared
    val ink = lerp(Color.White, Color(0xFF17171A), smooth((lit - 0.3f) / 0.35f))
    if (t <= 0.56f) {
        // the shadow disc slides over the moon until only its rim is left lit, and holds there a moment
        val a = smooth(t / 0.45f)
        val shadowR = r * 0.88f
        val shadow = Offset(center.x + r * 0.62f * (1f - a), center.y - r * 0.42f * (1f - a))
        drawContext.canvas.saveLayer(Rect(center, r * 1.2f), androidx.compose.ui.graphics.Paint())
        drawCircle(ink, r, center)
        drawCircle(Color.Black, shadowR, shadow, blendMode = BlendMode.Clear)
        drawContext.canvas.restore()
        if (a > 0.6f) {
            // the corona, coming up as the eclipse closes
            val k = (a - 0.6f) / 0.4f
            drawCircle(ink.copy(alpha = 0.22f * k), r * 1.18f, center, style = Stroke(width = r * 0.10f))
        }
    } else {
        // the ring tightens and fills to the sun's dark face, the rays turning out from it
        val b = smooth((t - 0.56f) / 0.4f)
        val outer = r * (1f - 0.30f * b)
        val hole = r * 0.88f * (1f - b)
        drawContext.canvas.saveLayer(Rect(center, r * 1.2f), androidx.compose.ui.graphics.Paint())
        drawCircle(ink, outer, center)
        if (hole > r * 0.1f) drawCircle(Color.Black, hole, center, blendMode = BlendMode.Clear)
        drawContext.canvas.restore()
        if (b > 0.05f) {
            val inner = outer + r * 0.24f
            val length = r * 0.32f * b
            rotate(degrees = 45f * (1f - b), pivot = center) {
                for (i in 0 until 8) {
                    val angle = (i * PI / 4).toFloat()
                    val dx = cos(angle)
                    val dy = sin(angle)
                    drawLine(
                        color = ink.copy(alpha = b),
                        start = Offset(center.x + dx * inner, center.y + dy * inner),
                        end = Offset(center.x + dx * (inner + length), center.y + dy * (inner + length)),
                        strokeWidth = r * 0.17f,
                        cap = StrokeCap.Round,
                    )
                }
            }
        }
    }
}

// the faint outlined sun on the pill
private fun DrawScope.drawSmallSun(center: Offset, r: Float, color: Color) {
    val stroke = r * 0.22f
    drawCircle(color, r * 0.55f, center, style = Stroke(width = stroke))
    for (i in 0 until 8) {
        val angle = (i * PI / 4).toFloat()
        val dx = cos(angle)
        val dy = sin(angle)
        drawLine(
            color = color,
            start = Offset(center.x + dx * r * 0.95f, center.y + dy * r * 0.95f),
            end = Offset(center.x + dx * r * 1.3f, center.y + dy * r * 1.3f),
            strokeWidth = stroke,
            cap = StrokeCap.Round,
        )
    }
}

// the faint outlined crescent on the pill
private fun DrawScope.drawSmallMoon(center: Offset, r: Float, color: Color) {
    val outer = Path().apply { addOval(Rect(center, r * 1.05f)) }
    val bite = Path().apply { addOval(Rect(Offset(center.x + r * 0.55f, center.y - r * 0.45f), r * 0.9f)) }
    val crescent = Path().apply { op(outer, bite, androidx.compose.ui.graphics.PathOperation.Difference) }
    drawPath(crescent, color, style = Stroke(width = r * 0.22f))
}

private fun mix(a: Float, b: Float, t: Float) = a + (b - a) * t

private fun smooth(x: Float): Float {
    val c = x.coerceIn(0f, 1f)
    return c * c * (3f - 2f * c)
}

/**
 * The wash between themes: a picture of the screen taken just before it turns, laid over the new one and opened out
 * in a soft circle from the switch, so the light (or the dark) spreads from where it was flipped.
 */
object ThemeSwitch {
    internal var shot by mutableStateOf<ImageBitmap?>(null)
        private set
    internal var origin by mutableStateOf(Offset.Zero)
        private set
    internal var stamp by mutableIntStateOf(0)
        private set
    private var raw: Bitmap? = null

    /** takes the picture, then runs [apply] to turn the theme under it; without a picture it just turns */
    fun flip(view: View, from: Offset, apply: () -> Unit) {
        val window = view.context.findActivity()?.window
        val root = view.rootView
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || window == null || root.width <= 0 || root.height <= 0 || shot != null) {
            apply()
            return
        }
        val bitmap = runCatching { Bitmap.createBitmap(root.width, root.height, Bitmap.Config.ARGB_8888) }.getOrNull()
        if (bitmap == null) {
            apply()
            return
        }
        runCatching {
            PixelCopy.request(window, bitmap, { result ->
                if (result == PixelCopy.SUCCESS) {
                    raw = bitmap
                    shot = bitmap.asImageBitmap()
                    origin = from
                    stamp++
                } else {
                    bitmap.recycle()
                }
                apply()
            }, Handler(Looper.getMainLooper()))
        }.onFailure {
            bitmap.recycle()
            apply()
        }
    }

    internal fun done() {
        shot = null
        raw?.recycle()
        raw = null
    }
}

// mochy's soft ease out, quick to start and long to settle
private val WashEasing = CubicBezierEasing(0.22f, 0.8f, 0.24f, 1f)

/** sits over the whole app and plays the wash when the theme is flipped */
@Composable
fun ThemeSwitchOverlay() {
    val shot = ThemeSwitch.shot ?: return
    val stamp = ThemeSwitch.stamp
    val origin = ThemeSwitch.origin
    val progress = remember(stamp) { Animatable(0f) }
    LaunchedEffect(stamp) {
        progress.animateTo(1f, tween(durationMillis = 760, easing = WashEasing))
        ThemeSwitch.done()
    }
    Canvas(
        Modifier
            .fillMaxSize()
            // the circle punches through the picture, so it needs its own layer to punch through
            .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen },
    ) {
        drawImage(shot)
        val far = hypot(max(origin.x, size.width - origin.x), max(origin.y, size.height - origin.y))
        val feather = 110.dp.toPx()
        // starts already past the switch, so its old picture never sits over the live one
        val start = 64.dp.toPx()
        val radius = start + (far + feather - start) * progress.value
        val solid = (radius - feather).coerceAtLeast(0f)
        drawCircle(
            brush = Brush.radialGradient(
                0f to Color.Black,
                (solid / radius).coerceIn(0f, 0.999f) to Color.Black,
                1f to Color.Transparent,
                center = origin,
                radius = radius,
            ),
            radius = radius,
            center = origin,
            blendMode = BlendMode.DstOut,
        )
    }
}

/** the switch, wired: flips the app with the wash from wherever it sits */
@Composable
fun AppThemeToggle(light: Boolean, onSet: (Boolean) -> Unit, modifier: Modifier = Modifier) {
    val view = LocalView.current
    ThemeToggle(
        light = light,
        onFlip = { toLight, origin -> ThemeSwitch.flip(view, origin) { onSet(toLight) } },
        modifier = modifier,
    )
}
