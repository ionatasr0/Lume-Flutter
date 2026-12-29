package com.jonatas.lume.engine

import com.jonatas.lume.data.EqCurve
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.sin
import kotlin.math.sqrt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FxDspTest {
    private val rate = 48000

    /** Toca meio segundo de uma nota e devolve o fim, já assentado, dos dois lados. */
    private fun play(s: FxSettings, hz: Double, dsp: FxDsp = FxDsp().apply { configure(rate) }, left: Float = 0.1f, right: Float = 0.1f): Pair<FloatArray, FloatArray> {
        val l = FloatArray(rate / 2) { (left * sin(2 * PI * hz * it / rate)).toFloat() }
        val r = FloatArray(rate / 2) { (right * sin(2 * PI * hz * it / rate)).toFloat() }
        val n = 480
        for (at in l.indices step n) {
            val a = l.copyOfRange(at, at + n); val b = r.copyOfRange(at, at + n)
            dsp.process(a, b, n, s)
            a.copyInto(l, at); b.copyInto(r, at)
        }
        return l.copyOfRange(l.size / 2, l.size) to r.copyOfRange(r.size / 2, r.size)
    }

    private fun db(x: FloatArray, amp: Float = 0.1f) = 20 * log10(sqrt(x.sumOf { (it * it).toDouble() } / x.size) / (amp / sqrt(2.0)))

    @Test fun `sem nada ligado os bytes saem iguais`() {
        val s = FxSettings()
        assertFalse(s.active)
        val dsp = FxDsp().apply { configure(rate) }
        val (l, _) = play(s, 440.0, dsp)
        val want = FloatArray(rate / 2) { (0.1f * sin(2 * PI * 440.0 * it / rate)).toFloat() }.copyOfRange(rate / 4, rate / 2)
        assertTrue(l.contentEquals(want))
        assertFalse(dsp.busy)
    }

    @Test fun `a curva pedida e a que sai, fora a folga`() {
        val curve = List(32) { if (it < 12) 6f else if (it > 22) -4f else 0f }
        val s = FxSettings(bands = EqCurve.bands(curve))
        assertTrue(s.active)
        val middle = db(play(s, EqCurve.hz[17]).first)
        assertEquals(6.0, db(play(s, EqCurve.hz[5]).first) - middle, 0.6)
        assertEquals(-4.0, db(play(s, EqCurve.hz[26]).first) - middle, 0.6)
    }

    @Test fun `desligar o equalizador volta ao som original`() {
        val dsp = FxDsp().apply { configure(rate) }
        play(FxSettings(bands = FloatArray(32) { 9f }), 1000.0, dsp)
        assertTrue(dsp.busy)
        play(FxSettings(), 1000.0, dsp)
        assertFalse(dsp.busy)
        assertEquals(0.0, db(play(FxSettings(), 1000.0, dsp).first), 0.01)
    }

    @Test fun `surround abre os lados sem mudar a soma`() {
        val (l, r) = play(FxSettings(wide = 1f), 1000.0)
        assertTrue(l.indices.any { abs(l[it] - r[it]) > 0.01f })
        val sum = FloatArray(l.size) { (l[it] + r[it]) / 2 }
        assertEquals(0.0, db(sum), 0.05)
    }
}
