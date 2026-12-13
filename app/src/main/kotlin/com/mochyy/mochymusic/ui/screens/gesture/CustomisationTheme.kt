// light and dark: the glass sun and moon switch, and following the phone's own dark theme

package com.mochyy.mochymusic.ui.screens.gesture

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.constants.ThemeModeKey
import com.mochyy.mochymusic.ui.component.AppThemeToggle
import com.mochyy.mochymusic.ui.screens.DarkMode
import com.mochyy.mochymusic.ui.screens.audiolab.LabCard
import com.mochyy.mochymusic.ui.screens.audiolab.LabColors
import com.mochyy.mochymusic.ui.screens.audiolab.LabToggleRow
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.LocalAppLight
import com.mochyy.mochymusic.ui.theme.LookTheme
import com.mochyy.mochymusic.utils.rememberEnumPreference

/** what a search for light or dark mode scrolls to */
internal const val ThemeHighlightKey = "Light mode"

@Composable
internal fun ThemeSection(modifier: Modifier = Modifier) {
    val (mode, setMode) = rememberEnumPreference(ThemeModeKey, defaultValue = DarkMode.ON)
    val light = LocalAppLight.current
    val followsPhone = mode == DarkMode.AUTO
    // a look with its own paper and ink keeps them, so the switch has nothing to turn
    val lookOwns = LookTheme.background != null || LookTheme.ink != null

    Column(modifier.fillMaxWidth()) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(StyleCardHeight)
                .clip(CardShape)
                .background(LabColors.card),
        ) {
            CardTitle(title = "Light & dark", canReset = false, onReset = null)
            Column(
                modifier = Modifier.padding(start = CardTextInset, top = 52.dp, end = 160.dp),
            ) {
                Text(
                    text = when {
                        lookOwns -> "Your look brings its own colours, turn it off to pick"
                        light -> "Home, Library, Search and Settings go light. The player keeps its cover's colours"
                        else -> "Mochy's own dark. Slide the moon over to the sun for light"
                    },
                    style = CaptionStyle,
                    color = Ink.copy(alpha = 0.5f),
                )
            }
            if (!lookOwns) {
                AppThemeToggle(
                    light = light,
                    onSet = { toLight -> setMode(if (toLight) DarkMode.OFF else DarkMode.ON) },
                    modifier = Modifier
                        .align(Alignment.CenterEnd)
                        .padding(end = 22.dp, top = 6.dp),
                )
            }
            BasicText(
                text = if (light) "Light" else "Dark",
                style = CardValueStyle.copy(color = Ink),
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .padding(start = CardTextInset, bottom = 24.dp),
            )
        }
        if (!lookOwns) {
            Spacer(Modifier.height(11.dp))
            LabCard(padding = 20.dp) {
                LabToggleRow(
                    title = "Match my phone",
                    subtitle = if (followsPhone) "Turns with your phone's dark theme" else null,
                    checked = followsPhone,
                    onCheckedChange = { on ->
                        // leaving the phone's lead keeps whatever it was showing, so nothing jumps
                        setMode(if (on) DarkMode.AUTO else if (light) DarkMode.OFF else DarkMode.ON)
                    },
                )
            }
        }
    }
}
