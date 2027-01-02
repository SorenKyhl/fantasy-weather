package com.mcmackmedia.fantasysnowfall

import android.content.Context
import android.content.Intent
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Bundle
import com.github.dart_lang.jni.JniPlugin
import com.github.dart_lang.jni_flutter.JniFlutterPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformViewFactory
import io.flutter.plugins.flutter_plugin_android_lifecycle.FlutterAndroidLifecyclePlugin
import io.flutter.plugins.imagepicker.ImagePickerPlugin
import xyz.luan.audioplayers.AudioplayersPlugin
import java.io.File

class MainActivity : FlutterActivity() {
    private val views = mutableSetOf<EarthView>()
    private var active = false
    private var share: ResultShare? = null
    private var device: MethodChannel? = null
    private var originalRate: Float? = null
    private var restoringTask = false
    private var flutterReady = false
    private val pendingLinks = ArrayDeque<Intent>()
    private val displays by lazy { getSystemService(DisplayManager::class.java) }
    private val changes = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(id: Int) = Unit
        override fun onDisplayRemoved(id: Int) = Unit
        override fun onDisplayChanged(id: Int) {
            if (window.decorView.display?.displayId == id) refreshDisplay()
        }
    }

    // A SurfaceView in a Flutter AndroidView may live on a 60 Hz virtual
    // display even on a 120 Hz phone. Only the Activity owns the real display.
    private fun refreshDisplay() {
        val display = window.decorView.display ?: return
        val mode = display.mode
        val maximum = display.supportedModes.filter {
            it.physicalWidth == mode.physicalWidth && it.physicalHeight == mode.physicalHeight
        }.maxOfOrNull { it.refreshRate } ?: mode.refreshRate
        views.forEach { it.maxHz = kotlin.math.round(maximum).toInt() }
        updateHint()
    }

    private fun updateHint() {
        // Ask for a boost only during high-rate motion. An idle globe or a
        // covered activity must never throttle Flutter sheets or other apps.
        val target = if (active) views.maxOfOrNull { it.requestedHz } ?: 0 else 0
        val params = window.attributes
        val hint = if (target > 60) {
            if (originalRate == null) originalRate = params.preferredRefreshRate
            target.toFloat()
        } else {
            val restore = originalRate ?: return
            originalRate = null
            restore
        }
        if (params.preferredRefreshRate != hint) {
            params.preferredRefreshRate = hint
            window.attributes = params
        }
    }

    // After process death Android can recreate the task with the original
    // VIEW intent, then deliver the new invite separately through onNewIntent.
    override fun onCreate(savedInstanceState: Bundle?) {
        restoringTask = savedInstanceState != null
        super.onCreate(savedInstanceState)
    }

    override fun getInitialRoute(): String? =
        if (restoringTask && intent.action == Intent.ACTION_VIEW) "/" else super.getInitialRoute()

    override fun onNewIntent(intent: Intent) {
        // Dart installs its link observer after backend startup, before runApp.
        // Keep Flutter's own intent validation and navigation channel.
        if (!flutterReady && intent.action == Intent.ACTION_VIEW && intent.data != null) {
            pendingLinks.addLast(intent)
        } else {
            super.onNewIntent(intent)
        }
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        flutterReady = true
        while (pendingLinks.isNotEmpty()) super.onNewIntent(pendingLinks.removeFirst())
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        // Registration alone touches the Firestore SDK. Keep local features
        // available without a named backend. AudioCache uses path_provider,
        // whose Android implementation needs the two JNI plugins.
        // labs/android/sample.py checks for changes to the generated list.
        if (BuildConfig.BACKEND_ENABLED) {
            super.configureFlutterEngine(engine)
        } else {
            engine.plugins.add(FlutterAndroidLifecyclePlugin())
            engine.plugins.add(ImagePickerPlugin())
            engine.plugins.add(JniPlugin())
            engine.plugins.add(JniFlutterPlugin())
            engine.plugins.add(AudioplayersPlugin())
        }
        val messenger = engine.dartExecutor.binaryMessenger
        // The tracker starts before the first globe exists. Report only
        // public model, OS and app versions, never device identifiers.
        device = MethodChannel(messenger, "fantasy_weather/device").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when {
                    call.method != "info" -> result.notImplemented()
                    call.arguments != null -> result.error("device_arguments", "Expected null", null)
                    else -> result.success(mapOf(
                        "platform" to "android",
                        "os_version" to Build.VERSION.RELEASE,
                        "device_model" to Build.MODEL,
                        "app_version" to "${BuildConfig.VERSION_NAME}+${BuildConfig.VERSION_CODE}",
                        "app_build" to BuildConfig.VERSION_CODE.toString()
                    ))
                }
            }
        }
        share = ResultShare(this, messenger)
        engine.platformViewsController.registry.registerViewFactory(
            "earth",
            object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, id: Int, args: Any?): EarthView {
                    // Only the separate debug study target writes this private file.
                    val spec = if (BuildConfig.DEBUG && intent.getBooleanExtra("earth.study", false)) {
                        File(cacheDir, "earth-spec.json").takeIf { it.isFile }
                    } else null
                    return EarthView(context, id, args, messenger, spec, ::updateHint) {
                        views.remove(it)
                        updateHint()
                    }.also {
                        views.add(it)
                        refreshDisplay()
                        it.resume(active)
                    }
                }
            }
        )
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level in 10..15 || level >= 40) views.forEach { it.releaseMemory() }
    }

    override fun onResume() {
        super.onResume()
        active = true
        displays?.registerDisplayListener(changes, null)
        refreshDisplay()
        views.forEach { it.resume(true) }
    }

    override fun onPause() {
        active = false
        displays?.unregisterDisplayListener(changes)
        updateHint()
        views.forEach { it.resume(false) }
        super.onPause()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) refreshDisplay()
    }

    override fun cleanUpFlutterEngine(engine: FlutterEngine) {
        views.toList().forEach { it.dispose() }
        share?.detach()
        share = null
        device?.setMethodCallHandler(null)
        device = null
        super.cleanUpFlutterEngine(engine)
    }

    @Deprecated("FlutterActivity delegates plugin activity results here")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (share?.finished(requestCode, resultCode) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }
}
