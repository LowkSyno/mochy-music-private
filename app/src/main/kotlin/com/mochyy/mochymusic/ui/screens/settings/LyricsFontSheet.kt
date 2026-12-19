// LyricsFontSheet.kt
// picks the font every lyric is drawn in: the app's own, one of the built-in title fonts, or one added from files.
// an album dressed up in the ReEditor can still set its own, which wins while its songs play
package com.mochyy.mochymusic.ui.screens.settings

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.PopupSheetHandle
import com.mochyy.mochymusic.ui.component.PopupSheetState
import com.mochyy.mochymusic.ui.component.SheetIcon
import com.mochyy.mochymusic.ui.component.SheetLabel
import com.mochyy.mochymusic.ui.component.SheetOptionRow
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.sheetHandleRoom
import com.mochyy.mochymusic.ui.screens.album.ReFonts
import com.mochyy.mochymusic.ui.screens.album.TitleFont
import com.mochyy.mochymusic.ui.utils.stableSystemBars
import kotlinx.coroutines.launch

/** what the row under "Lyrics font" says */
internal fun lyricsFontName(key: String): String = if (key.isEmpty()) "App font" else ReFonts.label(key)

fun PopupSheetState.showLyricsFontSheet(selected: String, onSelect: (String) -> Unit) {
    var sheet: PopupSheetHandle? = null
    sheet = showWithHandle {
        LyricsFontPicker(selected) { picked ->
            onSelect(picked)
            sheet?.dismiss()
        }
    }
}

@Composable
private fun LyricsFontPicker(selected: String, onPick: (String) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { ReFonts.load(context) }
    val added by ReFonts.all.collectAsState()
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val name = ReFonts.add(context, uri)
            if (name != null) TopToaster.show("Added $name", iconRes = R.drawable.check)
            else TopToaster.show("That file isn't a font this phone can read", iconRes = R.drawable.close)
        }
    }
    val navBottom = WindowInsets.stableSystemBars.asPaddingValues().calculateBottomPadding()
    val keys = buildList {
        add("")
        TitleFont.entries.forEach { add(it.name) }
        added.forEach { add(it.key) }
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(top = sheetHandleRoom(), bottom = 12.dp + navBottom),
    ) {
        SheetLabel("Lyrics font", Modifier.padding(start = 4.dp, bottom = 4.dp))
        for (key in keys) {
            SheetOptionRow(
                title = lyricsFontName(key),
                subtitle = if (key.isEmpty()) "Albums you dressed up in the ReEditor can still use their own" else null,
                subtitleLines = 2,
                onClick = { onPick(key) },
                leading = { ChoiceMark(key == selected) },
                trailing = {
                    Text(
                        "Aa",
                        fontFamily = ReFonts.family(key),
                        fontWeight = ReFonts.weight(key),
                        fontSize = 22.sp,
                        color = Color.White,
                        modifier = Modifier.padding(end = 6.dp),
                    )
                },
            )
        }
        SheetOptionRow(
            title = "Add a font from files",
            subtitle = if (ReFonts.supported) ".ttf or .otf, it shows up in the ReEditor too" else "Needs Android 8 or newer",
            enabled = ReFonts.supported,
            onClick = {
                picker.launch(arrayOf("font/ttf", "font/otf", "application/x-font-ttf", "application/x-font-otf", "application/octet-stream", "font/*"))
            },
            leading = { SheetIcon(icon = R.drawable.add, tint = Color.White) },
        )
    }
}
