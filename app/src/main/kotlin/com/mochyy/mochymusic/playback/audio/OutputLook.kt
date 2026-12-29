// OutputLook.kt

package com.mochyy.mochymusic.playback.audio

import android.Manifest
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.os.Build
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.core.content.ContextCompat
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.core.isBuds
import com.mochyy.mochymusic.core.isSpeaker

/** what the thing you're listening on looks like: our own drawings, guessed from its name and kind, or picked by hand */
enum class OutputLook(@DrawableRes val icon: Int, @StringRes val label: Int) {
    PHONE(R.drawable.out_phone, R.string.out_phone),
    STEMS(R.drawable.out_stems, R.string.out_stems),
    STEMS_PRO(R.drawable.out_stems_pro, R.string.out_stems_pro),
    BIG_CUPS(R.drawable.out_big_cups, R.string.out_big_cups),
    BUDS(R.drawable.out_buds, R.string.out_buds),
    HEADPHONES(R.drawable.re_headphones, R.string.out_headphones),
    WIRED(R.drawable.out_wired, R.string.out_wired),
    SPEAKER(R.drawable.out_speaker, R.string.out_speaker),
    CAR(R.drawable.out_car, R.string.out_car),
    TV(R.drawable.out_tv, R.string.out_tv),
    DAC(R.drawable.out_dac, R.string.out_dac);

    companion object {
        // makers that put their name on the car's bluetooth, and what cars call it themselves
        private val CarWords = setOf(
            "car", "auto", "carplay", "handsfree", "uconnect", "sync", "mylink", "intellilink", "bluelink", "entune", "mmi", "idrive", "comand", "mbux",
            "bmw", "audi", "vw", "volkswagen", "toyota", "honda", "ford", "nissan", "mazda", "hyundai", "kia", "tesla", "volvo", "skoda", "seat", "opel",
            "renault", "peugeot", "citroen", "dacia", "fiat", "jeep", "dodge", "chevrolet", "gmc", "subaru", "lexus", "acura", "infiniti", "mercedes", "suzuki",
            "mitsubishi", "porsche", "mini", "cupra",
        )
        private val BudWords = listOf("buds", "pods", "earphone", "earpods", "in-ear", "wf-", "liberty", "earfun", "ear (", "linkbuds", "tour pro", "tws", "airdots")
        // buds known to have a stem
        private val StemWords = listOf("oneplus buds", "buds3", "buds 3", "freebuds", "oppo enco", "redmi buds", "nothing ear", "liberty 4")
        private val HeadphoneWords = listOf("wh-", "headphone", "over-ear", "quietcomfort", "studio pro", "solo", "momentum", "tune 7", "live 6", "live 7", "space one", "space q", "headset", "crusher")
        private val SpeakerWords = listOf("flip", "charge", "boombox", "soundlink", "soundcore motion", "sonos", "homepod", "echo", "marshall", "megaboom", "wonderboom", "srs-", "partybox", "xtreme", "clip")
        private val Splits = Regex("[^a-z0-9]+")

        /** by its name and how it's plugged in; [deviceClass] is what bluetooth says it is, when the phone may ask */
        fun guess(name: String, kind: AudioOutputs.Kind, type: Int = 0, deviceClass: Int? = null): OutputLook {
            when (kind) {
                AudioOutputs.Kind.PHONE -> return PHONE
                AudioOutputs.Kind.HDMI -> return TV
                AudioOutputs.Kind.WIRED -> return WIRED
                AudioOutputs.Kind.USB -> return if (type == AudioDeviceInfo.TYPE_USB_HEADSET) WIRED else DAC
                AudioOutputs.Kind.BLUETOOTH -> Unit
            }
            val low = name.lowercase()
            // the name knows best when it says exactly what it is
            when {
                "airpods max" in low -> return BIG_CUPS
                "airpods pro" in low -> return STEMS_PRO
                "airpods" in low -> return STEMS
            }
            when (deviceClass) {
                BluetoothClass.Device.AUDIO_VIDEO_CAR_AUDIO -> return CAR
                BluetoothClass.Device.AUDIO_VIDEO_VIDEO_DISPLAY_AND_LOUDSPEAKER, BluetoothClass.Device.AUDIO_VIDEO_VIDEO_MONITOR -> return TV
            }
            return when {
                HeadphoneWords.any { it in low } -> HEADPHONES
                StemWords.any { it in low } -> STEMS_PRO
                BudWords.any { it in low } || isBuds(name) -> BUDS
                SpeakerWords.any { it in low } || type == AudioDeviceInfo.TYPE_BLE_SPEAKER -> SPEAKER
                low.split(Splits).any { it in CarWords } -> CAR
                low.split(Splits).any { it == "tv" } -> TV
                deviceClass == BluetoothClass.Device.AUDIO_VIDEO_LOUDSPEAKER || deviceClass == BluetoothClass.Device.AUDIO_VIDEO_PORTABLE_AUDIO ||
                    deviceClass == BluetoothClass.Device.AUDIO_VIDEO_HIFI_AUDIO -> SPEAKER
                // earbuds and headphones both call themselves headsets, so these stay headphones
                deviceClass == BluetoothClass.Device.AUDIO_VIDEO_HEADPHONES || deviceClass == BluetoothClass.Device.AUDIO_VIDEO_WEARABLE_HEADSET -> HEADPHONES
                isSpeaker(name) -> SPEAKER
                else -> HEADPHONES
            }
        }

        /** the icons picked by hand, a line each: STEMS=Name. The icon goes first, a device's name can hold anything */
        fun picked(stored: String): Map<String, OutputLook> = stored.lines().mapNotNull { line ->
            val look = entries.firstOrNull { it.name == line.substringBefore('=', "") } ?: return@mapNotNull null
            line.substringAfter('=').takeIf { it.isNotEmpty() }?.let { it to look }
        }.toMap()

        /** [stored] with [look] picked for [device], or its own guess back when null */
        fun pick(stored: String, device: String, look: OutputLook?): String {
            val key = keyOf(device)
            val all = picked(stored).toMutableMap()
            if (look == null) all.remove(key) else all[key] = look
            return all.entries.joinToString("\n") { "${it.value.name}=${it.key}" }
        }

        fun keyOf(device: String): String = device.replace('\n', ' ').trim()
    }
}

/** what bluetooth itself knows about a connected device: what kind of thing it is and how full its battery is */
class BluetoothFacts(val deviceClass: Int?, val battery: Int?) {
    companion object {
        val None = BluetoothFacts(null, null)

        // asks the bluetooth service, so off the main thread; nothing without the nearby devices permission
        fun of(context: Context, name: String): BluetoothFacts {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
            ) return None
            return runCatching {
                val device = context.getSystemService(BluetoothManager::class.java)?.adapter?.bondedDevices
                    ?.firstOrNull { it.name == name || it.alias() == name } ?: return None
                BluetoothFacts(device.bluetoothClass?.deviceClass, battery(device))
            }.getOrDefault(None)
        }

        private fun BluetoothDevice.alias(): String? =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) runCatching { alias }.getOrNull() else null

        // not part of android's public list, but every phone since 8.1 answers it; -1 when the device doesn't share it
        private fun battery(device: BluetoothDevice): Int? = runCatching {
            BluetoothDevice::class.java.getMethod("getBatteryLevel").invoke(device) as? Int
        }.getOrNull()?.takeIf { it in 0..100 }
    }
}
