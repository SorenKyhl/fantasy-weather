package com.mcmackmedia.fantasysnowfall

import android.animation.ValueAnimator
import android.content.Context
import android.content.res.AssetManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.os.Handler
import android.os.PowerManager
import java.util.concurrent.Executors
import android.os.HandlerThread
import android.os.Looper
import android.util.Log
import android.view.Choreographer
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.nio.ByteBuffer
import kotlin.math.atan2
import kotlin.math.hypot

// UTF-8 JSON stays internal to JNI. Each earth/<id> still speaks the Flutter
// standard codec. Map snapshots travel as bytes without a JSON expansion.
internal object Vulkan {
    init { System.loadLibrary("snowfall") }
    external fun create(assets: AssetManager, draft: ByteArray, spec: ByteArray): Long
    external fun destroy(handle: Long)
    external fun surface(handle: Long, surface: Surface?, width: Float, height: Float)
    external fun command(handle: Long, packet: ByteArray, data: ByteArray?, reduced: Boolean): ByteArray
    external fun input(handle: Long, x: Float, y: Float, span: Float, angle: Float,
                       count: Int, seconds: Double, moved: Boolean, cancelled: Boolean)
    external fun frame(handle: Long, seconds: Double, reduced: Boolean, thermal: Int,
                       lowPower: Boolean, maximum: Int): ByteArray?
    external fun decodeMap(key: String, bytes: ByteArray): ByteArray?
    external fun decodeTile(layer: Int, z: Int, x: Int, y: Int, bytes: ByteArray): ByteArray?
    external fun tile(handle: Long, layer: Int, z: Int, x: Int, y: Int, pixels: ByteArray?)
    external fun ink(handle: Long, key: Int, widths: FloatArray, pixels: ByteArray)
    external fun poster(handle: Long, key: String, width: Int, height: Int, pixels: ByteArray)
    external fun pressure(handle: Long)
    external fun pause(handle: Long)
}

private fun decode(value: Any?): Any? = when (value) {
    null, JSONObject.NULL -> null
    is JSONObject -> value.keys().asSequence().associateWith { decode(value.get(it)) }
    is JSONArray -> List(value.length()) { decode(value[it]) }
    else -> value
}

class EarthView(
    context: Context,
    id: Int,
    args: Any?,
    messenger: BinaryMessenger,
    study: File?,
    private val updateHint: () -> Unit,
    private val removed: (EarthView) -> Unit
) : PlatformView, SurfaceHolder.Callback, Choreographer.FrameCallback {
    private val view = SurfaceView(context)
    private val displayName = context.applicationInfo.loadLabel(context.packageManager).toString()
    private val logging = study != null
    private val emulator = Build.HARDWARE == "ranchu" || Build.HARDWARE == "goldfish" ||
        Build.MODEL.contains("sdk_gphone") || Build.FINGERPRINT.startsWith("generic")
    @Volatile var maxHz = 60
    private var preferredHz = 0
    private var showing = false
    val requestedHz get() = if (showing) minOf(preferredHz, maxHz) else 0
    private val channel = MethodChannel(messenger, "earth/$id")
    private val main = Handler(Looper.getMainLooper())
    private val thread = HandlerThread("Earth-$id").apply { start() }
    private val render = Handler(thread.looper)
    @Volatile private var disposed = false

    // All the following mutable state belongs to the render looper.
    private val power = context.getSystemService(PowerManager::class.java)
    private var lastThermalCheck = 0L
    private var thermal = 0
    private var lowPower = false
    private var measurement: MethodChannel.Result? = null
    private val images = Executors.newSingleThreadExecutor()
    private val lettering by lazy { DuelInk(context.assets) }
    private val tiles = TileLoader(File(context.cacheDir, "surface-v1"), study != null)
    private var native = 0L
    private var failure: String? = null
    private var active = false
    private var surfaceReady = false
    private var posted = false
    private var attached = false

    init {
        val assets = context.assets
        render.post {
            safely {
                native = Vulkan.create(
                    assets,
                    JSONArray(args as List<*>).toString().toByteArray(),
                    study?.readBytes() ?: "{}".toByteArray()
                )
            }
        }
        view.holder.addCallback(this)
        view.setOnTouchListener { _, event -> touch(event) }
        channel.setMethodCallHandler(::command)
    }

    override fun getView(): View = view

    private inline fun safely(action: () -> Unit) {
        if (disposed || failure != null) return
        try {
            action()
        } catch (e: Exception) {
            failure = e.message ?: "Vulkan initialization failed"
            Log.e("Snowfall", "Earth display", e)
            finishMeasurement(null)
        } catch (e: LinkageError) {
            failure = e.message ?: "Vulkan unavailable"
            Log.e("Snowfall", "Native library", e)
            finishMeasurement(null)
        }
    }

    private fun command(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.error("renderer", "Earth disposed", null)
            return
        }
        if (call.method != "map") {
            deliver(call, result, null)
            return
        }
        val args = call.arguments as? Map<*, *>
        val layer = args?.get("layer") as? String
        val bytes = args?.get("bytes") as? ByteArray
        if (layer == null || bytes == null) {
            result.error("map", "Missing map", null)
            return
        }
        images.execute {
            val pixels = Vulkan.decodeMap(layer, bytes)
            if (pixels == null) result.error("map", "Invalid image", null)
            else deliver(call, result, pixels)
        }
    }

    // A map can finish decoding on the image worker during disposal. Make
    // the check and enqueue atomic with closing the render queue.
    @Synchronized
    private fun deliver(call: MethodCall, result: MethodChannel.Result, pixels: ByteArray?) {
        if (disposed) {
            result.error("renderer", "Earth disposed", null)
            return
        }
        render.post {
            if (disposed || failure != null) {
                result.error("renderer", failure ?: "Earth disposed", null)
                return@post
            }
            try {
                val map = if (call.method == "map") call.arguments as? Map<*, *> else null
                val args = map?.filterKeys { it != "bytes" } ?: call.arguments
                val packet = JSONArray().put(call.method).put(JSONObject.wrap(args))
                val response = Vulkan.command(
                    native, packet.toString().toByteArray(), pixels,
                    !ValueAnimator.areAnimatorsEnabled()
                )
                val reply = JSONObject(response.toString(Charsets.UTF_8))
                when (val code = reply.optString("code")) {
                    "" -> {
                        if (call.method == "attach") {
                            reply.getJSONObject("value").put("name", displayName)
                            attached = true
                            schedule()
                        }
                        events(reply.getJSONArray("events"))
                        if (call.method == "measure" || call.method == "cancelMeasure") {
                            finishMeasurement(null)
                        }
                        if (call.method == "measure") measurement = result
                        else result.success(decode(reply.get("value")))
                    }
                    "unimplemented" -> result.notImplemented()
                    else -> result.error(code, reply.optString("message"), null)
                }
            } catch (e: Exception) {
                val code = when (call.method) {
                    "setBarValues" -> "bar_values"
                    "focusPair" -> "pair"
                    "map", "cast" -> call.method
                    else -> "renderer"
                }
                result.error(code, e.message, null)
            }
        }
    }

    // Serialize completion with command delivery, including cancel, a second
    // measurement, pause and disposal. A pending Flutter reply fires once.
    private fun finishMeasurement(report: JSONObject?) {
        val result = measurement ?: return
        measurement = null
        report?.put("environment", if (emulator) "Android emulator · diagnostics only" else "Android device")
        result.success(decode(report))
    }

    private fun events(events: JSONArray) {
        if (events.length() == 0) return
        for (i in 0 until events.length()) {
            val event = events.getJSONArray(i)
            if (event.getString(0) == "_report") finishMeasurement(event.optJSONObject(1))
        }
        main.post {
            if (disposed) return@post
            for (i in 0 until events.length()) {
                val event = events.getJSONArray(i)
                val name = event.getString(0)
                if (name == "_report") continue
                if (name == "_haptic") {
                    val strength = event.getDouble(1)
                    val effect = if (strength >= .60) HapticFeedbackConstants.CONTEXT_CLICK
                                 else HapticFeedbackConstants.CLOCK_TICK
                    // Respect Android's view and system feedback settings.
                    val accepted = view.performHapticFeedback(effect)
                    if (logging) Log.i("Snowfall", "Haptic $effect strength $strength delivered $accepted")
                } else if (name == "_rate") {
                    preferredHz = event.getInt(1)
                    hintSurface()
                } else if (name == "_compact") {
                    val density = view.resources.displayMetrics.density
                    if (event.getBoolean(1) && density > 2) {
                        view.holder.setFixedSize(
                            kotlin.math.round(view.width * 2 / density).toInt().coerceAtLeast(1),
                            kotlin.math.round(view.height * 2 / density).toInt().coerceAtLeast(1)
                        )
                    } else view.holder.setSizeFromLayout()
                } else if (name == "_poster") {
                    val model = event.getString(1)
                    images.execute { loadStill(model) }
                } else if (name == "_ink") {
                    val item = event.getJSONArray(1)
                    val key = item.getInt(0)
                    images.execute {
                        val stamp = lettering.make(item.getJSONArray(1))
                        upload { Vulkan.ink(native, key, stamp.widths, stamp.rgba) }
                    }
                } else if (name == "_mapTile") {
                    val item = event.getJSONArray(1)
                    val key = MapKey(item.getInt(0), item.getInt(1), item.getInt(2), item.getInt(3))
                    tiles.load(key) { bytes ->
                        upload { Vulkan.tile(native, key.layer, key.z, key.x, key.y, bytes) }
                    }
                } else {
                    channel.invokeMethod(name, decode(event[1]))
                }
            }
        }
    }

    @Synchronized
    private fun upload(action: () -> Unit) {
        if (!disposed) render.post { safely(action) }
    }

    // The same WebP as the iOS low-memory overlay. Use the platform WebP
    // decoder and composite in Vulkan without adding a second touch surface.
    private fun loadStill(model: String) {
        if (disposed) return
        val options = BitmapFactory.Options().apply { inPreferredConfig = Bitmap.Config.ARGB_8888 }
        try {
            val image = view.context.assets.open("flutter_assets/assets/cast/$model.webp").use {
                BitmapFactory.decodeStream(it, null, options)
            } ?: throw IllegalArgumentException("Invalid cast still")
            val bytes = ByteBuffer.allocate(image.byteCount)
            image.copyPixelsToBuffer(bytes)
            val width = image.width
            val height = image.height
            image.recycle()
            upload { Vulkan.poster(native, model, width, height, bytes.array()) }
        } catch (error: Exception) {
            Log.e("Snowfall", "Cannot decode cast still", error)
        }
    }

    private fun schedule() {
        if (!active || !attached || !surfaceReady || posted || disposed || failure != null) return
        posted = true
        Choreographer.getInstance().postFrameCallback(this)
    }

    override fun doFrame(frameTimeNanos: Long) {
        posted = false
        if (!active || !surfaceReady) return
        safely {
            if (frameTimeNanos - lastThermalCheck > 1_000_000_000L) {
                lowPower = power?.isPowerSaveMode == true
                if (Build.VERSION.SDK_INT >= 29) thermal = power?.currentThermalStatus ?: 0
                lastThermalCheck = frameTimeNanos
            }
            val batch = Vulkan.frame(native, frameTimeNanos / 1e9, !ValueAnimator.areAnimatorsEnabled(),
                                     thermal, lowPower, maxHz)
            if (batch != null) events(JSONArray(batch.toString(Charsets.UTF_8)))
            schedule()
        }
    }

    fun releaseMemory() {
        render.post { safely { Vulkan.pressure(native) } }
    }

    fun resume(running: Boolean) {
        render.post {
            safely {
                active = running
                if (!running) {
                    Vulkan.pause(native)
                    finishMeasurement(null)
                } else schedule()
            }
        }
    }

    private fun hintSurface() {
        updateHint()
        val surface = view.holder.surface
        if (Build.VERSION.SDK_INT >= 30 && surface.isValid && preferredHz > 0) {
            try {
                surface.setFrameRate(preferredHz.toFloat(), Surface.FRAME_RATE_COMPATIBILITY_DEFAULT)
            } catch (_: IllegalStateException) {
                // surfaceChanged reapplies the hint to any replacement.
            }
        }
    }

    override fun surfaceCreated(holder: SurfaceHolder) = Unit

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        val surface = holder.surface
        showing = true
        hintSurface()
        val density = view.resources.displayMetrics.density
        val w = view.width.coerceAtLeast(1) / density
        val h = view.height.coerceAtLeast(1) / density
        render.post {
            safely {
                if (!surface.isValid) return@safely
                Vulkan.surface(native, surface, w, h)
                surfaceReady = true
                schedule()
            }
        }
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        showing = false
        updateHint()
        render.post {
            surfaceReady = false
            safely { Vulkan.surface(native, null, 0f, 0f) }
        }
    }

    private fun touch(e: MotionEvent): Boolean {
        if (disposed) return false
        val d = view.resources.displayMetrics.density
        val action = e.actionMasked
        val cancel = action == MotionEvent.ACTION_CANCEL
        val moved = action == MotionEvent.ACTION_MOVE
        val up = action == MotionEvent.ACTION_POINTER_UP || action == MotionEvent.ACTION_UP
        val skip = if (up) e.actionIndex else -1
        val count = if (cancel) 0 else e.pointerCount - if (up) 1 else 0
        var x = 0f
        var y = 0f
        var dx = 0f
        var dy = 0f
        if (count > 0) {
            for (i in 0 until e.pointerCount) {
                if (i == skip) continue
                val px = e.getX(i) / d
                val py = e.getY(i) / d
                dx = px - x
                dy = py - y
                x += px
                y += py
            }
            x /= count
            y /= count
        }
        val span = if (count == 2) hypot(dx, dy) else 0f
        val angle = if (count == 2) atan2(dy, dx) else 0f
        val seconds = e.eventTime / 1000.0
        render.post {
            safely { Vulkan.input(native, x, y, span, angle, count, seconds, moved, cancel) }
        }
        return true
    }

    @Synchronized
    override fun dispose() {
        if (disposed) return
        disposed = true
        removed(this)
        tiles.close()
        images.shutdown()
        channel.setMethodCallHandler(null)
        view.setOnTouchListener(null)
        view.holder.removeCallback(this)
        render.post {
            finishMeasurement(null)
            if (native != 0L) Vulkan.destroy(native)
            native = 0
            if (logging) Log.i("Snowfall", "View disposed")
            if (!posted) {
                thread.quitSafely()
                return@post
            }
            // Removing a frame callback cannot retract a requested vsync.
            // Consume it without rendering before closing the looper. A
            // sleeping display may never deliver it, so bound the wait.
            val clock = Choreographer.getInstance()
            clock.removeFrameCallback(this)
            val quit = Runnable { thread.quitSafely() }
            clock.postFrameCallback {
                render.removeCallbacks(quit)
                quit.run()
            }
            render.postDelayed(quit, 500L)
        }
    }
}
