package com.jonatas.lume.data

import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.roundToInt

/**
 * A curva do equalizador: quantos dB cada uma das 32 frequências sobe ou desce de verdade.
 *
 * As bandas do motor são picos que se espalham pelas vizinhas, então pôr +6 em várias seguidas passaria
 * de +6. [bands] faz a conta de quanto cada banda precisa para o som ser o do desenho, e [shown] é o caminho de volta.
 */
object EqCurve {
    const val SIZE = 32
    val hz: DoubleArray get() = HeadphoneFit.bandHz
    val flat = List(SIZE) { 0f }

    /** O que a banda da coluna faz na frequência da linha, por dB. */
    private val spread = Array(SIZE) { i -> DoubleArray(SIZE) { j -> HeadphoneFit.peakDb(hz[j], 6.0, hz[i]) / 6.0 } }
    private val undo by lazy { inverse(spread) }

    /** Os ganhos das bandas do motor para o som seguir a [curve]. */
    fun bands(curve: List<Float>): FloatArray = times(undo, curve, 15f)

    /** A curva que os ganhos [bands] do motor fazem soar. */
    fun shown(bands: List<Float>): List<Float> = times(spread, bands, EqPresets.MAX_DB).map(::tenth)

    /** A curva que passa por alguns pontos, em linha reta na escala dos ouvidos. */
    fun through(points: List<Float>, gains: List<Float>): List<Float> = hz.map { f ->
        val i = points.indexOfLast { it <= f }
        val v = when {
            i < 0 -> gains.first()
            i == points.lastIndex -> gains.last()
            else -> gains[i] + (gains[i + 1] - gains[i]) * ((ln(f) - ln(points[i].toDouble())) / (ln(points[i + 1].toDouble()) - ln(points[i].toDouble()))).toFloat()
        }
        tenth(v.coerceIn(-EqPresets.MAX_DB, EqPresets.MAX_DB))
    }

    fun isFlat(curve: List<Float>) = curve.all { abs(it) < 0.05f }

    fun tenth(v: Float) = (v * 10f).roundToInt() / 10f

    private fun times(m: Array<DoubleArray>, v: List<Float>, limit: Float) =
        FloatArray(SIZE) { i -> (0 until SIZE).sumOf { m[i][it] * v[it] }.toFloat().coerceIn(-limit, limit) }

    private fun inverse(a: Array<DoubleArray>): Array<DoubleArray> {
        val n = a.size
        val m = Array(n) { i -> DoubleArray(2 * n) { j -> if (j < n) a[i][j] else if (j - n == i) 1.0 else 0.0 } }
        for (c in 0 until n) {
            val p = (c until n).maxBy { abs(m[it][c]) }
            m[c] = m[p].also { m[p] = m[c] }
            val d = m[c][c]
            for (j in 0 until 2 * n) m[c][j] /= d
            for (i in 0 until n) if (i != c) {
                val f = m[i][c]
                if (f != 0.0) for (j in 0 until 2 * n) m[i][j] -= f * m[c][j]
            }
        }
        return Array(n) { i -> m[i].copyOfRange(n, 2 * n) }
    }
}

/** Os presets do app. */
object EqPresets {
    const val CUSTOM = "Personalizado"
    const val FLAT = "Plano"
    const val MAX_DB = 12f

    val ten = listOf(31f, 62f, 125f, 250f, 500f, 1000f, 2000f, 4000f, 8000f, 16000f)
    private val five = listOf(63f, 250f, 1000f, 4000f, 12500f)
    private fun ten(vararg gains: Float) = EqCurve.through(ten, gains.asList())
    private fun five(vararg gains: Float) = EqCurve.through(five, gains.asList())

    val all: Map<String, List<Float>> = linkedMapOf(
        FLAT to EqCurve.flat,
        // O neutro do app visto como equalizador: a diferença entre a Harman e a JM-1.
        "JM-1" to EqCurve.hz.map { EqCurve.tenth(HeadphoneFit.at(HeadphoneFit.JM1_FROM_HARMAN, it)) },
        "Graves" to ten(6f, 5f, 4f, 2f, 0f, 0f, 0f, 0f, 0f, 0f),
        // Só o que fica abaixo do bumbo: o tremor de 20 a 60 Hz sobe, e do corpo para cima nada muda.
        "Subgraves" to ten(9f, 6f, 1f, 0f, 0f, 0f, 0f, 0f, 0f, 0f),
        "Voz" to ten(-2f, -1f, 0f, 2f, 4f, 4f, 3f, 1f, 0f, -1f),
        "Agudos" to ten(0f, 0f, 0f, 0f, 0f, 1f, 2f, 3f, 4f, 5f),
        // Formas vistas de lado: V (graves e agudos em cima), U (a mesma ideia, mais suave), M (dois picos) e W.
        "V" to ten(6f, 5f, 3f, 0f, -3f, -3f, 0f, 3f, 5f, 6f),
        "U" to ten(4f, 4f, 3f, 1f, -1f, -1f, 0f, 2f, 3f, 4f),
        "M" to ten(-3f, -1f, 3f, 4f, 1f, -1f, 1f, 4f, 3f, -2f),
        "W" to ten(4f, 2f, -2f, -3f, 0f, 3f, 0f, -3f, 2f, 4f),
        "Quente" to ten(3f, 3f, 2f, 1f, 0f, -1f, -1f, 0f, 1f, 1f),
        "Rock" to five(5f, 2f, -1f, 3f, 4f),
        "Pop" to five(1f, 2f, 4f, 2f, 1f),
        "Eletrônica" to five(7f, 1f, -2f, 2f, 5f),
        "Acústico" to five(2f, 2f, 1f, 3f, 2f),
        "Noite" to five(-4f, -1f, 1f, 0f, -3f),
    )
}
