/*
 * Re:Play profile showcase (Act 3): favorite songs, a profile song, badges and a name style.
 * Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
 */
package com.mochyy.mochymusic.social

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

@Serializable
data class ShowcaseSong(val id: String, val title: String, val artist: String = "", val art: String? = null)

/** what you show on your profile; friends read it from the showcase column */
@Serializable
data class Showcase(
    val favorites: List<ShowcaseSong> = emptyList(),
    val anthem: ShowcaseSong? = null,
    val anthemStart: Int = 30,
    val anthemLength: Int = 15,
    val nameStyle: String? = null,
    val badges: List<String> = emptyList(),
    val pinned: List<String> = emptyList(),
    val bio: String? = null,
    /** the profile banner, see [Banners.wireFor]; filled in when it's sent, never in the editor */
    val banner: String? = null,
) {
    fun encode(): String = json.encodeToString(serializer(), cleaned())

    /** keeps it small and sane before it leaves the phone */
    fun cleaned() = copy(
        favorites = favorites.take(MAX_FAVORITES).map { it.trimmed() },
        anthem = anthem?.trimmed(),
        anthemStart = anthemStart.coerceIn(0, 600),
        anthemLength = anthemLength.coerceIn(5, 30),
        nameStyle = nameStyle?.take(20),
        badges = badges.filter { id -> Achievements.all.any { it.id == id } }.distinct(),
        pinned = pinned.take(3),
        bio = bio?.trim()?.take(120)?.takeIf { it.isNotEmpty() },
        banner = Banners.clean(banner),
    )

    companion object {
        const val MAX_FAVORITES = 10
        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = false }

        /** what goes to friends: the showcase from the editor ([wire], maybe blank) with the banner they can open */
        fun toSend(wire: String, banner: String?): String =
            (wire.takeIf { it.isNotBlank() }?.let { decode(it) } ?: Showcase()).copy(banner = banner?.takeIf { it.isNotBlank() }).encode()
        fun decode(text: String?): Showcase? =
            text?.takeIf { it.isNotBlank() }?.let { runCatching { json.decodeFromString(serializer(), it) }.getOrNull() }
    }
}

private fun ShowcaseSong.trimmed() = ShowcaseSong(id.take(40), title.take(100), artist.take(80), art?.take(300))

enum class Tier(val colors: List<Color>, val label: String) {
    BRONZE(listOf(Color(0xFFF3B27A), Color(0xFFB8682F), Color(0xFF6E3A15)), "Bronze"),
    SILVER(listOf(Color(0xFFF4F7FB), Color(0xFFAEB7C4), Color(0xFF5E6775)), "Silver"),
    GOLD(listOf(Color(0xFFFFF0A8), Color(0xFFF0B429), Color(0xFF8C5A00)), "Gold"),
    HOLO(listOf(Color(0xFFFF8BD8), Color(0xFF8BE8FF), Color(0xFFB79BFF)), "Holo"),
}

/** the numbers achievements are checked against, all from this phone */
data class ProfileStats(
    val minutes: Long = 0,
    val songs: Int = 0,
    val artists: Int = 0,
    val liked: Int = 0,
    val friends: Int = 0,
    val owner: Boolean = false,
    val curated: Boolean = false,
)

data class Achievement(
    val id: String,
    val title: String,
    val how: String,
    @DrawableRes val icon: Int,
    val tier: Tier,
    val goal: Long,
    val value: (ProfileStats) -> Long,
) {
    fun progress(s: ProfileStats): Float = (value(s).toFloat() / goal).coerceIn(0f, 1f)
    fun earned(s: ProfileStats) = value(s) >= goal
}

object Achievements {
    val all: List<Achievement> = listOf(
        Achievement("first_hour", "Warming Up", "Listen for 1 hour", R.drawable.timer, Tier.BRONZE, 60) { it.minutes },
        Achievement("day_one", "Full Day", "Listen for 24 hours", R.drawable.timer, Tier.SILVER, 1_440) { it.minutes },
        Achievement("marathon", "Marathon", "Listen for 100 hours", R.drawable.timer, Tier.GOLD, 6_000) { it.minutes },
        Achievement("explorer", "Explorer", "Play 100 different songs", R.drawable.globe, Tier.BRONZE, 100) { it.songs.toLong() },
        Achievement("crate_digger", "Crate Digger", "Play 500 different songs", R.drawable.album, Tier.SILVER, 500) { it.songs.toLong() },
        Achievement("encyclopedia", "Encyclopedia", "Play 1,500 different songs", R.drawable.music_note, Tier.GOLD, 1_500) { it.songs.toLong() },
        Achievement("fan_club", "Fan Club", "Play 25 different artists", R.drawable.artist, Tier.BRONZE, 25) { it.artists.toLong() },
        Achievement("tour_bus", "Tour Bus", "Play 100 different artists", R.drawable.mic, Tier.SILVER, 100) { it.artists.toLong() },
        Achievement("heart_eyes", "Heart Eyes", "Like 25 songs", R.drawable.heart, Tier.BRONZE, 25) { it.liked.toLong() },
        Achievement("collector", "Collector", "Like 200 songs", R.drawable.favorite, Tier.GOLD, 200) { it.liked.toLong() },
        Achievement("squad", "Plus One", "Add a friend", R.drawable.group, Tier.BRONZE, 1) { it.friends.toLong() },
        Achievement("crew", "The Crew", "Have 5 friends", R.drawable.group, Tier.SILVER, 5) { it.friends.toLong() },
        Achievement("curator", "Curator", "Pick 5 favorites and a profile song", R.drawable.star, Tier.SILVER, 1) { if (it.curated) 1 else 0 },
        Achievement("founder", "Founder", "Made Re:Play", R.drawable.crown, Tier.HOLO, 1) { if (it.owner) 1 else 0 },
    )

    fun byId(id: String) = all.firstOrNull { it.id == id }
    /** the owner of Re:Play has every one; only the server hands that badge out */
    fun earned(s: ProfileStats) = all.filter { s.owner || it.earned(s) }.map { it.id }
}

/** animated name colors, each unlocked by an achievement (Classic is free) */
enum class NameStyle(val label: String, val unlock: String?, val colors: List<Color>, val speedMs: Int) {
    CLASSIC("Classic", null, listOf(Color.White, Color(0xFFD9D9E8)), 0),
    SUNSET("Sunset", "first_hour", listOf(Color(0xFFFF7A59), Color(0xFFFFC371), Color(0xFFFF5F8F)), 4000),
    OCEAN("Ocean", "heart_eyes", listOf(Color(0xFF3AA8FF), Color(0xFF7CF5E1), Color(0xFF3557FF)), 4500),
    NEON("Neon", "explorer", listOf(Color(0xFF39FF88), Color(0xFF00E1FF), Color(0xFFB4FF39)), 2600),
    AURORA("Aurora", "day_one", listOf(Color(0xFF6EF3C4), Color(0xFF8A7CFF), Color(0xFF48C6FF), Color(0xFFE38CFF)), 5000),
    FIRE("Fire", "crate_digger", listOf(Color(0xFFFFE259), Color(0xFFFF7B00), Color(0xFFFF2E2E)), 1800),
    RAINBOW("Rainbow", "marathon", listOf(Color(0xFFFF5E5E), Color(0xFFFFC15E), Color(0xFF6BFF7B), Color(0xFF5EC8FF), Color(0xFFB35EFF)), 3000),
    HOLO("Holo", "collector", Tier.HOLO.colors + Color.White, 2200),
    ROYAL("Royal", "founder", listOf(Color(0xFFFFF0A8), Color(0xFFF0B429), Color(0xFFFFFFFF), Color(0xFFC98A00)), 2400);

    fun unlocked(earned: Collection<String>) = unlock == null || unlock in earned

    companion object {
        fun of(name: String?): NameStyle = entries.firstOrNull { it.name == name } ?: CLASSIC
    }
}

/** a name painted with a moving gradient */
@Composable
fun StyledName(
    text: String,
    style: NameStyle,
    fontSize: TextUnit = 30.sp,
    modifier: Modifier = Modifier,
    fallback: List<Color> = style.colors,
    /** the type to write it in, when it sits in a list with other names */
    type: TextStyle = TextStyle(fontSize = fontSize, fontWeight = FontWeight.Black, letterSpacing = (-0.8).sp),
) {
    val colors = if (style == NameStyle.CLASSIC) fallback else style.colors
    val smooth by com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SmoothModeKey, false)
    val shift by if (style.speedMs > 0 && !smooth) {
        rememberInfiniteTransition(label = "name").animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(tween(style.speedMs, easing = LinearEasing), RepeatMode.Restart),
            label = "nameShift",
        )
    } else {
        androidx.compose.runtime.remember { androidx.compose.runtime.mutableFloatStateOf(0f) }
    }
    // as wide as a few letters, so a small name in a list shows the colours moving too
    val width = with(androidx.compose.ui.platform.LocalDensity.current) { type.fontSize.toPx() } * 7f
    val x = shift * width * 2
    val brush = Brush.linearGradient(
        colors = colors + colors.first(),
        start = Offset(x - width, 0f),
        end = Offset(x, 80f),
        tileMode = TileMode.Mirror,
    )
    Text(
        text,
        style = type.copy(brush = brush),
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier,
    )
}

/** a hexagon medal in its tier's metal with the icon stamped in, grey and dim while locked */
@Composable
fun Medallion(achievement: Achievement, unlocked: Boolean, size: Dp = 56.dp, modifier: Modifier = Modifier) {
    val metal = if (unlocked) achievement.tier.colors else listOf(Color(0xFF5A5A66), Color(0xFF3A3A44), Color(0xFF26262E))
    val shine by rememberInfiniteTransition(label = "medal").animateFloat(
        initialValue = -1f,
        targetValue = 2f,
        animationSpec = infiniteRepeatable(tween(3200, easing = LinearEasing)),
        label = "medalShine",
    )
    Box(modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(size)) {
            val r = this.size.minDimension / 2f
            val c = center
            fun hex(radius: Float) = Path().apply {
                for (i in 0 until 6) {
                    val a = (PI / 3.0 * i - PI / 2.0).toFloat()
                    val p = Offset(c.x + radius * cos(a), c.y + radius * sin(a))
                    if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y)
                }
                close()
            }
            drawPath(hex(r), Brush.linearGradient(metal, start = Offset.Zero, end = Offset(this.size.width, this.size.height)))
            drawPath(hex(r * 0.8f), Brush.radialGradient(listOf(metal[1], metal[2]), center = c, radius = r))
            drawPath(hex(r * 0.8f), Color.White.copy(alpha = 0.35f), style = Stroke(width = r * 0.05f))
            if (unlocked) {
                val sx = this.size.width * shine
                drawPath(
                    hex(r),
                    Brush.linearGradient(
                        listOf(Color.Transparent, Color.White.copy(alpha = 0.45f), Color.Transparent),
                        start = Offset(sx - r, 0f),
                        end = Offset(sx, this.size.height),
                    ),
                )
            }
        }
        Icon(
            painterResource(if (unlocked) achievement.icon else R.drawable.lock),
            contentDescription = achievement.title,
            tint = if (unlocked) Color.White else Color.White.copy(alpha = 0.45f),
            modifier = Modifier.size(size * 0.4f),
        )
    }
}
