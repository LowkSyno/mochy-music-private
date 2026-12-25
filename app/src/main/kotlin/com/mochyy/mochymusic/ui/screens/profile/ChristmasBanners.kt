// the christmas banners in a row to tap, in edit profile and at the top of customisation

package com.mochyy.mochymusic.ui.screens.profile

import android.widget.Toast
import androidx.compose.foundation.Image
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.ProfileBannerKey
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.rememberResourcePainter
import com.mochyy.mochymusic.ui.screens.gesture.CaptionStyle
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.ChristmasBanner
import com.mochyy.mochymusic.utils.ChristmasDrop
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.launch

/** nothing at all once the drop is over and none were kept */
@Composable
internal fun ChristmasBannerRow(ink: Color, edge: Dp = 0.dp) {
    val context = LocalContext.current
    val banners = ChristmasDrop.banners(context)
    if (banners.isEmpty()) return
    val scope = rememberCoroutineScope()
    val path by rememberPreference(ProfileBannerKey, "")
    val on = ProfileBanner.christmasOn(path)
    var saving by remember { mutableStateOf(false) }
    val done = stringResource(R.string.christmas_banner_set)
    val failed = stringResource(R.string.christmas_banner_failed)

    fun wear(banner: ChristmasBanner) {
        if (saving || banner == on) return
        saving = true
        scope.launch {
            val worn = ProfileBanner.wearChristmas(context.applicationContext, banner)
            Toast.makeText(context, if (worn) done else failed, Toast.LENGTH_SHORT).show()
            saving = false
        }
    }

    Row(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = edge),
    ) {
        banners.forEach { banner ->
            val picked = banner == on
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .semantics { selected = picked }
                    .clickable(interactionSource = null, indication = RemoteFocus) { wear(banner) },
            ) {
                Image(
                    painter = rememberResourcePainter(banner.still),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(width = 160.dp, height = 70.dp)
                        .border(2.dp, if (picked) ink.copy(alpha = 0.95f) else Color.Transparent, RoundedCornerShape(18.dp))
                        .padding(4.dp)
                        .clip(RoundedCornerShape(14.dp)),
                )
                Spacer(Modifier.height(6.dp))
                Text(
                    text = stringResource(banner.label),
                    style = CaptionStyle.copy(fontSize = 12.sp, lineHeight = 15.sp, fontWeight = if (picked) FontWeight.Bold else FontWeight.Medium),
                    color = ink.copy(alpha = if (picked) 1f else 0.6f),
                )
            }
        }
    }
}
