package com.mcmackmedia.fantasysnowfall

import android.content.res.AssetManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import org.json.JSONArray
import java.nio.ByteBuffer
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

// The GPU only sees four quads. Shape each line once at the same 3x scale as
// CoreText and send the premultiplied sRGB pixels to the render thread.
internal class DuelInk(assets: AssetManager) {
    private fun font(assets: AssetManager, face: String) =
        Typeface.Builder(assets, "flutter_assets/assets/fonts/$face.ttf")
            .setFontVariationSettings("'wght' 800").build() ?: Typeface.DEFAULT_BOLD

    private val digits = font(assets, "Inter")
    private val letters = font(assets, "Nunito")

    class Stamp(val widths: FloatArray, val rgba: ByteArray)

    fun make(lines: JSONArray): Stamp {
        val bitmap = Bitmap.createBitmap(576, 312, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap).apply { scale(3f, 3f) }
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            textSize = 12f
            hinting = Paint.HINTING_OFF
            isLinearText = true
        }
        val widths = FloatArray(4)
        for (i in widths.indices) {
            val runs = lines.getJSONArray(i)
            var length = 0f
            var ascent = 0f
            var descent = 0f
            val advances = FloatArray(runs.length()) { j ->
                val run = runs.getJSONArray(j)
                paint.typeface = if (run.getBoolean(1)) digits else letters
                ascent = min(ascent, paint.ascent())
                descent = max(descent, paint.descent())
                paint.measureText(run.getString(0)).also { length += it }
            }
            val span = min(192f, ceil(length) + 20f)
            widths[i] = span
            val top = 26f * i
            paint.color = Color.argb(230, 15, 21, 34)
            canvas.drawRoundRect(0f, top, span, top + 26, 13f, 13f, paint)
            canvas.save()
            canvas.translate(span * .5f, top + 13f)
            canvas.scale(min(1f, (span - 20f) / max(1f, length)), 1f)
            var x = -length * .5f
            for (j in advances.indices) {
                val run = runs.getJSONArray(j)
                paint.typeface = if (run.getBoolean(1)) digits else letters
                paint.color = if (run.getBoolean(2)) Color.rgb(59, 230, 210) else Color.WHITE
                canvas.drawText(run.getString(0), x, -(ascent + descent) * .5f, paint)
                x += advances[j]
            }
            canvas.restore()
        }
        val pixels = ByteBuffer.allocate(bitmap.byteCount)
        bitmap.copyPixelsToBuffer(pixels)
        bitmap.recycle()
        return Stamp(widths, pixels.array())
    }
}
