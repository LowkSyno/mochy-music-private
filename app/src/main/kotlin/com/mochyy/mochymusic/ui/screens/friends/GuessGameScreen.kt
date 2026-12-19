// guess the song: the setup, lobby, rounds, reveals and podium, in the friends tab's dark mochy look.
// the game itself lives in social/GuessGame; this page draws it and plays the clips on a small player of its own,
// so the real queue, the mini player and your stats never see the songs (and nobody can peek at the title)

package com.mochyy.mochymusic.ui.screens.friends

import android.app.Activity
import android.content.Intent
import android.os.SystemClock
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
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
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.material3.CircularProgressIndicator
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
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
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.GuessCategory
import com.mochyy.mochymusic.social.GuessGame
import com.mochyy.mochymusic.social.GuessPhase
import com.mochyy.mochymusic.social.GuessPlayer
import com.mochyy.mochymusic.social.GuessSession
import com.mochyy.mochymusic.social.GuessSnapshot
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.recap.RecapSnippetPlayer
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.roundToInt

const val GuessGameRoute = "guess_song"

// the friends tab's greys, so the game reads as part of it
private val GSurface = Color(0xFF1C1C1E)
private val GSurfaceHi = Color(0xFF2F2F2F)
private val GMuted = Color(0xFFB5B5B5)
private val GFaint = Color(0xFF7A7A7A)
private val GRight = Color(0xFF23A55A)
private val GWrong = Color(0xFFF23F43)
private val GHero = TextStyle(fontWeight = FontWeight.Bold, fontSize = 34.sp, letterSpacing = (-1).sp, color = Color.White)
private val GTitle = TextStyle(fontWeight = FontWeight.Bold, fontSize = 23.sp, letterSpacing = (-0.6).sp, color = Color.White)
private val GMono = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 12.sp, color = GMuted, letterSpacing = 0.6.sp)
private val GBody = TextStyle(fontSize = 15.sp, color = Color.White)
private val GSmall = TextStyle(fontSize = 13.sp, color = GMuted)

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

    Box(Modifier.fillMaxSize().background(Color.Black)) {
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
                    (fadeIn(tween(260)) + scaleIn(tween(320), initialScale = 0.96f)) togetherWith
                        (fadeOut(tween(160)) + scaleOut(tween(200), targetScale = 1.02f))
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
                        HostLobby(now, onStart = { category, artist, rounds, typed ->
                            GuessGame.start(database, category, artist, rounds, typed) { TopToaster.show(it, iconRes = R.drawable.music_note) }
                        }, onEnd = { GuessGame.leave() })
                    } else {
                        GuestLobby(now) { GuessGame.leave(); navController.popBackStack() }
                    }
                    now.snapshot.phase == GuessPhase.Countdown -> CountdownPage(now)
                    now.snapshot.phase == GuessPhase.Playing -> PlayingPage(now)
                    now.snapshot.phase == GuessPhase.Reveal -> RevealPage(now)
                    else -> PodiumPage(now, onAgain = { GuessGame.again() }, onLeave = { GuessGame.leave(); navController.popBackStack() })
                }
            }
        }
    }
}

// ---- top bar ------------------------------------------------------------------------------------------------------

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
                .background(GSurfaceHi)
                .clickable(interactionSource = interaction, indication = null, onClick = onBack),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(R.drawable.arrow_back), contentDescription = "Back", tint = Color.White, modifier = Modifier.size(20.dp))
        }
        Spacer(Modifier.width(14.dp))
        Text("GUESS THE SONG", style = GMono, modifier = Modifier.weight(1f))
        val code = session?.code
        if (session != null && code != null && session.snapshot.phase != GuessPhase.Lobby) {
            Text(code, style = GMono.copy(color = GFaint, letterSpacing = 3.sp))
        }
    }
}

// ---- before a game ------------------------------------------------------------------------------------------------

@Composable
private fun SetupPage(onFriends: () -> Unit, onSolo: () -> Unit) {
    val scope = rememberCoroutineScope()
    var code by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val friendsOk = GuessGame.canPlayWithFriends()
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
        Column(Modifier.padding(horizontal = HomeContentInset, vertical = 18.dp)) {
            EqualizerBars(playing = true, modifier = Modifier.height(34.dp))
            Spacer(Modifier.height(16.dp))
            Text("Guess the Song", style = GHero)
            Spacer(Modifier.height(6.dp))
            Text("Pick a category, hear a clip, be the first to name it.", style = GSmall.copy(fontSize = 15.sp))
        }
        BigChoice(
            icon = R.drawable.group,
            title = "Play with friends",
            body = if (friendsOk) "Start a game and send the code" else "Sign in on the Friends tab to play together",
            primary = true,
            enabled = friendsOk,
            onClick = onFriends,
        )
        Spacer(Modifier.height(10.dp))
        BigChoice(icon = R.drawable.person, title = "Play solo", body = "Just you against the clock", onClick = onSolo)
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
        Panel {
            HowLine("1", "Everyone hears the same clip at the same time")
            HowLine("2", "Pick the right song, or type its name")
            HowLine("3", "Whoever gets it first takes the point")
        }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun HowLine(n: String, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 6.dp)) {
        Box(Modifier.size(26.dp).clip(CircleShape).background(GSurfaceHi), contentAlignment = Alignment.Center) {
            Text(n, style = GMono.copy(color = Color.White, fontSize = 12.sp))
        }
        Spacer(Modifier.width(12.dp))
        Text(text, style = GBody)
    }
}

@Composable
private fun BigChoice(icon: Int, title: String, body: String, primary: Boolean = false, enabled: Boolean = true, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val bg = if (primary) Color.White else GSurface
    val ink = if (primary) Color.Black else Color.White
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .pressBounce(interaction, pressedScale = 0.96f)
            .fillMaxWidth()
            .clip(RoundedCornerShape(24.dp))
            .background(bg)
            .alpha(if (enabled) 1f else 0.45f)
            .clickable(interactionSource = interaction, indication = null, enabled = enabled) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onClick()
            }
            .padding(18.dp),
    ) {
        Box(
            Modifier.size(46.dp).clip(CircleShape).background(if (primary) Color.Black else GSurfaceHi),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = Color.White, modifier = Modifier.size(22.dp))
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = GBody.copy(color = ink, fontWeight = FontWeight.SemiBold, fontSize = 17.sp))
            Text(body, style = GSmall.copy(color = ink.copy(alpha = 0.6f)))
        }
    }
}

// ---- the lobby ----------------------------------------------------------------------------------------------------

@Composable
private fun HostLobby(
    s: GuessSession,
    onStart: (GuessCategory, String?, Int, Boolean) -> Unit,
    onEnd: () -> Unit,
) {
    val context = LocalContext.current
    var category by rememberSaveable { mutableStateOf(GuessCategory.Hits) }
    var byArtist by rememberSaveable { mutableStateOf(false) }
    var artist by rememberSaveable { mutableStateOf("") }
    var rounds by rememberSaveable { mutableIntStateOf(10) }
    var typed by rememberSaveable { mutableStateOf(false) }
    val code = s.code
    Column(Modifier.fillMaxSize()) {
        Column(
            Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState()),
        ) {
            if (code != null) {
                Spacer(Modifier.height(10.dp))
                Panel {
                    Text("GAME CODE", style = GMono.copy(fontSize = 10.sp))
                    Text(code, style = GTitle.copy(fontSize = 40.sp, letterSpacing = 8.sp, fontFamily = FontFamily.Monospace))
                    Spacer(Modifier.height(12.dp))
                    Pill("Share code", primary = true, icon = R.drawable.share, modifier = Modifier.fillMaxWidth()) {
                        val text = "Play Guess the Song with me on Re:Play 🎵 game code $code"
                        context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), "Share game"))
                    }
                }
                SectionLabel("Players", trailing = "${s.snapshot.players.size}")
                PlayersPanel(s.snapshot, s.myId)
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
            SectionLabel("Answer by")
            ChoiceRow(listOf("Picking", "Typing"), if (typed) "Typing" else "Picking") { typed = it == "Typing" }
            Text(
                if (typed) "Type the song's name. Small typos are fine." else "Four songs, one pick each. A wrong pick sits out the round.",
                style = GSmall,
                modifier = Modifier.padding(start = HomeContentInset, end = HomeContentInset, top = 10.dp),
            )
            Spacer(Modifier.height(20.dp))
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier
                .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues())
                .padding(horizontal = HomeContentInset - 12.dp, vertical = 12.dp),
        ) {
            val ready = !byArtist || artist.isNotBlank()
            Pill("Start", primary = true, enabled = ready, icon = R.drawable.play, modifier = Modifier.weight(1f)) {
                onStart(category, artist.takeIf { byArtist }, rounds, typed)
            }
            Pill(if (code != null) "End" else "Back", onClick = onEnd)
        }
    }
}

@Composable
private fun GuestLobby(s: GuessSession, onLeave: () -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Spacer(Modifier.height(10.dp))
        Panel {
            Row(verticalAlignment = Alignment.CenterVertically) {
                EqualizerBars(playing = true, modifier = Modifier.height(22.dp))
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text("GAME ${s.code.orEmpty()}", style = GMono.copy(fontSize = 10.sp))
                    Text(
                        if (s.snapshot.hostName.isNotBlank()) "Waiting for ${s.snapshot.hostName} to start" else "Joining…",
                        style = GBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 17.sp),
                    )
                }
            }
        }
        if (s.snapshot.players.isNotEmpty()) {
            SectionLabel("Players", trailing = "${s.snapshot.players.size}")
            PlayersPanel(s.snapshot, s.myId)
        }
        Spacer(Modifier.height(16.dp))
        Box(Modifier.padding(horizontal = HomeContentInset - 12.dp)) {
            Pill("Leave", modifier = Modifier.fillMaxWidth(), onClick = onLeave)
        }
    }
}

@Composable
private fun PlayersPanel(snap: GuessSnapshot, myId: String) {
    Panel {
        snap.players.forEachIndexed { i, p ->
            if (i > 0) Spacer(Modifier.height(10.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Avatar(p.name, null, 38.dp, userId = p.id)
                Spacer(Modifier.width(12.dp))
                Text(if (p.id == myId) "${p.name} (you)" else p.name, style = GBody, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (p.id == snap.hostId) Text("HOST", style = GMono.copy(fontSize = 10.sp, color = GFaint))
            }
        }
    }
}

private fun GuessCategory.icon(): Int = when (this) {
    GuessCategory.Likes -> R.drawable.favorite
    GuessCategory.MostPlayed -> R.drawable.history
    GuessCategory.Hits, GuessCategory.Viral -> R.drawable.trending_up
    GuessCategory.Throwbacks, GuessCategory.Nineties, GuessCategory.TwoThousands, GuessCategory.TwentyTens -> R.drawable.replay
    else -> R.drawable.music_note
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
                        icon = cat?.icon() ?: R.drawable.person,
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
private fun CategoryTile(label: String, icon: Int, on: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val bg by androidx.compose.animation.animateColorAsState(if (on) Color.White else GSurface, tween(180), label = "catTile")
    val ink = if (on) Color.Black else Color.White
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .pressBounce(interaction, pressedScale = 0.94f)
            .height(58.dp)
            .clip(RoundedCornerShape(18.dp))
            .background(bg)
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                onClick()
            }
            .padding(horizontal = 14.dp),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(10.dp))
        Text(label, style = GBody.copy(color = ink, fontWeight = FontWeight.SemiBold, fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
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
            .background(GSurface)
            .padding(4.dp),
    ) {
        options.forEach { o ->
            val on = o == picked
            val bg by androidx.compose.animation.animateColorAsState(if (on) Color.White else Color.Transparent, tween(180), label = "choice")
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
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(26.dp))
        Spacer(Modifier.height(18.dp))
        Text("Finding songs", style = GTitle)
        if (category.isNotBlank()) Text(category, style = GSmall)
    }
}

@Composable
private fun RoundLabel(s: GuessSnapshot) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(horizontal = HomeContentInset, vertical = 12.dp),
    ) {
        Text("ROUND ${s.round} OF ${s.rounds}", style = GMono, modifier = Modifier.weight(1f))
        Text(s.category.uppercase(), style = GMono.copy(color = GFaint), maxLines = 1)
    }
}

@Composable
private fun CountdownPage(s: GuessSession) {
    val left = rememberLeft(s)
    val n = ceil(left / 1000.0).toInt().coerceIn(1, 3)
    val haptics = LocalHapticFeedback.current
    LaunchedEffect(n) { haptics.performHapticFeedback(HapticFeedbackType.SegmentFrequentTick) }
    Column(Modifier.fillMaxSize()) {
        RoundLabel(s.snapshot)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            AnimatedContent(
                targetState = n,
                transitionSpec = {
                    (scaleIn(spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessMediumLow), initialScale = 1.8f) + fadeIn(tween(120))) togetherWith
                        (scaleOut(tween(220), targetScale = 0.5f) + fadeOut(tween(180)))
                },
                label = "countdown",
            ) { num ->
                Text("$num", style = GHero.copy(fontSize = 140.sp, letterSpacing = (-6).sp))
            }
        }
        Text(
            "Get ready",
            style = GSmall.copy(fontSize = 15.sp),
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(bottom = 80.dp),
        )
    }
}

@Composable
private fun PlayingPage(s: GuessSession) {
    val snap = s.snapshot
    val left = rememberLeft(s)
    val total = 20_000f
    val iAnswered = s.myId in snap.answered
    Column(
        Modifier
            .fillMaxSize()
            .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues()),
    ) {
        RoundLabel(snap)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            TimerRing(progress = (left / total).coerceIn(0f, 1f), seconds = ceil(left / 1000.0).toInt())
        }
        if (snap.typed) {
            TypeAnswer(s)
        } else {
            Column(
                Modifier.padding(horizontal = HomeContentInset - 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                var mine by remember(snap.round) { mutableStateOf<String?>(null) }
                snap.options.forEach { o ->
                    OptionButton(
                        title = o.title,
                        artist = o.artist,
                        state = when {
                            mine == o.id -> OptionLook.Picked
                            iAnswered -> OptionLook.Dimmed
                            else -> OptionLook.Open
                        },
                    ) {
                        if (!iAnswered) {
                            mine = o.id
                            GuessGame.pick(o.id)
                        }
                    }
                }
                Text(
                    if (iAnswered) "Locked in. Waiting for the others…" else "First right pick gets the point",
                    style = GSmall,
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

private enum class OptionLook { Open, Picked, Dimmed, Right, Wrong }

@Composable
private fun OptionButton(title: String, artist: String, state: OptionLook, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val bg by androidx.compose.animation.animateColorAsState(
        when (state) {
            OptionLook.Picked -> Color.White
            OptionLook.Right -> GRight
            OptionLook.Wrong -> GWrong
            else -> GSurface
        },
        tween(180),
        label = "option",
    )
    val ink = if (state == OptionLook.Picked) Color.Black else Color.White
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .pressBounce(interaction, pressedScale = 0.95f)
            .fillMaxWidth()
            .height(64.dp)
            .alpha(if (state == OptionLook.Dimmed) 0.4f else 1f)
            .clip(RoundedCornerShape(20.dp))
            .background(bg)
            .clickable(interactionSource = interaction, indication = null, enabled = state == OptionLook.Open) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                onClick()
            }
            .padding(horizontal = 18.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = GBody.copy(color = ink, fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(artist, style = GSmall.copy(color = ink.copy(alpha = 0.6f)), maxLines = 1, overflow = TextOverflow.Ellipsis)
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
    Column(Modifier.padding(horizontal = HomeContentInset - 12.dp)) {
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
            if (misses > 0) "Not it, try again ($misses)" else "First right name gets the point",
            style = GSmall.copy(color = if (misses > 0) GWrong else GMuted),
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
        )
    }
}

@Composable
private fun TimerRing(progress: Float, seconds: Int) {
    val shown by animateFloatAsState(progress, tween(90, easing = LinearEasing), label = "timer")
    val urgent = seconds <= 5
    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(220.dp)) {
        Canvas(Modifier.matchParentSize()) {
            val stroke = 10.dp.toPx()
            val inset = stroke / 2
            val arcSize = Size(size.width - stroke, size.height - stroke)
            drawArc(GSurfaceHi, 0f, 360f, false, Offset(inset, inset), arcSize, style = Stroke(stroke))
            drawArc(
                if (urgent) GWrong else Color.White,
                -90f, 360f * shown, false, Offset(inset, inset), arcSize,
                style = Stroke(stroke, cap = StrokeCap.Round),
            )
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            EqualizerBars(playing = true, modifier = Modifier.height(48.dp))
            Spacer(Modifier.height(10.dp))
            Text("$seconds", style = GTitle.copy(fontSize = 30.sp, color = if (urgent) GWrong else Color.White))
        }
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
                cornerRadius = CornerRadius(bar / 2f),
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
                    .background(GSurface)
                    .border(1.5.dp, if (answered) Color.White.copy(alpha = 0.7f) else Color.Transparent, CircleShape)
                    .padding(start = 4.dp, end = 12.dp, top = 4.dp, bottom = 4.dp),
            ) {
                Avatar(p.name, null, 26.dp, userId = p.id)
                Spacer(Modifier.width(8.dp))
                Text(if (p.id == myId) "You" else p.name, style = GSmall.copy(color = Color.White), maxLines = 1)
                Spacer(Modifier.width(8.dp))
                Text("${p.score}", style = GMono.copy(color = Color.White, fontWeight = FontWeight.Bold))
            }
        }
    }
}

@Composable
private fun RevealPage(s: GuessSession) {
    val snap = s.snapshot
    val reveal = snap.reveal ?: return
    val left = rememberLeft(s)
    val haptics = LocalHapticFeedback.current
    val iWon = reveal.winnerId == s.myId
    LaunchedEffect(reveal.song.id) {
        haptics.performHapticFeedback(if (iWon) HapticFeedbackType.Confirm else HapticFeedbackType.LongPress)
    }
    val pop = remember { Animatable(0.7f) }
    LaunchedEffect(reveal.song.id) { pop.animateTo(1f, spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessLow)) }
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues()),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        RoundLabel(snap)
        Spacer(Modifier.height(8.dp))
        AsyncImage(
            model = reveal.song.artwork,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.size(220.dp).scale(pop.value).clip(RoundedCornerShape(28.dp)).background(GSurfaceHi),
        )
        Spacer(Modifier.height(20.dp))
        Text(reveal.song.title, style = GTitle, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = HomeContentInset))
        Text(reveal.song.artist, style = GSmall.copy(fontSize = 15.sp), textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = HomeContentInset))
        Spacer(Modifier.height(18.dp))
        val (line, tint) = when {
            iWon -> "You got it! +1" to GRight
            reveal.winnerName != null -> "${reveal.winnerName} got it" to Color.White
            else -> "Nobody got it" to GMuted
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.clip(CircleShape).background(if (iWon) GRight.copy(alpha = 0.18f) else GSurface).padding(horizontal = 18.dp, vertical = 10.dp),
        ) {
            if (reveal.winnerId != null) {
                Icon(painterResource(R.drawable.star), contentDescription = null, tint = tint, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(8.dp))
            }
            Text(line, style = GBody.copy(color = tint, fontWeight = FontWeight.SemiBold))
            reveal.winnerMs?.let {
                Text("  ·  ${"%.1f".format(it / 1000f)}s", style = GBody.copy(color = tint.copy(alpha = 0.7f)))
            }
        }
        // in picking mode you see how your own pick went
        if (!snap.typed && !iWon) {
            val wrong = s.myId in snap.answered
            if (wrong) Text("Your pick wasn't it", style = GSmall.copy(color = GWrong), modifier = Modifier.padding(top = 10.dp))
        }
        Spacer(Modifier.height(22.dp))
        if (snap.players.size > 1) {
            Panel { Leaderboard(snap.players, s.myId, limit = 5) }
            Spacer(Modifier.height(14.dp))
        }
        val last = snap.round >= snap.rounds
        Text(
            "${if (last) "Final scores" else "Next round"} in ${ceil(left / 1000.0).toInt().coerceAtLeast(0)}",
            style = GMono.copy(color = GFaint),
        )
        Spacer(Modifier.height(20.dp))
    }
}

@Composable
private fun Leaderboard(players: List<GuessPlayer>, myId: String, limit: Int = Int.MAX_VALUE, skip: Int = 0) {
    players.sortedByDescending { it.score }.drop(skip).take(limit).forEachIndexed { i, p ->
        if (i > 0) Spacer(Modifier.height(10.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("${i + 1 + skip}", style = GMono.copy(color = GFaint), modifier = Modifier.width(24.dp))
            Avatar(p.name, null, 32.dp, userId = p.id)
            Spacer(Modifier.width(12.dp))
            Text(if (p.id == myId) "You" else p.name, style = GBody, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text("${p.score}", style = GBody.copy(fontWeight = FontWeight.Bold))
        }
    }
}

// ---- the end ------------------------------------------------------------------------------------------------------

@Composable
private fun PodiumPage(s: GuessSession, onAgain: () -> Unit, onLeave: () -> Unit) {
    val snap = s.snapshot
    val ranked = snap.players.sortedByDescending { it.score }
    val haptics = LocalHapticFeedback.current
    LaunchedEffect(Unit) { haptics.performHapticFeedback(HapticFeedbackType.Confirm) }
    Column(Modifier.fillMaxSize()) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(12.dp))
            Text("FINAL SCORES", style = GMono)
            Text(snap.category, style = GSmall)
            Spacer(Modifier.height(18.dp))
            if (ranked.size <= 1) {
                val mine = ranked.firstOrNull()?.score ?: 0
                Text("$mine", style = GHero.copy(fontSize = 120.sp, letterSpacing = (-5).sp))
                Text("out of ${snap.rounds}", style = GSmall.copy(fontSize = 16.sp))
                Spacer(Modifier.height(10.dp))
                Text(
                    when {
                        snap.rounds > 0 && mine == snap.rounds -> "Perfect. You know your music 🔥"
                        snap.rounds > 0 && mine * 2 >= snap.rounds -> "Not bad at all"
                        else -> "The clips were tough this time"
                    },
                    style = GBody,
                )
            } else {
                Podium(ranked.take(3), s.myId)
                if (ranked.size > 3) {
                    Spacer(Modifier.height(16.dp))
                    Panel { Leaderboard(ranked, s.myId, skip = 3) }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier
                .padding(LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues())
                .padding(horizontal = HomeContentInset - 12.dp, vertical = 12.dp),
        ) {
            if (s.hosting) {
                Pill("Play again", primary = true, icon = R.drawable.replay, modifier = Modifier.weight(1f), onClick = onAgain)
                Pill("Leave", onClick = onLeave)
            } else {
                Pill("Leave", modifier = Modifier.weight(1f), onClick = onLeave)
            }
        }
    }
}

@Composable
private fun Podium(top: List<GuessPlayer>, myId: String) {
    // second, first, third, the way a real podium stands
    val order = listOfNotNull(top.getOrNull(1)?.let { it to 1 }, top.getOrNull(0)?.let { it to 0 }, top.getOrNull(2)?.let { it to 2 })
    val heights = listOf(150.dp, 110.dp, 80.dp)
    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.Bottom,
        modifier = Modifier.fillMaxWidth().padding(horizontal = HomeContentInset - 12.dp),
    ) {
        order.forEach { (p, place) ->
            val rise = remember { Animatable(0f) }
            LaunchedEffect(Unit) {
                delay(120L * (2 - place))
                rise.animateTo(1f, spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessLow))
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.weight(1f)) {
                if (place == 0) Icon(painterResource(R.drawable.star), contentDescription = null, tint = Color.White, modifier = Modifier.size(22.dp).alpha(rise.value.coerceIn(0f, 1f)))
                Spacer(Modifier.height(6.dp))
                Avatar(p.name, null, if (place == 0) 60.dp else 48.dp, userId = p.id)
                Spacer(Modifier.height(8.dp))
                Text(if (p.id == myId) "You" else p.name, style = GBody.copy(fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${p.score} pts", style = GSmall)
                Spacer(Modifier.height(10.dp))
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(heights[place] * rise.value.coerceIn(0f, 1.2f))
                        .clip(RoundedCornerShape(topStart = 18.dp, topEnd = 18.dp))
                        .background(if (place == 0) Color.White else GSurface),
                    contentAlignment = Alignment.TopCenter,
                ) {
                    Text(
                        "${place + 1}",
                        style = GTitle.copy(fontSize = 28.sp, color = if (place == 0) Color.Black else Color.White),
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
        Panel {
            Text(if (neverStarted) "Couldn't find that game" else "The host ended the game", style = GBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 17.sp))
            Spacer(Modifier.height(6.dp))
            Text(if (neverStarted) "Check the code, or ask them to start a new one." else "Thanks for playing!", style = GSmall)
            Spacer(Modifier.height(14.dp))
            Pill("Back", primary = true, onClick = onBack)
        }
    }
}

// ---- the friends tab's entry --------------------------------------------------------------------------------------

@Composable
internal fun GamesSection(onOpen: () -> Unit) {
    SectionLabel("Games")
    Panel {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(52.dp).clip(RoundedCornerShape(16.dp)).background(GSurfaceHi), contentAlignment = Alignment.Center) {
                EqualizerBars(playing = true, modifier = Modifier.height(22.dp))
            }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text("Guess the Song", style = GBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 17.sp))
                Text("First to name the clip gets the point", style = GSmall)
            }
        }
        Spacer(Modifier.height(14.dp))
        Pill("Play", primary = true, icon = R.drawable.play, modifier = Modifier.fillMaxWidth(), onClick = onOpen)
    }
}
