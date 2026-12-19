// tap to share: while the tap sheet is open, this phone pretends to be a plain nfc sticker (an "nfc forum type 4
// tag") that holds one link, the song's music.youtube.com address. another phone held against it reads that link the
// way it reads any sticker: re:play opens it if it's installed, anything else opens youtube music or the browser.
// nothing is sent or answered while the sheet is closed, and the link is the only thing on the "sticker"

package com.mochyy.mochymusic.share.tap

import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.cardemulation.HostApduService
import android.os.Bundle
import android.os.SystemClock
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow

/** what's on offer right now, and a signal each time another phone has read it all */
object TapShare {
    // the ndef file as the other phone reads it: two bytes of length, then the message
    @Volatile
    internal var ndefFile: ByteArray? = null
        private set

    @Volatile
    private var until = 0L

    private val _delivered = MutableSharedFlow<Unit>(extraBufferCapacity = 4)

    /** fires when the other phone has read the whole link */
    val delivered: SharedFlow<Unit> = _delivered

    /** puts [url] on the "sticker" for at most two minutes */
    fun offer(url: String) {
        val message = NdefMessage(NdefRecord.createUri(url)).toByteArray()
        ndefFile = byteArrayOf((message.size shr 8).toByte(), message.size.toByte()) + message
        until = SystemClock.elapsedRealtime() + 120_000L
    }

    fun stop() {
        ndefFile = null
        until = 0L
    }

    internal fun current(): ByteArray? {
        if (SystemClock.elapsedRealtime() > until) ndefFile = null
        return ndefFile
    }

    internal fun markDelivered() {
        _delivered.tryEmit(Unit)
    }

    fun songUrl(id: String) = "https://music.youtube.com/watch?v=$id"
}

/** answers the reading phone's questions the way a type 4 tag does: pick the ndef app, then read its two files */
class TapShareService : HostApduService() {
    private enum class File { NONE, CC, NDEF }

    private var selected = File.NONE
    private var sentWhole = false

    override fun processCommandApdu(apdu: ByteArray, extras: Bundle?): ByteArray {
        val ndef = TapShare.current() ?: return NotFound
        if (apdu.size < 4) return WrongCommand
        val ins = apdu[1].toInt() and 0xFF
        val p1 = apdu[2].toInt() and 0xFF
        return when (ins) {
            0xA4 -> select(apdu, p1)
            0xB0 -> read(apdu, ndef)
            else -> WrongCommand
        }
    }

    private fun select(apdu: ByteArray, p1: Int): ByteArray {
        if (apdu.size < 5) return WrongCommand
        val len = apdu[4].toInt() and 0xFF
        if (apdu.size < 5 + len) return WrongCommand
        val data = apdu.copyOfRange(5, 5 + len)
        return when {
            // by name: the ndef app
            p1 == 0x04 && data.contentEquals(NdefAid) -> {
                selected = File.NONE
                sentWhole = false
                Ok
            }
            // by file id: the capability container or the ndef file
            p1 == 0x00 && data.contentEquals(CcId) -> { selected = File.CC; Ok }
            p1 == 0x00 && data.contentEquals(NdefId) -> { selected = File.NDEF; Ok }
            else -> NotFound
        }
    }

    private fun read(apdu: ByteArray, ndef: ByteArray): ByteArray {
        val file = when (selected) {
            File.CC -> Cc
            File.NDEF -> ndef
            File.NONE -> return WrongCommand
        }
        val offset = ((apdu[2].toInt() and 0xFF) shl 8) or (apdu[3].toInt() and 0xFF)
        val wanted = if (apdu.size > 4) (apdu[4].toInt() and 0xFF).let { if (it == 0) 256 else it } else 256
        if (offset > file.size) return WrongOffset
        val end = minOf(file.size, offset + wanted)
        val chunk = file.copyOfRange(offset, end)
        // the reader asked for the last byte of the link: it has the whole thing
        if (selected == File.NDEF && end == file.size && file.size > 2) {
            if (!sentWhole) {
                sentWhole = true
                TapShare.markDelivered()
            }
        }
        return chunk + Ok
    }

    override fun onDeactivated(reason: Int) {
        selected = File.NONE
    }

    private companion object {
        val Ok = byteArrayOf(0x90.toByte(), 0x00)
        val NotFound = byteArrayOf(0x6A, 0x82.toByte())
        val WrongCommand = byteArrayOf(0x6D, 0x00)
        val WrongOffset = byteArrayOf(0x6B, 0x00)
        val NdefAid = byteArrayOf(0xD2.toByte(), 0x76, 0x00, 0x00, 0x85.toByte(), 0x01, 0x01)
        val CcId = byteArrayOf(0xE1.toByte(), 0x03)
        val NdefId = byteArrayOf(0xE1.toByte(), 0x04)

        // the capability container: type 4 tag version 2.0, the ndef file is E104, up to 1 kB, read only
        val Cc = byteArrayOf(
            0x00, 0x0F, // its own length
            0x20, // mapping version 2.0
            0x00, 0x3B, // most the reader may read at once
            0x00, 0x34, // most the reader may write at once
            0x04, 0x06, // an ndef file control block follows
            0xE1.toByte(), 0x04, // the ndef file's id
            0x04, 0x00, // its biggest size
            0x00, // anyone may read it
            0xFF.toByte(), // nobody may write it
        )
    }
}
