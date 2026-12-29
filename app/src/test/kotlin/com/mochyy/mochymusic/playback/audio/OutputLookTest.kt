package com.mochyy.mochymusic.playback.audio

import android.bluetooth.BluetoothClass
import android.media.AudioDeviceInfo
import com.mochyy.mochymusic.playback.StreamFacts
import com.mochyy.mochymusic.playback.audio.AudioOutputs.Kind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class OutputLookTest {
    private fun bt(name: String, deviceClass: Int? = null) = OutputLook.guess(name, Kind.BLUETOOTH, AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, deviceClass)

    @Test fun `names say what they are`() {
        assertEquals(OutputLook.STEMS, bt("Joe's AirPods"))
        assertEquals(OutputLook.STEMS_PRO, bt("AirPods Pro"))
        assertEquals(OutputLook.BIG_CUPS, bt("AirPods Max"))
        assertEquals(OutputLook.BUDS, bt("Galaxy Buds2 Pro"))
        assertEquals(OutputLook.STEMS_PRO, bt("OnePlus Buds 4"))
        assertEquals(OutputLook.BUDS, bt("WF-1000XM5"))
        assertEquals(OutputLook.HEADPHONES, bt("WH-1000XM4"))
        assertEquals(OutputLook.SPEAKER, bt("JBL Flip 6"))
        assertEquals(OutputLook.CAR, bt("BMW 50783"))
        assertEquals(OutputLook.CAR, bt("My Car"))
    }

    // short words only count on their own: a carbon speaker isn't a car, a stadium isn't an audi
    @Test fun `a word inside another one doesn't count`() {
        assertEquals(OutputLook.SPEAKER, bt("Carbon Speaker"))
        assertEquals(OutputLook.HEADPHONES, bt("Kiara"))
    }

    @Test fun `bluetooth's own word settles an unknown name`() {
        assertEquals(OutputLook.CAR, bt("XJ-220", BluetoothClass.Device.AUDIO_VIDEO_CAR_AUDIO))
        assertEquals(OutputLook.SPEAKER, bt("XJ-220", BluetoothClass.Device.AUDIO_VIDEO_LOUDSPEAKER))
        assertEquals(OutputLook.HEADPHONES, bt("XJ-220", BluetoothClass.Device.AUDIO_VIDEO_WEARABLE_HEADSET))
        assertEquals(OutputLook.HEADPHONES, bt("XJ-220"))
    }

    @Test fun `cables and the phone`() {
        assertEquals(OutputLook.PHONE, OutputLook.guess("", Kind.PHONE))
        assertEquals(OutputLook.WIRED, OutputLook.guess("", Kind.WIRED))
        assertEquals(OutputLook.TV, OutputLook.guess("LG", Kind.HDMI))
        assertEquals(OutputLook.DAC, OutputLook.guess("FiiO KA3", Kind.USB, AudioDeviceInfo.TYPE_USB_DEVICE))
    }

    @Test fun `a pick is kept per device, whatever its name holds`() {
        var stored = OutputLook.pick("", "A=B", OutputLook.CAR)
        stored = OutputLook.pick(stored, "Buds", OutputLook.STEMS)
        assertEquals(mapOf("A=B" to OutputLook.CAR, "Buds" to OutputLook.STEMS), OutputLook.picked(stored))
        stored = OutputLook.pick(stored, "A=B", null)
        assertNull(OutputLook.picked(stored)["A=B"])
        assertEquals(OutputLook.STEMS, OutputLook.picked(stored)["Buds"])
        assertTrue(OutputLook.picked("nonsense\nGONE=x").isEmpty())
    }

    @Test fun `only what can't lose anything is called lossless`() {
        listOf("FLAC", "ALAC", "PCM").forEach { assertTrue(it, StreamFacts(it).lossless) }
        listOf("OPUS", "AAC", "MP3", "VORBIS", "DOLBY ATMOS", null).forEach { assertFalse("$it", StreamFacts(it).lossless) }
    }

    @Test fun `a source that promises lossless and sends something else isn't believed`() {
        listOf("AAC", "MP3", "OPUS").forEach { assertFalse(it, StreamFacts(StreamFacts.played("FLAC", it), fromModule = true).lossless) }
        assertEquals("AAC", StreamFacts.played("DOLBY ATMOS", "AAC"))
        assertEquals("FLAC", StreamFacts.played("AAC", "FLAC"))
    }

    @Test fun `a source's word stands while the file is unread or only names it plainer`() {
        assertEquals("FLAC", StreamFacts.played("FLAC", null))
        assertEquals("FLAC", StreamFacts.played(null, "FLAC"))
        assertEquals("DOLBY ATMOS", StreamFacts.played("DOLBY ATMOS", "E-AC-3"))
        assertEquals("HE-AAC", StreamFacts.played("HE-AAC", "AAC"))
    }
}
