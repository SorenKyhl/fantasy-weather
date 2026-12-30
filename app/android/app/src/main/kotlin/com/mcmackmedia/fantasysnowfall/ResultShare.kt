package com.mcmackmedia.fantasysnowfall

import android.app.Activity
import android.content.ClipData
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Intent
import android.database.MatrixCursor
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.FileNotFoundException
import java.io.IOException
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/** Only the chosen target receives a read grant. No shared storage or
 * network is used, even for the chooser's thumbnail. */
class CardProvider : ContentProvider() {
    companion object {
        private val cards = ConcurrentHashMap<Uri, ByteArray>()
        private val cleanup = Handler(Looper.getMainLooper())

        fun issue(authority: String, bytes: ByteArray): Uri {
            val uri = Uri.Builder().scheme("content").authority(authority)
                .appendPath(UUID.randomUUID().toString()).appendPath("score.png").build()
            cards[uri] = bytes
            // Some apps open the attachment after returning control to us.
            cleanup.postDelayed({ cards.remove(uri) }, 5 * 60_000L)
            return uri
        }
    }

    override fun onCreate() = true
    override fun getType(uri: Uri) = if (cards.containsKey(uri)) "image/png" else null
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val bytes = cards[uri]?.takeIf { mode == "r" } ?: throw FileNotFoundException()
        return openPipeHelper(uri, "image/png", null, bytes) { output, _, _, _, data ->
            try {
                ParcelFileDescriptor.AutoCloseOutputStream(output).use { it.write(data) }
            } catch (_: IOException) {
                // The user can close the chooser during a thumbnail read.
            }
        }
    }

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?,
                       selectionArgs: Array<out String>?, sortOrder: String?): MatrixCursor {
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val cursor = MatrixCursor(columns)
        val bytes = cards[uri] ?: return cursor
        cursor.addRow(columns.map {
            when (it) {
                OpenableColumns.DISPLAY_NAME -> "score.png"
                OpenableColumns.SIZE -> bytes.size
                else -> null
            }
        })
        return cursor
    }

    override fun update(uri: Uri, values: ContentValues?, selection: String?,
                        selectionArgs: Array<out String>?) = 0
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
}

internal class ResultShare(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "fantasy_weather/share")
    private val request = 0x47ab
    private var pending: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "shareResult") {
                result.notImplemented()
            } else if (pending != null) {
                result.error("share_busy", "Already sharing", null)
            } else {
                val args = call.arguments as? Map<*, *>
                val text = args?.get("text") as? String
                val png = args?.get("png")
                val rect = args?.get("sourceRect")
                if (text.isNullOrBlank() || !validPng(png) || !validRect(rect)) {
                    result.error("share_arguments", "Invalid result card", null)
                } else {
                    present(text, png as? ByteArray, result)
                }
            }
        }
    }

    private fun validRect(value: Any?) = value == null ||
        (value is List<*> && value.size == 4 && value.all { it is Number && it.toDouble().isFinite() })

    private fun validPng(value: Any?): Boolean {
        if (value == null) return true
        if (value !is ByteArray || value.size < 33 ||
            !value.copyOfRange(0, 8).contentEquals(byteArrayOf(-119, 80, 78, 71, 13, 10, 26, 10))) return false
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(value, 0, value.size, bounds)
        if (bounds.outMimeType != "image/png" || bounds.outWidth <= 0 || bounds.outHeight <= 0) return false
        val options = BitmapFactory.Options().apply { inSampleSize = 1 }
        while (maxOf(bounds.outWidth, bounds.outHeight) / options.inSampleSize > 512) {
            options.inSampleSize *= 2
        }
        val decoded = BitmapFactory.decodeByteArray(value, 0, value.size, options) ?: return false
        decoded.recycle()
        return true
    }

    @Suppress("DEPRECATION")
    private fun present(text: String, png: ByteArray?, result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = if (png == null) "text/plain" else "image/png"
            putExtra(Intent.EXTRA_TEXT, text)
            if (png != null) {
                val uri = CardProvider.issue(activity.packageName + ".cards", png)
                putExtra(Intent.EXTRA_STREAM, uri)
                clipData = ClipData.newUri(activity.contentResolver, "score.png", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
        pending = result
        try {
            activity.startActivityForResult(Intent.createChooser(intent, null), request)
        } catch (_: RuntimeException) {
            pending = null
            result.error("share_failed", "Could not present the chooser", null)
        }
    }

    fun finished(code: Int): Boolean {
        if (code != request) return false
        val result = pending
        pending = null
        result?.success(null)
        return true
    }

    fun detach() {
        channel.setMethodCallHandler(null)
        finished(request)
    }
}
