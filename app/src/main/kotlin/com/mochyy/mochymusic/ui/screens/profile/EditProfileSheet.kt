// edit profile, the username, picture and passcode the profile already has ready to change, built from the onboarding's own pieces so it reads like the profile step you filled in on day one

package com.mochyy.mochymusic.ui.screens.profile

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.profiles.MochyProfile
import com.mochyy.mochymusic.profiles.ProfileActions
import com.mochyy.mochymusic.profiles.Profiles
import com.mochyy.mochymusic.ui.component.PopupSheetHandle
import com.mochyy.mochymusic.ui.component.PopupSheetState
import com.mochyy.mochymusic.ui.screens.setup.PhotoCropperContainer
import com.mochyy.mochymusic.ui.screens.setup.onboarding.Onb
import com.mochyy.mochymusic.ui.screens.profiles.PasscodeChange
import com.mochyy.mochymusic.ui.screens.profiles.showBackupQuestionSheet
import com.mochyy.mochymusic.ui.screens.profiles.showPasscodeSheet
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbButton
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbButtonStyle
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbTextField
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnboardingPage
import com.mochyy.mochymusic.ui.screens.setup.onboarding.PageBadge
import kotlinx.coroutines.launch
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.sheetHandleRoom
import com.mochyy.mochymusic.ui.theme.CircleShape

/** Opens the editor filled in with the name and picture the profile shows now; [profileId] is a closed profile's, null for the open one. */
fun PopupSheetState.showEditProfileSheet(currentName: String, currentPhoto: Any?, profileId: String? = null) {
    val popup = this
    var sheet: PopupSheetHandle? = null
    sheet = showWithHandle(fullBleed = true, surface = Onb.Page) {
        ProfileStudio(currentName, currentPhoto, profileId, popup, onSaved = { sheet?.dismiss() })
    }
}

@Composable
private fun EditProfileContent(currentName: String, currentPhoto: Any?, profileId: String?, popup: PopupSheetState, onSaved: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val profiles by Profiles.profiles.collectAsState()
    val activeId by Profiles.activeId.collectAsState()
    val profile = profiles.firstOrNull { it.id == (profileId ?: activeId) }
    var name by rememberSaveable { mutableStateOf(currentName) }
    // a picked picture goes through the cropper first; only the cropped copy is kept
    var uncropped by remember { mutableStateOf<Uri?>(null) }
    var cropped by remember { mutableStateOf<Uri?>(null) }
    var saving by remember { mutableStateOf(false) }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { picked ->
        // a gif skips the cropper, cropping would freeze it; the circle centres it anyway
        if (picked != null) scope.launch {
            val moving = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { AvatarLoop.movingType(context, picked) != null }
            if (moving) cropped = picked else uncropped = picked
        }
    }
    fun pickPhoto() = picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))

    PhotoCropperContainer(
        uri = uncropped,
        onDone = {
            cropped = it
            uncropped = null
        },
        onCancel = { uncropped = null },
        onSelectNewImage = ::pickPhoto,
    ) {
        OnboardingPage(
            badge = { PageBadge(painterResource(R.drawable.person)) },
            title = stringResource(R.string.profile_edit_title),
            // the page scrolls from the sheet's top edge, under its handle
            contentTop = sheetHandleRoom() + 22.dp,
            modifier = Modifier.background(Onb.Page),
            footer = {
                Text(
                    stringResource(R.string.profile_data_privacy_hint),
                    color = Onb.Faint,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(start = 4.dp),
                )
                OnbButton(
                    text = stringResource(R.string.profile_done),
                    enabled = name.isNotBlank() && !saving,
                    onClick = {
                        saving = true
                        scope.launch {
                            // a closed profile's settings aren't open, so the new name and picture wait in the profile list
                            if (profileId == null) ProfileStore.save(context, name.trim(), cropped)
                            else ProfileActions.editClosed(context, profileId, name.trim(), cropped)
                            onSaved()
                        }
                    },
                )
            },
        ) {
            Text(stringResource(R.string.profile_username_label), color = Onb.Muted, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(10.dp))
            OnbTextField(value = name, onValueChange = { name = it.take(32) }, placeholder = stringResource(R.string.profile_username_placeholder))
            Spacer(Modifier.height(24.dp))
            Text(stringResource(R.string.profile_picture_label), color = Onb.Muted, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(12.dp))
            EditablePhoto(photo = cropped ?: currentPhoto, onClick = ::pickPhoto)
            // the banner belongs to the open profile's own settings, so it's only offered for that one
            if (profileId == null) {
                Spacer(Modifier.height(24.dp))
                Text(stringResource(R.string.profile_banner_label), color = Onb.Muted, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(12.dp))
                ProfileBannerPicker()
                Spacer(Modifier.height(24.dp))
                Text("Card finish", color = Onb.Muted, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(14.dp))
                CardFinishPicker()
                Spacer(Modifier.height(16.dp))
                ProfileVerifiedSwitch()
            }
            if (profile != null) {
                Spacer(Modifier.height(24.dp))
                PasscodeButtons(profile, popup)
            }
        }
    }
}

// "Set passcode" under the picture, or change, remove and the backup question once there is one
@Composable
private fun PasscodeButtons(profile: MochyProfile, popup: PopupSheetState) {
    Text(stringResource(R.string.profiles_passcode), color = Onb.Muted, fontSize = 18.sp, fontWeight = FontWeight.Bold)
    Spacer(Modifier.height(12.dp))
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (!profile.hasPasscode) {
            OnbButton(stringResource(R.string.profiles_set_passcode), onClick = { popup.showPasscodeSheet(profile.id, PasscodeChange.Set) }, style = OnbButtonStyle.Secondary)
            return@Column
        }
        OnbButton(stringResource(R.string.profiles_change_passcode), onClick = { popup.showPasscodeSheet(profile.id, PasscodeChange.Change) }, style = OnbButtonStyle.Secondary)
        OnbButton(
            stringResource(if (profile.hasBackupQuestion) R.string.profiles_change_backup_question else R.string.profiles_add_backup_question),
            onClick = { popup.showBackupQuestionSheet(profile.id) },
            style = OnbButtonStyle.Secondary,
        )
        OnbButton(stringResource(R.string.profiles_remove_passcode), onClick = { popup.showPasscodeSheet(profile.id, PasscodeChange.Remove) }, style = OnbButtonStyle.Secondary)
    }
}

/** The picture as it will be saved. Tapping it picks a new one; it dips a little while pressed. */
@Composable
private fun EditablePhoto(photo: Any?, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(100.dp)
            .graphicsLayer {
                val s = if (pressed) 0.95f else 1f
                scaleX = s
                scaleY = s
            }
            .clip(CircleShape)
            .background(Color(0xFF4F4F4F))
            .clickable(interactionSource = interaction, indication = RemoteFocus, onClick = onClick),
    ) {
        if (photo != null) {
            AsyncImage(
                model = photo,
                contentDescription = stringResource(R.string.profile_picture_cd),
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            Icon(
                painterResource(R.drawable.add),
                contentDescription = stringResource(R.string.profile_picture_add_cd),
                tint = Color.White.copy(alpha = 0.7f),
                modifier = Modifier.size(34.dp),
            )
        }
    }
}


// ---- profile studio: the editor, with your banner, picture and id card live at the top ---------------------------

private enum class StudioTab(val label: String, val icon: Int) {
    Look("Look", R.drawable.image),
    Card("ID card", R.drawable.palette),
    Showcase("Showcase", R.drawable.star),
    Account("Account", R.drawable.person),
}

/** the editor: a live preview up top (banner, picture, name, or the id card), tabs below, Done pinned at the bottom */
@Composable
private fun ProfileStudio(currentName: String, currentPhoto: Any?, profileId: String?, popup: PopupSheetState, onSaved: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val profiles by Profiles.profiles.collectAsState()
    val activeId by Profiles.activeId.collectAsState()
    val profile = profiles.firstOrNull { it.id == (profileId ?: activeId) }
    // the banner, card and check belong to the open profile's own settings; a closed one only gets name + picture
    val own = profileId == null
    var name by rememberSaveable { mutableStateOf(currentName) }
    var uncropped by remember { mutableStateOf<Uri?>(null) }
    var cropped by remember { mutableStateOf<Uri?>(null) }
    var photoRemoved by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var tab by rememberSaveable { mutableStateOf(StudioTab.Look) }
    val banner by com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.ProfileBannerKey, "")
    var bannerBusy by remember { mutableStateOf(false) }
    val social by com.mochyy.mochymusic.social.Social.state.collectAsState()
    val me = (social as? com.mochyy.mochymusic.social.SocialState.Ready)?.me
    val tooBig = stringResource(R.string.profile_banner_too_big)

    val photoPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { picked ->
        // a gif skips the cropper, cropping would freeze it; the circle centres it anyway
        if (picked != null) scope.launch {
            val moving = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { AvatarLoop.movingType(context, picked) != null }
            photoRemoved = false
            if (moving) cropped = picked else uncropped = picked
        }
    }
    fun pickPhoto() = photoPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
    val bannerPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { picked ->
        if (picked == null) return@rememberLauncherForActivityResult
        bannerBusy = true
        scope.launch {
            val path = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { ProfileBanner.keep(context.applicationContext, picked) }
            if (path == null) android.widget.Toast.makeText(context, tooBig, android.widget.Toast.LENGTH_LONG).show()
            else ProfileBanner.set(context.applicationContext, path)
            bannerBusy = false
        }
    }
    fun pickBanner() { if (own && !bannerBusy) bannerPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }

    val shownPhoto: Any? = if (photoRemoved) null else cropped ?: currentPhoto
    val shownName = name.ifBlank { currentName }

    PhotoCropperContainer(
        uri = uncropped,
        onDone = {
            cropped = it
            uncropped = null
        },
        onCancel = { uncropped = null },
        onSelectNewImage = ::pickPhoto,
    ) {
        Box(Modifier.fillMaxSize().background(Onb.Page)) {
            Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(top = sheetHandleRoom() + 10.dp, bottom = 120.dp),
            ) {
                Text(
                    stringResource(R.string.profile_edit_title),
                    color = Color.White,
                    fontSize = 30.sp,
                    fontWeight = FontWeight.Black,
                    modifier = Modifier.padding(horizontal = 22.dp),
                )
                Spacer(Modifier.height(16.dp))
                // the preview: the card tab shows the id card itself, the others how friends see your page
                androidx.compose.animation.Crossfade(tab == StudioTab.Card && own, label = "studioPreview") { card ->
                    if (card) {
                        Box(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                            com.mochyy.mochymusic.ui.screens.friends.LeaningIdCard(
                                name = shownName,
                                photo = shownPhoto,
                                number = me?.friendCode ?: "RP-?????",
                                caption = me?.username?.let { "@$it" } ?: "Re:Play",
                                owner = me?.badge == "owner",
                            )
                        }
                    } else {
                        StudioHero(
                            banner = banner.takeIf { own && it.isNotBlank() },
                            photo = shownPhoto,
                            name = shownName,
                            handle = me?.username,
                            owner = me?.badge == "owner",
                            bannerBusy = bannerBusy,
                            canBanner = own,
                            onBanner = ::pickBanner,
                            onPhoto = ::pickPhoto,
                        )
                    }
                }
                Spacer(Modifier.height(20.dp))
                val tabs = if (own) StudioTab.entries else listOf(StudioTab.Look, StudioTab.Account)
                StudioTabs(tabs, tab) { tab = it }
                Spacer(Modifier.height(18.dp))
                Column(Modifier.padding(horizontal = 18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    when (tab) {
                        StudioTab.Look -> {
                            StudioGroup("Picture", "Still or moving, a GIF keeps moving everywhere") {
                                StudioAction(R.drawable.image, if (shownPhoto == null) "Add a picture" else "Change picture", onClick = ::pickPhoto)
                                if (shownPhoto != null) StudioAction(R.drawable.delete, "Remove picture", danger = true) {
                                    cropped = null
                                    photoRemoved = true
                                }
                            }
                            if (own) StudioGroup("Banner", stringResource(R.string.profile_banner_hint)) {
                                StudioAction(R.drawable.image, if (banner.isBlank()) "Add a banner" else "Change banner", onClick = ::pickBanner)
                                if (banner.isNotBlank()) StudioAction(R.drawable.delete, stringResource(R.string.profile_banner_remove), danger = true) {
                                    scope.launch { ProfileBanner.set(context.applicationContext, null) }
                                }
                            }
                            if (own && com.mochyy.mochymusic.utils.ChristmasDrop.banners(context).isNotEmpty()) {
                                StudioGroup(stringResource(R.string.christmas_title), stringResource(com.mochyy.mochymusic.utils.ChristmasDrop.note())) {
                                    ChristmasBannerRow(ink = Color.White)
                                }
                            }
                        }
                        StudioTab.Card -> {
                            Text("Pick a finish, it changes on the card above right away", color = Onb.Muted, fontSize = 13.sp, modifier = Modifier.padding(start = 4.dp))
                            CardFinishPicker()
                        }
                        StudioTab.Showcase -> ShowcaseEditor(shownName)
                        StudioTab.Account -> {
                            StudioGroup(stringResource(R.string.profile_username_label), null) {
                                OnbTextField(value = name, onValueChange = { name = it.take(32) }, placeholder = stringResource(R.string.profile_username_placeholder))
                            }
                            if (own) ProfileVerifiedSwitch()
                            if (profile != null) PasscodeButtons(profile, popup)
                            Text(stringResource(R.string.profile_data_privacy_hint), color = Onb.Faint, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(start = 4.dp, top = 4.dp))
                        }
                    }
                }
            }
            // Done stays put at the bottom, over a fade so the page scrolls under it
            Box(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .background(androidx.compose.ui.graphics.Brush.verticalGradient(listOf(Color.Transparent, Onb.Page, Onb.Page)))
                    .padding(start = 18.dp, end = 18.dp, top = 28.dp, bottom = 22.dp),
            ) {
                OnbButton(
                    text = stringResource(R.string.profile_done),
                    enabled = name.isNotBlank() && !saving && !bannerBusy,
                    onClick = {
                        saving = true
                        scope.launch {
                            if (profileId == null) {
                                if (photoRemoved) ProfileStore.removePhoto(context)
                                ProfileStore.save(context, name.trim(), cropped)
                            } else ProfileActions.editClosed(context, profileId, name.trim(), cropped)
                            onSaved()
                        }
                    },
                )
            }
        }
    }
}

/** your page as friends see it: the banner, your picture sitting on its edge, your name and @ underneath */
@Composable
private fun StudioHero(
    banner: String?,
    photo: Any?,
    name: String,
    handle: String?,
    owner: Boolean,
    bannerBusy: Boolean,
    canBanner: Boolean,
    onBanner: () -> Unit,
    onPhoto: () -> Unit,
) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 18.dp)) {
        Box(Modifier.fillMaxWidth().height(230.dp)) {
            val bannerShape = androidx.compose.foundation.shape.RoundedCornerShape(28.dp)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(170.dp)
                    .clip(bannerShape)
                    .background(androidx.compose.ui.graphics.Brush.linearGradient(listOf(Color(0xFF3A3A44), Color(0xFF1F1F26))))
                    .clickable(enabled = canBanner, onClick = onBanner),
            ) {
                if (banner != null) {
                    AsyncImage(
                        model = java.io.File(banner),
                        contentDescription = stringResource(R.string.profile_banner_label),
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize(),
                    )
                } else if (canBanner) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Icon(painterResource(R.drawable.add), contentDescription = null, tint = Color.White.copy(alpha = 0.7f), modifier = Modifier.size(28.dp))
                        Spacer(Modifier.height(6.dp))
                        Text("Tap to add a banner", color = Color.White.copy(alpha = 0.6f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    }
                }
                if (bannerBusy) androidx.compose.material3.CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(26.dp))
                if (banner != null && canBanner) EditBubble(Modifier.align(Alignment.TopEnd).padding(12.dp))
            }
            // the picture overlaps the banner's bottom edge, ringed in the page colour so it reads as cut out
            val interaction = remember { MutableInteractionSource() }
            val pressed by interaction.collectIsPressedAsState()
            Box(
                Modifier
                    .align(Alignment.BottomStart)
                    .padding(start = 18.dp)
                    .graphicsLayer {
                        val s = if (pressed) 0.94f else 1f
                        scaleX = s
                        scaleY = s
                    },
            ) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(112.dp)
                        .clip(CircleShape)
                        .background(Onb.Page)
                        .padding(5.dp)
                        .clip(CircleShape)
                        .background(Color(0xFF4F4F4F))
                        .clickable(interactionSource = interaction, indication = RemoteFocus, onClick = onPhoto),
                ) {
                    if (photo != null) {
                        AsyncImage(model = photo, contentDescription = stringResource(R.string.profile_picture_cd), contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                    } else {
                        Text(name.trim().take(1).uppercase(), color = Color.White.copy(alpha = 0.8f), fontSize = 40.sp, fontWeight = FontWeight.Black)
                    }
                }
                EditBubble(Modifier.align(Alignment.BottomEnd).padding(end = 2.dp, bottom = 2.dp))
            }
        }
        Spacer(Modifier.height(10.dp))
        Text(name, color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Bold, maxLines = 1, modifier = Modifier.padding(start = 6.dp))
        if (handle != null) Text("@$handle", color = Onb.Muted, fontSize = 14.sp, modifier = Modifier.padding(start = 6.dp))
        if (owner) OwnerTag(Modifier.padding(start = 4.dp, top = 8.dp))
    }
}

/** the little pencil on things you can tap to change */
@Composable
private fun EditBubble(modifier: Modifier = Modifier) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(32.dp)
            .clip(CircleShape)
            .background(Color.White),
    ) { Icon(painterResource(R.drawable.edit), contentDescription = null, tint = Color.Black, modifier = Modifier.size(16.dp)) }
}

/** the tab pills: the picked one fills white */
@Composable
private fun StudioTabs(tabs: List<StudioTab>, picked: StudioTab, onPick: (StudioTab) -> Unit) {
    androidx.compose.foundation.layout.Row(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .padding(horizontal = 18.dp)
            .fillMaxWidth()
            .clip(androidx.compose.foundation.shape.RoundedCornerShape(50))
            .background(Onb.Card)
            .padding(5.dp),
    ) {
        tabs.forEach { t ->
            val on = t == picked
            val bg by androidx.compose.animation.animateColorAsState(if (on) Color.White else Color.Transparent, label = "tabBg")
            val ink by androidx.compose.animation.animateColorAsState(if (on) Color.Black else Color.White.copy(alpha = 0.7f), label = "tabInk")
            androidx.compose.foundation.layout.Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
                modifier = Modifier
                    .weight(1f)
                    .clip(androidx.compose.foundation.shape.RoundedCornerShape(50))
                    .background(bg)
                    .clickable { onPick(t) }
                    .padding(vertical = 11.dp),
            ) {
                Icon(painterResource(t.icon), contentDescription = null, tint = ink, modifier = Modifier.size(17.dp))
                Spacer(Modifier.size(6.dp))
                Text(t.label, color = ink, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1)
            }
        }
    }
}

/** a rounded card with a title, an optional hint and its rows */
@Composable
private fun StudioGroup(title: String, hint: String?, content: @Composable () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(androidx.compose.foundation.shape.RoundedCornerShape(24.dp))
            .background(Onb.Card)
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(title, color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold)
        if (hint != null) Text(hint, color = Onb.Muted, fontSize = 12.sp)
        content()
    }
}

/** one row inside a group: an icon in a circle and what it does */
@Composable
private fun StudioAction(icon: Int, text: String, danger: Boolean = false, onClick: () -> Unit) {
    val ink = if (danger) Color(0xFFFF6B6B) else Color.White
    androidx.compose.foundation.layout.Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(androidx.compose.foundation.shape.RoundedCornerShape(16.dp))
            .background(Onb.ButtonSecondary)
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 12.dp),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(32.dp).clip(CircleShape).background(ink.copy(alpha = 0.12f)),
        ) { Icon(painterResource(icon), contentDescription = null, tint = ink, modifier = Modifier.size(17.dp)) }
        Spacer(Modifier.size(12.dp))
        Text(text, color = ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
    }
}
