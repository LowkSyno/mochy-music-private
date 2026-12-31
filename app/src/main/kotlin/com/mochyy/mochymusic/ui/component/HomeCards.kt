// HomeCards.kt

package com.mochyy.mochymusic.ui.component

import com.mochyy.mochymusic.ui.theme.Ink
import androidx.compose.ui.graphics.Shape
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.LocalGridItemSize
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.GridItemSize
import com.mochyy.mochymusic.ui.overlay.overlayEdge
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.ExactCornerShape
import com.mochyy.mochymusic.ui.theme.LookTheme
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.theme.lookFill
import com.mochyy.mochymusic.ui.theme.globalTextStyle
import com.mochyy.mochymusic.ui.theme.headingTextStyle
import com.mochyy.mochymusic.ui.theme.squarable
import com.mochyy.mochymusic.ui.theme.subheadingTextStyle
import com.mochyy.mochymusic.ui.utils.resize
import coil3.compose.AsyncImage

// spacing and type straight from the Figma home frames (13:11 / 14:212)
val HomeContentInset: Dp get() = if (simpleHomeSides) 16.dp else 36.dp
/** on the simple home words start a little further in than the cards' edges */
val HomeTitleInset: Dp get() = if (simpleHomeSides) 21.dp else HomeContentInset
/** the simple home is drawn closer to the screen's edges */
internal var simpleHomeSides by androidx.compose.runtime.mutableStateOf(false)
val HomeCardSpacing = 15.dp

private val HomeTracking = (-0.06).em

private val HomeLabelStyleCache = subheadingTextStyle(
    TextStyle(fontWeight = FontWeight.Bold, fontSize = 16.sp, lineHeight = 19.sp, letterSpacing = HomeTracking),
)
val HomeLabelStyle: TextStyle get() = HomeLabelStyleCache.current()

private val HomeTitleStyleCache = headingTextStyle(
    TextStyle(fontWeight = FontWeight.Bold, fontSize = 24.sp, lineHeight = 28.sp, letterSpacing = HomeTracking),
)
val HomeTitleStyle: TextStyle get() = HomeTitleStyleCache.current()

private val HomeCardTitleStyleCache = globalTextStyle(
    TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 17.sp, letterSpacing = (-0.03).em),
)
private val HomeCardTitleStyle: TextStyle get() = HomeCardTitleStyleCache.current()

private val HomeCardSubtitleStyleCache = globalTextStyle(
    TextStyle(fontWeight = FontWeight.Medium, fontSize = 12.sp, lineHeight = 15.sp, letterSpacing = (-0.02).em),
)
private val HomeCardSubtitleStyle: TextStyle get() = HomeCardSubtitleStyleCache.current()

private val HomeRankStyleCache = headingTextStyle(
    TextStyle(fontWeight = FontWeight.Bold, fontSize = 22.sp, letterSpacing = HomeTracking),
)
private val HomeRankStyle: TextStyle get() = HomeRankStyleCache.current()

private val SectionLabelColor: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = Ink.copy(alpha = 0.69f)
private val HomeRowShape by squarable { RoundedCornerShape(14.dp) }
val HomeRowHeight = 54.dp

// a song row's height, the home row height or taller when a big system font makes the title and artist lines need more room, a fixed 54dp cut both lines off at the top and bottom
@Composable
fun homeRowHeight(): Dp {
    val linesHeight = with(LocalDensity.current) { (HomeRowTitleLineHeight.value + HomeCardSubtitleStyle.lineHeight.value).sp.toDp() }
    return maxOf(HomeRowHeight, linesHeight + 14.dp)
}

private val HomeRowTitleLineHeight = 17.sp

// pressing anything on Home shows a soft rounded box behind it instead of a square ripple
private val SectionTapMargin = 12.dp
private val SectionTitleHighlight = RoundedHighlight(cornerRadius = 100.dp)
private val TrackRowHighlight = RoundedHighlight(cornerRadius = 22.dp, spillX = 8.dp)

/** for the cover cards: a little bigger than the card all round, cornered to match */
val HomeCardHighlight = RoundedHighlight(cornerRadius = 31.dp, spillX = 7.dp, spillY = 7.dp)

/** square cover size on Home: the Figma 137dp card, or the compact size if the user picked small grids */
@Composable
fun homeCardSize(): Dp =
    if (LocalGridItemSize.current == GridItemSize.BIG) 137.dp else 104.dp

// recently played style header, the whole line is the tap target so pressing it lights a pill from one side of the screen to the other, and the dots play the whole section on their own
@Composable
fun HomeSectionTitle(
    title: String,
    modifier: Modifier = Modifier,
    label: String? = null,
    thumbnail: (@Composable () -> Unit)? = null,
    onClick: (() -> Unit)? = null,
) {
    val haptics = LocalMochyHaptics.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .padding(start = SectionTapMargin, end = SectionTapMargin, bottom = 6.dp)
            .then(
                if (onClick != null) {
                    Modifier.clickable(
                        interactionSource = null,
                        indication = SectionTitleHighlight,
                        onClick = {
                            haptics.play(HapticCue.TAP)
                            onClick()
                        },
                    )
                } else {
                    Modifier
                }
            )
            // the text still starts on the 36dp inset, inside the wider tap area
            .padding(
                start = HomeTitleInset - SectionTapMargin,
                end = HomeTitleInset - SectionTapMargin,
                top = 4.dp,
                bottom = 4.dp,
            ),
    ) {
        if (thumbnail != null) {
            thumbnail()
            Spacer(Modifier.width(10.dp))
        }
        Column(modifier = Modifier.weight(1f, fill = false)) {
            if (label != null) {
                Text(
                    text = label,
                    style = HomeCardSubtitleStyle,
                    color = Ink.copy(alpha = 0.45f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Text(
                text = title,
                // the simple home names its rows in plain bold
                style = if (simpleHomeSides) HomeLabelStyle.copy(fontSize = 20.sp, lineHeight = 25.sp, fontWeight = FontWeight.SemiBold, letterSpacing = (-0.1).sp) else HomeLabelStyle,
                color = if (simpleHomeSides) Ink else SectionLabelColor,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (onClick != null) {
            Spacer(Modifier.width(6.dp))
            SectionChevron()
        }
    }
}

@Composable
private fun SectionChevron() {
    Icon(
        painter = painterResource(R.drawable.ic_chevron_right),
        contentDescription = null,
        tint = Ink.copy(alpha = 0.55f),
        modifier = Modifier.size(18.dp),
    )
}

/** square (or round, for artists) cover with two lines under it. no outline, on purpose. */
@Composable
fun HomeCoverCard(
    title: String,
    subtitle: String?,
    thumbnailUrl: String?,
    modifier: Modifier = Modifier,
    circular: Boolean = false,
    isActive: Boolean = false,
    isPlaying: Boolean = false,
    sharedElementKey: String? = null,
    badges: @Composable RowScope.() -> Unit = {},
    cover: (@Composable (Dp) -> Unit)? = null,
) = HomeCoverCard(
    title, subtitle, thumbnailUrl, modifier, circular, isActive, { isPlaying }, sharedElementKey, badges, cover,
)

// isPlaying is read only inside the cover's indicator, so a play or pause doesn't recompose every card
@Composable
fun HomeCoverCard(
    title: String,
    subtitle: String?,
    thumbnailUrl: String?,
    modifier: Modifier = Modifier,
    circular: Boolean = false,
    isActive: Boolean = false,
    isPlaying: () -> Boolean,
    sharedElementKey: String? = null,
    badges: @Composable RowScope.() -> Unit = {},
    cover: (@Composable (Dp) -> Unit)? = null,
) {
    val size = homeCardSize()
    val shape = if (circular) CircleShape else ExactCornerShape(HomeCardCornerRadius)

    Column(modifier = modifier.width(size)) {
        Box(
            modifier = Modifier
                .size(size)
                .overlayEdge(shape)
                .homeSharedElement(sharedElementKey, coverUrl = thumbnailUrl)
                .clip(shape)
                .background(BoneColor),
        ) {
            if (cover != null) {
                cover(size)
            } else {
                ItemThumbnail(
                    thumbnailUrl = thumbnailUrl,
                    isActive = isActive,
                    isPlaying = isPlaying,
                    shape = shape,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(
            text = title,
            style = HomeCardTitleStyle,
            color = (com.mochyy.mochymusic.ui.component.detail.LocalDetailInk.current ?: Ink).copy(alpha = 0.92f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = if (circular) TextAlign.Center else TextAlign.Start,
            modifier = Modifier.fillMaxWidth(),
        )
        if (!subtitle.isNullOrEmpty()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                badges()
                Text(
                    text = subtitle,
                    style = HomeCardSubtitleStyle,
                    color = (com.mochyy.mochymusic.ui.component.detail.LocalDetailInk.current ?: Ink).copy(alpha = 0.5f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

// the Figma "Concert" card (20:195) is 314 x 247 on a 402 wide frame
const val HomeVideoCardAspect = 314f / 247f

private val HomeVideoTitleStyleCache = globalTextStyle(
    TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 15.sp, lineHeight = 18.sp, letterSpacing = (-0.03).em),
)
private val HomeVideoTitleStyle: TextStyle get() = HomeVideoTitleStyleCache.current()

private val HomeVideoSubtitleStyleCache = globalTextStyle(
    TextStyle(fontWeight = FontWeight.Medium, fontSize = 13.sp, lineHeight = 16.sp, letterSpacing = (-0.02).em),
)
private val HomeVideoSubtitleStyle: TextStyle get() = HomeVideoSubtitleStyleCache.current()

// dark at the top where the text sits, clear by the middle so the frame itself shows
private val HomeVideoScrim = Brush.verticalGradient(
    0f to Color.Black.copy(alpha = 0.62f),
    0.24f to Color.Black.copy(alpha = 0.34f),
    0.52f to Color.Transparent,
)


@Composable
fun HomeVideoCard(
    title: String,
    subtitle: String?,
    videoId: String,
    fallbackThumbnailUrl: String?,
    width: Dp,
    isActive: Boolean,
    isPlaying: Boolean,
    modifier: Modifier = Modifier,
) = HomeVideoCard(title, subtitle, videoId, fallbackThumbnailUrl, width, isActive, { isPlaying }, modifier)

// isPlaying is read only inside the indicator, same as the cover card
@Composable
fun HomeVideoCard(
    title: String,
    subtitle: String?,
    videoId: String,
    fallbackThumbnailUrl: String?,
    width: Dp,
    isActive: Boolean,
    isPlaying: () -> Boolean,
    modifier: Modifier = Modifier,
) {
    val shape = ExactCornerShape(HomeCardCornerRadius)
    var useFallback by remember(videoId) { mutableStateOf(false) }

    Box(
        modifier = modifier
            .width(width)
            .height(width / HomeVideoCardAspect)
            .overlayEdge(shape)
            .clip(shape)
            .background(BoneColor),
    ) {
        AsyncImage(
            model = if (useFallback) fallbackThumbnailUrl else "https://i.ytimg.com/vi/$videoId/hq720.jpg",
            contentDescription = null,
            contentScale = ContentScale.Crop,
            onError = { if (!useFallback) useFallback = true },
            modifier = Modifier.fillMaxSize(),
        )
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(HomeVideoScrim),
        )
        PlayingIndicatorBox(
            isActive = isActive,
            playWhenReady = isPlaying,
            shape = shape,
            modifier = Modifier.fillMaxSize(),
        )
        Column(modifier = Modifier.padding(start = 18.dp, top = 16.dp, end = 18.dp)) {
            Text(
                text = title,
                style = HomeVideoTitleStyle,
                color = Color.White,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            if (!subtitle.isNullOrEmpty()) {
                Spacer(Modifier.height(5.dp))
                Text(
                    text = subtitle,
                    style = HomeVideoSubtitleStyle,
                    color = Color.White.copy(alpha = 0.72f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

// the list and rank rows with a 54dp cover, two lines and a small more button, rank adds the big number, with no more click there's no button and the library's lists use these rows and open the menu on long press
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun HomeTrackRow(
    thumbnailUrl: String?,
    title: String,
    subtitle: String?,
    isActive: Boolean,
    isPlaying: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    onMoreClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    rank: Int? = null,
    /** The cover's outline: Home's rounded square, or a circle for an artist. */
    coverShape: Shape = ExactCornerShape((HomeCardCornerRadius * 0.56f).coerceIn(0.dp, 20.dp)),
    /** Applied to the cover itself, e.g. to open a playlist growing out of it. */
    coverModifier: Modifier = Modifier,
    /** A song's id: marks the row when the song is downloaded or an imported file. */
    songId: String? = null,
    /** something small at the end of the row, like a local file's format */
    trailing: (@Composable () -> Unit)? = null,
) = HomeTrackRow(
    thumbnailUrl, title, subtitle, isActive, { isPlaying }, onClick, onLongClick, onMoreClick, modifier,
    rank, coverShape, coverModifier, songId, trailing,
)

// isPlaying is read only inside the cover's indicator, so a play or pause doesn't recompose every row
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun HomeTrackRow(
    thumbnailUrl: String?,
    title: String,
    subtitle: String?,
    isActive: Boolean,
    isPlaying: () -> Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    onMoreClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    rank: Int? = null,
    coverShape: Shape = ExactCornerShape((HomeCardCornerRadius * 0.56f).coerceIn(0.dp, 20.dp)),
    coverModifier: Modifier = Modifier,
    songId: String? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val haptics = LocalMochyHaptics.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .height(homeRowHeight())
            .songRow(songId, title, subtitle, thumbnailUrl)
            .combinedClickable(
                interactionSource = null,
                indication = TrackRowHighlight,
                onClick = {
                    haptics.play(HapticCue.TAP)
                    onClick()
                },
                onLongClick = {
                    haptics.play(HapticCue.LONG_PRESS)
                    onLongClick()
                },
            ),
    ) {
        if (rank != null) {
            Text(
                text = rank.toString(),
                style = HomeRankStyle,
                color = Ink,
                maxLines = 1,
                modifier = Modifier.width(37.dp),
            )
        }
        Box(
            modifier = coverModifier
                .size(HomeRowHeight)
                .clip(coverShape)
                .background(BoneColor),
        ) {
            ItemThumbnail(
                thumbnailUrl = thumbnailUrl,
                isActive = isActive,
                isPlaying = isPlaying,
                shape = coverShape,
                imageSizePx = 192,
                modifier = Modifier.fillMaxSize(),
            )
        }
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 13.dp),
        ) {
            TitleWithMarks(
                text = title,
                songId = songId,
                style = HomeCardTitleStyle.copy(fontSize = 15.sp),
                color = if (isActive) Ink else Ink.copy(alpha = 0.92f),
            )
            if (!subtitle.isNullOrEmpty()) {
                Text(
                    text = subtitle,
                    style = HomeCardSubtitleStyle,
                    color = Ink.copy(alpha = 0.5f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        trailing?.invoke()
        if (onMoreClick != null) Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(38.dp)
                .clip(CircleShape)
                .clickable {
                    haptics.play(HapticCue.TAP)
                    onMoreClick()
                },
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(24.dp)
                    .background(Ink.copy(alpha = 0.14f), CircleShape),
            ) {
                Icon(
                    painter = painterResource(R.drawable.more_horiz),
                    contentDescription = stringResource(R.string.more_label),
                    tint = Ink.copy(alpha = 0.85f),
                    modifier = Modifier.size(17.dp),
                )
            }
        }
    }
}

/** a section that hasn't arrived yet: header bar plus a row of cards, all bones */
@Composable
fun HomeSectionBones(modifier: Modifier = Modifier) {
    val size = homeCardSize()
    Column(modifier = modifier.fillMaxWidth()) {
        Bone(
            width = 128.dp,
            height = 15.dp,
            modifier = Modifier.padding(start = HomeContentInset),
        )
        Spacer(Modifier.height(14.dp))
        Row(
            horizontalArrangement = Arrangement.spacedBy(HomeCardSpacing),
            modifier = Modifier
                .fillMaxWidth()
                .wrapContentWidth(Alignment.Start, unbounded = true)
                .padding(start = HomeContentInset),
        ) {
            repeat(3) {
                Column {
                    Bone(width = size, height = size, shape = ExactCornerShape(HomeCardCornerRadius))
                    Spacer(Modifier.height(8.dp))
                    Bone(width = size * 0.62f, height = 15.dp)
                    Spacer(Modifier.height(3.dp))
                    Bone(width = size * 0.28f, height = 11.dp)
                }
            }
        }
    }
}

private val HopInCardBg = Color(0xFF1A1A1C)
// see-through, so the page's own colour stays in it
private val PlainTileBg = Color.White.copy(alpha = 0.085f)
val HopInCardHeight = 60.dp

private val PlainTileHeight = 53.dp

// compact horizontal pill card used in the hop in 2x2 speed-dial grid at the top of home
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun HomeHopInCard(
    title: String,
    subtitle: String?,
    thumbnailUrl: String?,
    isActive: Boolean,
    isPlaying: () -> Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    modifier: Modifier = Modifier,
    sharedElementKey: String? = null,
    cover: (@Composable (Dp, Shape) -> Unit)? = null,
    /** the simple home's: small corners and one line */
    plain: Boolean = false,
    /** other pictures of the same thing, tried in turn when the first is missing or won't load */
    spareCovers: List<String> = emptyList(),
) {
    val haptics = LocalMochyHaptics.current
    // the plain tile's picture runs right up to its edges, round at every corner
    val pictureShape: Shape = RoundedCornerShape(if (plain) 10.dp else (HomeCardCornerRadius * 0.65f).coerceIn(0.dp, 18.dp))
    val radius = if (plain) 11.dp else (HomeCardCornerRadius * 0.65f).coerceIn(0.dp, 18.dp)
    val shape = ExactCornerShape(radius)
    val height = if (plain) PlainTileHeight else HopInCardHeight

    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .height(height)
            .overlayEdge(shape, deepest = 6.dp)
            .clip(shape)
            .lookFill(LookTheme.cardFill(com.mochyy.mochymusic.ui.theme.themed(if (plain) PlainTileBg else HopInCardBg, Color.White)), shape)
            .combinedClickable(
                onClick = {
                    haptics.play(HapticCue.TAP)
                    onClick()
                },
                onLongClick = {
                    haptics.play(HapticCue.LONG_PRESS)
                    onLongClick()
                },
            ),
    ) {
        Box(
            modifier = Modifier
                .size(height)
                .homeSharedElement(sharedElementKey, coverUrl = thumbnailUrl)
                .clip(pictureShape)
                .background(BoneColor),
        ) {
            if (cover != null) {
                cover(height, pictureShape)
            } else {
                HopInPicture(listOfNotNull(thumbnailUrl) + spareCovers, height)
                // the playing bars alone, the picture is drawn above
                PlayingIndicatorBox(
                    isActive = isActive,
                    playWhenReady = isPlaying,
                    color = Color.White,
                    dimColor = Color.Black,
                    shape = pictureShape,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 11.dp),
        ) {
            Text(
                text = title,
                style = if (plain) HomeCardTitleStyle.copy(fontSize = 12.5.sp, lineHeight = 15.sp, letterSpacing = 0.1.sp) else HomeCardTitleStyle.copy(fontSize = 13.5.sp, lineHeight = 16.sp),
                color = Ink.copy(alpha = 0.94f),
                // a long name gets a second line while the letters are small enough for three rows
                maxLines = if (plain || LocalDensity.current.fontScale <= 1.1f) 2 else 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (!plain && !subtitle.isNullOrEmpty()) {
                Spacer(Modifier.height(2.dp))
                Text(
                    text = subtitle,
                    style = HomeCardSubtitleStyle.copy(fontSize = 11.sp, lineHeight = 13.sp),
                    color = Ink.copy(alpha = 0.5f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

// a note sits under the picture, so a tile whose cover is missing, slow or gone never looks empty
@Composable
private fun HopInPicture(covers: List<String>, size: Dp) {
    val usable = remember(covers) { covers.filter { it.isNotBlank() }.distinct() }
    var at by remember(usable) { mutableStateOf(0) }
    var shown by remember(usable) { mutableStateOf(false) }
    if (!shown) {
        Box(Modifier.fillMaxSize().background(Ink.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
            Icon(
                painter = painterResource(R.drawable.music_note),
                contentDescription = null,
                tint = Ink.copy(alpha = 0.45f),
                modifier = Modifier.size(size * 0.38f),
            )
        }
    }
    usable.getOrNull(at)?.let { url ->
        val px = with(LocalDensity.current) { size.roundToPx() }.coerceAtLeast(160)
        AsyncImage(
            model = remember(url, px) { url.resize(px, px) },
            contentDescription = null,
            contentScale = ContentScale.Crop,
            onSuccess = { shown = true },
            onError = { if (at <= usable.lastIndex) at++ },
            modifier = Modifier.lookCover().fillMaxSize(),
        )
    }
}

// skeleton bones for the compact listen-now or hop-in top section while home loads
@Composable
fun HomeCompactTopBones(
    isHopIn: Boolean,
    modifier: Modifier = Modifier,
) {
    val radius = (HomeCardCornerRadius * 0.65f).coerceIn(0.dp, 18.dp)
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = HomeContentInset),
    ) {
        Bone(width = 148.dp, height = 16.dp)
        Spacer(Modifier.height(14.dp))
        if (isHopIn) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                repeat(2) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        repeat(2) {
                            Bone(
                                width = 154.dp,
                                height = HopInCardHeight,
                                shape = ExactCornerShape(radius),
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                }
            }
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                repeat(3) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.height(HomeRowHeight),
                    ) {
                        Bone(
                            width = HomeRowHeight,
                            height = HomeRowHeight,
                            shape = ExactCornerShape(radius),
                        )
                        Spacer(Modifier.width(13.dp))
                        Column {
                            Bone(width = 140.dp, height = 14.dp)
                            Spacer(Modifier.height(6.dp))
                            Bone(width = 88.dp, height = 11.dp)
                        }
                    }
                }
            }
        }
    }
}
