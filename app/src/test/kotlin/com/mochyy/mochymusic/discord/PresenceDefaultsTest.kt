package com.mochyy.mochymusic.discord

import androidx.datastore.preferences.core.mutablePreferencesOf
import com.mochyy.mochymusic.constants.DiscordActivityNameKey
import org.junit.Assert.assertEquals
import org.junit.Test

class PresenceDefaultsTest {
    @Test fun `the title is the app, also for someone who had the old default saved`() {
        assertEquals("{app}", PresenceSettings().name)
        assertEquals("{app}", PresenceSettings.from(mutablePreferencesOf(DiscordActivityNameKey to "{artist} on {app}")).name)
        assertEquals("my tunes", PresenceSettings.from(mutablePreferencesOf(DiscordActivityNameKey to "my tunes")).name)
    }

    @Test fun `a big youtube cover has a smaller one behind it`() {
        assertEquals(
            listOf("https://i.ytimg.com/vi/a/maxresdefault.jpg", "https://i.ytimg.com/vi/a/hqdefault.jpg"),
            PresenceImages.coverUrls("https://i.ytimg.com/vi/a/maxresdefault.jpg"),
        )
        assertEquals(listOf("https://x/c=w512"), PresenceImages.coverUrls("https://x/c=w512"))
    }
}
