// AlbumPageExtras.kt

package com.mochyy.mochymusic.ui.screens.album

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.detail.detailFont
import com.mochyy.mochymusic.ui.player.styles.LocalStyleShowing
import com.mochyy.mochymusic.ui.player.styles.rememberLivePosition
import com.mochyy.mochymusic.ui.player.styles.rememberStyleLyrics
import com.mochyy.mochymusic.ui.player.styles.withLyricsOffset
import kotlinx.coroutines.launch
import java.io.File

// the album page's extras: the title as a logo or in a chosen font, the panel that sets it, and live lyrics sliding in from the side

/** what goes in the title's place, or null to keep the plain title */
fun albumTitleArt(title: String, look: AlbumLook?, playing: Boolean = true): (@Composable () -> Unit)? {
    if (look == null) return null
    return when (look.mode) {
        // an untouched plain title is the page's own, in the page's ink
        TitleMode.DEFAULT -> if (look.lettered) { { FontTitle(title, look, plain = true) } } else null
        TitleMode.FONT -> { { FontTitle(title, look) } }
        TitleMode.IMAGE -> look.imageFile?.let { path -> { PictureTitle(path, look, playing) } }
    }
}

/** the title as letters, filled the way the look says: plain, fading between two colours, an outline, or a light passing over */
@Composable
internal fun FontTitle(title: String, look: AlbumLook, plain: Boolean = false) {
    val ink = look.primary?.let { Color(it) } ?: Color.White
    val second = (look.titleColor2 ?: look.tertiary)?.let { Color(it) } ?: ink.copy(alpha = 0.45f)
    val glow = look.titleGlow.coerceIn(0f, 1f)
    val size = (if (plain) 24f else 34f) * look.size
    val base = if (plain) com.mochyy.mochymusic.ui.component.detail.PlaylistTitleStyle.detailFont() else androidx.compose.ui.text.TextStyle(
        fontFamily = ReFonts.family(look.font) ?: look.titleFont.family,
        fontWeight = ReFonts.weight(look.font),
    )
    val spacing = (if (plain) -0.06f else 0f) + look.titleSpacing * 0.16f
    val density = androidx.compose.ui.platform.LocalDensity.current
    val style = base.copy(
        fontSize = size.sp,
        lineHeight = (size * (if (plain) 1.16f else 1.08f) * look.titleLine).sp,
        textGeometricTransform = if (look.titleWide == 1f) null else androidx.compose.ui.text.style.TextGeometricTransform(scaleX = look.titleWide),
        letterSpacing = androidx.compose.ui.unit.TextUnit(spacing, androidx.compose.ui.unit.TextUnitType.Em),
        textAlign = look.titleSide.text,
        shadow = if (glow <= 0f) null else androidx.compose.ui.graphics.Shadow(
            (look.titleColor2?.let { Color(it) } ?: ink).copy(alpha = 0.9f * glow),
            blurRadius = with(density) { 26.dp.toPx() } * glow,
        ),
    ).let {
        when (look.titleFill) {
            TitleFill.PLAIN -> it.copy(color = ink)
            TitleFill.GRADIENT -> it.copy(brush = androidx.compose.ui.graphics.Brush.linearGradient(listOf(ink, second)))
            TitleFill.OUTLINE -> it.copy(
                color = ink,
                drawStyle = androidx.compose.ui.graphics.drawscope.Stroke(with(density) { 1.6.dp.toPx() }, join = androidx.compose.ui.graphics.StrokeJoin.Round),
            )
            TitleFill.SHINE -> it.copy(color = ink.copy(alpha = 0.72f))
        }
    }
    val words = if (look.titleCaps) title.uppercase() else title
    Box(Modifier.fillMaxWidth().titleMove(look.titleMove).titleTilt(look)) {
        // a hard shadow is the same letters again, a little down and to the right
        if (look.titleShadow > 0f) Text(
            text = words,
            style = style.copy(color = (look.titleColor2?.let { Color(it) } ?: Color.Black).copy(alpha = 0.9f), shadow = null, drawStyle = androidx.compose.ui.graphics.drawscope.Fill),
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.fillMaxWidth().clearAndSetSemantics { }.graphicsLayer {
                translationX = 6.dp.toPx() * look.titleShadow * look.size
                translationY = 6.dp.toPx() * look.titleShadow * look.size
            },
        )
        Text(
            text = words,
            style = style,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.fillMaxWidth().then(if (look.titleFill == TitleFill.SHINE) Modifier.titleShine() else Modifier),
        )
    }
}

/** something that stands in the title's place without being its letters or a picked logo, moved and tilted like they are */
@Composable
internal fun Modifier.titleWorn(look: AlbumLook): Modifier = titleMove(look.titleMove).titleTilt(look)

/** the title coming in as the page opens, or moving a little the whole time. smooth mode keeps it still */
@Composable
private fun Modifier.titleMove(move: TitleMove): Modifier {
    val (smooth) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SmoothModeKey, defaultValue = false)
    if (move == TitleMove.OFF || smooth) return this
    if (move == TitleMove.FLOAT || move == TitleMove.BREATHE) {
        val clock = com.mochyy.mochymusic.ui.component.detail.rememberDrawClock()
        return graphicsLayer {
            val t = clock.value
            if (move == TitleMove.FLOAT) {
                translationY = kotlin.math.sin(t * 1.5f) * 5.dp.toPx()
                rotationZ = kotlin.math.sin(t * 0.9f) * 0.8f
            } else {
                val zoom = 1f + 0.025f * kotlin.math.sin(t * 2.2f)
                scaleX = zoom
                scaleY = zoom
            }
        }
    }
    // once per visit: a title scrolled away and back is simply there
    var played by androidx.compose.runtime.saveable.rememberSaveable(move) { mutableStateOf(false) }
    val at = remember(move) { androidx.compose.animation.core.Animatable(if (played) 1f else 0f) }
    LaunchedEffect(move) {
        if (played) return@LaunchedEffect
        // lets the page finish opening first
        kotlinx.coroutines.delay(260)
        at.animateTo(1f, tween(if (move == TitleMove.REVEAL) 1100 else 850, easing = androidx.compose.animation.core.FastOutSlowInEasing))
        played = true
    }
    return when (move) {
        TitleMove.REVEAL -> drawWithContent {
            // the glow and a tilt reach past the letters, so only the side being uncovered is cut
            val room = 40.dp.toPx()
            clipRect(-room, -room, -room + (size.width + 2 * room) * at.value, size.height + room) { this@drawWithContent.drawContent() }
        }
        else -> graphicsLayer {
            val p = at.value
            alpha = p
            when (move) {
                TitleMove.RISE -> translationY = 46.dp.toPx() * (1f - p)
                TitleMove.ZOOM -> {
                    scaleX = 1.7f - 0.7f * p
                    scaleY = scaleX
                }
                else -> if (p < 0.99f) renderEffect = com.mochyy.mochymusic.ui.component.BlurEffectCache.get(24.dp.toPx() * (1f - p), android.graphics.Shader.TileMode.DECAL)
            }
        }
    }
}

private fun Modifier.titleTilt(look: AlbumLook): Modifier =
    if (look.titleTilt == 0f) this else graphicsLayer {
        rotationZ = look.titleTilt
        transformOrigin = androidx.compose.ui.graphics.TransformOrigin(look.titleSide.at, 0.5f)
    }

/** a light crossing the letters in about a second and a half, then a rest */
@Composable
private fun Modifier.titleShine(): Modifier {
    val clock = com.mochyy.mochymusic.ui.component.detail.rememberDrawClock()
    return graphicsLayer { compositingStrategy = androidx.compose.ui.graphics.CompositingStrategy.Offscreen }.drawWithContent {
        drawContent()
        val p = (clock.value % 4f) / 1.6f
        if (p < 1.3f) {
            val wide = size.width * 0.32f
            val x = -wide + (size.width + 2 * wide) * p / 1.3f
            drawRect(
                androidx.compose.ui.graphics.Brush.linearGradient(
                    listOf(Color.Transparent, Color.White, Color.Transparent),
                    androidx.compose.ui.geometry.Offset(x - wide, 0f),
                    androidx.compose.ui.geometry.Offset(x + wide, size.height * 0.5f),
                ),
                blendMode = androidx.compose.ui.graphics.BlendMode.SrcAtop,
            )
        }
    }
}

@Composable
internal fun PictureTitle(path: String, look: AlbumLook, playing: Boolean = true) {
    Box(Modifier.titleMove(look.titleMove)) {
        LogoMedia(path, look, height = 84.dp, playing = playing, sound = look.clipSound && look.logoKind == MediaKind.VIDEO)
    }
}

/**
 * the logo as the page draws it: at its own shape, [height] tall (times the title size), or framed into a cut-in strip
 * (see [AlbumLook.logoShape]) that zooms into the part of the clip picked in the editor's Frame
 */
@Composable
internal fun LogoMedia(path: String, look: AlbumLook, height: androidx.compose.ui.unit.Dp, modifier: Modifier = Modifier, playing: Boolean = true, sound: Boolean = false) {
    if (look.logoShape <= 0f) {
        ReMediaView(
            path = path,
            kind = look.logoKind,
            fill = false,
            playing = playing,
            sound = sound,
            alignment = look.titleSide.box,
            clipStartMs = look.logoClipStart,
            clipEndMs = look.logoClipEnd,
            modifier = modifier
                .titleTilt(look)
                .logoBlend(look.logoBlend)
                .fillMaxWidth()
                .height(height * look.size),
        )
        return
    }
    val fx = look.logoFocusX.coerceIn(0f, 1f)
    val fy = look.logoFocusY.coerceIn(0f, 1f)
    val zoom = look.logoZoom.coerceIn(1f, 4f)
    androidx.compose.foundation.layout.Box(
        modifier
            .fillMaxWidth()
            .wrapContentWidth(look.titleSide.column)
            .titleTilt(look)
            .logoBlend(look.logoBlend)
            .fillMaxWidth((look.logoWidth * look.size).coerceIn(0.25f, 1f))
            .aspectRatio(look.logoShape.coerceIn(0.5f, 8f))
            .clipToBounds(),
    ) {
        ReMediaView(
            path = path,
            kind = look.logoKind,
            fill = true,
            playing = playing,
            sound = sound,
            alignment = androidx.compose.ui.BiasAlignment(fx * 2f - 1f, fy * 2f - 1f),
            clipStartMs = look.logoClipStart,
            clipEndMs = look.logoClipEnd,
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    scaleX = zoom
                    scaleY = zoom
                    transformOrigin = androidx.compose.ui.graphics.TransformOrigin(fx, fy)
                },
        )
    }
}

/** draws a logo so its black or white drops out against whatever is under it */
internal fun Modifier.logoBlend(blend: LogoBlend): Modifier = when (blend) {
    LogoBlend.NONE -> this
    LogoBlend.DROP_BLACK -> graphicsLayer {
        compositingStrategy = androidx.compose.ui.graphics.CompositingStrategy.Offscreen
        blendMode = androidx.compose.ui.graphics.BlendMode.Screen
    }
    LogoBlend.DROP_WHITE -> graphicsLayer {
        compositingStrategy = androidx.compose.ui.graphics.CompositingStrategy.Offscreen
        blendMode = androidx.compose.ui.graphics.BlendMode.Multiply
    }
    LogoBlend.KEY_GREEN -> if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
        graphicsLayer { renderEffect = GreenKey.effect }
    } else this
}

/** true where the green screen cut-out works: it runs a small shader, which needs android 13 */
internal val greenKeyWorks: Boolean get() = android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU

// makes green-screen green see-through: the more a pixel's green outweighs its red and blue, the more it fades, and the
// green fringe left on the edges is pulled back toward grey so the cut-in doesn't glow green
@androidx.annotation.RequiresApi(android.os.Build.VERSION_CODES.TIRAMISU)
private object GreenKey {
    private const val Source = """
        uniform shader content;
        half4 main(float2 p) {
            half4 c = content.eval(p);
            if (c.a <= 0.0) return c;
            half3 rgb = c.rgb / c.a;
            half spill = rgb.g - max(rgb.r, rgb.b);
            half keep = 1.0 - smoothstep(0.10, 0.28, spill);
            rgb.g = min(rgb.g, max(rgb.r, rgb.b) + 0.04);
            half a = c.a * keep;
            return half4(rgb * a, a);
        }
    """
    val effect: androidx.compose.ui.graphics.RenderEffect by lazy {
        android.graphics.RenderEffect.createRuntimeShaderEffect(android.graphics.RuntimeShader(Source), "content").asComposeRenderEffect()
    }
}

/**
 * the album's title shrunk into a pill in the top bar, for once the big one has scrolled away: the logo (moving
 * ones keep moving) or the title in its font. null for the plain title, which the bar already doesn't need
 */
fun albumBarArt(title: String, look: AlbumLook?): (@Composable () -> Unit)? {
    if (look == null) return null
    return when (look.mode) {
        TitleMode.DEFAULT -> null
        TitleMode.FONT -> { {
            Text(
                text = title,
                fontFamily = ReFonts.family(look.font) ?: look.titleFont.family,
                fontWeight = ReFonts.weight(look.font),
                fontSize = 15.sp,
                color = look.primary?.let { Color(it) } ?: Color.White,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        } }
        TitleMode.IMAGE -> look.imageFile?.let { path -> {
            ReMediaView(
                path = path,
                kind = look.logoKind,
                fill = false,
                sound = false,
                alignment = Alignment.Center,
                clipStartMs = look.logoClipStart,
                clipEndMs = look.logoClipEnd,
                modifier = Modifier.logoBlend(look.logoBlend).width(118.dp).height(24.dp),
            )
        } }
    }
}

// ---- the customize panel ----------------------------------------------------------------

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AlbumCustomizeSheet(albumId: String, title: String, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val looks by AlbumLooks.all.collectAsState()
    val look = looks[albumId] ?: AlbumLook()
    // every change shows on the page behind at once
    val apply: (AlbumLook) -> Unit = { AlbumLooks.set(context, albumId, it.takeIf { new -> new != AlbumLook() }) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) scope.launch {
            AlbumLooks.keepPicture(context, albumId, uri)?.let { path -> apply(look.copy(mode = TitleMode.IMAGE, imageFile = path)) }
        }
    }
    val pickPicture = { picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Color(0xFF161616),
        contentColor = Color.White,
    ) {
        Column(Modifier.padding(horizontal = 20.dp).padding(bottom = 24.dp)) {
            Text(stringResource(R.string.album_customize_title), fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Text(title, fontSize = 13.sp, color = Color.White.copy(alpha = 0.6f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Spacer(Modifier.height(16.dp))

            // what the title is: plain, lettered, or a picture
            Segmented(
                options = listOf(
                    stringResource(R.string.album_customize_default),
                    stringResource(R.string.album_customize_font),
                    stringResource(R.string.album_customize_image),
                ),
                selected = look.mode.ordinal,
                onSelect = { index ->
                    val mode = TitleMode.entries[index]
                    if (mode == TitleMode.IMAGE && look.imageFile == null) pickPicture() else apply(look.copy(mode = mode))
                },
            )
            Spacer(Modifier.height(14.dp))

            // a preview on the page's own dark ground
            Box(
                contentAlignment = Alignment.CenterStart,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 96.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Color.Black)
                    .border(1.dp, Color.White.copy(alpha = 0.08f), RoundedCornerShape(14.dp))
                    .padding(16.dp),
            ) {
                val art = albumTitleArt(title, look)
                if (art != null) art() else Text(title, fontSize = 28.sp, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            Spacer(Modifier.height(14.dp))

            when (look.mode) {
                TitleMode.FONT -> LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(TitleFont.entries.toList()) { font ->
                        val picked = font == look.titleFont
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier
                                .clip(RoundedCornerShape(12.dp))
                                .background(Color.White.copy(alpha = if (picked) 0.18f else 0.06f))
                                .border(1.dp, Color.White.copy(alpha = if (picked) 0.5f else 0.08f), RoundedCornerShape(12.dp))
                                .clickable { apply(look.copy(font = font.name)) }
                                .padding(horizontal = 14.dp, vertical = 10.dp),
                        ) {
                            Text("Aa", fontFamily = font.family, fontWeight = font.weight, fontSize = 22.sp)
                            Text(font.label, fontSize = 11.sp, color = Color.White.copy(alpha = 0.7f))
                        }
                    }
                }
                TitleMode.IMAGE -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PillButton(stringResource(R.string.album_customize_change), onClick = pickPicture)
                    PillButton(stringResource(R.string.album_customize_remove)) {
                        apply(look.copy(mode = TitleMode.DEFAULT, imageFile = null))
                    }
                }
                TitleMode.DEFAULT -> Unit
            }

            if (look.mode != TitleMode.DEFAULT) {
                Spacer(Modifier.height(14.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.album_customize_size), fontSize = 14.sp, modifier = Modifier.weight(1f))
                    Text("${(look.size * 100).toInt()}%", fontSize = 13.sp, color = Color.White.copy(alpha = 0.6f))
                }
                Slider(
                    value = look.size,
                    onValueChange = { apply(look.copy(size = it)) },
                    valueRange = 0.5f..2f,
                    colors = SliderDefaults.colors(
                        thumbColor = Color.White,
                        activeTrackColor = Color.White,
                        inactiveTrackColor = Color.White.copy(alpha = 0.18f),
                    ),
                )
            }

            Spacer(Modifier.height(10.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = stringResource(R.string.album_customize_reset),
                    color = Color(0xFFFF6B6B),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(RoundedCornerShape(50))
                        .clickable { AlbumLooks.set(context, albumId, null) }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                )
                Spacer(Modifier.weight(1f))
                PillButton(stringResource(R.string.album_customize_done), filled = true, onClick = onDismiss)
            }
        }
    }
}

@Composable
private fun Segmented(options: List<String>, selected: Int, onSelect: (Int) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(Color.White.copy(alpha = 0.06f))
            .padding(3.dp),
    ) {
        options.forEachIndexed { index, label ->
            val on = index == selected
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (on) Color.White.copy(alpha = 0.16f) else Color.Transparent)
                    .clickable { onSelect(index) }
                    .padding(vertical = 9.dp),
            ) {
                Text(label, fontSize = 13.sp, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal)
            }
        }
    }
}

@Composable
private fun PillButton(text: String, filled: Boolean = false, onClick: () -> Unit) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(if (filled) Color.White else Color.White.copy(alpha = 0.1f))
            .clickable(onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 9.dp),
    ) {
        Text(text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = if (filled) Color.Black else Color.White)
    }
}

// ---- the lyrics panel -------------------------------------------------------------------

/**
 * the playing song's lyrics sliding in from the right over the album page: the line being sung bright, the rest dim,
 * following along on its own; tapping a line jumps the song there
 */
@Composable
fun BoxScope.AlbumLyricsPanel(open: Boolean, onClose: () -> Unit) {
    AnimatedVisibility(
        visible = open,
        enter = fadeIn(tween(200)),
        exit = fadeOut(tween(200)),
        modifier = Modifier.matchParentSize(),
    ) {
        // a tap on the dimmed page beside the panel closes it
        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.35f))
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onClose),
        )
    }
    AnimatedVisibility(
        visible = open,
        enter = slideInHorizontally(tween(320)) { it } + fadeIn(tween(200)),
        exit = slideOutHorizontally(tween(260)) { it } + fadeOut(tween(200)),
        modifier = Modifier.align(Alignment.CenterEnd),
    ) {
        val bars = WindowInsets.systemBars.asPaddingValues()
        Column(
            Modifier
                .fillMaxHeight()
                .fillMaxWidth(0.88f)
                .clip(RoundedCornerShape(topStart = 26.dp, bottomStart = 26.dp))
                .background(Color(0xF2121212))
                .border(1.dp, Color.White.copy(alpha = 0.06f), RoundedCornerShape(topStart = 26.dp, bottomStart = 26.dp))
                // the panel takes its own taps, so they don't close it
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {}
                .padding(top = bars.calculateTopPadding() + 12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 20.dp)) {
                Text(stringResource(R.string.album_lyrics_panel), fontSize = 18.sp, fontWeight = FontWeight.Bold, color = Color.White, modifier = Modifier.weight(1f))
                Icon(
                    painter = painterResource(R.drawable.close),
                    contentDescription = null,
                    tint = Color.White.copy(alpha = 0.8f),
                    modifier = Modifier
                        .size(36.dp)
                        .clip(RoundedCornerShape(50))
                        .clickable(onClick = onClose)
                        .padding(8.dp),
                )
            }
            // the lyrics clock only ticks while the panel is open
            CompositionLocalProvider(LocalStyleShowing provides { open }) {
                LiveLyricsList(bottom = bars.calculateBottomPadding())
            }
        }
    }
}

@Composable
private fun LiveLyricsList(bottom: androidx.compose.ui.unit.Dp) {
    val connection = LocalPlayerConnection.current
    val lyrics = rememberStyleLyrics(readings = true)
    val position = rememberLivePosition(animated = true).withLyricsOffset()
    val lines = lyrics.lines
    if (lines.isEmpty()) {
        Text(
            stringResource(R.string.album_lyrics_none),
            color = Color.White.copy(alpha = 0.5f),
            fontSize = 15.sp,
            modifier = Modifier.padding(20.dp),
        )
        return
    }
    // only changes when a new line starts, though the clock moves every frame
    val current by remember(lines, position) {
        derivedStateOf {
            val now = position.positionMs()
            lines.indexOfLast { it.time <= now }
        }
    }
    val listState = rememberLazyListState()
    LaunchedEffect(current) {
        if (current >= 0) listState.animateScrollToItem((current - 1).coerceAtLeast(0))
    }
    LazyColumn(
        state = listState,
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 16.dp, bottom = bottom + 200.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        itemsIndexed(lines, key = { index, line -> "${index}_${line.time}" }) { index, line ->
            val sung = index == current
            val alpha by animateFloatAsState(
                targetValue = when {
                    sung -> 1f
                    index < current -> 0.28f
                    else -> 0.42f
                },
                animationSpec = tween(300),
                label = "lyricLine",
            )
            Text(
                text = line.text,
                color = Color.White,
                fontSize = 24.sp,
                lineHeight = 28.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .fillMaxWidth()
                    .graphicsLayer {
                        this.alpha = alpha
                        // the sung line leans in a touch
                        val grow = if (sung) 1.02f else 1f
                        scaleX = grow
                        scaleY = grow
                        transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0f, 0.5f)
                    }
                    .clip(RoundedCornerShape(8.dp))
                    .clickable { connection?.player?.seekTo(line.time) },
            )
        }
    }
}
