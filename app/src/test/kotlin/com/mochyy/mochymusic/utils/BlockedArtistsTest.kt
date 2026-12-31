package com.mochyy.mochymusic.utils

import android.content.ContextWrapper
import android.content.SharedPreferences
import com.mochyy.mochymusic.models.MediaMetadata
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.lang.reflect.Proxy

class BlockedArtistsTest {
    private fun song(vararg artists: MediaMetadata.Artist) =
        MediaMetadata(id = "s", title = "Song", artists = artists.toList(), duration = 180)

    // storage kept in memory, the test has no phone to save on
    private class PhoneWithStorage : ContextWrapper(null) {
        private val saved = HashMap<String, Any?>()

        private val editor: SharedPreferences.Editor = fake<SharedPreferences.Editor> { self, name, args ->
            if (name == "putStringSet") saved[args[0] as String] = args[1]
            when (name) {
                "apply" -> null
                "commit" -> true
                else -> self
            }
        }

        private val prefs: SharedPreferences = fake<SharedPreferences> { _, name, args ->
            when (name) {
                "getStringSet" -> saved[args[0]] ?: args[1]
                "edit" -> editor
                else -> null
            }
        }

        override fun getSharedPreferences(name: String?, mode: Int): SharedPreferences = prefs

        private inline fun <reified T> fake(crossinline answer: (Any, String, Array<out Any?>) -> Any?): T =
            Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { self, method, args -> answer(self, method.name, args ?: emptyArray()) } as T
    }

    @Test
    fun aBlockedArtistStaysOutUntilUnblocked() {
        BlockedArtists.init(PhoneWithStorage())
        val blocked = MediaMetadata.Artist(id = "UC1", name = "Loud Band")
        val other = MediaMetadata.Artist(id = "UC2", name = "Quiet Band")
        assertFalse(BlockedArtists.blocks(song(blocked)))

        val keys = BlockedArtists.block(listOf(blocked))
        assertTrue(BlockedArtists.blocks(song(blocked)))
        assertTrue("a feature counts too", BlockedArtists.blocks(song(other, blocked)))
        assertFalse(BlockedArtists.blocks(song(other)))
        assertEquals("blocking twice adds nothing new", emptySet<String>(), BlockedArtists.block(listOf(blocked)))

        BlockedArtists.unblock(keys)
        assertFalse(BlockedArtists.blocks(song(blocked)))
        assertTrue(BlockedArtists.isEmpty)
    }
}
