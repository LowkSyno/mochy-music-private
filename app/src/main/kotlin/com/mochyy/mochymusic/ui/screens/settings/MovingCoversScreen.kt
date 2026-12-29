// settings > now playing > moving covers: the spotify sign-in for canvases, what may move and when, and a check that says why
// the playing song isn't moving

package com.mochyy.mochymusic.ui.screens.settings

import android.widget.Toast
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.navigation.NavController
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.canvas.CanvasTrouble
import com.mochyy.mochymusic.canvas.MovingCheck
import com.mochyy.mochymusic.canvas.MovingFix
import com.mochyy.mochymusic.canvas.MovingLine
import com.mochyy.mochymusic.canvas.MovingPart
import com.mochyy.mochymusic.canvas.MovingState
import com.mochyy.mochymusic.canvas.SpotifyLogin
import com.mochyy.mochymusic.constants.CanvasThumbnailAnimationKey
import com.mochyy.mochymusic.constants.CanvasWifiOnlyKey
import com.mochyy.mochymusic.constants.MeltRestKey
import com.mochyy.mochymusic.constants.MeltVideoKey
import com.mochyy.mochymusic.constants.SpotifyCanvasCookieKey
import com.mochyy.mochymusic.importer.account.AccountService
import com.mochyy.mochymusic.modules.graph.Slot
import com.mochyy.mochymusic.modules.graph.SlotItems
import com.mochyy.mochymusic.ui.component.LocalZoomOutOverlayState
import com.mochyy.mochymusic.ui.component.SettingsItem
import com.mochyy.mochymusic.ui.component.SubSettingsScaffold
import com.mochyy.mochymusic.ui.component.TextFieldDialog
import com.mochyy.mochymusic.ui.player.forgetKeptCanvases
import com.mochyy.mochymusic.ui.screens.settings.importsync.CaptureWebContent
import com.mochyy.mochymusic.ui.screens.settings.importsync.clearWebSession
import com.mochyy.mochymusic.ui.screens.settings.importsync.isSpotifyPostLoginUrl
import com.mochyy.mochymusic.ui.screens.settings.importsync.showBrowserSignInSheet
import com.mochyy.mochymusic.ui.screens.settings.importsync.spotifySignedInCookie
import com.mochyy.mochymusic.ui.screens.setup.onboarding.ProviderSquircle
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.utils.rememberPreference
import com.mochyy.mochymusic.viewmodels.AppManagerViewModel
import kotlinx.coroutines.launch

const val MovingCoversRoute = "moving_covers_settings"

@Composable
fun MovingCoversScreen(navController: NavController) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val overlay = LocalZoomOutOverlayState.current
    val appManager: AppManagerViewModel = androidx.hilt.navigation.compose.hiltViewModel()
    val slots by appManager.slots.collectAsState()
    val rows = slots[Slot.Canvas]?.rows.orEmpty()
    val spotifyOn = rows.firstOrNull { it.id == SlotItems.CanvasSpotify }?.paused == false
    val spotifyFirst = spotifyOn && rows.firstOrNull { !it.paused }?.id == SlotItems.CanvasSpotify
    val cookie by rememberPreference(SpotifyCanvasCookieKey, defaultValue = "")
    var pasting by remember { mutableStateOf(false) }
    // goes up when something was fixed, so the check runs again on its own
    var again by remember { mutableIntStateOf(0) }

    fun putSpotify(first: Boolean) {
        val others = rows.map { it.id }.ifEmpty { SlotItems.CanvasSources } - SlotItems.CanvasSpotify
        appManager.reorder(Slot.Canvas, if (first) listOf(SlotItems.CanvasSpotify) + others else others + SlotItems.CanvasSpotify)
    }

    val signedIn = stringResource(R.string.moving_spotify_done)
    val badCookie = stringResource(R.string.moving_paste_bad)
    fun signIn(value: String) {
        scope.launch {
            if (!SpotifyLogin.signIn(context, value)) {
                Toast.makeText(context, badCookie, Toast.LENGTH_LONG).show()
                return@launch
            }
            appManager.setPaused(Slot.Canvas, SlotItems.CanvasSpotify, false)
            putSpotify(first = true)
            // songs that had none get asked about again, now that spotify can answer
            forgetKeptCanvases(context)
            Toast.makeText(context, signedIn, Toast.LENGTH_SHORT).show()
            again++
        }
    }

    fun openSignIn() {
        // one that ran out would only bounce the page straight back here
        clearWebSession(AccountService.SPOTIFY.webOrigins)
        val start = AccountService.SPOTIFY.loginUrl.orEmpty()
        overlay.showBrowserSignInSheet(
            title = { stringResource(R.string.account_import_signin_title, AccountService.SPOTIFY.label) },
            icon = { ProviderSquircle(AccountService.SPOTIFY, size = 38.dp) },
            startUrl = start,
        ) { onUrlChange, close, modifier ->
            var done by remember { mutableStateOf(false) }
            CaptureWebContent(
                startUrl = start,
                playerOrigins = AccountService.SPOTIFY.playerOrigins,
                apiHosts = AccountService.SPOTIFY.apiHosts,
                desktopSite = false,
                onHeader = { _, _, _ -> },
                onTick = { view ->
                    val fresh = if (!done && isSpotifyPostLoginUrl(view.url)) spotifySignedInCookie() else null
                    if (fresh != null) {
                        done = true
                        signIn(fresh)
                        close()
                    }
                },
                onExit = close,
                onUrlChange = onUrlChange,
                modifier = modifier,
            )
        }
    }

    SubSettingsScaffold(title = stringResource(R.string.moving_covers), onBack = { navController.navigateUp() }) {
        SettingsSection(
            stringResource(R.string.moving_check),
            checkItems(again, onFix = { fix ->
                when (fix) {
                    MovingFix.SpotifyLogin -> openSignIn()
                    MovingFix.SpotifyOn -> {
                        appManager.setPaused(Slot.Canvas, SlotItems.CanvasSpotify, false)
                        putSpotify(first = true)
                    }
                    MovingFix.CoversOn -> appManager.setCanvasOn()
                    MovingFix.UseMobile -> Unit
                }
            }),
        )
        SettingsSection(
            stringResource(R.string.canvas_source_spotify),
            if (cookie.isBlank()) listOfNotNull(
                remember { spotifySignedInCookie() }?.let { known ->
                    linkItem(
                        key = "Use Spotify login for canvases",
                        title = stringResource(R.string.moving_spotify_use),
                        note = stringResource(R.string.moving_spotify_use_note),
                        icon = painterResource(R.drawable.check),
                        onClick = { signIn(known) },
                    )
                },
                linkItem(
                    key = "Spotify login for canvases",
                    title = stringResource(R.string.moving_spotify_login),
                    note = stringResource(R.string.moving_spotify_note),
                    icon = painterResource(R.drawable.person),
                    onClick = ::openSignIn,
                ),
                linkItem(
                    key = "Paste sp_dc",
                    title = stringResource(R.string.moving_paste),
                    note = stringResource(R.string.moving_paste_note),
                    icon = painterResource(R.drawable.edit),
                    onClick = { pasting = true },
                ),
            ) else listOf(
                switchItem(
                    key = "Spotify canvases",
                    title = stringResource(R.string.moving_spotify_on),
                    icon = painterResource(R.drawable.sparks),
                    checked = spotifyOn,
                    onCheckedChange = { on -> appManager.setPaused(Slot.Canvas, SlotItems.CanvasSpotify, !on) },
                ),
                switchItem(
                    key = "Spotify canvases first",
                    title = stringResource(R.string.moving_spotify_first),
                    description = stringResource(R.string.moving_spotify_first_note),
                    icon = painterResource(R.drawable.sparks),
                    checked = spotifyFirst,
                    onCheckedChange = { first ->
                        putSpotify(first)
                        scope.launch { com.mochyy.mochymusic.ui.player.CanvasArtworkPlaybackCache.clear() }
                    },
                    subOptionOf = spotifyOn,
                ),
                SettingsItem(
                    title = { Text(stringResource(R.string.moving_spotify_out)) },
                    icon = painterResource(R.drawable.close),
                    iconShape = CircleShape,
                    onClick = {
                        clearWebSession(AccountService.SPOTIFY.webOrigins)
                        scope.launch {
                            SpotifyLogin.signOut(context)
                            again++
                        }
                    },
                ),
            ),
        )
        SettingsSection(stringResource(R.string.moving_when), whenItems())
        Spacer(Modifier.height(140.dp))
    }

    if (pasting) TextFieldDialog(
        title = { Text("sp_dc") },
        placeholder = { Text(stringResource(R.string.moving_paste_hint)) },
        onDone = { signIn(it) },
        onDismiss = { pasting = false },
    )
}

@Composable
internal fun whenItems(): List<SettingsItem> {
    val (covers, setCovers) = rememberPreference(CanvasThumbnailAnimationKey, defaultValue = true)
    val (wifiOnly, setWifiOnly) = rememberPreference(CanvasWifiOnlyKey, defaultValue = true)
    val (video, setVideo) = rememberPreference(MeltVideoKey, defaultValue = true)
    val (rest, setRest) = rememberPreference(MeltRestKey, defaultValue = true)
    return listOf(
        switchItem("Moving covers", stringResource(R.string.appearance_canvas), painterResource(R.drawable.sparks), covers, setCovers),
        switchItem("Moving covers on Wi-Fi only", stringResource(R.string.appearance_canvas_wifi), painterResource(R.drawable.wifi_proxy), wifiOnly, setWifiOnly, subOptionOf = covers),
        switchItem("Music video in Melt", stringResource(R.string.moving_video), painterResource(R.drawable.slow_motion_video), video, setVideo, subOptionOf = covers, description = stringResource(R.string.moving_video_note)),
        switchItem("Hide buttons over a canvas", stringResource(R.string.moving_rest), painterResource(R.drawable.fullscreen), rest, setRest, subOptionOf = covers, description = stringResource(R.string.moving_rest_note)),
    )
}

// ---- why isn't it moving ----

@Composable
private fun checkItems(again: Int, onFix: (MovingFix) -> Unit): List<SettingsItem> {
    val context = LocalContext.current
    val connection = LocalPlayerConnection.current
    val track = connection?.uiState?.trackInfo?.collectAsState()?.value
    val metadata = connection?.mediaMetadata?.collectAsState()?.value
    val (_, setWifiOnly) = rememberPreference(CanvasWifiOnlyKey, defaultValue = true)
    val lines = remember { mutableStateMapOf<MovingPart, MovingLine>() }
    var round by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()
    val song = track?.takeIf { it.mediaId.isNotBlank() && it.title.isNotBlank() }
    // another song's answers say nothing about this one
    LaunchedEffect(song?.mediaId) {
        lines.clear()
        round = 0
    }
    LaunchedEffect(song?.mediaId, round, again) {
        if (song == null || round == 0) return@LaunchedEffect
        lines.clear()
        val about = metadata?.takeIf { it.id == song.mediaId }
        MovingCheck.run(context, song.mediaId, song.title, song.artist, about?.duration?.takeIf { it > 0 }, about?.isVideoSong == true) { lines[it.part] = it }
    }
    val start = SettingsItem(
        title = { Text(stringResource(if (round == 0) R.string.moving_check_go else R.string.moving_check_again)) },
        descriptionText = song?.title ?: stringResource(R.string.moving_check_play),
        note = stringResource(R.string.moving_check_note).takeIf { round == 0 },
        icon = painterResource(R.drawable.sparks),
        iconShape = CircleShape,
        enabled = song != null,
        onClick = { round++ },
        trailingContent = if (lines.values.any { it.state == MovingState.Asking }) {
            { CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Ink) }
        } else null,
    )
    return listOf(start) + MovingPart.entries.mapNotNull { lines[it] }.map { line ->
        lineItem(line) { fix ->
            if (fix == MovingFix.UseMobile) setWifiOnly(false)
            onFix(fix)
            // the sign-in runs the check itself once it's through
            if (fix != MovingFix.SpotifyLogin) scope.launch {
                // the switch is written a moment after it's flipped
                kotlinx.coroutines.delay(400)
                round++
            }
        }
    }
}

/** one thing that was looked at, tappable when there's a way out */
@Composable
internal fun lineItem(line: MovingLine, onFix: (MovingFix) -> Unit) = SettingsItem(
    title = { Text(stringResource(line.part.title)) },
    descriptionText = line.words(),
    icon = painterResource(
        when (line.state) {
            MovingState.Good -> R.drawable.check
            MovingState.Asking -> R.drawable.sparks
            MovingState.Empty -> R.drawable.info
            MovingState.Blocked -> R.drawable.close
        },
    ),
    iconShape = CircleShape,
    onClick = line.fix?.let { fix -> { onFix(fix) } },
    trailingContent = line.fix?.let { { FixPill() } },
)

@Composable
private fun FixPill() = Text(
    stringResource(R.string.moving_fix),
    color = Ink,
    fontFamily = com.mochyy.mochymusic.ui.theme.InterFontFamily,
    fontWeight = androidx.compose.ui.text.font.FontWeight.Bold,
    style = androidx.compose.material3.MaterialTheme.typography.labelLarge,
)

private val MovingPart.title: Int
    get() = when (this) {
        MovingPart.Covers -> R.string.appearance_canvas
        MovingPart.Offline -> R.string.moving_part_offline
        MovingPart.Connection -> R.string.moving_part_connection
        MovingPart.Saver -> R.string.moving_part_saver
        MovingPart.Apple -> R.string.canvas_source_apple
        MovingPart.Tidal -> R.string.canvas_source_tidal
        MovingPart.Spotify -> R.string.canvas_source_spotify
        MovingPart.Community -> R.string.moving_part_community
        MovingPart.Video -> R.string.moving_part_video
        MovingPart.Player -> R.string.moving_part_player
    }

@Composable
private fun MovingLine.words(): String {
    val base = when {
        state == MovingState.Asking -> R.string.moving_say_asking
        part == MovingPart.Covers -> if (state == MovingState.Good) R.string.moving_say_on else R.string.moving_say_off
        part == MovingPart.Player -> when (state) {
            MovingState.Good -> R.string.moving_say_played
            MovingState.Blocked -> R.string.moving_say_unplayed
            else -> R.string.moving_say_untried
        }
        part == MovingPart.Offline || part == MovingPart.Saver -> R.string.moving_say_in_way
        part == MovingPart.Connection -> if (state == MovingState.Good) R.string.moving_say_connection else R.string.moving_say_mobile
        state == MovingState.Good -> if (part == MovingPart.Video) R.string.moving_say_video else R.string.moving_say_found
        state == MovingState.Empty -> if (part == MovingPart.Video) R.string.moving_say_no_video else R.string.moving_say_none
        trouble == CanvasTrouble.SignedOut -> R.string.moving_say_signed_out
        trouble == CanvasTrouble.LoginExpired -> R.string.moving_say_expired
        trouble == CanvasTrouble.LoginStuck -> R.string.moving_say_stuck
        trouble == null -> R.string.moving_say_off
        else -> R.string.moving_say_no_answer
    }
    val said = stringResource(base)
    return code?.let { "$said ($it)" } ?: said
}
