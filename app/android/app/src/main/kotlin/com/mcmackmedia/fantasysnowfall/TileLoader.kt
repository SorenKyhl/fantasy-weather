package com.mcmackmedia.fantasysnowfall

import android.util.AtomicFile
import android.os.SystemClock
import java.io.File
import java.io.IOException
import java.net.URL
import java.net.SocketTimeoutException
import java.util.concurrent.Executors
import javax.net.ssl.HttpsURLConnection
import kotlin.math.max

internal data class MapKey(val layer: Int, val z: Int, val x: Int, val y: Int) {
    private val sentinel get() = layer == 0 && z >= 8
    val source get() = if (sentinel) "tile_eox" else "tile_gibs"
    val name get() = (if (sentinel) "s2-2016-" else "") + "$layer-$z-$x-$y.tile"
    val spacing get() = if (sentinel) 100L else 50L
    val url: URL get() {
        require(layer in 0..2 && z in 6..11 && x in 0 until (1 shl z) && y in 0 until (1 shl z))
        if (sentinel) {
            return URL("https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless_3857/default/g/$z/$y/$x.jpg")
        }
        val product = when (layer) {
            0 -> "BlueMarble_NextGeneration/default"
            1 -> "ASTER_GDEM_Color_Index/default"
            else -> "VIIRS_Black_Marble/default/2016-01-01"
        }
        val level = if (layer == 1) 12 else 8
        val ext = if (layer == 0) "jpeg" else "png"
        return URL("https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/" +
            "$product/GoogleMapsCompatible_Level$level/$z/$y/$x.$ext")
    }
}

internal fun tileFailure(status: Int): String = when {
    status == 429 -> "rate_limit"
    status >= 300 -> "http"
    else -> "invalid"
}

/** Immutable source bytes only. A corrupt entry falls through to a download.
 * No request contains an account, location sensor reading or game state. */
internal class TileLoader(private val directory: File, private val cacheOnly: Boolean) {
    private val pool = Executors.newFixedThreadPool(6)
    private val retry = mutableMapOf<String, Long>()
    private var next = 0L
    private val maximum = 256 * 1024
    private val limit = 80L * 1024 * 1024

    fun load(key: MapKey, done: (ByteArray?, String?) -> Unit) {
        pool.execute {
            fun decode(data: ByteArray?) = data?.let { Vulkan.decodeTile(key.layer, key.z, key.x, key.y, it) }
            val file = File(directory, key.name)
            val cached = synchronized(this) {
                if (file.length() in 1..maximum.toLong()) runCatching { file.readBytes() }.getOrNull() else null
            }
            var pixels = decode(cached)
            var reason: String? = null
            if (pixels != null) {
                val now = System.currentTimeMillis()
                if (now - file.lastModified() > 60_000) file.setLastModified(now)
            } else if (!pool.isShutdown) {
                if (cached != null) file.delete()
                if (!cacheOnly) {
                    val data = download(key) { reason = it }
                    pixels = decode(data)
                    if (pixels != null && data != null) runCatching { put(file, data) }
                    if (data != null && pixels == null) reason = "decode"
                }
            }
            if (!pool.isShutdown) done(pixels, reason)
        }
    }

    @Synchronized private fun put(file: File, data: ByteArray) {
        directory.mkdirs()
        val files = directory.listFiles { it -> it.extension == "tile" } ?: return
        var bytes = files.sumOf { it.length() }
        if (bytes + data.size > limit) {
            for (entry in files.sortedBy { it.lastModified() }) {
                val size = entry.length()
                if (entry.delete()) bytes -= size
                if (bytes + data.size <= limit * 95 / 100) break
            }
        }
        if (bytes + data.size > limit) return
        val atomic = AtomicFile(file)
        val output = atomic.startWrite()
        try {
            output.write(data)
            atomic.finishWrite(output)
        } catch (e: IOException) {
            atomic.failWrite(output)
        }
    }

    @Synchronized private fun backOff(host: String, seconds: Long = 60) {
        val until = SystemClock.elapsedRealtime() + seconds.coerceIn(60, 86400) * 1000
        retry[host] = max(retry[host] ?: 0, until)
    }

    private fun download(key: MapKey, failed: (String) -> Unit): ByteArray? {
        val url = key.url
        val wait = synchronized(this) {
            val now = SystemClock.elapsedRealtime()
            if (now < (retry[url.host] ?: 0)) return null
            val start = max(now, next)
            next = start + key.spacing
            start - now
        }
        SystemClock.sleep(wait)
        if (pool.isShutdown || synchronized(this) {
                SystemClock.elapsedRealtime() < (retry[url.host] ?: 0)
            }) return null
        var connection: HttpsURLConnection? = null
        return try {
            val request = url.openConnection() as HttpsURLConnection
            connection = request
            request.instanceFollowRedirects = false
            request.useCaches = false
            request.connectTimeout = 8000
            request.readTimeout = 12000
            request.setRequestProperty("User-Agent", "ImageClient/1.0")
            request.setRequestProperty("Accept", if (key.layer == 0) "image/jpeg" else "image/png")
            val status = request.responseCode
            if (status == 429 || status >= 500) backOff(url.host,
                request.getHeaderField("Retry-After")?.toLongOrNull() ?: 60)
            if (status != 200 || request.url != url || request.contentLength > maximum) {
                failed(tileFailure(status))
                return null
            }
            request.inputStream.use { input ->
                val data = ByteArray(maximum + 1)
                var n = 0
                while (n <= maximum) {
                    val read = input.read(data, n, data.size - n)
                    if (read < 0) break
                    n += read
                }
                if (n in 1..maximum) data.copyOf(n) else {
                    failed("invalid")
                    null
                }
            }
        } catch (error: IOException) {
            failed(if (error is SocketTimeoutException) "timeout" else "network")
            backOff(url.host)
            null
        } finally {
            connection?.disconnect()
        }
    }

    fun close() { pool.shutdownNow() }
}
