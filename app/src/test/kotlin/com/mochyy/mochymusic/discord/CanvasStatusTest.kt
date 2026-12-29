package com.mochyy.mochymusic.discord

import com.mochyy.mochymusic.discord.PresencePicture.CanvasSource
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.IOException

class CanvasStatusTest {
    private val all = listOf("apple_music", "tidal", "spotify")

    @Test fun `spotify's canvas is tried before apple's cover`() {
        assertEquals(listOf("spotify", "apple_music"), CanvasVideo.orderFor(CanvasSource.EITHER, all))
    }

    @Test fun `a picked source is the only one asked`() {
        assertEquals(listOf("spotify"), CanvasVideo.orderFor(CanvasSource.SPOTIFY, all))
        assertEquals(listOf("apple_music"), CanvasVideo.orderFor(CanvasSource.APPLE, all))
    }

    private fun bytes(vararg parts: Any): ByteArray = ByteArrayOutputStream().apply {
        for (part in parts) when (part) {
            is String -> write(part.toByteArray(Charsets.US_ASCII))
            is ByteArray -> write(part)
            else -> write(part as Int)
        }
    }.toByteArray()

    private fun still(vararg chunks: ByteArray) = bytes("RIFF", 0, 0, 0, 0, "WEBP", *chunks)

    // the two webp tests and the link tests follow Morphe's own (GPL v3, see third_party_notices.txt)
    @Test fun `a looping webp holds only the pictures`() {
        val odd = bytes("VP8 ", 3, 0, 0, 0, 7, 8, 9, 0)
        val even = bytes("VP8L", 2, 0, 0, 0, 5, 6)
        val loop = WebpLoop(320, 258)
        loop.add(still(bytes("VP8X", 10, 0, 0, 0, ByteArray(10)), bytes("ICCP", 1, 0, 0, 0, 1, 0), odd), 66)
        loop.add(still(even), 1000)
        assertArrayEquals(
            bytes(
                "RIFF", 106, 0, 0, 0, "WEBP",
                "VP8X", 10, 0, 0, 0, 2, 0, 0, 0, 0x3F, 1, 0, 1, 1, 0,
                "ANIM", 6, 0, 0, 0, ByteArray(6),
                "ANMF", 28, 0, 0, 0, ByteArray(6), 0x3F, 1, 0, 1, 1, 0, 66, 0, 0, 2, odd,
                "ANMF", 26, 0, 0, 0, ByteArray(6), 0x3F, 1, 0, 1, 1, 0, 0xE8, 3, 0, 2, even,
            ),
            loop.toByteArray(),
        )
    }

    @Test fun `a broken webp is refused`() {
        val loop = WebpLoop(320, 320)
        assertThrows(IOException::class.java) { loop.add(still(), 66) }
        assertThrows(IOException::class.java) { loop.add(still(bytes("VP8 ", 9, 0, 0, 0, 1, 2)), 66) }
        assertThrows(IOException::class.java) { loop.add(still(bytes("VP8 ", 0, 0, 0, 0xFF, 1, 2)), 66) }
    }

    private fun reply(query: String) = """{"attachment":{"id":"1","proxy_url":"https://media.discordapp.net/ephemeral-attachments/1/2/cover.webp$query"}}"""

    @Test fun `discord's link keeps its signature and moves`() {
        val name = "mp:ephemeral-attachments/1/2/cover.webp?ex=65f0a1b2&is=65ef5032&hm=ab%2Bcd&animated=true"
        assertEquals(name, DiscordAttachment.read(reply("?ex=65f0a1b2&is=65ef5032&hm=ab%2Bcd&"))?.url)
        assertEquals(name, DiscordAttachment.read(reply("?ex=65f0a1b2&is=65ef5032&hm=ab%2Bcd"))?.url)
        // stops an hour before discord deletes it, and another word ending in "ex" isn't the time
        assertEquals(0x65f0a1b2L * 1000 - 3_600_000, DiscordAttachment.read(reply("?index=1&ex=65f0a1b2&hm=ab"))?.usableUntilMs)
    }

    @Test fun `a link without a signature isn't used`() {
        assertNull(DiscordAttachment.read(reply("")))
        assertNull(DiscordAttachment.read(reply("?hm=abcd")))
        assertNull(DiscordAttachment.read("not json"))
    }

    @Test fun `a source switched off in the app isn't asked`() {
        assertEquals(listOf("apple_music"), CanvasVideo.orderFor(CanvasSource.EITHER, listOf("apple_music")))
        assertEquals(emptyList<String>(), CanvasVideo.orderFor(CanvasSource.SPOTIFY, listOf("apple_music")))
    }
}
