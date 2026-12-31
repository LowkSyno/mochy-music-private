// SearchDesign.kt

package com.mochyy.mochymusic.ui.screens.search

import androidx.compose.animation.core.tween as loopTween
import com.mochyy.mochymusic.ui.theme.Ink
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.runtime.mutableStateMapOf
import com.mochyy.mochymusic.ui.component.BarGlass
import com.mochyy.mochymusic.ui.component.RevealSeenState
import com.mochyy.mochymusic.ui.motion.MotionGroup
import com.mochyy.mochymusic.ui.motion.tween
import com.mochyy.mochymusic.ui.overlay.overlayEdge
import com.mochyy.mochymusic.ui.theme.squarable
import com.mochyy.mochymusic.ui.utils.MochyMotion
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.FlatBarScrimAlpha
import com.mochyy.mochymusic.ui.component.lookCover
import com.mochyy.mochymusic.ui.component.rememberProgressiveBlur
import com.mochyy.mochymusic.ui.component.GlassState
import com.mochyy.mochymusic.ui.component.LocalPlayerBottomSheetState
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.LookTheme
import com.mochyy.mochymusic.ui.theme.LightUi
import com.mochyy.mochymusic.ui.theme.Paper
import com.mochyy.mochymusic.ui.theme.themed
import androidx.compose.runtime.ReadOnlyComposable
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.ui.component.containerTransformSource
import com.mochyy.mochymusic.ui.utils.stableStatusBars
import com.mochyy.mochymusic.ui.component.RemoteFocus

val SearchHorizontalPadding: Dp get() = if (simpleSearchSides) 18.dp else 24.dp
/** the simple search is drawn closer to the screen's edges */
internal var simpleSearchSides by mutableStateOf(false)

val SearchFieldHeight = 48.dp

val AvatarSize = 36.dp

val SearchTitleBlockHeight = 62.dp

val SearchTopClearance = 18.dp

// search, library and the settings header share these, each one turned over while the page is drawn light (ThemedUi), and as made everywhere else
object SearchColors {
    val Field: Color @Composable @ReadOnlyComposable get() = LookTheme.cardFill(themed(onCalm(0.07f) ?: Color(0xFF141416), Color.White))
    val FieldFocused: Color @Composable @ReadOnlyComposable get() = LookTheme.cardFill(themed(onCalm(0.11f) ?: Color(0xFF1E1E21), Color.White))
    val Tile: Color @Composable @ReadOnlyComposable get() = LookTheme.cardFill(themed(onCalm(0.07f) ?: Color(0xFF121214), Color.White))
    val TileHigh: Color @Composable @ReadOnlyComposable get() = LookTheme.cardFill(themed(onCalm(0.12f) ?: Color(0xFF1C1C1F), Color(0xFFEDEDF1)))
    val Divider: Color @Composable @ReadOnlyComposable get() = LookTheme.line ?: themed(Color(0xFF232326), Color(0xFFDCDCE1))
    val Primary: Color @Composable @ReadOnlyComposable get() = LookTheme.ink ?: themed(Color.White, LightUi.Ink)
    val Secondary: Color @Composable @ReadOnlyComposable get() = LookTheme.muted ?: themed(Color(0xFF9A9AA0), LightUi.Muted)
    val Placeholder: Color @Composable @ReadOnlyComposable get() = LookTheme.muted ?: themed(Color(0xFF77777D), Color(0xFF9A9AA2))

    // on the simple look's coloured page the greys are see-through, so its colour stays in them
    @Composable
    @ReadOnlyComposable
    private fun onCalm(alpha: Float): Color? = com.mochyy.mochymusic.ui.theme.LocalCalmPaper.current?.let { Color.White.copy(alpha = alpha) }

    @Composable
    @ReadOnlyComposable
    fun page(pureBlack: Boolean): Color = LookTheme.background ?: Paper
}

val SearchCollapseEasing = CubicBezierEasing(0.57f, 0.53f, 0f, 1f)

const val SearchCollapseDurationMs = 900

// same latch and settle collapse as the lazy list version but for a plain scroll state like the settings screens, crossing the threshold flips a target that always eases all the way to 0 or 1 so the morph finishes smoothly even after the finger lifts
@Composable
fun rememberScrollCollapseProgress(
    scrollState: androidx.compose.foundation.ScrollState,
    enterDp: Dp = 24.dp,
    exitDp: Dp = 6.dp,
): State<Float> {
    val density = LocalDensity.current
    val enterPx = with(density) { enterDp.toPx() }
    val exitPx = with(density) { exitDp.toPx() }
    val latch = remember(scrollState) { booleanArrayOf(false) }
    val collapsed by remember(scrollState, enterPx, exitPx) {
        derivedStateOf {
            val offset = scrollState.value.toFloat()
            val next = when {
                offset > enterPx -> true
                offset < exitPx -> false
                else -> latch[0]
            }
            latch[0] = next
            next
        }
    }
    return animateFloatAsState(
        targetValue = if (collapsed) 1f else 0f,
        animationSpec = com.mochyy.mochymusic.ui.utils.MochyMotion.Header,
        label = "scrollCollapse",
    )
}

@Composable
fun rememberCollapseProgress(listState: LazyListState): State<Float> {
    val density = LocalDensity.current
    val enterPx = with(density) { 24.dp.toPx() }
    val exitPx = with(density) { 6.dp.toPx() }
    val latch = remember(listState) { booleanArrayOf(false) }
    val collapsed by remember(listState, enterPx, exitPx) {
        derivedStateOf {
            val offset = listState.firstVisibleItemScrollOffset.toFloat()
            val next = when {
                listState.firstVisibleItemIndex > 0 -> true
                offset > enterPx -> true
                offset < exitPx -> false
                else -> latch[0]
            }
            latch[0] = next
            next
        }
    }
    return animateFloatAsState(
        targetValue = if (collapsed) 1f else 0f,
        animationSpec = com.mochyy.mochymusic.ui.utils.MochyMotion.Header,
        label = "searchCollapse",
    )
}

@Composable
fun searchTopBarHeight(
    withTitle: Boolean = true,
    extra: Dp = 0.dp,
    titleBlockHeight: Dp = SearchTitleBlockHeight,
): Dp {
    val statusBar = WindowInsets.stableStatusBars.asPaddingValues().calculateTopPadding()
    val showTitle = withTitle && !LookTheme.hideTopBar
    return statusBar + SearchTopClearance +
        (if (showTitle) titleBlockHeight else 0.dp) +
        SearchFieldHeight + extra + 32.dp
}

/** Tight top clearance directly beneath the collapsed search pill so suggestions & recommendations sit fixed at the top. */
@Composable
fun searchActiveTopPadding(): Dp {
    val statusBar = WindowInsets.stableStatusBars.asPaddingValues().calculateTopPadding()
    return statusBar + SearchTopClearance + SearchFieldHeight + 12.dp
}

@Composable
fun SearchGlassTopBar(
    glassState: GlassState,
    progressProvider: () -> Float,
    pureBlack: Boolean,
    title: String?,

    blurActive: Boolean = true,
    modifier: Modifier = Modifier,
    trailing: (@Composable () -> Unit)? = null,

    /** Small line under the title, e.g. "All songs on your library listed here." */
    subtitle: String? = null,

    // overrides what renders inside the title block like a logo mark while keeping the same collapse fade, scale, translate and blur as the plain title, the title must still be non null to reserve the height and the subtitle is ignored when this is set
    titleContent: (@Composable () -> Unit)? = null,

    // height of the title block, the search tab's title only height by default and library screens pass a taller one for their subtitle line, it's the distance the block travels as it collapses so it must match what's rendered or the search field lands in the wrong place at rest
    titleBlockHeight: Dp = SearchTitleBlockHeight,

    below: (@Composable () -> Unit)? = null,
    field: @Composable () -> Unit,
) {
    val effectiveTitle = if (LookTheme.hideTopBar) null else title
    val statusBar = WindowInsets.stableStatusBars.asPaddingValues().calculateTopPadding()
    val pageColor = SearchColors.page(pureBlack)
    val density = LocalDensity.current
    val titleTravelPx = with(density) { titleBlockHeight.toPx() }

    val avatarReservePx = with(density) { (AvatarSize + 12.dp).toPx() }
    val avatarDropPx = with(density) { (SearchFieldHeight / 2 - titleBlockHeight / 2).toPx() }

    val obscured = com.mochyy.mochymusic.LocalAppContentObscured.current
    Box(modifier = modifier.fillMaxWidth()) {

        val showGlass by remember(progressProvider) { derivedStateOf { progressProvider() > 0.01f } }
        if (showGlass && blurActive) {
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .graphicsLayer {
                        if (effectiveTitle != null) translationY = -progressProvider().coerceIn(0f, 1f) * titleTravelPx
                    }
            ) {
                BarGlass(
                    state = glassState,
                    progress = progressProvider,
                    maxBlurRadius = 42f,
                    page = pageColor,
                    obscured = { obscured.value },
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
        // a flat bar only when there's glass under it, without blur the fade is all that keeps the title readable
        val flatBar = blurActive && !rememberProgressiveBlur()
        if (showGlass) {
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .graphicsLayer {
                        if (effectiveTitle != null) translationY = -progressProvider().coerceIn(0f, 1f) * titleTravelPx
                    }
                    .drawWithCache {
                        // build the scrim brush once per size/theme and modulate its alpha while scrolling
                        val boost = if (blurActive) 1f else 1.12f
                        val grad = Brush.verticalGradient(
                            0f to pageColor.copy(alpha = (0.95f * boost).coerceAtMost(1f)),
                            0.45f to pageColor.copy(alpha = (0.72f * boost).coerceAtMost(1f)),
                            0.78f to pageColor.copy(alpha = (0.34f * boost).coerceAtMost(1f)),
                            1f to Color.Transparent,
                        )
                        onDrawBehind {
                            val p = progressProvider().coerceIn(0f, 1f)
                            if (p <= 0.001f) return@onDrawBehind
                            if (flatBar) {
                                drawRect(pageColor.copy(alpha = p * FlatBarScrimAlpha))
                            } else {
                                drawRect(brush = grad, alpha = p)
                            }
                        }
                    }
            )
        }

        Column(modifier = Modifier.padding(top = statusBar + SearchTopClearance)) {
            if (effectiveTitle != null) {

                Box(
                    modifier = Modifier
                        .height(titleBlockHeight)
                        .fillMaxWidth()
                        .padding(horizontal = SearchHorizontalPadding)
                        .graphicsLayer {
                            val p = progressProvider().coerceIn(0f, 1f)
                            val a = (1f - p * 1.6f).coerceIn(0f, 1f)
                            alpha = a
                            translationY = -p * titleTravelPx
                            val scale = 1f - p * 0.18f
                            scaleX = scale
                            scaleY = scale
                            transformOrigin = TransformOrigin(0f, 0.5f)
                            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                                val quantised = ((p * 14f) / 3f).toInt() * 3f
                                // drop the blur once alpha reaches zero so scrolled lists never hold an idle render target
                                renderEffect = if (a > 0.001f && quantised > 0.5f) {
                                    com.mochyy.mochymusic.ui.component.BlurEffectCache.element(quantised)
                                } else {
                                    null
                                }
                            }
                        },
                    contentAlignment = Alignment.CenterStart,
                ) {
                    if (titleContent != null) {
                        titleContent()
                    } else {
                        Column(verticalArrangement = Arrangement.Center) {
                            Text(
                                text = effectiveTitle,
                                style = MaterialTheme.typography.displaySmall.copy(
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 34.sp,
                                ),
                                color = SearchColors.Primary,
                                maxLines = 1,
                            )
                            if (subtitle != null) {
                                Text(
                                    text = subtitle,
                                    style = MaterialTheme.typography.bodySmall.copy(fontSize = 12.sp),
                                    color = SearchColors.Secondary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .graphicsLayer {
                        if (effectiveTitle != null) {
                            translationY = -progressProvider().coerceIn(0f, 1f) * titleTravelPx
                        }
                    },
            ) {
              Box(modifier = Modifier.fillMaxWidth().padding(horizontal = SearchHorizontalPadding)) {
                Box(
                    modifier = if (trailing == null) {
                        Modifier.fillMaxWidth()
                    } else {
                        Modifier.layout { measurable, constraints ->

                            val reserve = if (effectiveTitle == null) {
                                avatarReservePx
                            } else {
                                avatarReservePx * progressProvider().coerceIn(0f, 1f)
                            }
                            val width = (constraints.maxWidth - reserve.toInt()).coerceAtLeast(0)
                            val placeable = measurable.measure(
                                constraints.copy(minWidth = width, maxWidth = width)
                            )
                            layout(constraints.maxWidth, placeable.height) { placeable.place(0, 0) }
                        }
                    },
                ) {
                    field()
                }
              }
              if (below != null) {
                Spacer(modifier = Modifier.height(16.dp))
                below()
              }
            }
        }

        if (trailing != null) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = statusBar + SearchTopClearance, end = SearchHorizontalPadding)
                    // as tall as this page's title block, taller on library pages with a subtitle, so the drop below lands its centre on the search field's centre
                    .height(if (effectiveTitle == null) SearchFieldHeight else titleBlockHeight)
                    .graphicsLayer {
                        if (effectiveTitle != null) {
                            translationY = progressProvider().coerceIn(0f, 1f) * avatarDropPx
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                trailing()
            }
        }
    }
}

@Composable
fun SearchAvatar(
    imageUrl: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    size: Dp = 36.dp,
) {
    val model = remember(imageUrl) {
        val url = imageUrl?.trim().orEmpty()
        when {
            url.isEmpty() -> null
            url.startsWith("content://") || url.startsWith("file://") || url.startsWith("http://") || url.startsWith("https://") -> url
            else -> "file://$url"
        }
    }

    Box(
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .background(SearchColors.TileHigh)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        if (model != null) {
            AsyncImage(
                model = model,
                contentDescription = stringResource(R.string.profile_label),
                contentScale = ContentScale.Crop,
                modifier = Modifier.lookCover().fillMaxSize(),
            )
        } else {
            Icon(
                painter = painterResource(R.drawable.person),
                contentDescription = null,
                tint = SearchColors.Secondary,
                modifier = Modifier.size(size * 0.5f),
            )
        }
    }
}

@Composable
fun SearchField(
    value: TextFieldValue,
    onValueChange: (TextFieldValue) -> Unit,
    onSearch: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    focused: Boolean = false,
    /** light runs round the edge while it's looking */
    busy: Boolean = false,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    enabled: Boolean = true,
    readOnlyClick: (() -> Unit)? = null,

    focusRequester: FocusRequester? = null,
    onFocusChanged: ((Boolean) -> Unit)? = null,
) {
    val playerSheet = LocalPlayerBottomSheetState.current
    val focusManager = LocalFocusManager.current
    var fieldHasFocus by remember { mutableStateOf(false) }

    // the search page stays composed beneath the player and once the player starts opening a focused field there can leave the text selection handle floating above it, so clear only this field's focus and not focus in the player's own sheets
    LaunchedEffect(playerSheet, focusManager) {
        val sheet = playerSheet ?: return@LaunchedEffect
        // only a real open counts: the keyboard coming up can change the nav bar inset, which rebuilds the sheet and nudges its progress a hair above zero, and that used to close the keyboard it had just opened
        snapshotFlow { sheet.isExpandedOrExpanding || sheet.progress > 0.2f }.collect { playerOpening ->
            if (playerOpening && fieldHasFocus) focusManager.clearFocus()
        }
    }

    // a hairline instead of the light round its edge in the simple look
    val (plain) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SimpleSearchKey, defaultValue = false)
    val fieldShape = RoundedCornerShape(50)
    val pillBackground by animateColorAsState(
        targetValue = if (focused) SearchColors.FieldFocused else SearchColors.Field,
        animationSpec = MotionGroup.BARS.tween(220),
        label = "searchPillBackground",
    )
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(SearchFieldHeight)
            .then(if (plain) Modifier else Modifier.searchRing(focused, busy))
            .overlayEdge(fieldShape, deepest = 7.dp)
            .clip(fieldShape)
            .background(pillBackground)
            .then(if (plain) Modifier.border(1.dp, Ink.copy(alpha = if (focused) 0.24f else 0.12f), fieldShape) else Modifier)
            .then(
                if (readOnlyClick != null) {
                    Modifier.clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = RemoteFocus,
                        onClick = readOnlyClick,
                    )
                } else {
                    Modifier
                }
            )
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (leading != null) {
            leading()
            Spacer(modifier = Modifier.width(10.dp))
        }
        Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (value.text.isEmpty()) {
                Text(
                    text = placeholder,
                    style = MaterialTheme.typography.bodyMedium.copy(fontSize = 15.sp),
                    color = SearchColors.Placeholder,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (enabled) {
                BasicTextField(
                    value = value,
                    onValueChange = onValueChange,
                    singleLine = true,
                    textStyle = LocalTextStyle.current.merge(
                        TextStyle(color = SearchColors.Primary, fontSize = 15.sp)
                    ),
                    cursorBrush = SolidColor(SearchColors.Primary),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = { onSearch(value.text) }),
                    modifier = Modifier
                        .fillMaxWidth()
                        .then(
                            if (focusRequester != null) {
                                Modifier.focusRequester(focusRequester)
                            } else {
                                Modifier
                            }
                        )
                        .onFocusChanged {
                            fieldHasFocus = it.isFocused
                            onFocusChanged?.invoke(it.isFocused)
                        },
                )
            }
        }
        if (trailing != null) {
            Spacer(modifier = Modifier.width(10.dp))
            trailing()
        }
    }
}

@Composable
fun SearchSectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    large: Boolean = true,
    ruleAbove: Boolean = true,
    ruleBelow: Boolean = false,
) {
    Column(modifier = modifier.fillMaxWidth().padding(horizontal = SearchHorizontalPadding)) {
        if (ruleAbove) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(SearchColors.Divider)
            )
            Spacer(modifier = Modifier.height(18.dp))
        }
        Text(
            text = title,
            style = MaterialTheme.typography.titleLarge.copy(
                fontSize = if (large) 22.sp else 18.sp,
                fontWeight = FontWeight.Bold,
            ),
            color = SearchColors.Primary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(modifier = Modifier.height(if (ruleBelow) 12.dp else 16.dp))
        if (ruleBelow) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(SearchColors.Divider)
            )
            Spacer(modifier = Modifier.height(14.dp))
        }
    }
}

@Composable
fun SearchCategoryRow(
    categories: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    /** a small picture in front of each name */
    icons: List<Int>? = null,
) {
    val scrollState = rememberScrollState()
    val chipBounds = remember(categories) { mutableStateMapOf<Int, Pair<Float, Float>>() }
    val pillX = remember { Animatable(0f) }
    val pillW = remember { Animatable(0f) }
    var initialized by remember(categories) { mutableStateOf(false) }
    val density = LocalDensity.current
    val horizontalPaddingPx = with(density) { SearchHorizontalPadding.toPx() }
    val tileColor = SearchColors.Tile
    // re:play light mode: the picked chip is ink with paper words, white and black on dark as before
    val pillColor = Ink
    val pickedLabel = Paper

    val targetBounds = chipBounds[selectedIndex]
    LaunchedEffect(selectedIndex, targetBounds) {
        val (left, width) = targetBounds ?: return@LaunchedEffect
        if (width <= 0f) return@LaunchedEffect
        if (!initialized) {
            initialized = true
            pillX.snapTo(left)
            pillW.snapTo(width)
        } else {
            launch { pillX.animateTo(left, MochyMotion.Morph) }
            launch { pillW.animateTo(width, MochyMotion.Morph) }
        }
        // gently keep the selected category pill visible when scrolling horizontally
        val chipStart = (left + horizontalPaddingPx).toInt()
        val chipEnd = chipStart + width.toInt()
        val viewport = scrollState.viewportSize
        if (viewport > 0) {
            val margin = horizontalPaddingPx.toInt()
            val desired = when {
                chipStart - margin < scrollState.value -> (chipStart - margin).coerceAtLeast(0)
                chipEnd + margin > scrollState.value + viewport -> (chipEnd + margin - viewport).coerceAtMost(scrollState.maxValue)
                else -> scrollState.value
            }
            if (desired != scrollState.value) {
                launch { scrollState.animateScrollTo(desired) }
            }
        }
    }

    Row(
        modifier = modifier
            .fillMaxWidth()
            .horizontalScroll(scrollState)
            .padding(horizontal = SearchHorizontalPadding)
            .drawBehind {
                val radius = CornerRadius(size.height / 2f, size.height / 2f)
                for (i in categories.indices) {
                    val b = chipBounds[i] ?: continue
                    drawRoundRect(
                        color = tileColor,
                        topLeft = Offset(b.first, 0f),
                        size = Size(b.second, size.height),
                        cornerRadius = radius,
                    )
                }
                val w = pillW.value
                if (w > 1f) {
                    drawRoundRect(
                        color = pillColor,
                        topLeft = Offset(pillX.value, 0f),
                        size = Size(w, size.height),
                        cornerRadius = radius,
                    )
                }
            },
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        categories.forEachIndexed { index, label ->
            val selected = index == selectedIndex
            val labelColor by animateColorAsState(
                targetValue = if (selected) pickedLabel else SearchColors.Primary,
                animationSpec = MotionGroup.BARS.tween(220),
                label = "categoryLabelColor_$index",
            )
            Box(
                modifier = Modifier
                    .height(34.dp)
                    .onPlaced { coords ->
                        val next = coords.positionInParent().x to coords.size.width.toFloat()
                        if (chipBounds[index] != next) chipBounds[index] = next
                    }
                    .clip(RoundedCornerShape(50))
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = RemoteFocus,
                    ) { onSelect(index) }
                    .padding(horizontal = if (icons == null) 16.dp else 14.dp),
                contentAlignment = Alignment.Center,
            ) {
              Row(verticalAlignment = Alignment.CenterVertically) {
                icons?.getOrNull(index)?.let { icon ->
                    Icon(painterResource(icon), contentDescription = null, tint = labelColor, modifier = Modifier.padding(end = 6.dp).size(15.dp))
                }
                Text(
                    text = label,
                    style = MaterialTheme.typography.labelLarge.copy(
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                    ),
                    color = labelColor,
                    maxLines = 1,
                )
              }
            }
        }
    }
}

/** Morphs a search result or suggestion row out of a compact pill shape into its full row on first appearance. */
@Composable
fun Modifier.pillMorphIn(
    key: String,
    seenState: RevealSeenState,
    cascade: Boolean = true,
    delayMillis: Int = 0,
): Modifier {
    val alreadySeen = remember(key) { seenState.hasSeen(key) }
    if (alreadySeen) return this

    val progress = remember(key) { Animatable(0f) }
    LaunchedEffect(key) {
        seenState.markSeen(key)
        val wait = delayMillis + if (cascade) seenState.nextBurstDelay() else 0
        if (wait > 0) delay(wait.toLong())
        progress.animateTo(1f, MochyMotion.Morph)
    }

    val slidePx = with(LocalDensity.current) { 18.dp.toPx() }
    val maxCornerPx = with(LocalDensity.current) { 24.dp.toPx() }
    return graphicsLayer {
        val p = progress.value.coerceIn(0f, 1f)
        alpha = (p * 1.35f).coerceIn(0f, 1f)
        scaleX = 0.91f + 0.09f * p
        scaleY = 0.85f + 0.15f * p
        translationY = -(1f - p) * slidePx
        transformOrigin = TransformOrigin(0.5f, 0f)
        if (p < 0.98f) {
            shape = androidx.compose.foundation.shape.RoundedCornerShape((1f - p) * maxCornerPx)
            clip = true
        } else {
            clip = false
        }
        compositingStrategy = CompositingStrategy.ModulateAlpha
    }
}

/** Compact loading pill shown directly beneath the search header before morphing into result rows. */
@Composable
fun SearchPillLoader(modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .padding(top = 24.dp, bottom = 24.dp),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .clip(RoundedCornerShape(50))
                .background(SearchColors.Tile)
                .searchCardBorder(50.dp)
                .padding(horizontal = 24.dp, vertical = 14.dp),
            contentAlignment = Alignment.Center,
        ) {
            SearchLoadingDots()
        }
    }
}

@Composable
fun SearchSimpleRow(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    leadingIcon: Int? = null,
    pill: Boolean = false,
    trailing: (@Composable () -> Unit)? = null,
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = SearchHorizontalPadding, vertical = 4.dp)
            .clip(RoundedCornerShape(if (pill) 14.dp else 0.dp))
            .then(if (pill) Modifier.background(SearchColors.Tile) else Modifier)
            .clickable(onClick = onClick)
            .padding(horizontal = if (pill) 16.dp else 0.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (leadingIcon != null) {
            Icon(
                painter = painterResource(leadingIcon),
                contentDescription = null,
                tint = SearchColors.Secondary,
                modifier = Modifier.size(20.dp),
            )
            Spacer(modifier = Modifier.width(14.dp))
        }
        Text(
            text = text,
            style = MaterialTheme.typography.bodyLarge.copy(fontSize = 15.sp),
            color = SearchColors.Primary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        if (trailing != null) {
            Spacer(modifier = Modifier.width(12.dp))
            trailing()
        }
    }
}

@Composable
fun SearchOverflowDots(onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .size(32.dp)
            .clip(CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            painter = painterResource(R.drawable.more_horiz),
            contentDescription = null,
            tint = SearchColors.Secondary,
            modifier = Modifier.size(20.dp),
        )
    }
}

@Composable
fun SearchRule(modifier: Modifier = Modifier, horizontalPadding: Dp = SearchHorizontalPadding) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = horizontalPadding)
            .height(1.dp)
            .background(SearchColors.Divider)
    )
}

@Composable
fun SearchArtwork(
    url: String?,
    size: Dp,
    modifier: Modifier = Modifier,
    circle: Boolean = false,
    corner: Dp = 6.dp,
    /** an album or playlist's page grows out of this cover, as from Home */
    sharedElementKey: String? = null,
) {

    val density = LocalDensity.current
    val requestPx = remember(size, density) {
        val px = with(density) { size.roundToPx() }
        ((px + 127) / 128) * 128
    }

    Box(
        modifier = modifier
            .size(size)
            .containerTransformSource(
                key = sharedElementKey,
                cornerRadius = if (circle) size / 2 else corner,
                coverUrl = url,
            )
            .clip(if (circle) CircleShape else RoundedCornerShape(corner))
            .background(SearchColors.TileHigh),
        contentAlignment = Alignment.Center,
    ) {
        if (url != null) {
            AsyncImage(
                model = url.resize(requestPx, requestPx),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.lookCover().fillMaxSize(),
            )
        } else {
            Icon(
                painter = painterResource(R.drawable.music_note),
                contentDescription = null,
                tint = SearchColors.Secondary,
                modifier = Modifier.size(size * 0.4f),
            )
        }
    }
}

@Composable
fun SearchLoadingDots(modifier: Modifier = Modifier) {
    val transition = androidx.compose.animation.core.rememberInfiniteTransition(label = "searchLoading")
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        repeat(3) { index ->
            val phaseState = transition.animateFloat(
                initialValue = 0f,
                targetValue = 1f,
                animationSpec = androidx.compose.animation.core.infiniteRepeatable(
                    animation = loopTween(
                        durationMillis = 900,
                        delayMillis = index * 150,
                        easing = androidx.compose.animation.core.CubicBezierEasing(0.4f, 0f, 0.2f, 1f),
                    ),
                    repeatMode = androidx.compose.animation.core.RepeatMode.Reverse,
                ),
                label = "searchLoadingDot$index",
            )
            Box(
                modifier = Modifier
                    .size(7.dp)
                    .graphicsLayer {
                        val p = phaseState.value
                        alpha = 0.3f + 0.7f * p
                        val s = 0.75f + 0.25f * p
                        scaleX = s
                        scaleY = s
                    }
                    .clip(CircleShape)
                    .background(Ink)
            )
        }
    }
}

fun Modifier.searchCardBorder(radius: Dp = 16.dp): Modifier = this.border(
    width = androidx.compose.ui.unit.Dp.Hairline,
    color = Color.White.copy(alpha = 0.05f),
    shape = RoundedCornerShape(radius),
)
