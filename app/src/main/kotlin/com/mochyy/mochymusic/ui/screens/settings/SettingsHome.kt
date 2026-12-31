// the settings page as a list: what might be wrong up top, then every page in groups that say what they're about
package com.mochyy.mochymusic.ui.screens.settings

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.SimpleBarsKey
import com.mochyy.mochymusic.modules.browser.ModuleFeed
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.SettingsHighlight
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.devices.DeviceIntegrationRoute
import com.mochyy.mochymusic.ui.screens.look.AppLookRoute
import com.mochyy.mochymusic.ui.screens.settings.appmanager.AppManagerRoute
import com.mochyy.mochymusic.ui.screens.settings.importsync.ImportSyncRoute
import com.mochyy.mochymusic.ui.screens.settings.integrations.IntegrationsRoute
import com.mochyy.mochymusic.ui.screens.settings.modules.ModuleBrowserRoute
import com.mochyy.mochymusic.ui.screens.settings.modules.ModuleSettingsPages
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.theme.squarable
import com.mochyy.mochymusic.utils.rememberPreference

internal const val ExperimentalSettingsRoute = "experimental_settings"

/** one settings page: [name] is what search calls it, the two colours are its icon tile's */
internal class SettingsPageInfo(
    val name: String,
    val route: String,
    @StringRes val title: Int,
    @DrawableRes val icon: Int,
    val top: Color,
    val bottom: Color,
) {
    @get:StringRes
    val note: Int? get() = settingNote(name)
}

private val StylePage = SettingsPageInfo("App style", AppLookRoute, R.string.look_title, R.drawable.smartphone, Color(0xFF8E7CFF), Color(0xFF5B45E0))
private val ThemesPage = SettingsPageInfo("Customisation", "customisation_settings", R.string.settings_customisation_category, R.drawable.palette, Color(0xFFFF7EB6), Color(0xFFE0407F))
private val PlayerPage = SettingsPageInfo("Now playing", NowPlayingSettingsRoute, R.string.settings_now_playing, R.drawable.lyrics, Color(0xFFFF9A5C), Color(0xFFF0603A))
private val LockPage = SettingsPageInfo("Lock screen", LockScreenSettingsRoute, R.string.lock_settings_title, R.drawable.lock, Color(0xFF7D8CFF), Color(0xFF3F4CC9))
private val QualityPage = SettingsPageInfo("Audio Quality", "audio_quality", R.string.aq_page_title, R.drawable.graphic_eq, Color(0xFF45C8F5), Color(0xFF1B86E0))
private val EffectsPage = SettingsPageInfo("Audio Lab", "audio_lab", R.string.settings_audio_lab_category, R.drawable.equalizer, Color(0xFF5ED88A), Color(0xFF1FA35B))
private val PlaybackPage = SettingsPageInfo("Playback", PlaybackSettingsRoute, R.string.settings_playback_category, R.drawable.play, Color(0xFFFF6B6B), Color(0xFFD93A4A))
private val ImportPage = SettingsPageInfo("Import & sync", ImportSyncRoute, R.string.experimental_import_sync_title, R.drawable.sync, Color(0xFF4FD1C5), Color(0xFF179487))
private val StoragePage = SettingsPageInfo("Storage", "storage_settings", R.string.storage, R.drawable.storage, Color(0xFF8FA3BF), Color(0xFF566A88))
private val AccountsPage = SettingsPageInfo("Integrations", IntegrationsRoute, R.string.integrations, R.drawable.integration, Color(0xFFB48CFF), Color(0xFF7A4BE0))
private val DevicesPage = SettingsPageInfo("Device integration", DeviceIntegrationRoute, R.string.devices_title, R.drawable.cast_connected, Color(0xFF6BA8FF), Color(0xFF3566E0))
private val GeneralPage = SettingsPageInfo("App behaviour", "general_settings", R.string.settings_app_behaviour, R.drawable.settings, Color(0xFF9A9AA6), Color(0xFF62626E))
private val ProxyPage = SettingsPageInfo("Proxy", ProxySettingsRoute, R.string.proxy, R.drawable.wifi_proxy, Color(0xFF57C7E8), Color(0xFF2280B8))
private val SecurityPage = SettingsPageInfo("Security & privacy", SecuritySettingsRoute, R.string.security_settings, R.drawable.security, Color(0xFFF2B84B), Color(0xFFD08419))
private val SourcesPage = SettingsPageInfo("App Manager", AppManagerRoute, R.string.app_manager, R.drawable.network_node, Color(0xFF7FCB6B), Color(0xFF3E9140))
private val ModulesPage = SettingsPageInfo("Modules", "modules", R.string.settings_modules_category, R.drawable.library_add, Color(0xFF8C93A8), Color(0xFF565D74))
private val StorePage = SettingsPageInfo("Module store", ModuleBrowserRoute, R.string.settings_module_store, R.drawable.puzzle, Color(0xFFE58CD8), Color(0xFFAD4CA0))
private val ExperimentalPage = SettingsPageInfo("Experimental", ExperimentalSettingsRoute, R.string.experimental_settings_title, R.drawable.sparks, Color(0xFFD9A066), Color(0xFF9C6530))

private val AllPages = listOf(
    StylePage, ThemesPage, PlayerPage, LockPage, QualityPage, EffectsPage, PlaybackPage, ImportPage, StoragePage, AccountsPage, DevicesPage,
    GeneralPage, ProxyPage, SecurityPage, SourcesPage, ModulesPage, StorePage, ExperimentalPage,
)

/** the page a search result lives on, for its icon */
internal fun settingsPageOf(entry: SettingsEntry): SettingsPageInfo =
    AllPages.firstOrNull { it.name == entry.page } ?: if (entry.page == "Module Manager") ModulesPage else GeneralPage

internal class SettingsPageGroup(val id: String, @StringRes val title: Int, val pages: List<SettingsPageInfo>, @StringRes val note: Int? = null)

internal val SettingsPageGroups: List<SettingsPageGroup> = listOf(
    SettingsPageGroup("looks", R.string.settings_group_looks, listOf(StylePage, ThemesPage, PlayerPage, LockPage)),
    SettingsPageGroup("sound", R.string.settings_group_sound, listOf(QualityPage, EffectsPage, PlaybackPage)),
    SettingsPageGroup("music", R.string.settings_group_music, listOf(ImportPage, StoragePage, AccountsPage, DevicesPage)),
    SettingsPageGroup("app", R.string.settings_group_app, listOf(GeneralPage, ProxyPage, SecurityPage)),
    SettingsPageGroup("advanced", R.string.settings_group_advanced, listOf(SourcesPage, ModulesPage, StorePage, ExperimentalPage), R.string.settings_group_advanced_note),
)

/** pages the grid never had a card for */
internal val SettingsGridExtraPages: List<SettingsPageInfo> = listOf(LockPage, ImportPage, ProxyPage, ExperimentalPage)

/** something that bothers people, and the page and row that sort it out */
private class SettingsFix(
    @StringRes val problem: Int,
    @StringRes val answer: Int,
    val page: SettingsPageInfo,
    val highlight: String? = null,
    val icon: Int = page.icon,
    /** opens the report sheet instead of a page */
    val report: Boolean = false,
)

private val SettingsFixes = listOf(
    SettingsFix(R.string.settings_fix_load, R.string.settings_fix_load_do, ProxyPage),
    SettingsFix(R.string.settings_fix_stops, R.string.settings_fix_stops_do, PlaybackPage, "Keep playing even when closed", R.drawable.pause),
    SettingsFix(R.string.settings_fix_data, R.string.settings_fix_data_do, GeneralPage, "Data saver", R.drawable.download),
    SettingsFix(R.string.settings_fix_slow, R.string.settings_fix_slow_do, ThemesPage, "Smooth mode", R.drawable.speed),
    SettingsFix(R.string.settings_fix_busy, R.string.settings_fix_busy_do, StylePage),
    SettingsFix(R.string.settings_fix_lyrics, R.string.settings_fix_lyrics_do, PlayerPage, "Override lyrics sorting"),
    SettingsFix(R.string.settings_fix_covers, R.string.settings_fix_covers_do, PlayerPage, "Enable animated canvas", R.drawable.slow_motion_video),
    SettingsFix(R.string.settings_fix_move, R.string.settings_fix_move_do, ImportPage),
    SettingsFix(R.string.settings_fix_other, R.string.settings_fix_other_do, GeneralPage, icon = R.drawable.bug_report, report = true),
)

private val FixShape by squarable { RoundedCornerShape(22.dp) }
private val GroupShape by squarable { RoundedCornerShape(26.dp) }
private val ResultShape by squarable { RoundedCornerShape(20.dp) }

/** a page's icon on its own colour, the same one on the main page, a fix card and a search result */
@Composable
internal fun SettingsTile(page: SettingsPageInfo, size: Dp = 40.dp, icon: Int = page.icon) {
    val shape = remember(size) { RoundedCornerShape(size * 0.3f) }
    Box(
        Modifier.size(size).clip(shape).background(Brush.verticalGradient(listOf(page.top, page.bottom))),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = Color.White, modifier = Modifier.size(size * 0.52f))
    }
}

@Composable
internal fun SettingsGroupTitle(title: String, note: String? = null, modifier: Modifier = Modifier) {
    Column(modifier.padding(start = 24.dp, end = 24.dp, bottom = 10.dp)) {
        Text(title, fontFamily = InterFontFamily, fontWeight = FontWeight.Bold, fontSize = 20.sp, letterSpacing = (-0.4).sp, color = Ink)
        if (note != null) {
            Spacer(Modifier.height(2.dp))
            Text(note, fontFamily = InterFontFamily, fontSize = 13.sp, lineHeight = 17.sp, color = Ink.copy(alpha = 0.6f))
        }
    }
}

/** the cards for when something's wrong: the problem in the words people use, and what to do about it */
@Composable
internal fun SettingsFixCards(open: (String) -> Unit, modifier: Modifier = Modifier) {
    val (simpleBars) = rememberPreference(SimpleBarsKey, defaultValue = false)
    val haptics = LocalMochyHaptics.current
    // someone who's on simple already doesn't need to be sent there
    val fixes = remember(simpleBars) { if (simpleBars) SettingsFixes.filter { it.page !== StylePage } else SettingsFixes }
    Column(modifier.fillMaxWidth().padding(bottom = 26.dp)) {
        SettingsGroupTitle(stringResource(R.string.settings_fix_title))
        LazyRow(contentPadding = PaddingValues(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            items(fixes, key = { it.problem }) { fix ->
                val interaction = remember { MutableInteractionSource() }
                Column(
                    Modifier
                        .pressBounce(interaction, pressedScale = 0.96f)
                        .size(width = 160.dp, height = 140.dp)
                        .clip(FixShape)
                        .background(bubbleColor)
                        .clickable(interactionSource = interaction, indication = null) {
                            haptics.play(HapticCue.TAP)
                            if (fix.report) {
                                com.mochyy.mochymusic.report.ReportButton.open()
                            } else {
                                SettingsHighlight.pending = fix.highlight
                                open(fix.page.route)
                            }
                        }
                        .padding(14.dp),
                ) {
                    SettingsTile(fix.page, 32.dp, fix.icon)
                    Spacer(Modifier.weight(1f))
                    Text(
                        stringResource(fix.problem),
                        fontFamily = InterFontFamily,
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 15.sp,
                        lineHeight = 18.sp,
                        color = Ink,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Spacer(Modifier.height(3.dp))
                    Text(
                        stringResource(fix.answer),
                        fontFamily = InterFontFamily,
                        fontSize = 12.5.sp,
                        lineHeight = 15.sp,
                        color = Ink.copy(alpha = 0.6f),
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

/** every page in its group, each with what's inside in one line */
internal fun LazyListScope.settingsListItems(selected: String?, open: (String) -> Unit, itemModifier: Modifier = Modifier) {
    SettingsPageGroups.forEach { group ->
        item(key = "list_${group.id}", contentType = "settings_group") {
            SettingsPagesCard(group, selected, open, itemModifier)
        }
    }
    item(key = "list_modules", contentType = "settings_modules") {
        Column(itemModifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            ModuleSettingsPages(open = open, selected = selected)
        }
    }
}

@Composable
internal fun SettingsPagesCard(group: SettingsPageGroup, selected: String?, open: (String) -> Unit, modifier: Modifier = Modifier) {
    val pages = remember(group) { group.pages.filter { it !== StorePage || ModuleFeed.FeedUrl.isNotBlank() } }
    Column(modifier.fillMaxWidth().padding(bottom = 26.dp)) {
        SettingsGroupTitle(stringResource(group.title), group.note?.let { stringResource(it) })
        Column(Modifier.padding(horizontal = 20.dp).fillMaxWidth().clip(GroupShape).background(bubbleColor).padding(vertical = 4.dp)) {
            pages.forEachIndexed { index, page ->
                if (index > 0) Box(Modifier.fillMaxWidth().padding(start = 70.dp).height(0.7.dp).background(Ink.copy(alpha = 0.08f)))
                SettingsPageRow(page, selected == page.route) { open(page.route) }
            }
        }
    }
}

@Composable
private fun SettingsPageRow(page: SettingsPageInfo, selected: Boolean, onClick: () -> Unit) {
    val haptics = LocalMochyHaptics.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .background(if (selected) selectedBubbleColor else Color.Transparent)
            .clickable {
                haptics.play(HapticCue.TAP)
                onClick()
            }
            .padding(start = 16.dp, end = 12.dp, top = 12.dp, bottom = 12.dp),
    ) {
        SettingsTile(page)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(stringResource(page.title), fontFamily = InterFontFamily, fontWeight = FontWeight.SemiBold, fontSize = 16.sp, color = Ink)
            page.note?.let {
                Spacer(Modifier.height(1.dp))
                Text(stringResource(it), fontFamily = InterFontFamily, fontSize = 13.sp, lineHeight = 17.sp, color = Ink.copy(alpha = 0.6f))
            }
        }
        Spacer(Modifier.width(8.dp))
        Icon(painterResource(R.drawable.navigate_next), contentDescription = null, tint = Ink.copy(alpha = 0.35f), modifier = Modifier.size(20.dp))
    }
}

/** a setting the search found: its page's icon, what it does, and where it is */
@Composable
internal fun SettingsResultRow(entry: SettingsEntry, open: (String) -> Unit, modifier: Modifier = Modifier) {
    val page = settingsPageOf(entry)
    val pageName = entry.shownPage()?.let { stringResource(it) } ?: entry.page
    val title = entry.shownTitle()?.let { stringResource(it) } ?: entry.title
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 5.dp)
            .clip(ResultShape)
            .background(bubbleColor)
            .clickable {
                SettingsHighlight.pending = entry.highlightKey
                open(entry.route)
            }
            .padding(horizontal = 14.dp, vertical = 13.dp),
    ) {
        SettingsTile(page, 38.dp)
        Spacer(Modifier.width(13.dp))
        Column(Modifier.weight(1f)) {
            Text(title, fontFamily = InterFontFamily, fontWeight = FontWeight.SemiBold, fontSize = 16.sp, color = Ink)
            settingNote(entry.highlightKey)?.let {
                Spacer(Modifier.height(1.dp))
                Text(stringResource(it), fontFamily = InterFontFamily, fontSize = 13.sp, lineHeight = 17.sp, color = Ink.copy(alpha = 0.6f))
            }
            // the page itself doesn't need to say it's in itself
            if (pageName != title) {
                Spacer(Modifier.height(3.dp))
                Text(stringResource(R.string.settings_crumb, pageName), fontFamily = InterFontFamily, fontWeight = FontWeight.Medium, fontSize = 12.sp, color = Ink.copy(alpha = 0.45f))
            }
        }
    }
}
