package com.mochyy.mochymusic.ui.screens.update

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.ui.text.style.TextAlign
import com.mochyy.mochymusic.ui.screens.donate.NameMarquee
import com.mochyy.mochymusic.utils.rememberPreference
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.BuildConfig
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.core.updater.GithubRelease
import com.mochyy.mochymusic.core.updater.downloadApk
import com.mochyy.mochymusic.core.updater.formatBytes
import com.mochyy.mochymusic.core.updater.installApk
import com.mochyy.mochymusic.ui.player.menu.MenuRowSurface
import com.mochyy.mochymusic.ui.player.menu.MenuSheetSurface
import kotlinx.coroutines.launch
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.pressBounce
import androidx.compose.foundation.layout.Arrangement
import com.mochyy.mochymusic.ui.component.sheetHandleRoom
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape

private val CardSurface = MenuRowSurface

@Composable
fun UpdatePromptSheet(
    release: GithubRelease,
    userName: String,
    onSnooze: () -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    onReveal: ((Float) -> Unit)? = null,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var downloading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val progress = remember { mutableFloatStateOf(0f) }

    var readyToInstall by remember(release.apkName) {
        mutableStateOf(com.mochyy.mochymusic.core.updater.isDownloaded(context, release))
    }

    var needsPermission by remember { mutableStateOf(false) }
    val newBuild = release.version.substringAfter("build#", "").takeIf { it.isNotBlank() }
    val installPermissionMessage = stringResource(R.string.supplemental_install_permission)
    val downloadFailedMessage = stringResource(R.string.download_failed)

    val startInstall: (java.io.File) -> Unit = { file ->
        if (installApk(context, file)) {
            needsPermission = false
        } else {
            needsPermission = true
            readyToInstall = true
            error = installPermissionMessage
        }
    }

    // the release's own headline, the first line of its notes, as the line under the title
    val headline = remember(release.body) {
        release.body.lineSequence().map { it.trim().trimStart('#', ' ') }.firstOrNull { it.isNotBlank() && !it.startsWith("-") }
    }
    var showChanges by remember { mutableStateOf(false) }
    val from = BuildConfig.VERSION_NAME.substringAfter("build#", "")
    val animatedProgress by animateFloatAsState(
        targetValue = progress.floatValue,
        animationSpec = tween(durationMillis = 120),
        label = "promptDownloadProgress",
    )
    val install: () -> Unit = {
        error = null
        val existing = com.mochyy.mochymusic.core.updater.apkFileFor(context, release)
        if (com.mochyy.mochymusic.core.updater.isDownloaded(context, release)) {
            startInstall(existing)
        } else {
            downloading = true
            progress.floatValue = 0f
            scope.launch {
                val result = downloadApk(context, release) { progress.floatValue = it }
                downloading = false
                result.fold(
                    onSuccess = { startInstall(it) },
                    onFailure = { error = it.message ?: downloadFailedMessage },
                )
            }
        }
    }

    MenuSheetSurface(
        onDismiss = onDismiss,
        modifier = modifier,
        wrapHeight = true,
        fullDetent = 0.92f,

        dismissEnabled = !downloading,
        revealProvider = onReveal,
    ) { _ ->
        val scroll = rememberScrollState()
        Column(
            modifier = Modifier
                // keep the scroll viewport above the navigation bar so bottom actions never sit behind it
                .navigationBarsPadding()
                .verticalScroll(scroll)
                .animateContentSize()
        ) {
            // laid out like mochy's support sheet: RE:PLAY gliding along the lilac band with mochy's coffee girl
            // leaning out of it, then a big headline, two buttons side by side and a quiet way out
            val room = sheetHandleRoom()
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val characterWidth = com.mochyy.mochymusic.ui.screens.donate.characterWidth(maxWidth, 900.dp)
                NameMarquee(
                    text = "RE:PLAY",
                    band = ReplayBand,
                    ink = ReplayInk,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(room + com.mochyy.mochymusic.ui.screens.donate.CharacterTop + characterWidth * com.mochyy.mochymusic.ui.screens.donate.CharacterAspect * PromptBandEndsOnCharacter),
                )
                Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    Spacer(Modifier.height(room + com.mochyy.mochymusic.ui.screens.donate.CharacterTop))
                    com.mochyy.mochymusic.ui.screens.donate.DonateCharacter(width = characterWidth)
                }
            }

            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 26.dp).padding(top = 14.dp, bottom = 20.dp),
            ) {
                Text(
                    text = when {
                        downloading -> "Downloading ${(animatedProgress * 100).toInt()}%…"
                        readyToInstall -> "Downloaded, ready to install"
                        userName.isNotBlank() -> "Hey $userName, something new dropped"
                        else -> "Something new dropped"
                    },
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = com.mochyy.mochymusic.ui.screens.donate.DonateSoftText,
                    textAlign = TextAlign.Center,
                )
                Spacer(Modifier.height(6.dp))
                Text(
                    text = newBuild?.let { "Re:Play build #$it is here!" } ?: stringResource(R.string.update_available_title),
                    fontSize = 32.sp,
                    lineHeight = 36.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-1).sp,
                    textAlign = TextAlign.Center,
                    color = Color.White,
                )
                Spacer(Modifier.height(14.dp))
                Text(
                    text = buildString {
                        headline?.let { append(it).append("\n\n") }
                        append(if (from.isNotBlank() && newBuild != null) "#$from → #$newBuild" else "${shortVersion(BuildConfig.VERSION_NAME)} → ${shortVersion(release.version)}")
                        if (release.apkSizeBytes > 0) append(" · ").append(formatBytes(release.apkSizeBytes))
                    },
                    fontSize = 13.5.sp,
                    lineHeight = 18.sp,
                    fontWeight = FontWeight.Bold,
                    textAlign = TextAlign.Center,
                    color = com.mochyy.mochymusic.ui.screens.donate.DonateSoftText,
                )

                if (showChanges) {
                    Spacer(Modifier.height(16.dp))
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(18.dp))
                            .background(CardSurface)
                            .padding(16.dp)
                    ) {
                        Text(
                            text = stringResource(R.string.supplemental_update_changes, release.version),
                            color = Color.White,
                            fontSize = 18.sp,
                            fontWeight = FontWeight.Bold,
                        )
                        Spacer(modifier = Modifier.height(4.dp))
                        ChangelogMarkdown(markdown = release.body)
                    }
                }

                error?.let {
                    Spacer(modifier = Modifier.height(10.dp))
                    Text(text = it, color = Color(0xFFE0736B), fontSize = 12.sp, textAlign = TextAlign.Center)
                }

                Spacer(Modifier.height(24.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                    PromptButton(
                        enabled = !downloading && release.apkUrl != null,
                        progress = animatedProgress,
                        label = when {
                            downloading -> "${(animatedProgress * 100).toInt()}%"
                            release.apkUrl == null -> stringResource(R.string.supplemental_update_no_apk)
                            readyToInstall || needsPermission -> "Install!"
                            else -> "Update now!"
                        },
                        dimmed = release.apkUrl == null,
                        onClick = install,
                        modifier = Modifier.weight(1f),
                    )
                    PromptButton(
                        enabled = true,
                        label = if (showChanges) "Hide changes" else "What's new?",
                        onClick = { showChanges = !showChanges },
                        modifier = Modifier.weight(1f),
                    )
                }
                Spacer(Modifier.height(8.dp))
                PromptButton(
                    enabled = !downloading,
                    label = "not now, remind me tomorrow",
                    quiet = true,
                    onClick = onSnooze,
                )
                Text(
                    text = stringResource(R.string.supplemental_update_open_web),
                    color = Color.White.copy(alpha = 0.3f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .padding(top = 4.dp)
                        .clip(CircleShape)
                        .clickable(enabled = !downloading) { context.openReleaseUrl(release.htmlUrl) }
                        .padding(horizontal = 14.dp, vertical = 8.dp),
                )
            }
        }
    }
}

// the band stops around her chest like on the support sheet, above where her fade starts
private const val PromptBandEndsOnCharacter = 0.53f

@Composable
private fun PromptButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    dimmed: Boolean = false,
    quiet: Boolean = false,
    progress: Float = 0f,
) {
    val interaction = remember { MutableInteractionSource() }
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .pressBounce(interaction, pressedScale = 0.97f)
            .fillMaxWidth()
            .height(48.dp)
            .clip(RoundedCornerShape(50))
            .background(CardSurface)
            .clickable(
                enabled = enabled,
                interactionSource = interaction,
                indication = RemoteFocus,
                onClick = onClick,
            )
    ) {
        if (progress > 0f) {
            Box(
                modifier = Modifier
                    .align(Alignment.CenterStart)
                    .fillMaxHeight()
                    .fillMaxWidth(fraction = progress)
                    .background(ReplayBand.copy(alpha = 0.45f))
            )
        }
        Text(
            text = label,
            color = Color.White.copy(alpha = when {
                quiet -> 0.38f
                dimmed -> 0.5f
                else -> 1f
            }),
            fontSize = 16.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = (-0.4).sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

private fun android.content.Context.openReleaseUrl(url: String) {
    if (!com.mochyy.mochymusic.core.updater.ApkVerifier.isSafeExternalWebUrl(url)) return
    runCatching {
        startActivity(
            android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url))
                .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }
}
