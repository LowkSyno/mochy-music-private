// guess the song, flagship edition: a glow in the category's colours behind every page, a record that spins
// inside the timer, four coloured answer tiles, speed points and streaks, clues while you type, the cover
// blooming behind the answer, and confetti on the podium.
// the game itself lives in social/GuessGame; this page draws it and plays the clips on a small player of its own,
// so the real queue, the mini player and your stats never see the songs (and nobody can peek at the title)

package com.mochyy.mochymusic.ui.screens.friends

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.edit
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.GuessCategory
import com.mochyy.mochymusic.social.GuessClipLengths
import com.mochyy.mochymusic.social.GuessGame
import com.mochyy.mochymusic.social.GuessPhase
import com.mochyy.mochymusic.social.GuessPlayer
import com.mochyy.mochymusic.social.GuessSession
import com.mochyy.mochymusic.social.GuessSnapshot
import com.mochyy.mochymusic.social.GuessReactions
import com.mochyy.mochymusic.social.GuessReveal
import com.mochyy.mochymusic.social.GuessRound
import com.mochyy.mochymusic.social.GuessSong
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Celebration
import androidx.compose.material.icons.rounded.ContentCut
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.Groups
import androidx.compose.material.icons.rounded.Headphones
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.LocalFlorist
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Nightlife
import androidx.compose.material.icons.rounded.Radio
import androidx.compose.material.icons.rounded.RecordVoiceOver
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.ShowChart
import androidx.compose.material.icons.rounded.Smartphone
import androidx.compose.material.icons.rounded.WorkspacePremium
import androidx.compose.ui.graphics.vector.ImageVector
import com.mochyy.mochymusic.ui.component.FlameColors
import com.mochyy.mochymusic.ui.component.GlyphMotion
import com.mochyy.mochymusic.ui.component.GlyphText
import com.mochyy.mochymusic.ui.component.GoldColors
import com.mochyy.mochymusic.ui.component.ReGlyph
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.recap.RecapSnippetPlayer
import com.mochyy.mochymusic.ui.utils.resize
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.roundToInt

const val GuessGameRoute = "guess_song"

private val GSurfaceHi = Color(0xFF2F2F2F)
private val GMuted = Color(0xFFB5B5B5)
private val GFaint = Color(0xFF7A7A7A)
private val GRight = Color(0xFF23D17A)
private val GWrong = Color(0xFFFF4D5E)
private val GHero = TextStyle(fontWeight = FontWeight.Black, fontSize = 38.sp, letterSpacing = (-1.4).sp, color = Color.White)
private val GTitle = TextStyle(fontWeight = FontWeight.Bold, fontSize = 23.sp, letterSpacing = (-0.6).sp, color = Color.White)
private val GMono = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 12.sp, color = GMuted, letterSpacing = 0.8.sp)
private val GBody = TextStyle(fontSize = 15.sp, color = Color.White)
private val GSmall = TextStyle(fontSize = 13.sp, color = GMuted)

// ---- how each category looks ------------------------------------------------------------------------------------

/** a category's emoji and the two colours its tile, its glow and its record label wear */
internal data class GuessLook(val icon: ImageVector, val colors: List<Color>)

private fun look(icon: ImageVector, a: Long, b: Long) = GuessLook(icon, listOf(Color(a), Color(b)))

internal fun GuessCategory.look(): GuessLook = when (this) {
    GuessCategory.Likes -> look(Icons.Rounded.Favorite, 0xFFFF4D8D, 0xFFB57BFF)
    GuessCategory.MostPlayed -> look(Icons.Rounded.Repeat, 0xFF7B5CFF, 0xFF00B8FF)
    GuessCategory.Hits -> look(Icons.Rounded.LocalFireDepartment, 0xFFFF5A36, 0xFFFFB03C)
    GuessCategory.Pop -> look(Icons.Rounded.Mic, 0xFFFF5CC8, 0xFFFF9A3C)
    GuessCategory.HipHop -> look(Icons.Rounded.Headphones, 0xFFFFC94D, 0xFFFF6A3D)
    GuessCategory.RnB -> look(Icons.Rounded.Nightlife, 0xFF9D4DFF, 0xFFFF4D8D)
    GuessCategory.Throwbacks -> look(Icons.Rounded.History, 0xFF00C2A8, 0xFF7B5CFF)
    GuessCategory.TwoThousands -> look(Icons.Rounded.Album, 0xFF00B8FF, 0xFFB57BFF)
    GuessCategory.TwentyTens -> look(Icons.Rounded.Smartphone, 0xFF3AA0FF, 0xFF00D39A)
    GuessCategory.Nineties -> look(Icons.Rounded.Radio, 0xFFFF9A3C, 0xFFFF4D8D)
    GuessCategory.Rock -> look(Icons.Rounded.Bolt, 0xFFFF3B3B, 0xFF8E2DE2)
    GuessCategory.Latin -> look(Icons.Rounded.Celebration, 0xFFFF6A3D, 0xFFFFC94D)
    GuessCategory.KPop -> look(Icons.Rounded.AutoAwesome, 0xFFFF7AD9, 0xFF6AD8FF)
    GuessCategory.Viral -> look(Icons.Rounded.ShowChart, 0xFF00E08A, 0xFF00B8FF)
    GuessCategory.Anime -> look(Icons.Rounded.LocalFlorist, 0xFFFF8FB1, 0xFF8A7CFF)
}

private val ArtistLook = look(Icons.Rounded.RecordVoiceOver, 0xFF6A5CFF, 0xFFFF4D8D)
private val GameLook = GuessLook(Icons.Rounded.MusicNote, FriendsFx.Guess)

/** a running game only knows its category by name, so the look is found by that */
private fun lookFor(label: String): GuessLook =
    if (label.isBlank()) GameLook else GuessCategory.entries.firstOrNull { it.label == label }?.look() ?: ArtistLook

// the four answer tiles, each its own colour like a game show's buttons
private val OptionColors = listOf(
    listOf(Color(0xFFFF4D8D), Color(0xFFFF7A59)),
    listOf(Color(0xFF7B5CFF), Color(0xFF3AA0FF)),
    listOf(Color(0xFF00C2A8), Color(0xFF00D36B)),
    listOf(Color(0xFFFFB03C), Color(0xFFFF6A3D)),
)
private val OptionLetters = listOf("A", "B", "C", "D")

// ---- your own record, kept on this phone ------------------------------------------------------------------------

/** games played, best score and best streak, counted once per game on this phone; nothing leaves it */
internal object GuessStats {
    private fun prefs(context: Context) = context.getSharedPreferences("guess_song_stats", Context.MODE_PRIVATE)
    data class Record(val games: Int, val bestScore: Int, val bestStreak: Int, val wins: Int)

    fun read(context: Context): Record = prefs(context).let {
        Record(it.getInt("games", 0), it.getInt("best_score", 0), it.getInt("best_streak", 0), it.getInt("wins", 0))
    }

    fun record(context: Context, gameId: Long, me: GuessPlayer?, wonGame: Boolean) {
        if (gameId == 0L || me == null) return
        val p = prefs(context)
        if (p.getLong("last_game", 0L) == gameId) return
        p.edit {
            putLong("last_game", gameId)
            putInt("games", p.getInt("games", 0) + 1)
            putInt("best_score", maxOf(p.getInt("best_score", 0), me.score))
            putInt("best_streak", maxOf(p.getInt("best_streak", 0), me.bestStreak))
            if (wonGame) putInt("wins", p.getInt("wins", 0) + 1)
        }
    }
}

private fun Int.pts(): String = "%,d".format(this)

// ---- the page -----------------------------------------------------------------------------------------------------

@Composable
fun GuessGameScreen(navController: NavController) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val database = LocalDatabase.current
    val playerConnection = LocalPlayerConnection.current
    val session by GuessGame.session.collectAsState()

    // the clips play on their own little player; the real one waits paused until you leave
    val songSource = remember(playerConnection) { playerConnection?.service?.shareDataSourceFactory() }
    val clips = remember { RecapSnippetPlayer(context, scope, database, songSource) }
    // the answer's music video, loaded while the round is still running and kept on the clip's beat
    val deck = remember { GuessVideoDeck(context, scope) { playerConnection?.service } }
    DisposableEffect(deck) { onDispose { deck.release() } }
    var pausedMusic by remember { mutableStateOf(false) }
    DisposableEffect(clips) {
        onDispose {
            clips.release()
            if (pausedMusic) playerConnection?.player?.play()
            // turning the phone shouldn't end the game, only leaving the page does
            if ((context as? Activity)?.isChangingConfigurations != true) GuessGame.leave()
        }
    }

    val snap = session?.snapshot
    LaunchedEffect(snap?.songId, snap?.phase) {
        val snap = snap ?: run { clips.stop(); return@LaunchedEffect }
        val id = snap.songId
        when (snap.phase) {
            GuessPhase.Countdown, GuessPhase.Playing -> {
                val player = playerConnection?.player
                if (!pausedMusic && player?.isPlaying == true) {
                    player.pause()
                    pausedMusic = true
                }
                if (id != null) {
                    // loads during the countdown, starts the moment the round does
                    clips.setPaused(snap.phase == GuessPhase.Countdown)
                    clips.play(id, snap.clipStartMs, fadeInMs = 500L)
                    if (snap.phase == GuessPhase.Playing) clips.setPaused(false)
                }
            }
            // the song keeps going under the answer, then fades when the next one loads
            GuessPhase.Reveal -> clips.setPaused(false)
            else -> clips.stop()
        }
    }

    val roundVideo = snap?.videoId ?: snap?.reveal?.videoId
    LaunchedEffect(roundVideo, snap?.songId) {
        val s = snap ?: return@LaunchedEffect
        val song = s.songId ?: s.reveal?.song?.id
        if (roundVideo != null && song != null) deck.prepare(song, roundVideo, s.clipStartMs)
    }
    LaunchedEffect(snap?.phase, snap?.round) {
        when (snap?.phase) {
            GuessPhase.Reveal -> deck.start { clips.positionMs() }
            // a new round, or no more rounds: the last video goes
            GuessPhase.Countdown, GuessPhase.Done, GuessPhase.Lobby, null -> deck.reset()
            else -> Unit
        }
    }

    // a finished game goes into your own record once
    LaunchedEffect(snap?.phase, snap?.gameId) {
        val s = session ?: return@LaunchedEffect
        if (s.snapshot.phase != GuessPhase.Done) return@LaunchedEffect
        val ranked = s.snapshot.players.sortedByDescending { it.score }
        val me = s.snapshot.players.firstOrNull { it.id == s.myId }
        GuessStats.record(context, s.snapshot.gameId, me, wonGame = ranked.size > 1 && ranked.first().id == s.myId && ranked.first().score > 0)
    }

    // the glow behind it all wears the category's colours; in the lobby it follows the tile you've picked
    var lobbyLook by remember { mutableStateOf<GuessLook?>(null) }
    val pageLook = when {
        session == null -> GameLook
        snap?.phase == GuessPhase.Lobby && session?.hosting == true -> lobbyLook ?: GameLook
        else -> lookFor(snap?.category.orEmpty())
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        AuroraBackdrop(pageLook.colors, key = "${pageLook.icon.name}-${snap?.phase}-${snap?.round}")
        // the answer's cover blooms behind the reveal
        val revealArt = snap?.reveal?.song?.artwork.takeIf { snap?.phase == GuessPhase.Reveal }
        AnimatedVisibility(revealArt != null, enter = fadeIn(tween(600)), exit = fadeOut(tween(400))) {
            Box(Modifier.fillMaxSize()) {
                AsyncImage(
                    model = revealArt?.resize(300, 300),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .fillMaxSize()
                        .graphicsLayer {
                            scaleX = 1.3f
                            scaleY = 1.3f
                        }
                        .blur(60.dp)
                        .alpha(0.75f),
                )
                Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.35f), Color.Black.copy(alpha = 0.85f)))))
            }
        }
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars)) {
            GuessTopBar(session) { navController.popBackStack() }
            val s = session
            val key = when {
                s == null -> "setup"
                s.ended -> "ended"
                s.snapshot.phase == GuessPhase.Countdown && s.snapshot.songId == null -> "loading"
                else -> "${s.snapshot.phase}-${s.snapshot.round}"
            }
            AnimatedContent(
                targetState = key,
                transitionSpec = {
                    (fadeIn(tween(280)) + scaleIn(tween(340), initialScale = 0.94f)) togetherWith
                        (fadeOut(tween(160)) + scaleOut(tween(220), targetScale = 1.04f))
                },
                label = "guessPhase",
                modifier = Modifier.weight(1f),
            ) { k ->
                val now = GuessGame.session.collectAsState().value
                if (now == null || k == "setup") {
                    SetupPage(onFriends = {
                        scope.launch { if (!GuessGame.host(withFriends = true)) TopToaster.show("Couldn't start a game, try again", iconRes = R.drawable.group) }
                    }, onSolo = {
                        scope.launch { GuessGame.host(withFriends = false) }
                    })
                } else when {
                    k == "ended" -> EndedPage(now.snapshot.hostId.isEmpty()) { navController.popBackStack() }
                    k == "loading" -> LoadingPage(now.snapshot.category)
                    now.snapshot.phase == GuessPhase.Lobby -> if (now.hosting) {
                        HostLobby(now, onLook = { lobbyLook = it }, onStart = { category, artist, rounds, typed, clip ->
                            GuessGame.start(database, category, artist, rounds, typed, clip) { TopToaster.show(it, iconRes = R.drawable.music_note) }
                        }, onEnd = { GuessGame.leave() })
                    } else {
                        GuestLobby(now) { GuessGame.leave(); navController.popBackStack() }
                    }
                    now.snapshot.phase == GuessPhase.Countdown -> CountdownPage(now)
                    now.snapshot.phase == GuessPhase.Playing -> PlayingPage(now)
                    now.snapshot.phase == GuessPhase.Reveal -> RevealPage(now, deck)
                    else -> PodiumPage(now, onAgain = { GuessGame.again() }, onLeave = { GuessGame.leave(); navController.popBackStack() }, onPlay = { song ->
                        // plays the whole song for real; the game's own clips are already done by now
                        playerConnection?.playQueue(YouTubeQueue(WatchEndpoint(videoId = song.id)))
                        pausedMusic = false
                        TopToaster.show("Playing ${song.title}", iconRes = R.drawable.music_note)
                    })
                }
            }
        }
        session?.takeIf { it.code != null }?.let { ReactionLayer(it.myId) }
    }
}

// ---- shared pieces ------------------------------------------------------------------------------------------------

/** frosted glass over the glow, instead of the friends tab's solid grey */
@Composable
private fun Glass(modifier: Modifier = Modifier, corner: Int = 24, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(corner.dp))
            .background(Color.White.copy(alpha = 0.07f))
            .border(1.dp, Color.White.copy(alpha = 0.09f), RoundedCornerShape(corner.dp))
            .padding(18.dp),
        content = content,
    )
}

/** a wide button filled with a gradient, the one thing to press on a page */
@Composable
private fun GlowButton(text: String, colors: List<Color>, modifier: Modifier = Modifier, icon: Int? = null, enabled: Boolean = true, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        modifier = modifier
            .pressBounce(interaction, pressedScale = 0.95f)
            .height(54.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .clip(CircleShape)
            .background(Brush.horizontalGradient(colors))
            .clickable(interactionSource = interaction, indication = null, enabled = enabled) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                onClick()
            }
            .padding(horizontal = 22.dp),
    ) {
        if (icon != null) {
            Icon(painterResource(icon), contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(10.dp))
        }
        Text(text, style = GBody.copy(fontWeight = FontWeight.Bold, fontSize = 16.sp))
    }
}

@Composable
private fun GuessTopBar(session: GuessSession?, onBack: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(start = HomeContentInset - 20.dp, end = HomeContentInset - 12.dp, top = 8.dp, bottom = 4.dp),
    ) {
        val interaction = remember { MutableInteractionSource() }
        Box(
            Modifier
                .pressBounce(interaction)
                .size(44.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.1f))
                .clickable(interactionSource = interaction, indication = null, onClick = onBack),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(R.drawable.arrow_back), contentDescription = "Back", tint = Color.White, modifier = Modifier.size(20.dp))
        }
        Spacer(Modifier.width(14.dp))
        Text("GUESS THE SONG", style = GMono.copy(color = Color.White.copy(alpha = 0.7f)), modifier = Modifier.weight(1f))
        val code = session?.code
        if (session != null && code != null && session.snapshot.phase != GuessPhase.Lobby) {
            Text(
                code,
                style = GMono.copy(color = Color.White, letterSpacing = 3.sp),
                modifier = Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.1f)).padding(horizontal = 12.dp, vertical = 6.dp),
            )
        }
    }
}

// ---- before a game ------------------------------------------------------------------------------------------------

@Composable
private fun SetupPage(onFriends: () -> Unit, onSolo: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var code by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val friendsOk = GuessGame.canPlayWithFriends()
    val stats = remember { GuessStats.read(context) }
    val spin = rememberSettlingSpin(Unit, turns = 4f)
    fun join() {
        if (busy || code.isBlank()) return
        busy = true
        scope.launch { error = GuessGame.join(code); busy = false }
    }
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues()),
    ) {
        Column(Modifier.fillMaxWidth().padding(top = 18.dp, bottom = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Vinyl(FriendsFx.Guess, spin, Modifier.size(168.dp))
            Spacer(Modifier.height(22.dp))
            Text("Guess the Song", style = GHero.copy(brush = Brush.horizontalGradient(listOf(Color.White, Color(0xFFFFC2D6), Color(0xFFFFD29A)))))
            Spacer(Modifier.height(6.dp))
            Text(
                "Hear a clip. Name it first. Faster answers score more.",
                style = GSmall.copy(fontSize = 15.sp, color = Color.White.copy(alpha = 0.7f)),
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = HomeContentInset),
            )
        }
        if (stats.games > 0) {
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.padding(horizontal = HomeContentInset - 12.dp, vertical = 14.dp),
            ) {
                StatChip("Games", stats.games.toString(), Modifier.weight(1f))
                StatChip("Best score", stats.bestScore.pts(), Modifier.weight(1f))
                StatChip("Best streak", "${stats.bestStreak}", Modifier.weight(1f), Icons.Rounded.LocalFireDepartment, FlameColors)
            }
        } else {
            Spacer(Modifier.height(14.dp))
        }
        ModeCard(
            icon = Icons.Rounded.Groups,
            title = "Play with friends",
            body = if (friendsOk) "Start a game and send the code" else "Sign in on the Friends tab to play together",
            colors = FriendsFx.Guess,
            enabled = friendsOk,
            onClick = onFriends,
        )
        Spacer(Modifier.height(10.dp))
        ModeCard(icon = Icons.Rounded.Headphones, title = "Play solo", body = "Just you against the clock", colors = FriendsFx.Room, onClick = onSolo)
        if (friendsOk) {
            SectionLabel("Join a friend")
            Column(Modifier.padding(horizontal = HomeContentInset - 12.dp)) {
                PillField(
                    value = code,
                    onValueChange = { code = it.take(20).uppercase(); error = null },
                    placeholder = "Got a game code?",
                    action = "Join",
                    busy = busy,
                    onAction = ::join,
                )
                AnimatedVisibility(error != null) {
                    Text(error.orEmpty(), style = GSmall.copy(color = GWrong), modifier = Modifier.padding(start = 20.dp, top = 8.dp))
                }
            }
        }
        SectionLabel("How it works")
        Glass {
            HowLine(Icons.Rounded.GraphicEq, "Everyone hears the same clip at the same time", FriendsFx.Live)
            HowLine(Icons.Rounded.Bolt, "Pick the right song or type it. Quicker = up to 1,000 points", GoldColors)
            HowLine(Icons.Rounded.LocalFireDepartment, "Win rounds in a row for a streak bonus", FlameColors)
            HowLine(Icons.Rounded.Lightbulb, "Typing? Clues drop in while the clip plays", GoldColors)
        }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun StatChip(label: String, value: String, modifier: Modifier, icon: ImageVector? = null, colors: List<Color>? = null) {
    Column(
        modifier
            .clip(RoundedCornerShape(18.dp))
            .background(Color.White.copy(alpha = 0.07f))
            .border(1.dp, Color.White.copy(alpha = 0.08f), RoundedCornerShape(18.dp))
            .padding(horizontal = 12.dp, vertical = 10.dp),
    ) {
        Text(label.uppercase(), style = GMono.copy(fontSize = 9.sp))
        if (icon != null) {
            GlyphText(icon, value, GBody.copy(fontWeight = FontWeight.Bold, fontSize = 17.sp), colors = colors, iconSize = 17.dp)
        } else {
            Text(value, style = GBody.copy(fontWeight = FontWeight.Bold, fontSize = 17.sp), maxLines = 1)
        }
    }
}

@Composable
private fun HowLine(icon: ImageVector, text: String, colors: List<Color>) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 7.dp)) {
        Box(Modifier.size(32.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
            ReGlyph(icon, size = 17.dp, colors = colors)
        }
        Spacer(Modifier.width(12.dp))
        Text(text, style = GBody.copy(fontSize = 14.sp))
    }
}

@Composable
private fun ModeCard(icon: ImageVector, title: String, body: String, colors: List<Color>, enabled: Boolean = true, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .pressBounce(interaction, pressedScale = 0.96f)
            .fillMaxWidth()
            .height(92.dp)
            .alpha(if (enabled) 1f else 0.45f)
            .clip(RoundedCornerShape(26.dp))
            .background(Brush.linearGradient(colors))
            .drawWithCache {
                val sheen = Brush.radialGradient(0f to Color.White.copy(alpha = 0.3f), 1f to Color.Transparent, center = Offset(size.width * 0.1f, 0f), radius = size.width * 0.8f)
                onDrawBehind { drawRect(sheen) }
            }
            .clickable(interactionSource = interaction, indication = null, enabled = enabled) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                onClick()
            }
            .padding(horizontal = 18.dp),
    ) {
        Box(Modifier.size(52.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.22f)), contentAlignment = Alignment.Center) {
            ReGlyph(icon, size = 26.dp)
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = GBody.copy(fontWeight = FontWeight.Bold, fontSize = 18.sp))
            Text(body, style = GSmall.copy(color = Color.White.copy(alpha = 0.82f)), maxLines = 2)
        }
        Icon(painterResource(R.drawable.play), contentDescription = null, tint = Color.White, modifier = Modifier.size(22.dp))
    }
}

// ---- the lobby ----------------------------------------------------------------------------------------------------

@Composable
private fun HostLobby(
    s: GuessSession,
    onLook: (GuessLook) -> Unit,
    onStart: (GuessCategory, String?, Int, Boolean, Long) -> Unit,
    onEnd: () -> Unit,
) {
    val context = LocalContext.current
    var category by rememberSaveable { mutableStateOf(GuessCategory.Hits) }
    var byArtist by rememberSaveable { mutableStateOf(false) }
    var artist by rememberSaveable { mutableStateOf("") }
    var rounds by rememberSaveable { mutableIntStateOf(10) }
    var typed by rememberSaveable { mutableStateOf(false) }
    var clip by rememberSaveable { mutableLongStateOf(20_000L) }
    val picked = if (byArtist) ArtistLook else category.look()
    LaunchedEffect(picked) { onLook(picked) }
    val code = s.code
    Column(Modifier.fillMaxSize()) {
        Column(
            Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState()),
        ) {
            if (code != null) {
                Spacer(Modifier.height(10.dp))
                Glass {
                    Text("GAME CODE", style = GMono.copy(fontSize = 10.sp))
                    Spacer(Modifier.height(10.dp))
                    CodeTiles(code)
                    Spacer(Modifier.height(14.dp))
                    Pill("Share code", primary = true, icon = R.drawable.share, modifier = Modifier.fillMaxWidth()) {
                        val text = "Play Guess the Song with me on Re:Play 🎵 game code $code"
                        context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), "Share game"))
                    }
                }
                SectionLabel("Players", trailing = "${s.snapshot.players.size}")
                PlayerBubbles(s.snapshot, s.myId)
            }
            SectionLabel("Category")
            CategoryGrid(
                picked = if (byArtist) null else category,
                artistPicked = byArtist,
                onPick = { category = it; byArtist = false },
                onArtist = { byArtist = true },
            )
            AnimatedVisibility(byArtist) {
                Column(Modifier.padding(start = HomeContentInset - 12.dp, end = HomeContentInset - 12.dp, top = 10.dp)) {
                    PlainField(artist, { artist = it.take(60) }, "Which artist?")
                }
            }
            SectionLabel("Rounds")
            ChoiceRow(listOf("5", "10", "15"), rounds.toString()) { rounds = it.toInt() }
            SectionLabel("Clip length")
            ChoiceRow(GuessClipLengths.map { "${it / 1000}s" }, "${clip / 1000}s") { label -> clip = (label.removeSuffix("s").toLongOrNull() ?: 20L) * 1000L }
            SectionLabel("Answer by")
            ChoiceRow(listOf("Picking", "Typing"), if (typed) "Typing" else "Picking") { typed = it == "Typing" }
            Text(
                if (typed) "Type the song's name. Small typos are fine, and clues drop in as the clip plays." else "Four songs, one pick each. A wrong pick sits out the round.",
                style = GSmall,
                modifier = Modifier.padding(start = HomeContentInset, end = HomeContentInset, top = 10.dp),
            )
            Spacer(Modifier.height(20.dp))
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier
                .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues())
                .padding(horizontal = HomeContentInset - 12.dp, vertical = 12.dp),
        ) {
            val ready = !byArtist || artist.isNotBlank()
            GlowButton("Start", picked.colors, Modifier.weight(1f), icon = R.drawable.play, enabled = ready) {
                onStart(category, artist.takeIf { byArtist }, rounds, typed, clip)
            }
            Pill(if (code != null) "End" else "Back", onClick = onEnd)
        }
    }
}

/** the game code as big letter tiles, easy to read out loud */
@Composable
private fun CodeTiles(code: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
        code.forEachIndexed { i, ch ->
            val pop = remember { Animatable(0.6f) }
            LaunchedEffect(Unit) {
                delay(60L * i)
                pop.animateTo(1f, spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessMediumLow))
            }
            Box(
                Modifier
                    .weight(1f)
                    .aspectRatio(0.82f)
                    .scale(pop.value)
                    .clip(RoundedCornerShape(16.dp))
                    .background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.16f), Color.White.copy(alpha = 0.05f))))
                    .border(1.dp, Color.White.copy(alpha = 0.14f), RoundedCornerShape(16.dp)),
                contentAlignment = Alignment.Center,
            ) {
                Text(ch.toString(), style = GTitle.copy(fontSize = 30.sp, fontFamily = FontFamily.Monospace))
            }
        }
    }
}

/** everyone in the game as faces that pop in as they join */
@Composable
private fun PlayerBubbles(snap: GuessSnapshot, myId: String) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = HomeContentInset - 8.dp),
    ) {
        snap.players.forEach { p ->
            androidx.compose.runtime.key(p.id) {
                val pop = remember { Animatable(0f) }
                LaunchedEffect(Unit) { pop.animateTo(1f, spring(dampingRatio = 0.45f, stiffness = Spring.StiffnessMediumLow)) }
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(64.dp).scale(pop.value)) {
                    Box {
                        Box(Modifier.size(60.dp).clip(CircleShape).border(2.dp, Brush.sweepGradient(FriendsFx.Live), CircleShape).padding(4.dp)) {
                            Avatar(p.name, null, 52.dp, userId = p.id)
                        }
                        if (p.id == snap.hostId) {
                            ReGlyph(Icons.Rounded.WorkspacePremium, Modifier.align(Alignment.TopEnd), size = 16.dp, colors = GoldColors, motion = GlyphMotion.Bob)
                        }
                    }
                    Spacer(Modifier.height(6.dp))
                    Text(if (p.id == myId) "You" else p.name.substringBefore(' '), style = GSmall.copy(color = Color.White, fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

@Composable
private fun GuestLobby(s: GuessSession, onLeave: () -> Unit) {
    val pulse = rememberInfiniteTransition(label = "wait")
    val glow by pulse.animateFloat(0.4f, 1f, infiniteRepeatable(tween(900), RepeatMode.Reverse), label = "waitGlow")
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Spacer(Modifier.height(10.dp))
        Glass {
            Row(verticalAlignment = Alignment.CenterVertically) {
                EqualizerBars(playing = true, modifier = Modifier.height(24.dp))
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text("GAME ${s.code.orEmpty()}", style = GMono.copy(fontSize = 10.sp))
                    Text(
                        if (s.snapshot.hostName.isNotBlank()) "Waiting for ${s.snapshot.hostName} to start" else "Joining…",
                        style = GBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 17.sp),
                        modifier = Modifier.alpha(glow),
                    )
                }
            }
        }
        if (s.snapshot.players.isNotEmpty()) {
            SectionLabel("Players", trailing = "${s.snapshot.players.size}")
            PlayerBubbles(s.snapshot, s.myId)
        }
        Spacer(Modifier.height(20.dp))
        Box(Modifier.padding(horizontal = HomeContentInset - 12.dp)) {
            Pill("Leave", modifier = Modifier.fillMaxWidth(), onClick = onLeave)
        }
    }
}

@Composable
private fun CategoryGrid(picked: GuessCategory?, artistPicked: Boolean, onPick: (GuessCategory) -> Unit, onArtist: () -> Unit) {
    val tiles: List<Pair<GuessCategory?, String>> = GuessCategory.entries.map { it to it.label } + (null to "An artist")
    Column(Modifier.padding(horizontal = HomeContentInset - 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        tiles.chunked(2).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { (cat, label) ->
                    val on = if (cat == null) artistPicked else cat == picked
                    CategoryTile(
                        label = label,
                        look = cat?.look() ?: ArtistLook,
                        on = on,
                        modifier = Modifier.weight(1f),
                    ) { if (cat == null) onArtist() else onPick(cat) }
                }
                if (row.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun CategoryTile(label: String, look: GuessLook, on: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val lit by animateFloatAsState(if (on) 1f else 0f, spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessMedium), label = "catTile")
    Box(
        modifier
            .pressBounce(interaction, pressedScale = 0.94f)
            .height(72.dp)
            .scale(1f + 0.03f * lit)
            .clip(RoundedCornerShape(20.dp))
            .background(Color.White.copy(alpha = 0.06f))
            .drawWithCache {
                val fill = Brush.linearGradient(look.colors)
                onDrawBehind { drawRect(fill, alpha = 0.22f + 0.78f * lit) }
            }
            .border(if (on) 2.dp else 1.dp, Color.White.copy(alpha = if (on) 0.9f else 0.08f), RoundedCornerShape(20.dp))
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                onClick()
            }
            .padding(horizontal = 14.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            ReGlyph(look.icon, size = 22.dp)
            Spacer(Modifier.width(10.dp))
            Text(label, style = GBody.copy(fontWeight = FontWeight.Bold, fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            if (on) Icon(painterResource(R.drawable.check), contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun ChoiceRow(options: List<String>, picked: String, onPick: (String) -> Unit) {
    val haptics = LocalHapticFeedback.current
    Row(
        modifier = Modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .fillMaxWidth()
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.07f))
            .border(1.dp, Color.White.copy(alpha = 0.08f), CircleShape)
            .padding(4.dp),
    ) {
        options.forEach { o ->
            val on = o == picked
            val bg by animateColorAsState(if (on) Color.White else Color.Transparent, tween(180), label = "choice")
            Box(
                Modifier
                    .weight(1f)
                    .height(40.dp)
                    .clip(CircleShape)
                    .background(bg)
                    .clickable {
                        haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                        onPick(o)
                    },
                contentAlignment = Alignment.Center,
            ) {
                Text(o, style = GBody.copy(color = if (on) Color.Black else Color.White, fontWeight = FontWeight.SemiBold, fontSize = 14.sp))
            }
        }
    }
}

@Composable
private fun PlainField(value: String, onValueChange: (String) -> Unit, placeholder: String, onGo: (() -> Unit)? = null) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(52.dp)
            .clip(CircleShape)
            .background(GSurfaceHi)
            .padding(horizontal = 20.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        if (value.isEmpty()) Text(placeholder, style = GBody.copy(color = GFaint))
        BasicTextField(
            value = value,
            onValueChange = onValueChange,
            singleLine = true,
            textStyle = GBody,
            cursorBrush = SolidColor(Color.White),
            keyboardOptions = KeyboardOptions(imeAction = if (onGo != null) ImeAction.Go else ImeAction.Done),
            keyboardActions = KeyboardActions(onGo = { onGo?.invoke() }),
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

// ---- rounds -------------------------------------------------------------------------------------------------------

/** milliseconds left in the current phase, ticking */
@Composable
private fun rememberLeft(s: GuessSession): Long {
    var left by remember { mutableLongStateOf((s.phaseEndsAt - SystemClock.elapsedRealtime()).coerceAtLeast(0)) }
    LaunchedEffect(s.phaseEndsAt) {
        while (true) {
            left = (s.phaseEndsAt - SystemClock.elapsedRealtime()).coerceAtLeast(0)
            if (left == 0L) break
            delay(50)
        }
    }
    return left
}

@Composable
private fun LoadingPage(category: String) {
    val look = lookFor(category)
    val spin = rememberInfiniteTransition(label = "load")
    val angle by spin.animateFloat(0f, 360f, infiniteRepeatable(tween(1600, easing = LinearEasing)), label = "loadSpin")
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Vinyl(look.colors, { angle }, Modifier.size(140.dp))
        Spacer(Modifier.height(24.dp))
        Text("Finding songs", style = GTitle)
        if (category.isNotBlank()) GlyphText(look.icon, category, GSmall.copy(fontSize = 15.sp), colors = look.colors)
    }
}

/** round x of y, the category, and a bar of segments filling up as the game goes */
@Composable
private fun RoundLabel(s: GuessSnapshot) {
    val look = lookFor(s.category)
    Column(Modifier.fillMaxWidth().padding(horizontal = HomeContentInset, vertical = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("ROUND ${s.round} OF ${s.rounds}", style = GMono.copy(color = Color.White.copy(alpha = 0.8f)), modifier = Modifier.weight(1f))
            GlyphText(look.icon, s.category.uppercase(), GMono, colors = look.colors, iconSize = 13.dp)
        }
        if (s.double && s.phase != GuessPhase.Reveal) {
            Spacer(Modifier.height(8.dp))
            DoubleBanner(Modifier.align(Alignment.CenterHorizontally))
        }
        Spacer(Modifier.height(8.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.fillMaxWidth().height(4.dp)) {
            repeat(s.rounds.coerceAtLeast(1)) { i ->
                Box(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(CircleShape)
                        .background(
                            when {
                                i < s.round - 1 -> Brush.horizontalGradient(look.colors)
                                i == s.round - 1 -> SolidColor(Color.White)
                                else -> SolidColor(Color.White.copy(alpha = 0.14f))
                            },
                        ),
                )
            }
        }
    }
}

@Composable
private fun CountdownPage(s: GuessSession) {
    val left = rememberLeft(s)
    val n = ceil(left / 1000.0).toInt().coerceIn(1, 3)
    val haptics = LocalHapticFeedback.current
    val look = lookFor(s.snapshot.category)
    val ring = remember { Animatable(0f) }
    LaunchedEffect(n) {
        haptics.performHapticFeedback(HapticFeedbackType.SegmentFrequentTick)
        ring.snapTo(0f)
        ring.animateTo(1f, tween(900, easing = FastOutSlowInEasing))
    }
    Column(Modifier.fillMaxSize()) {
        RoundLabel(s.snapshot)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            // a ring that bursts out on every tick
            Canvas(Modifier.size(300.dp)) {
                val r = size.minDimension / 2f * (0.35f + 0.65f * ring.value)
                drawCircle(
                    Brush.sweepGradient(look.colors + look.colors.first()),
                    r,
                    style = Stroke(6.dp.toPx() * (1f - ring.value) + 1f),
                    alpha = 1f - ring.value,
                )
            }
            AnimatedContent(
                targetState = n,
                transitionSpec = {
                    (scaleIn(spring(dampingRatio = 0.45f, stiffness = Spring.StiffnessMediumLow), initialScale = 2f) + fadeIn(tween(120))) togetherWith
                        (scaleOut(tween(220), targetScale = 0.4f) + fadeOut(tween(180)))
                },
                label = "countdown",
            ) { num ->
                Text("$num", style = GHero.copy(fontSize = 150.sp, letterSpacing = (-6).sp, brush = Brush.verticalGradient(listOf(Color.White, look.colors.first()))))
            }
        }
        Text(
            if (s.snapshot.double) "Last one counts twice" else "Get ready",
            style = GSmall.copy(fontSize = 16.sp, color = if (s.snapshot.double) FriendsFx.Gold else Color.White.copy(alpha = 0.7f)),
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(bottom = 80.dp),
        )
    }
}

@Composable
private fun PlayingPage(s: GuessSession) {
    val snap = s.snapshot
    val left = rememberLeft(s)
    val total = snap.clipMs.coerceAtLeast(1L).toFloat()
    val iAnswered = s.myId in snap.answered
    val look = lookFor(snap.category)
    // the record turns for as long as the clip plays
    val turn = rememberInfiniteTransition(label = "record")
    val angle by turn.animateFloat(0f, 360f, infiniteRepeatable(tween(2400, easing = LinearEasing)), label = "recordSpin")
    Column(
        Modifier
            .fillMaxSize()
            .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues()),
    ) {
        RoundLabel(snap)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            TimerRecord(
                progress = (left / total).coerceIn(0f, 1f),
                seconds = ceil(left / 1000.0).toInt(),
                colors = look.colors,
                angle = { angle },
            )
        }
        val streak = snap.players.firstOrNull { it.id == s.myId }?.streak ?: 0
        if (streak >= 2) {
            Box(Modifier.fillMaxWidth().padding(bottom = 8.dp), contentAlignment = Alignment.Center) {
                GlyphText(Icons.Rounded.LocalFireDepartment, "$streak in a row, keep it going", GSmall.copy(color = FriendsFx.Gold, fontWeight = FontWeight.SemiBold), colors = FlameColors, motion = GlyphMotion.Flicker)
            }
        }
        if (snap.typed) {
            Hints(snap.hints)
            TypeAnswer(s)
        } else {
            var mine by remember(snap.round) { mutableStateOf<String?>(null) }
            val cut = snap.cuts[s.myId].orEmpty()
            Column(
                Modifier.padding(horizontal = HomeContentInset - 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                snap.options.chunked(2).forEachIndexed { row, pair ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        pair.forEachIndexed { col, o ->
                            val i = row * 2 + col
                            OptionTile(
                                letter = OptionLetters[i % 4],
                                title = o.title,
                                artist = o.artist,
                                colors = OptionColors[i % 4],
                                state = when {
                                    mine == o.id -> OptionLook.Picked
                                    iAnswered || o.id in cut -> OptionLook.Dimmed
                                    else -> OptionLook.Open
                                },
                                modifier = Modifier.weight(1f),
                            ) {
                                if (!iAnswered && o.id !in cut) {
                                    mine = o.id
                                    GuessGame.pick(o.id)
                                }
                            }
                        }
                        if (pair.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
                val me = snap.players.firstOrNull { it.id == s.myId }
                if (!iAnswered && me != null) {
                    Box(Modifier.fillMaxWidth().padding(top = 2.dp), contentAlignment = Alignment.Center) {
                        FiftyButton(used = me.fiftyUsed) { GuessGame.fifty() }
                    }
                }
                Text(
                    if (iAnswered) "Locked in. Waiting for the others…" else if (cut.isNotEmpty()) "Two gone. Right answers count 60% now" else "Faster right picks score more",
                    style = GSmall.copy(color = Color.White.copy(alpha = 0.65f)),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
                )
            }
        }
        Spacer(Modifier.height(12.dp))
        ScoreStrip(snap, s.myId)
        Spacer(Modifier.height(8.dp))
    }
}

/** the clues so far, popping in one at a time */
@Composable
private fun Hints(hints: List<String>) {
    Column(
        Modifier.fillMaxWidth().padding(horizontal = HomeContentInset - 12.dp, vertical = 4.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        hints.forEach { hint ->
            androidx.compose.runtime.key(hint) {
                var shown by remember { mutableStateOf(false) }
                LaunchedEffect(Unit) { shown = true }
                AnimatedVisibility(shown, enter = fadeIn(tween(300)) + expandVertically(spring(dampingRatio = 0.7f))) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color.White.copy(alpha = 0.1f))
                            .border(1.dp, FriendsFx.Gold.copy(alpha = 0.35f), CircleShape)
                            .padding(horizontal = 14.dp, vertical = 7.dp),
                    ) {
                        ReGlyph(Icons.Rounded.Lightbulb, size = 15.dp, colors = GoldColors)
                        Spacer(Modifier.width(8.dp))
                        Text(
                            hint,
                            style = GBody.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold, fontFamily = if (hint.contains('_')) FontFamily.Monospace else FontFamily.Default),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

private enum class OptionLook { Open, Picked, Dimmed }

@Composable
private fun OptionTile(letter: String, title: String, artist: String, colors: List<Color>, state: OptionLook, modifier: Modifier, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val picked = state == OptionLook.Picked
    val lift by animateFloatAsState(if (picked) 1f else 0f, spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessMedium), label = "optionLift")
    val fade by animateFloatAsState(if (state == OptionLook.Dimmed) 0.32f else 1f, tween(220), label = "optionFade")
    Box(
        modifier
            .pressBounce(interaction, pressedScale = 0.94f)
            .height(92.dp)
            .alpha(fade)
            .scale(1f + 0.04f * lift)
            .clip(RoundedCornerShape(22.dp))
            .background(Brush.linearGradient(colors))
            .border(if (picked) 3.dp else 0.dp, if (picked) Color.White else Color.Transparent, RoundedCornerShape(22.dp))
            .clickable(interactionSource = interaction, indication = null, enabled = state == OptionLook.Open) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                onClick()
            }
            .padding(12.dp),
    ) {
        Box(
            Modifier.size(24.dp).clip(CircleShape).background(Color.White.copy(alpha = if (picked) 1f else 0.25f)),
            contentAlignment = Alignment.Center,
        ) {
            if (picked) {
                Icon(painterResource(R.drawable.check), contentDescription = null, tint = colors.first(), modifier = Modifier.size(15.dp))
            } else {
                Text(letter, style = GMono.copy(color = Color.White, fontWeight = FontWeight.Bold, fontSize = 11.sp))
            }
        }
        Column(Modifier.align(Alignment.BottomStart)) {
            Text(title, style = GBody.copy(fontWeight = FontWeight.Bold, fontSize = 14.sp, lineHeight = 17.sp), maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(artist, style = GSmall.copy(color = Color.White.copy(alpha = 0.78f), fontSize = 11.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun TypeAnswer(s: GuessSession) {
    val haptics = LocalHapticFeedback.current
    var text by remember(s.snapshot.round) { mutableStateOf("") }
    val misses = s.snapshot.misses[s.myId] ?: 0
    val shake = remember { Animatable(0f) }
    LaunchedEffect(misses) {
        if (misses == 0) return@LaunchedEffect
        haptics.performHapticFeedback(HapticFeedbackType.Reject)
        for (x in listOf(18f, -14f, 10f, -6f, 0f)) shake.animateTo(x, tween(55))
    }
    fun send() {
        if (text.isBlank()) return
        GuessGame.type(text)
        text = ""
    }
    Column(Modifier.padding(horizontal = HomeContentInset - 12.dp, vertical = 6.dp)) {
        Box(Modifier.offset { IntOffset(shake.value.roundToInt(), 0) }) {
            PillField(
                value = text,
                onValueChange = { text = it.take(120) },
                placeholder = "Type the song's name",
                action = "Guess",
                busy = false,
                onAction = ::send,
            )
        }
        Text(
            if (misses > 0) "Not it, try again ($misses)" else "First right name gets the points",
            style = GSmall.copy(color = if (misses > 0) GWrong else Color.White.copy(alpha = 0.65f)),
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
        )
    }
}

/** the timer as a glowing ring round a spinning record, the seconds under it; it turns red for the last five */
@Composable
private fun TimerRecord(progress: Float, seconds: Int, colors: List<Color>, angle: () -> Float) {
    val shown by animateFloatAsState(progress, tween(90, easing = LinearEasing), label = "timer")
    val urgent = seconds <= 5
    val ringColors = if (urgent) listOf(GWrong, Color(0xFFFF9A3C)) else colors
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .sizeIn(maxWidth = 250.dp, maxHeight = 250.dp)
                .fillMaxHeight(0.82f)
                .aspectRatio(1f, matchHeightConstraintsFirst = true),
        ) {
            Canvas(Modifier.matchParentSize()) {
                val stroke = 9.dp.toPx()
                val inset = stroke / 2
                val arcSize = Size(size.width - stroke, size.height - stroke)
                val sweep = Brush.sweepGradient(ringColors + ringColors.first())
                drawArc(Color.White.copy(alpha = 0.1f), 0f, 360f, false, Offset(inset, inset), arcSize, style = Stroke(stroke))
                // a soft halo under the arc, then the arc itself
                drawArc(sweep, -90f, 360f * shown, false, Offset(inset, inset), arcSize, alpha = 0.18f, style = Stroke(stroke * 2.6f, cap = StrokeCap.Round))
                drawArc(sweep, -90f, 360f * shown, false, Offset(inset, inset), arcSize, style = Stroke(stroke, cap = StrokeCap.Round))
            }
            Vinyl(colors, angle, Modifier.fillMaxSize(0.8f))
        }
        Spacer(Modifier.height(10.dp))
        Text("$seconds", style = GTitle.copy(fontSize = 34.sp, color = if (urgent) GWrong else Color.White, fontFamily = FontFamily.Monospace))
    }
}

/** five bars bouncing like a little equalizer, mochy's "something's playing" sign */
@Composable
private fun EqualizerBars(playing: Boolean, modifier: Modifier = Modifier, color: Color = Color.White) {
    val t = rememberInfiniteTransition(label = "eq")
    val speeds = listOf(520, 380, 610, 450, 340)
    val levels = speeds.mapIndexed { i, ms ->
        t.animateFloat(
            initialValue = 0.25f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(tween(ms, delayMillis = i * 40), RepeatMode.Reverse),
            label = "eq$i",
        )
    }
    Canvas(modifier.width(46.dp)) {
        val bar = size.width / 9f
        levels.forEachIndexed { i, level ->
            val h = size.height * (if (playing) level.value else 0.25f)
            drawRoundRect(
                color = color,
                topLeft = Offset(i * bar * 2f, size.height - h),
                size = Size(bar, h),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(bar / 2f),
            )
        }
    }
}

@Composable
private fun ScoreStrip(snap: GuessSnapshot, myId: String) {
    if (snap.players.size < 2) return
    Row(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = HomeContentInset - 12.dp),
    ) {
        snap.players.sortedByDescending { it.score }.forEach { p ->
            val answered = !snap.typed && p.id in snap.answered && snap.phase == GuessPhase.Playing
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(Color.White.copy(alpha = if (p.id == myId) 0.16f else 0.08f))
                    .border(1.5.dp, if (answered) Color.White.copy(alpha = 0.8f) else Color.Transparent, CircleShape)
                    .padding(start = 4.dp, end = 12.dp, top = 4.dp, bottom = 4.dp),
            ) {
                Avatar(p.name, null, 26.dp, userId = p.id)
                Spacer(Modifier.width(8.dp))
                Text(if (p.id == myId) "You" else p.name.substringBefore(' '), style = GSmall.copy(color = Color.White), maxLines = 1)
                Spacer(Modifier.width(8.dp))
                Text(p.score.pts(), style = GMono.copy(color = Color.White, fontWeight = FontWeight.Bold))
                if (p.streak >= 2) GlyphText(Icons.Rounded.LocalFireDepartment, "${p.streak}", GMono.copy(color = FriendsFx.Gold, fontSize = 11.sp), Modifier.padding(start = 4.dp), colors = FlameColors, iconSize = 12.dp)
            }
        }
    }
}

@Composable
private fun RevealPage(s: GuessSession, deck: GuessVideoDeck) {
    val snap = s.snapshot
    val reveal = snap.reveal ?: return
    val left = rememberLeft(s)
    val haptics = LocalHapticFeedback.current
    val look = lookFor(snap.category)
    val iWon = reveal.winnerId == s.myId
    LaunchedEffect(reveal.song.id) {
        haptics.performHapticFeedback(if (iWon) HapticFeedbackType.Confirm else HapticFeedbackType.LongPress)
    }
    // the points float up off the card and fade
    val rise = remember { Animatable(0f) }
    LaunchedEffect(reveal.song.id) {
        delay(350)
        rise.animateTo(1f, tween(1500, easing = FastOutSlowInEasing))
    }
    // the title and the rest slide up one after another
    val enter = remember { Animatable(0f) }
    LaunchedEffect(reveal.song.id) { enter.animateTo(1f, tween(900, easing = FastOutSlowInEasing)) }
    fun Modifier.step(i: Int) = graphicsLayer {
        val v = ((enter.value - i * 0.12f) / 0.6f).coerceIn(0f, 1f)
        alpha = v
        translationY = (1f - v) * 24.dp.toPx()
    }
    // how everyone moved on the board this round: the winner's points come off to find where they stood before
    val before = snap.players.map { if (it.id == reveal.winnerId) it.copy(score = it.score - reveal.points) else it }
        .sortedByDescending { it.score }.map { it.id }
    val after = snap.players.sortedByDescending { it.score }.map { it.id }
    val climbed = after.mapIndexedNotNull { i, id -> before.indexOf(id).takeIf { it > i }?.let { id to it - i } }.toMap()
    val solo = snap.players.size < 2
    Box(Modifier.fillMaxSize()) {
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues())
                .padding(bottom = if (solo) 0.dp else 64.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            RoundLabel(snap)
            Spacer(Modifier.height(6.dp))
            Box(Modifier.padding(horizontal = HomeContentInset - 12.dp), contentAlignment = Alignment.Center) {
                RevealMedia(reveal, deck, look.colors)
                if (reveal.winnerId != null && reveal.points > 0) {
                    Text(
                        "+${reveal.points.pts()}",
                        style = GHero.copy(fontSize = 52.sp, brush = Brush.verticalGradient(listOf(Color.White, FriendsFx.Gold))),
                        modifier = Modifier.graphicsLayer {
                            val r = rise.value
                            translationY = -r * 120.dp.toPx()
                            alpha = if (r < 0.65f) 1f else (1f - r) / 0.35f
                            val grow = 0.5f + 0.7f * (r.coerceAtMost(0.25f) / 0.25f)
                            scaleX = grow
                            scaleY = grow
                        },
                    )
                }
            }
            Spacer(Modifier.height(18.dp))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().padding(horizontal = HomeContentInset).step(0),
            ) {
                AsyncImage(
                    model = reveal.song.artwork?.resize(120, 120),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.size(52.dp).clip(RoundedCornerShape(12.dp)).background(GSurfaceHi),
                )
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text("IT WAS", style = GMono.copy(color = look.colors.first().copy(alpha = 0.9f), fontSize = 10.sp, fontWeight = FontWeight.Bold))
                    Text(reveal.song.title, style = GTitle.copy(fontSize = 24.sp), maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text(reveal.song.artist, style = GSmall.copy(fontSize = 15.sp, color = Color.White.copy(alpha = 0.7f)), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            Spacer(Modifier.height(16.dp))
            val (line, tint) = when {
                iWon -> "You got it!" to GRight
                reveal.winnerName != null -> "${reveal.winnerName} got it" to Color.White
                else -> "Nobody got it" to GMuted
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .step(1)
                    .clip(CircleShape)
                    .background(if (iWon) GRight.copy(alpha = 0.2f) else Color.White.copy(alpha = 0.08f))
                    .border(1.dp, if (iWon) GRight.copy(alpha = 0.5f) else Color.White.copy(alpha = 0.08f), CircleShape)
                    .padding(start = if (reveal.winnerId != null) 6.dp else 18.dp, end = 18.dp, top = 6.dp, bottom = 6.dp),
            ) {
                if (reveal.winnerId != null) {
                    Avatar(reveal.winnerName.orEmpty(), null, 28.dp, userId = reveal.winnerId)
                    Spacer(Modifier.width(10.dp))
                }
                Text(line, style = GBody.copy(color = tint, fontWeight = FontWeight.SemiBold))
                reveal.winnerMs?.let {
                    Text("  ·  ${"%.1f".format(it / 1000f)}s", style = GBody.copy(color = tint.copy(alpha = 0.7f)))
                }
            }
            val badges = buildList {
                if (reveal.streak >= 2) add(Triple(Icons.Rounded.LocalFireDepartment, "${reveal.streak} IN A ROW", listOf(Color(0xFFFF7A1A), FriendsFx.Gold)))
                if (reveal.double && reveal.winnerId != null) add(Triple(Icons.Rounded.Bolt, "×2 DOUBLE", listOf(Color(0xFFFFB020), Color(0xFFFF4D8D))))
                if (reveal.fifty) add(Triple(Icons.Rounded.ContentCut, "WITH A 50/50", listOf(Color(0xFF6A5CFF), Color(0xFF3AC8FF))))
            }
            if (badges.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.step(2)) {
                    badges.forEach { (i, t, c) -> RevealBadge(i, t, c) }
                }
            }
            // in picking mode you see how your own pick went
            if (!snap.typed && !iWon && s.myId in snap.answered) {
                Text("Your pick wasn't it", style = GSmall.copy(color = GWrong), modifier = Modifier.padding(top = 10.dp).step(2))
            }
            Spacer(Modifier.height(18.dp))
            if (!snap.typed && !solo) {
                Box(Modifier.padding(horizontal = HomeContentInset - 12.dp).step(3)) { PickBreakdown(snap, reveal, s.myId) }
                Spacer(Modifier.height(12.dp))
            }
            if (!solo) {
                Box(Modifier.padding(horizontal = HomeContentInset - 12.dp).step(4)) {
                    Glass { Leaderboard(snap.players, s.myId, limit = 5, climbed = climbed) }
                }
                Spacer(Modifier.height(14.dp))
            }
            val last = snap.round >= snap.rounds
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    "${if (last) "Final scores" else "Next round"} in ${ceil(left / 1000.0).toInt().coerceAtLeast(0)}",
                    style = GMono.copy(color = Color.White.copy(alpha = 0.6f)),
                )
                if (s.hosting) Pill(if (last) "Scores" else "Next", onClick = { GuessGame.skipReveal() })
            }
            Spacer(Modifier.height(20.dp))
        }
        if (!solo) {
            ReactionBar(
                Modifier
                    .align(Alignment.BottomCenter)
                    .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues())
                    .padding(bottom = 10.dp),
            )
        }
        if (iWon) ConfettiBurst(reveal.song.id, colors = listOf(GRight, FriendsFx.Gold, Color.White) + look.colors)
    }
}

@Composable
private fun Leaderboard(players: List<GuessPlayer>, myId: String, limit: Int = Int.MAX_VALUE, skip: Int = 0, climbed: Map<String, Int> = emptyMap()) {
    players.sortedByDescending { it.score }.drop(skip).take(limit).forEachIndexed { i, p ->
        if (i > 0) Spacer(Modifier.height(10.dp))
        // the score counts up to its new value instead of jumping
        val shown by androidx.compose.animation.core.animateIntAsState(p.score, tween(900, easing = FastOutSlowInEasing), label = "boardScore")
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("${i + 1 + skip}", style = GMono.copy(color = Color.White.copy(alpha = 0.5f)), modifier = Modifier.width(24.dp))
            Avatar(p.name, null, 32.dp, userId = p.id)
            Spacer(Modifier.width(12.dp))
            Text(if (p.id == myId) "You" else p.name, style = GBody, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            climbed[p.id]?.let { Text("▲$it  ", style = GSmall.copy(color = GRight, fontWeight = FontWeight.Bold)) }
            if (p.streak >= 2) GlyphText(Icons.Rounded.LocalFireDepartment, "${p.streak}", GSmall.copy(color = FriendsFx.Gold), Modifier.padding(end = 8.dp), colors = FlameColors, iconSize = 14.dp)
            Text(shown.pts(), style = GBody.copy(fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace))
        }
    }
}

// ---- the end ------------------------------------------------------------------------------------------------------

@Composable
private fun PodiumPage(s: GuessSession, onAgain: () -> Unit, onLeave: () -> Unit, onPlay: (GuessSong) -> Unit) {
    val snap = s.snapshot
    val ranked = snap.players.sortedByDescending { it.score }
    val haptics = LocalHapticFeedback.current
    val look = lookFor(snap.category)
    val me = snap.players.firstOrNull { it.id == s.myId }
    val myWins = me?.wins ?: 0
    val iWon = ranked.size > 1 && ranked.first().id == s.myId && ranked.first().score > 0
    LaunchedEffect(Unit) { haptics.performHapticFeedback(HapticFeedbackType.Confirm) }
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Spacer(Modifier.height(12.dp))
                Text("FINAL SCORES", style = GMono.copy(color = Color.White.copy(alpha = 0.7f)))
                GlyphText(look.icon, snap.category, GSmall.copy(fontSize = 15.sp), colors = look.colors)
                Spacer(Modifier.height(18.dp))
                if (ranked.size <= 1) {
                    val mine = ranked.firstOrNull()?.score ?: 0
                    Text(mine.pts(), style = GHero.copy(fontSize = 84.sp, letterSpacing = (-4).sp, brush = Brush.verticalGradient(listOf(Color.White, look.colors.first()))))
                    Text("points · $myWins of ${snap.rounds} right", style = GSmall.copy(fontSize = 16.sp, color = Color.White.copy(alpha = 0.75f)))
                    Spacer(Modifier.height(10.dp))
                    Text(
                        when {
                            snap.rounds > 0 && myWins == snap.rounds -> "Perfect game. You know your music"
                            snap.rounds > 0 && myWins * 2 >= snap.rounds -> "Not bad at all"
                            else -> "The clips were tough this time"
                        },
                        style = GBody,
                    )
                } else {
                    GlyphText(
                        Icons.Rounded.EmojiEvents,
                        if (iWon) "You won!" else "${ranked.first().name.substringBefore(' ')} takes it",
                        GTitle.copy(fontSize = 28.sp),
                        colors = GoldColors,
                        motion = GlyphMotion.Pulse,
                        iconSize = 30.dp,
                        trailing = true,
                    )
                    Spacer(Modifier.height(18.dp))
                    Podium(ranked.take(3), s.myId)
                    if (ranked.size > 3) {
                        Spacer(Modifier.height(16.dp))
                        Glass { Leaderboard(ranked, s.myId, skip = 3) }
                    }
                }
                if (me != null) {
                    Spacer(Modifier.height(18.dp))
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        modifier = Modifier.padding(horizontal = HomeContentInset - 12.dp),
                    ) {
                        StatChip("Right", "$myWins/${snap.rounds}", Modifier.weight(1f))
                        StatChip("Best streak", "${me.bestStreak}", Modifier.weight(1f), Icons.Rounded.LocalFireDepartment, FlameColors)
                        StatChip("Fastest", me.fastestMs?.let { "%.1fs".format(it / 1000f) } ?: "–", Modifier.weight(1f))
                    }
                }
                if (snap.history.isNotEmpty()) {
                    Spacer(Modifier.height(22.dp))
                    Setlist(snap.history, s.myId, onPlay)
                }
                if (ranked.size > 1) {
                    Spacer(Modifier.height(16.dp))
                    ReactionBar()
                }
                Spacer(Modifier.height(20.dp))
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier
                    .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues())
                    .padding(horizontal = HomeContentInset - 12.dp, vertical = 12.dp),
            ) {
                if (s.hosting) {
                    GlowButton("Play again", look.colors, Modifier.weight(1f), icon = R.drawable.replay, onClick = onAgain)
                    Pill("Leave", onClick = onLeave)
                } else {
                    Pill("Leave", modifier = Modifier.weight(1f), onClick = onLeave)
                }
            }
        }
        if (iWon || (ranked.size <= 1 && snap.rounds > 0 && myWins * 2 >= snap.rounds)) {
            ConfettiBurst(snap.gameId, colors = FriendsFx.Live + FriendsFx.Gold + look.colors)
        }
    }
}

@Composable
private fun Podium(top: List<GuessPlayer>, myId: String) {
    // second, first, third, the way a real podium stands
    val order = listOfNotNull(top.getOrNull(1)?.let { it to 1 }, top.getOrNull(0)?.let { it to 0 }, top.getOrNull(2)?.let { it to 2 })
    val heights = listOf(150.dp, 110.dp, 80.dp)
    val medals = listOf(
        listOf(FriendsFx.Gold, Color(0xFFFF9A3C)),
        listOf(FriendsFx.Silver, Color(0xFF8E9AAF)),
        listOf(FriendsFx.Bronze, Color(0xFF9C5A33)),
    )
    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.Bottom,
        modifier = Modifier.fillMaxWidth().padding(horizontal = HomeContentInset - 12.dp),
    ) {
        order.forEach { (p, place) ->
            val rise = remember { Animatable(0f) }
            LaunchedEffect(Unit) {
                delay(160L * (2 - place))
                rise.animateTo(1f, spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessLow))
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.weight(1f)) {
                if (place == 0) {
                    ReGlyph(
                        Icons.Rounded.WorkspacePremium,
                        size = 30.dp,
                        colors = GoldColors,
                        motion = GlyphMotion.Bob,
                        modifier = Modifier.graphicsLayer {
                            alpha = rise.value.coerceIn(0f, 1f)
                            translationY = (1f - rise.value) * -20.dp.toPx()
                        },
                    )
                }
                Spacer(Modifier.height(4.dp))
                Box(
                    Modifier
                        .size(if (place == 0) 70.dp else 56.dp)
                        .clip(CircleShape)
                        .border(3.dp, Brush.linearGradient(medals[place]), CircleShape)
                        .padding(4.dp),
                ) {
                    Avatar(p.name, null, if (place == 0) 62.dp else 48.dp, userId = p.id)
                }
                Spacer(Modifier.height(8.dp))
                Text(if (p.id == myId) "You" else p.name.substringBefore(' '), style = GBody.copy(fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(p.score.pts(), style = GSmall.copy(fontFamily = FontFamily.Monospace, color = Color.White.copy(alpha = 0.75f)))
                Spacer(Modifier.height(10.dp))
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(heights[place] * rise.value.coerceIn(0f, 1.2f))
                        .clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp))
                        .background(Brush.verticalGradient(medals[place])),
                    contentAlignment = Alignment.TopCenter,
                ) {
                    Text(
                        "${place + 1}",
                        style = GTitle.copy(fontSize = 30.sp, color = Color.Black.copy(alpha = 0.6f), fontWeight = FontWeight.Black),
                        modifier = Modifier.padding(top = 10.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun EndedPage(neverStarted: Boolean, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().padding(top = 20.dp)) {
        Glass {
            Text(if (neverStarted) "Couldn't find that game" else "The host ended the game", style = GBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 17.sp))
            Spacer(Modifier.height(6.dp))
            Text(if (neverStarted) "Check the code, or ask them to start a new one." else "Thanks for playing!", style = GSmall)
            Spacer(Modifier.height(14.dp))
            Pill("Back", primary = true, onClick = onBack)
        }
    }
}

// ---- the friends tab's entry --------------------------------------------------------------------------------------

/** the game's big banner on the friends tab: a record turning on a sunset gradient, your best score, and play */
@Composable
internal fun GamesSection(onOpen: () -> Unit) {
    val context = LocalContext.current
    val stats = remember { GuessStats.read(context) }
    val spin = rememberSettlingSpin(Unit, turns = 2f, millis = 6_000)
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    SectionLabel("Games")
    Box(
        Modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .pressBounce(interaction, pressedScale = 0.97f)
            .fillMaxWidth()
            .height(184.dp)
            .clip(RoundedCornerShape(28.dp))
            .background(Brush.linearGradient(listOf(Color(0xFFFF4D8D), Color(0xFFFF7A59), Color(0xFFFFB03C))))
            .drawWithCache {
                val sheen = Brush.radialGradient(0f to Color.White.copy(alpha = 0.32f), 1f to Color.Transparent, center = Offset(0f, 0f), radius = size.width * 0.8f)
                val shade = Brush.verticalGradient(0.45f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.3f))
                onDrawBehind {
                    drawRect(sheen)
                    drawRect(shade)
                }
            }
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                onOpen()
            },
    ) {
        // the record peeks in from the right edge
        Vinyl(listOf(Color(0xFF7B5CFF), Color(0xFF00B8FF)), spin, Modifier.align(Alignment.CenterEnd).offset(x = 54.dp).size(200.dp))
        Column(Modifier.align(Alignment.TopStart).padding(18.dp).width(200.dp)) {
            Text("NEW · FLAGSHIP", style = GMono.copy(color = Color.White.copy(alpha = 0.85f), fontSize = 10.sp, fontWeight = FontWeight.Bold))
            Spacer(Modifier.height(6.dp))
            Text("Guess the Song", style = GTitle.copy(fontSize = 26.sp, fontWeight = FontWeight.Black))
            Text("Speed points, streaks and clues. Solo or with friends.", style = GSmall.copy(color = Color.White.copy(alpha = 0.88f)), maxLines = 2)
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.align(Alignment.BottomStart).padding(18.dp),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.height(40.dp).clip(CircleShape).background(Color.White).padding(horizontal = 18.dp),
            ) {
                Icon(painterResource(R.drawable.play), contentDescription = null, tint = Color.Black, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(8.dp))
                Text("Play", style = GBody.copy(color = Color.Black, fontWeight = FontWeight.Bold, fontSize = 14.sp))
            }
            if (stats.bestScore > 0) {
                Spacer(Modifier.width(10.dp))
                GlyphText(Icons.Rounded.LocalFireDepartment, "Best ${stats.bestScore.pts()}  ·  ${stats.bestStreak}", GSmall.copy(color = Color.White, fontWeight = FontWeight.SemiBold), colors = FlameColors, trailing = false)
            }
        }
    }
}

// ---- 2.0: the music video, reactions, 50/50, double points and the setlist -----------------------------------------


/**
 * the answer's big card: the cover pops in first, then the song's music video fades in over it once this phone has
 * loaded its own copy. muted, the clip's audio keeps playing under it; no video found and it simply stays the cover
 */
@Composable
private fun RevealMedia(reveal: GuessReveal, deck: GuessVideoDeck, colors: List<Color>, modifier: Modifier = Modifier) {
    val hasVideo = reveal.videoId != null
    val loaded by deck.loaded
    val showing by deck.showing
    // fades in only once the picture is lined up with the sound, and back out if it ever has to jump
    val videoIn by animateFloatAsState(if (showing) 1f else 0f, tween(if (showing) 550 else 250, easing = FastOutSlowInEasing), label = "revealVideoIn")
    val pop = remember { Animatable(0.82f) }
    LaunchedEffect(reveal.song.id) { pop.animateTo(1f, spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessLow)) }
    // the cover drifts slowly while it's the only thing on the card
    val drift = rememberInfiniteTransition(label = "coverDrift")
    val zoom by drift.animateFloat(1.0f, 1.08f, infiniteRepeatable(tween(6000, easing = LinearEasing), RepeatMode.Reverse), label = "coverZoom")
    val shape = RoundedCornerShape(28.dp)
    Box(
        modifier
            .graphicsLayer {
                scaleX = pop.value
                scaleY = pop.value
            }
            .fillMaxWidth()
            .aspectRatio(16f / 10f)
            .clip(shape)
            .background(Brush.linearGradient(colors.map { it.copy(alpha = 0.55f) }))
            .border(1.dp, Color.White.copy(alpha = 0.16f), shape),
    ) {
        AsyncImage(
            model = reveal.song.artwork?.resize(300, 300),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().blur(28.dp).alpha(0.7f),
        )
        AsyncImage(
            model = reveal.song.artwork,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .align(Alignment.Center)
                .fillMaxHeight(0.78f)
                .aspectRatio(1f)
                .graphicsLayer {
                    scaleX = zoom
                    scaleY = zoom
                    alpha = 1f - videoIn
                }
                .clip(RoundedCornerShape(20.dp)),
        )
        if (hasVideo && loaded) {
            val aspect by deck.aspect
            // cropped to fill the card whatever shape the video is
            androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxSize().graphicsLayer { alpha = videoIn }) {
                val boxAspect = maxWidth / maxHeight
                val w = if (aspect >= boxAspect) maxHeight * aspect else maxWidth
                val h = if (aspect >= boxAspect) maxHeight else maxWidth / aspect
                androidx.compose.ui.viewinterop.AndroidView(
                    factory = { ctx -> android.view.TextureView(ctx).also { deck.attach(it) } },
                    onRelease = { deck.detach(it) },
                    modifier = Modifier
                        .align(Alignment.Center)
                        .requiredSize(w, h),
                )
            }
        }
        // a soft shade at the bottom so the chip and the edges read on any picture
        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(0.55f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.55f))),
        )
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .align(Alignment.BottomStart)
                .padding(12.dp)
                .clip(CircleShape)
                .background(Color.Black.copy(alpha = 0.45f))
                .padding(horizontal = 10.dp, vertical = 5.dp),
        ) {
            if (videoIn > 0.5f) {
                Box(Modifier.size(7.dp).clip(CircleShape).background(GWrong))
                Spacer(Modifier.width(6.dp))
                Text("MUSIC VIDEO", style = GMono.copy(color = Color.White, fontSize = 10.sp, fontWeight = FontWeight.Bold))
            } else {
                EqualizerBars(playing = true, modifier = Modifier.size(12.dp))
                Spacer(Modifier.width(6.dp))
                Text(if (hasVideo) "SYNCING VIDEO" else "NOW PLAYING", style = GMono.copy(color = Color.White, fontSize = 10.sp, fontWeight = FontWeight.Bold))
            }
        }
    }
}

/** small badges under the answer: the double round, a 50/50 win */
@Composable
private fun RevealBadge(icon: ImageVector, text: String, colors: List<Color>) {
    GlyphText(
        icon,
        text,
        GMono.copy(color = Color.White, fontWeight = FontWeight.Bold, fontSize = 11.sp),
        iconSize = 13.dp,
        modifier = Modifier
            .clip(CircleShape)
            .background(Brush.horizontalGradient(colors))
            .padding(horizontal = 12.dp, vertical = 6.dp),
    )
}

/** the four options again, each with the faces of whoever picked it, the right one lit green */
@Composable
private fun PickBreakdown(snap: GuessSnapshot, reveal: GuessReveal, myId: String) {
    if (snap.options.isEmpty()) return
    val byId = snap.players.associateBy { it.id }
    Glass {
        Text("WHO PICKED WHAT", style = GMono.copy(color = Color.White.copy(alpha = 0.6f)))
        Spacer(Modifier.height(10.dp))
        snap.options.forEachIndexed { i, o ->
            if (i > 0) Spacer(Modifier.height(8.dp))
            val right = o.id == reveal.song.id
            val pickers = reveal.picks.filterValues { it == o.id }.keys.mapNotNull { byId[it] } +
                listOfNotNull(byId[reveal.winnerId ?: ""]?.takeIf { right && it.id !in reveal.picks })
            val share by animateFloatAsState(
                if (snap.players.isEmpty()) 0f else pickers.size / snap.players.size.toFloat(),
                tween(700, delayMillis = 150 + i * 90, easing = FastOutSlowInEasing),
                label = "pickShare",
            )
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(44.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (right) GRight.copy(alpha = 0.14f) else Color.White.copy(alpha = 0.05f))
                    .border(1.dp, if (right) GRight.copy(alpha = 0.6f) else Color.Transparent, RoundedCornerShape(14.dp)),
            ) {
                Box(
                    Modifier
                        .fillMaxHeight()
                        .fillMaxWidth(share.coerceIn(0f, 1f))
                        .background(if (right) GRight.copy(alpha = 0.28f) else OptionColors[i % 4].first().copy(alpha = 0.22f)),
                )
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxSize().padding(horizontal = 12.dp),
                ) {
                    Text(OptionLetters[i % 4], style = GMono.copy(color = if (right) GRight else Color.White.copy(alpha = 0.6f), fontWeight = FontWeight.Bold), modifier = Modifier.width(18.dp))
                    Text(o.title, style = GBody.copy(fontSize = 14.sp, fontWeight = if (right) FontWeight.Bold else FontWeight.Normal), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                    Row(horizontalArrangement = Arrangement.spacedBy((-8).dp)) {
                        pickers.take(4).forEach { p -> Avatar(p.name, null, 24.dp, ring = if (p.id == myId) Color.White else Color.Black, userId = p.id) }
                    }
                    if (pickers.size > 4) Text(" +${pickers.size - 4}", style = GSmall.copy(fontSize = 11.sp))
                    if (right) {
                        Spacer(Modifier.width(8.dp))
                        Icon(painterResource(R.drawable.check), contentDescription = null, tint = GRight, modifier = Modifier.size(16.dp))
                    }
                }
            }
        }
    }
}

/** the emojis anyone in the game can throw; they fly up on every phone */
@Composable
private fun ReactionBar(modifier: Modifier = Modifier) {
    val haptics = LocalHapticFeedback.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.45f))
            .border(1.dp, Color.White.copy(alpha = 0.12f), CircleShape)
            .padding(horizontal = 6.dp, vertical = 4.dp),
    ) {
        GuessReactions.forEach { e ->
            val interaction = remember { MutableInteractionSource() }
            Box(
                Modifier
                    .pressBounce(interaction, pressedScale = 0.8f)
                    .size(42.dp)
                    .clip(CircleShape)
                    .clickable(interactionSource = interaction, indication = null) {
                        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        GuessGame.react(e)
                    },
                contentAlignment = Alignment.Center,
            ) { Text(e, fontSize = 22.sp) }
        }
    }
}

private class FlyingReaction(val id: Long, val emoji: String, val name: String, val x: Float, val sway: Float)

/** every thrown emoji floats up from the bottom with a little sway and the thrower's name, then fades */
@Composable
private fun ReactionLayer(myId: String) {
    val flying = remember { androidx.compose.runtime.mutableStateListOf<FlyingReaction>() }
    var next by remember { mutableLongStateOf(0L) }
    LaunchedEffect(Unit) {
        GuessGame.reactions.collect { r ->
            next++
            if (flying.size >= 24) flying.removeAt(0)
            flying += FlyingReaction(
                next, r.emoji,
                if (r.userId == myId) "You" else r.name.substringBefore(' '),
                x = 0.12f + kotlin.random.Random.nextFloat() * 0.76f,
                sway = (kotlin.random.Random.nextFloat() - 0.5f) * 2f,
            )
        }
    }
    androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = constraints.maxWidth.toFloat()
        val h = constraints.maxHeight.toFloat()
        flying.forEach { f ->
            androidx.compose.runtime.key(f.id) {
                val t = remember { Animatable(0f) }
                LaunchedEffect(Unit) {
                    t.animateTo(1f, tween(2300, easing = LinearEasing))
                    flying.remove(f)
                }
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.graphicsLayer {
                        val v = t.value
                        translationX = f.x * w - 24.dp.toPx() + kotlin.math.sin(v * 7f) * 18.dp.toPx() * f.sway
                        translationY = h * (0.86f - 0.62f * FastOutSlowInEasing.transform(v))
                        val grow = if (v < 0.12f) 0.4f + 5f * v else 1f
                        scaleX = grow
                        scaleY = grow
                        alpha = if (v < 0.7f) 1f else (1f - v) / 0.3f
                    },
                ) {
                    Text(f.emoji, fontSize = 38.sp)
                    Text(
                        f.name,
                        style = GMono.copy(color = Color.White, fontSize = 10.sp, fontWeight = FontWeight.Bold),
                        maxLines = 1,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color.Black.copy(alpha = 0.5f))
                            .padding(horizontal = 6.dp, vertical = 2.dp),
                    )
                }
            }
        }
    }
}

/** the gold strip the last round of a longer game wears */
@Composable
private fun DoubleBanner(modifier: Modifier = Modifier) {
    val shine = rememberInfiniteTransition(label = "doubleShine")
    val x by shine.animateFloat(-1f, 2f, infiniteRepeatable(tween(1800, easing = LinearEasing)), label = "doubleShineX")
    Box(
        modifier
            .clip(CircleShape)
            .background(Brush.horizontalGradient(listOf(Color(0xFFFFB020), FriendsFx.Gold, Color(0xFFFF7A1A))))
            .drawWithCache {
                val band = size.width * 0.35f
                onDrawWithContent {
                    drawContent()
                    val at = x * size.width
                    drawRect(Brush.horizontalGradient(listOf(Color.Transparent, Color.White.copy(alpha = 0.45f), Color.Transparent), startX = at - band, endX = at))
                }
            }
            .padding(horizontal = 14.dp, vertical = 6.dp),
    ) {
        Text("×2  FINAL ROUND · DOUBLE POINTS", style = GMono.copy(color = Color.Black, fontWeight = FontWeight.Black, fontSize = 11.sp))
    }
}

/** your one 50/50: two wrong picks vanish, a right answer then counts 60% */
@Composable
private fun FiftyButton(used: Boolean, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .pressBounce(interaction, pressedScale = 0.92f)
            .alpha(if (used) 0.35f else 1f)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.1f))
            .border(1.dp, Color.White.copy(alpha = 0.22f), CircleShape)
            .clickable(interactionSource = interaction, indication = null, enabled = !used, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp),
    ) {
        ReGlyph(Icons.Rounded.ContentCut, size = 15.dp)
        Spacer(Modifier.width(6.dp))
        Text(if (used) "50/50 used" else "50/50 · once a game", style = GSmall.copy(color = Color.White, fontWeight = FontWeight.SemiBold))
    }
}

/** every song of the game, who got it and how fast; tap one to play the whole song */
@Composable
private fun Setlist(history: List<GuessRound>, myId: String, onPlay: (GuessSong) -> Unit) {
    if (history.isEmpty()) return
    Column(Modifier.fillMaxWidth().padding(horizontal = HomeContentInset - 12.dp)) {
        Text("THE SETLIST", style = GMono.copy(color = Color.White.copy(alpha = 0.7f)), modifier = Modifier.padding(start = 4.dp, bottom = 8.dp))
        Glass {
            history.forEachIndexed { i, r ->
                if (i > 0) Spacer(Modifier.height(10.dp))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .clickable { onPlay(r.song) },
                ) {
                    Text("${i + 1}", style = GMono.copy(color = Color.White.copy(alpha = 0.45f)), modifier = Modifier.width(22.dp))
                    AsyncImage(
                        model = r.song.artwork?.resize(120, 120),
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.size(44.dp).clip(RoundedCornerShape(10.dp)).background(GSurfaceHi),
                    )
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(r.song.title, style = GBody.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(r.song.artist, style = GSmall.copy(fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Spacer(Modifier.width(8.dp))
                    if (r.winnerId != null) {
                        Column(horizontalAlignment = Alignment.End) {
                            Text(if (r.winnerId == myId) "You" else r.winnerName?.substringBefore(' ').orEmpty(), style = GSmall.copy(color = if (r.winnerId == myId) GRight else Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold), maxLines = 1)
                            r.winnerMs?.let { Text("%.1fs".format(it / 1000f), style = GMono.copy(fontSize = 11.sp)) }
                        }
                    } else {
                        Text("nobody", style = GSmall.copy(color = GFaint, fontSize = 12.sp))
                    }
                    Spacer(Modifier.width(8.dp))
                    Icon(painterResource(R.drawable.play), contentDescription = null, tint = Color.White.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
                }
            }
        }
    }
}
