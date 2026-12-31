package com.mcmackmedia.fantasysnowfall

import android.animation.ValueAnimator
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.AssetManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.os.Handler
import android.os.PowerManager
import android.os.SystemClock
import androidx.annotation.Keep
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
import java.util.ArrayDeque
import kotlin.math.atan2
import kotlin.math.hypot

// Only fixed categories cross JNI. Preserve the constructor when R8 shrinks
// the APK. No driver strings, stack traces or device IDs reach the tracker.
@Keep
internal class GraphicsLoss(kind: String) : IllegalStateException(kind) {
    val simulated = kind.endsWith("_test")
    val surface = kind.startsWith("surface")
    val reason = when {
        surface -> "surface_lost"
        kind.startsWith("device") -> "command_error"
        else -> "no_frame"
    }
    val gpuCode = when {
        surface -> -1000000000 // VK_ERROR_SURFACE_LOST_KHR
        kind.startsWith("device") -> -4 // VK_ERROR_DEVICE_LOST
        kind == "timeout" -> 2 // VK_TIMEOUT on a submission fence
        else -> 0 // No display callback
    }
}

internal fun thermalClass(status: Int): Int = when (status) {
    0 -> 0
    1, 2 -> 1
    3 -> 2
    in 4..6 -> 3
    else -> -1
}

// UTF-8 JSON stays internal to JNI. Each earth/<id> still speaks the Flutter
// standard codec. Map snapshots travel as bytes without a JSON expansion.
internal object Vulkan {
    init { System.loadLibrary("snowfall") }
    external fun create(assets: AssetManager, draft: ByteArray, spec: ByteArray): Long
    external fun destroy(handle: Long)
    external fun replaceDevice(handle: Long)
    external fun completedMs(handle: Long): Long
    external fun sceneContext(handle: Long): ByteArray
    external fun surface(handle: Long, surface: Surface?, width: Float, height: Float)
    external fun command(handle: Long, packet: ByteArray, data: ByteArray?, original: ByteArray?,
                         reduced: Boolean): ByteArray
    external fun input(handle: Long, x: Float, y: Float, span: Float, angle: Float,
                       count: Int, seconds: Double, moved: Boolean, cancelled: Boolean): ByteArray?
    external fun power(handle: Long, thermal: Int, lowPower: Boolean, maximum: Int,
                       resume: Boolean): ByteArray?
    external fun frame(handle: Long, seconds: Double, reduced: Boolean,
                       maximum: Int, awaitingFrame: Boolean): ByteArray?
    external fun decodeMap(key: String, bytes: ByteArray): ByteArray?
    external fun decodeTile(layer: Int, z: Int, x: Int, y: Int, bytes: ByteArray): ByteArray?
    external fun tile(handle: Long, layer: Int, z: Int, x: Int, y: Int, pixels: ByteArray?)
    external fun ink(handle: Long, key: Int, widths: FloatArray, pixels: ByteArray)
    external fun poster(handle: Long, key: String, width: Int, height: Int, pixels: ByteArray)
    external fun pressure(handle: Long)
    external fun pause(handle: Long): ByteArray?
    external fun interrupted(handle: Long): ByteArray?
    external fun loadFailure(handle: Long, source: String, reason: String): ByteArray?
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
    @Volatile private var bottomInset = 0f

    private val power = context.getSystemService(PowerManager::class.java)
    private val unregister = mutableListOf<() -> Unit>()

    // All the following mutable state belongs to the render looper.
    private var thermal = readThermal()
    private var lowPower = power?.isPowerSaveMode == true
    private var pollPower = false
    private var nextPoll = 0L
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
    private var target: Surface? = null
    private var targetWidth = 0f
    private var targetHeight = 0f
    private var needsDevice = false
    private var exhausted = false
    private var retryOnSurface = false
    private var recoveringSince: Long? = null
    private var simulated = false
    private var watchSince = 0L
    private var stalled = false
    private val attempts = ArrayDeque<Long>()
    private val pendingEvents = ArrayDeque<Map<String, Any>>()
    private val assets = context.assets
    private val create = {
        Vulkan.create(assets, JSONArray(args as List<*>).toString().toByteArray(),
                      study?.readBytes() ?: "{}".toByteArray())
    }

    init {
        monitorPower(context.applicationContext)
        render.post {
            safely {
                native = retryUpload("rebuild", create)
                applyPower()
                needsDevice = false
            }
        }
        view.holder.addCallback(this)
        view.setOnTouchListener { _, event -> touch(event) }
        channel.setMethodCallHandler(::command)
    }

    override fun getView(): View = view

    private fun telemetry(name: String, properties: Map<String, Any>) {
        val event = mapOf("event" to "client.globe.$name", "properties" to properties)
        if (attached) main.post { if (!disposed) channel.invokeMethod("telemetry", event) }
        else pendingEvents.addLast(event)
    }

    private fun flushTelemetry() {
        while (pendingEvents.isNotEmpty()) {
            val event = pendingEvents.removeFirst()
            main.post { if (!disposed) channel.invokeMethod("telemetry", event) }
        }
    }

    private fun bindTarget() {
        stopWatch()
        val surface = target?.takeIf { it.isValid }
        surfaceReady = false
        Vulkan.surface(native, surface, targetWidth, targetHeight)
        surfaceReady = surface != null
    }

    // Native completion timestamps and Android uptime both use CLOCK_MONOTONIC.
    // The render looper's timer is independent of Choreographer. Arm it only
    // while a visible, attached view has a surface and can submit frames.
    private val watch = object : Runnable {
        override fun run() {
            if (watchSince == 0L || !canDraw()) return
            val last = maxOf(watchSince, Vulkan.completedMs(native))
            if (SystemClock.uptimeMillis() - last >= 2_000L) {
                recover(GraphicsLoss(if (stalled) "clock_test" else "clock"), "display")
            } else render.postDelayed(this, 500L)
        }
    }

    private fun stopWatch() {
        watchSince = 0L
        render.removeCallbacks(watch)
        stalled = false
    }

    private fun heat(): Int = thermalClass(thermal)

    private fun readThermal() = if (Build.VERSION.SDK_INT >= 29) {
        runCatching { power?.currentThermalStatus ?: -1 }.getOrDefault(-1)
    } else -1

    // Preserve each notification, including a short warm interval while the
    // render thread is busy. Sampling later can miss the entire cooldown.
    private fun monitorPower(app: Context) {
        val service = power ?: return
        if (Build.VERSION.SDK_INT >= 29) {
            val listener = PowerManager.OnThermalStatusChangedListener { status ->
                render.post {
                    thermal = status
                    safely { applyPower() }
                }
            }
            try {
                service.addThermalStatusListener(app.mainExecutor, listener)
                unregister.add { service.removeThermalStatusListener(listener) }
            } catch (_: RuntimeException) {
                pollPower = true
            }
        }
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action != PowerManager.ACTION_POWER_SAVE_MODE_CHANGED) return
                val saving = service.isPowerSaveMode
                render.post {
                    lowPower = saving
                    safely { applyPower() }
                }
            }
        }
        val filter = IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)
        try {
            if (Build.VERSION.SDK_INT >= 33) {
                app.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else app.registerReceiver(receiver, filter)
            unregister.add { app.unregisterReceiver(receiver) }
        } catch (_: RuntimeException) {
            pollPower = true
        }
    }

    private fun applyPower(resume: Boolean = false) {
        if (native != 0L) receive(Vulkan.power(native, thermal, lowPower, maxHz, resume))
    }

    private fun rebuild() {
        if (native == 0L) native = create()
        else if (needsDevice) Vulkan.replaceDevice(native)
        needsDevice = false
        applyPower()
        bindTarget()
        schedule()
    }

    // Work stays on the render looper. An invalid Android window waits for
    // surfaceChanged. A usable one can be rebound without a Flutter rebuild.
    private fun recover(first: Exception, pass: String): Boolean {
        stopWatch()
        if (native != 0L) receive(Vulkan.interrupted(native))
        if (posted) {
            Choreographer.getInstance().removeFrameCallback(this)
            posted = false
        }
        var cause: Exception = first
        var stage = pass
        while (!disposed) {
            val now = SystemClock.uptimeMillis()
            if (recoveringSince == null) recoveringSince = now
            val loss = cause as? GraphicsLoss
            if (loss?.surface != true) needsDevice = true
            simulated = loss?.simulated == true
            val fault = mapOf(
                "reason" to (loss?.reason ?: "initialization"),
                "pass" to if (loss?.surface == true) "surface" else stage,
                "gpu_code" to (loss?.gpuCode ?: 0),
                "simulated" to simulated
            )
            val state = if (native == 0L) JSONObject() else
                JSONObject(Vulkan.sceneContext(native).toString(Charsets.UTF_8))
            while (attempts.isNotEmpty() && now - attempts.first >= 30_000L) attempts.removeFirst()
            telemetry("gpu_reset", fault + mapOf(
                "attempt" to attempts.size + 1,
                "roster_size" to state.optInt("roster_size", -1),
                "bars" to state.optInt("bars", 0),
                "foreground_cast" to state.optBoolean("foreground_cast"),
                "motion" to state.optBoolean("motion"),
                "active" to active,
                "thermal" to heat()
            ))
            surfaceReady = false
            if (attempts.size >= 2) {
                exhausted = true
                // Drop the old swapchain before SurfaceView recycles its
                // native window on resume, even during the retry pause.
                if (native != 0L) Vulkan.surface(native, null, 0f, 0f)
                telemetry("renderer_failed", fault)
                finishMeasurement(null)
                main.post {
                    if (!disposed) {
                        preferredHz = 0
                        updateHint()
                    }
                }
                if (logging) Log.i("Snowfall", "Recovery paused until foreground")
                return false
            }
            attempts.addLast(now)
            try {
                // The outer create loop owns retries until we have a view.
                if (native != 0L) rebuild()
                return true
            } catch (next: Exception) {
                cause = next
                stage = "rebuild"
            }
        }
        return false
    }

    private inline fun <T> retryUpload(pass: String, block: () -> T): T {
        while (true) {
            try {
                return block()
            } catch (loss: GraphicsLoss) {
                if (!recover(loss, pass)) throw loss
            }
        }
    }

    private inline fun safely(action: () -> Unit) {
        if (disposed || failure != null || exhausted) return
        try {
            action()
        } catch (loss: GraphicsLoss) {
            if (!exhausted) recover(loss, "frame")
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
            if (pixels == null) {
                val known = layer in setOf("clouds", "goes", "radar", "wind", "lightning")
                if (known) reportLoadFailure(layer, "decode")
                result.error("map", "Invalid image", if (known) "reported" else null)
            } else deliver(call, result, pixels)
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
            if (disposed || failure != null || exhausted) {
                if (call.method == "attach") flushTelemetry()
                result.error("renderer", failure ?: if (exhausted) "Renderer unavailable" else "Earth disposed", null)
                return@post
            }
            try {
                val map = if (call.method == "map") call.arguments as? Map<*, *> else null
                val args = map?.filterKeys { it != "bytes" } ?: call.arguments
                val packet = JSONArray().put(call.method).put(JSONObject.wrap(args))
                val response = retryUpload("texture_upload") {
                    Vulkan.command(native, packet.toString().toByteArray(), pixels,
                                   map?.get("bytes") as? ByteArray, !ValueAnimator.areAnimatorsEnabled())
                }
                val reply = JSONObject(response.toString(Charsets.UTF_8))
                if (reply.has("code")) reply.optJSONArray("events")?.let(::events)
                when (val code = reply.optString("code")) {
                    "" -> {
                        if (call.method == "setBarValues") {
                            bottomInset = ((args as? Map<*, *>)?.get("bottomInset") as? Number)?.toFloat() ?: 0f
                        }
                        if (call.method == "attach") {
                            reply.getJSONObject("value").put("name", displayName)
                            attached = true
                            flushTelemetry()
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

    private fun receive(batch: ByteArray?) {
        if (batch != null) events(JSONArray(batch.toString(Charsets.UTF_8)))
    }

    private fun events(events: JSONArray) {
        if (events.length() == 0) return
        for (i in 0 until events.length()) {
            val event = events.getJSONArray(i)
            if (event.getString(0) == "_report") finishMeasurement(event.optJSONObject(1))
            if (logging && event.getString(0) == "_stall") stalled = true
            if (event.getString(0) == "_presented") recoveringSince?.let { since ->
                recoveringSince = null
                telemetry("renderer_recovered", mapOf(
                    "attempt" to attempts.size,
                    "duration_ms" to SystemClock.uptimeMillis() - since,
                    "simulated" to simulated
                ))
                if (logging) Log.i("Snowfall", "Replacement frame presented")
            }
        }
        main.post {
            if (disposed) return@post
            for (i in 0 until events.length()) {
                val event = events.getJSONArray(i)
                val name = event.getString(0)
                if (name == "_report" || name == "_presented" || name == "_stall") continue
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
                    tiles.load(key) { bytes, reason ->
                        if (reason != null) reportLoadFailure(key.source, reason)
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
        if (!disposed) render.post { safely { retryUpload("texture_upload", action) } }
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

    @Synchronized
    private fun reportLoadFailure(source: String, reason: String) {
        if (!disposed) render.post {
            if (!disposed && native != 0L) receive(Vulkan.loadFailure(native, source, reason))
        }
    }

    private fun canDraw() = active && attached && surfaceReady && !disposed && failure == null && !exhausted

    private fun schedule() {
        if (!canDraw() || stalled) return
        if (watchSince == 0L) {
            watchSince = SystemClock.uptimeMillis()
            render.postDelayed(watch, 500L)
        }
        if (posted) return
        posted = true
        Choreographer.getInstance().postFrameCallback(this)
    }

    override fun doFrame(frameTimeNanos: Long) {
        posted = false
        if (!active || !surfaceReady) return
        safely {
            if (pollPower && frameTimeNanos >= nextPoll) {
                nextPoll = frameTimeNanos + 1_000_000_000L
                lowPower = power?.isPowerSaveMode == true
                thermal = readThermal()
                applyPower()
            }
            val batch = Vulkan.frame(native, frameTimeNanos / 1e9, !ValueAnimator.areAnimatorsEnabled(),
                                     maxHz, recoveringSince != null)
            receive(batch)
            schedule()
        }
    }

    fun releaseMemory() {
        render.post { safely { Vulkan.pressure(native) } }
    }

    private val retryForeground = Runnable {
        if (!disposed && retryOnSurface && active && exhausted) {
            retryOnSurface = false
            exhausted = false
            attempts.clear()
            attempts.addLast(SystemClock.uptimeMillis())
            try {
                rebuild()
            } catch (next: Exception) {
                recover(next, "rebuild")
            }
        }
    }

    fun resume(running: Boolean) {
        render.post {
            if (disposed || failure != null) return@post
            if (!running) {
                render.removeCallbacks(retryForeground)
                retryOnSurface = false
                stopWatch()
            }
            if (exhausted && running && !active) {
                active = true
                retryOnSurface = true
                // Flutter can retire the old virtual display just after
                // onResume. Its abandoned Surface still claims isValid.
                // Prefer the next surfaceChanged. Short interruptions may
                // keep the same window, so also handle no replacement.
                if (target == null) retryForeground.run()
                else render.postDelayed(retryForeground, 500L)
                return@post
            }
            if (exhausted && !running) {
                active = false
                if (native != 0L) receive(Vulkan.pause(native))
                return@post
            }
            safely {
                if (running && !active) {
                    thermal = readThermal()
                    lowPower = power?.isPowerSaveMode == true
                    applyPower(resume = true)
                }
                active = running
                if (!running) {
                    receive(Vulkan.pause(native))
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
            target = surface
            targetWidth = w
            targetHeight = h
            if (retryOnSurface) {
                render.removeCallbacks(retryForeground)
                retryForeground.run()
                return@post
            }
            safely {
                bindTarget()
                schedule()
            }
        }
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        showing = false
        updateHint()
        render.post {
            target = null
            surfaceReady = false
            stopWatch()
            if (!disposed && native != 0L) receive(Vulkan.interrupted(native))
            safely { Vulkan.surface(native, null, 0f, 0f) }
        }
    }

    private fun touch(e: MotionEvent): Boolean {
        if (disposed) return false
        val d = view.resources.displayMetrics.density
        val action = e.actionMasked
        // Match Metal's view hit test. Ignore a stroke that starts in the
        // reserved sheet area, including its eventual finger-up.
        if (action == MotionEvent.ACTION_DOWN && e.y >= view.height - bottomInset * d) return false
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
            safely { receive(Vulkan.input(native, x, y, span, angle, count, seconds, moved, cancel)) }
        }
        return true
    }

    @Synchronized
    override fun dispose() {
        if (disposed) return
        disposed = true
        unregister.forEach { remove -> runCatching { remove() } }
        unregister.clear()
        removed(this)
        tiles.close()
        images.shutdown()
        channel.setMethodCallHandler(null)
        view.setOnTouchListener(null)
        view.holder.removeCallback(this)
        render.post {
            render.removeCallbacks(watch)
            render.removeCallbacks(retryForeground)
            finishMeasurement(null)
            if (native != 0L) Vulkan.destroy(native)
            native = 0
            if (logging) Log.i("Snowfall", "View disposed")
            // Removing a frame callback cannot retract a requested vsync.
            // Even a removed callback from an earlier renderer can leave
            // one in flight. Drain it before closing the looper. A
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
