// turns a cover's video into a small looping picture discord can show, and reads the link discord hands back for it.
// changed for Re:Play and written again in kotlin from Morphe's AnimatedImageEncoder, AnimatedWebpWriter and UploadedImage:
//   Copyright 2026 Morphe. https://github.com/MorpheApp/morphe-patches/pull/7060
//   GPL v3, with the section 7 terms in Morphe's NOTICE, kept whole in assets/licenses/third_party_notices.txt

package com.mochyy.mochymusic.discord

import android.graphics.Bitmap
import android.graphics.ImageFormat
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.SystemClock
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.URI
import kotlin.math.roundToInt

private fun ByteArrayOutputStream.put(bytes: ByteArray) = write(bytes, 0, bytes.size)

private fun ByteArrayOutputStream.int24(value: Int) {
    write(value)
    write(value ushr 8)
    write(value ushr 16)
}

private fun ByteArrayOutputStream.chunk(type: String, data: ByteArray) {
    put(type.toByteArray(Charsets.US_ASCII))
    int24(data.size)
    write(data.size ushr 24)
    put(data)
    // chunks are padded to an even length
    if (data.size and 1 != 0) write(0)
}

/** joins still webp pictures into one that loops forever: android only writes still ones, an animation is the same pictures in another box */
internal class WebpLoop(private val width: Int, private val height: Int) {
    private val frames = ByteArrayOutputStream()

    fun add(still: ByteArray, durationMs: Int) {
        val frame = ByteArrayOutputStream(still.size)
        frame.int24(0)
        frame.int24(0)
        frame.int24(width - 1)
        frame.int24(height - 1)
        frame.int24(durationMs)
        // takes the last frame's place instead of blending with it
        frame.write(0x02)
        copyPicture(still, frame)
        frames.chunk("ANMF", frame.toByteArray())
    }

    fun toByteArray(): ByteArray {
        val header = ByteArrayOutputStream()
        // has an animation
        header.write(0x02)
        header.int24(0)
        header.int24(width - 1)
        header.int24(height - 1)
        val content = ByteArrayOutputStream(frames.size())
        content.put("WEBP".toByteArray(Charsets.US_ASCII))
        content.chunk("VP8X", header.toByteArray())
        // no background colour, and a loop count of 0 is forever
        content.chunk("ANIM", ByteArray(6))
        frames.writeTo(content)
        return ByteArrayOutputStream(content.size()).apply { chunk("RIFF", content.toByteArray()) }.toByteArray()
    }

    // newer androids also write a header and a colour profile, which a frame can't have
    private fun copyPicture(still: ByteArray, into: ByteArrayOutputStream) {
        var found = false
        var at = 12
        while (at + 8 <= still.size) {
            val type = String(still, at, 4, Charsets.US_ASCII)
            val length = (0..3).fold(0) { sum, i -> sum or ((still[at + 4 + i].toInt() and 0xFF) shl (8 * i)) }
            val whole = 8 + length + (length and 1)
            if (length < 0 || whole < 0 || whole > still.size - at) throw IOException("broken webp")
            val picture = type == "VP8 " || type == "VP8L"
            if (picture || type == "ALPH") into.write(still, at, whole)
            found = found || picture
            at += whole
        }
        if (!found) throw IOException("not a webp picture")
    }
}

/** a picture discord keeps for a day: the name a status shows it by, and when to stop using it */
internal object DiscordAttachment {
    private val Expiry = Regex("(?:^|&)ex=([0-9a-fA-F]+)")
    // it has to last as long as the song does
    private const val SpareMs = 60 * 60_000L
    private val json = Json { ignoreUnknownKeys = true }

    /** null when the reply isn't a signed link */
    fun read(reply: String): PictureHosts.Hosted? = runCatching {
        val attachment = json.parseToJsonElement(reply).jsonObject.getValue("attachment").jsonObject
        val link = URI.create(attachment["proxy_url"]?.jsonPrimitive?.contentOrNull.orEmpty())
        val query = link.rawQuery ?: return null
        val until = Expiry.find(query)?.groupValues?.get(1)?.toLong(16) ?: return null
        // the signed link without its host; without the last word only the first frame shows
        PictureHosts.Hosted("mp:${link.rawPath.drop(1)}?${query.trimEnd('&')}&animated=true", until * 1000 - SpareMs)
    }.getOrNull()
}

/** cuts the middle square of a video into a looping webp, every frame decoded once from start to end */
internal class MovingWebp private constructor(private val size: Int, private val fps: Int, private val step: (Float) -> Unit) {
    private val loop = WebpLoop(size, size)
    // without see-through data on every frame
    private val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).apply { setHasAlpha(false) }
    private val reader = FrameReader(size)
    private val encoded = ByteArrayOutputStream()
    // a frame is only written once the next one's time is known
    private var waiting: ByteArray? = null
    private var waitingUs = 0L
    private var count = 0

    private fun make(video: File): ByteArray {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(video.path)
            val format = pickVideo(extractor)
            val lengthUs = lengthOf(extractor)
            codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            codec.configure(format, null, null, 0)
            codec.start()
            frames(extractor, codec, lengthUs)
            return loop.toByteArray()
        } finally {
            codec?.release()
            extractor.release()
            bitmap.recycle()
        }
    }

    private fun pickVideo(extractor: MediaExtractor): MediaFormat {
        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            if (format.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true) {
                extractor.selectTrack(i)
                return format
            }
        }
        throw IOException("no video in it")
    }

    // read from the frames themselves, a joined stream has no length in its header
    private fun lengthOf(extractor: MediaExtractor): Long {
        var last = 0L
        var seen = 0
        do {
            last = maxOf(last, extractor.sampleTime)
            seen++
        } while (extractor.advance())
        if (seen < 2 || last == 0L) throw IOException("video has no frames")
        extractor.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
        // the last frame stays as long as the others
        return last + last / (seen - 1)
    }

    private fun frames(extractor: MediaExtractor, codec: MediaCodec, lengthUs: Long) {
        // a longer video gets fewer frames a second instead of being cut, so it still loops
        val gapUs = maxOf(1_000_000L / fps, lengthUs / MaxFrames)
        val info = MediaCodec.BufferInfo()
        val giveUpAt = SystemClock.elapsedRealtime() + GiveUpMs
        var fed = false
        var done = false
        while (!done) {
            if (SystemClock.elapsedRealtime() > giveUpAt) throw IOException("decoder stopped answering")
            if (!fed) fed = feed(extractor, codec)
            val index = codec.dequeueOutputBuffer(info, WaitUs)
            if (index < 0) continue
            done = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
            val atUs = info.presentationTimeUs
            // frame times are rounded, so one can be a hair early
            if (info.size > 0 && atUs >= count * gapUs - 5_000) {
                val image = codec.getOutputImage(index) ?: throw IOException("frame can't be read")
                image.use {
                    if (it.format != ImageFormat.YUV_420_888) throw IOException("frame format ${it.format}")
                    reader.read(it, codec.getOutputFormat(index), bitmap)
                }
                flush(atUs)
                waiting = still()
                waitingUs = atUs
                count++
                step((atUs.toFloat() / lengthUs).coerceIn(0f, 1f))
            }
            codec.releaseOutputBuffer(index, false)
        }
        flush(lengthUs)
        if (count < 2) throw IOException("too few frames")
    }

    /** true once the end of the video is in */
    private fun feed(extractor: MediaExtractor, codec: MediaCodec): Boolean {
        val index = codec.dequeueInputBuffer(WaitUs)
        if (index < 0) return false
        val length = extractor.readSampleData(codec.getInputBuffer(index)!!, 0)
        if (length < 0) {
            codec.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            return true
        }
        codec.queueInputBuffer(index, 0, length, extractor.sampleTime, 0)
        extractor.advance()
        return false
    }

    @Suppress("DEPRECATION") // the format that replaced it needs android 11
    private fun still(): ByteArray {
        encoded.reset()
        if (!bitmap.compress(Bitmap.CompressFormat.WEBP, Quality, encoded)) throw IOException("couldn't write a frame")
        return encoded.toByteArray()
    }

    private fun flush(untilUs: Long) {
        // rounds the times and not the length, so the rounding never adds up
        waiting?.let { loop.add(it, (untilUs / 1000 - waitingUs / 1000).toInt().coerceAtLeast(1)) }
    }

    /** the middle square of a decoded frame, made smaller by averaging its pixels */
    private class FrameReader(private val size: Int) {
        private val luma = IntArray(size * size)
        private val blue = IntArray(size * size)
        private val red = IntArray(size * size)
        private val pixels = IntArray(size * size)
        private val sums = IntArray(size)
        private var row = ByteArray(0)

        fun read(frame: Image, format: MediaFormat, into: Bitmap) {
            val crop = frame.cropRect
            val side = minOf(crop.width(), crop.height())
            val left = crop.left + (crop.width() - side) / 2
            val top = crop.top + (crop.height() - side) / 2
            val planes = frame.planes
            scale(planes[0], left, top, side, luma)
            // colour comes at half the size
            scale(planes[1], left / 2, top / 2, side / 2, blue)
            scale(planes[2], left / 2, top / 2, side / 2, red)
            colour(format)
            into.setPixels(pixels, 0, size, 0, 0, size, size)
        }

        private fun scale(plane: Image.Plane, left: Int, top: Int, side: Int, out: IntArray) {
            val buffer = plane.buffer
            val pixel = plane.pixelStride
            val length = (side - 1) * pixel + 1
            if (row.size < length) row = ByteArray(length)
            for (y in 0 until size) {
                val from = y * side / size
                // a small video is made bigger, where a row can count more than once
                val to = maxOf(from + 1, (y + 1) * side / size)
                sums.fill(0)
                for (line in from until to) {
                    buffer.position((top + line) * plane.rowStride + left * pixel)
                    buffer.get(row, 0, length)
                    for (x in 0 until size) {
                        val start = x * side / size
                        val end = maxOf(start + 1, (x + 1) * side / size)
                        var sum = 0
                        for (i in start until end) sum += row[i * pixel].toInt() and 0xFF
                        sums[x] += sum / (end - start)
                    }
                }
                for (x in 0 until size) out[y * size + x] = sums[x] / (to - from)
            }
        }

        private fun colour(format: MediaFormat) {
            fun has(key: String, value: Int) = format.containsKey(key) && format.getInteger(key) == value
            // hd video is bt.709 with limited range unless it says otherwise
            val old = has(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT601_PAL) || has(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT601_NTSC)
            val full = has(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_FULL)
            val black = if (full) 0 else 16
            val light = if (full) 1f else 255f / 219
            val tint = if (full) 1f else 255f / 224
            val rr = (if (old) 1.402f else 1.5748f) * tint
            val gb = (if (old) -0.3441f else -0.1873f) * tint
            val gr = (if (old) -0.7141f else -0.4681f) * tint
            val bb = (if (old) 1.772f else 1.8556f) * tint
            fun value(v: Float) = v.roundToInt().coerceIn(0, 255)
            for (i in pixels.indices) {
                val y = (luma[i] - black) * light
                val u = blue[i] - 128
                val v = red[i] - 128
                pixels[i] = (0xFF shl 24) or (value(y + rr * v) shl 16) or (value(y + gb * u + gr * v) shl 8) or value(y + bb * u)
            }
        }
    }

    companion object {
        private const val Quality = 70
        private const val MaxFrames = 150
        private const val WaitUs = 10_000L
        private const val GiveUpMs = 60_000L

        /** takes a few seconds, off the main thread; [step] hears how far it is, 0 to 1, and may throw to stop it */
        fun of(video: File, size: Int, fps: Int, step: (Float) -> Unit): ByteArray = MovingWebp(size, fps, step).make(video)
    }
}
