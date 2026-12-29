package com.jonatas.lume_mini

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.Shader
import java.nio.ByteBuffer
import kotlin.math.roundToInt

/**
 * A capa grande já no tamanho da tela e com as bordas dissolvidas, em pixels prontos.
 * É feita no processador de propósito: em alguns aparelhos a placa de vídeo devolvia a imagem recém-aberta
 * com quadradinhos coloridos, e montar a capa em cima dela guardava o estrago.
 */
object CoverBake {
    /** [width] zero: a capa inteira, na proporção dela, com o maior lado até [most]. [alphas] nulo: sem dissolver. */
    fun of(art: Bitmap, width: Int, height: Int, most: Int, stops: FloatArray?, alphas: IntArray?, sideways: Boolean): Map<String, Any> {
        val k = minOf(1f, most.toFloat() / maxOf(art.width, art.height))
        val w = if (width > 0) width else (art.width * k).roundToInt().coerceAtLeast(1)
        val h = if (width > 0) height else (art.height * k).roundToInt().coerceAtLeast(1)
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        canvas.drawBitmap(art, middle(art.width, art.height, w, h), Rect(0, 0, w, h), Paint(Paint.FILTER_BITMAP_FLAG))
        if (stops != null && alphas != null) {
            val colors = IntArray(alphas.size) { alphas[it] shl 24 }
            canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), Paint().apply {
                shader = LinearGradient(0f, 0f, if (sideways) w.toFloat() else 0f, if (sideways) 0f else h.toFloat(), colors, stops, Shader.TileMode.CLAMP)
                xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN)
            })
        }
        // ARGB_8888 na memória é R, G, B, A já multiplicado: o mesmo que o Flutter espera.
        val pixels = ByteArray(w * h * 4)
        out.copyPixelsToBuffer(ByteBuffer.wrap(pixels))
        out.recycle()
        return mapOf("width" to w, "height" to h, "pixels" to pixels)
    }

    /** O pedaço do meio que enche [w]×[h] sem esticar. */
    private fun middle(aw: Int, ah: Int, w: Int, h: Int): Rect {
        val k = maxOf(w.toFloat() / aw, h.toFloat() / ah)
        val cw = (w / k).roundToInt().coerceIn(1, aw)
        val ch = (h / k).roundToInt().coerceIn(1, ah)
        val x = (aw - cw) / 2
        val y = (ah - ch) / 2
        return Rect(x, y, x + cw, y + ch)
    }
}
