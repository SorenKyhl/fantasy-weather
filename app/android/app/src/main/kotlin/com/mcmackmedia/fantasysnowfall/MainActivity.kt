package com.mcmackmedia.fantasysnowfall

import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformViewFactory
import io.flutter.plugins.flutter_plugin_android_lifecycle.FlutterAndroidLifecyclePlugin
import io.flutter.plugins.imagepicker.ImagePickerPlugin
import java.io.File

class MainActivity : FlutterActivity() {
    private val views = mutableSetOf<EarthView>()
    private var active = false
    private var share: ResultShare? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        // Registration alone touches the Firestore SDK. Keep the public
        // picker and lifecycle support available without a named backend.
        // labs/android/sample.py checks for changes to the generated list.
        if (BuildConfig.BACKEND_ENABLED) {
            super.configureFlutterEngine(engine)
        } else {
            engine.plugins.add(FlutterAndroidLifecyclePlugin())
            engine.plugins.add(ImagePickerPlugin())
        }
        val messenger = engine.dartExecutor.binaryMessenger
        share = ResultShare(this, messenger)
        engine.platformViewsController.registry.registerViewFactory(
            "earth",
            object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, id: Int, args: Any?): EarthView {
                    // Only the separate debug study target writes this private file.
                    val spec = if (BuildConfig.DEBUG && intent.getBooleanExtra("earth.study", false)) {
                        File(cacheDir, "earth-spec.json").takeIf { it.isFile }
                    } else null
                    return EarthView(context, id, args, messenger, spec) { views.remove(it) }
                        .also { views.add(it); it.resume(active) }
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
        views.forEach { it.resume(true) }
    }

    override fun onPause() {
        active = false
        views.forEach { it.resume(false) }
        super.onPause()
    }

    override fun cleanUpFlutterEngine(engine: FlutterEngine) {
        views.toList().forEach { it.dispose() }
        share?.detach()
        share = null
        super.cleanUpFlutterEngine(engine)
    }

    @Deprecated("FlutterActivity delegates plugin activity results here")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (share?.finished(requestCode) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }
}
