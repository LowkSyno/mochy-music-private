// whether the phone's connection costs data. a vpn counts as metered on most phones even over home wi-fi, which kept every
// moving cover and video off for anyone using one

package com.mochyy.mochymusic.utils

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.core.content.getSystemService

/** true on mobile data and hotspots; a vpn over ordinary wi-fi or a cable is as free as what it runs on */
fun Context.onCostlyNetwork(): Boolean {
    val manager = getSystemService<ConnectivityManager>() ?: return false
    if (!manager.isActiveNetworkMetered) return false
    return runCatching {
        val active = manager.getNetworkCapabilities(manager.activeNetwork) ?: return true
        if (!active.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) return true
        @Suppress("DEPRECATION")
        val under = manager.allNetworks.mapNotNull(manager::getNetworkCapabilities)
            .filterNot { it.hasTransport(NetworkCapabilities.TRANSPORT_VPN) }
        vpnCosts(
            freeUnder = under.any { it.isLocal() && it.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED) },
            overMobile = active.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR),
        )
    }.getOrDefault(true)
}

/** what a metered vpn really costs: nothing with free wi-fi or a cable under it, unless it says it runs over mobile data */
internal fun vpnCosts(freeUnder: Boolean, overMobile: Boolean): Boolean = overMobile || !freeUnder

private fun NetworkCapabilities.isLocal(): Boolean =
    hasTransport(NetworkCapabilities.TRANSPORT_WIFI) || hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
