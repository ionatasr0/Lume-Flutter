package com.jonatas.lume.data

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LabsUpgradeTest {
    private fun curve(m: Map<String, Any>, key: String = "eq_curve") = (m[key] as String).split(',').map { it.toFloat() }
    private fun text(gains: List<Float>) = gains.joinToString(",")
    private val hand10 = listOf(1f, 2f, 3f, 4f, 5f, 4f, 3f, 2f, 1f, 0f)
    private val hand32 = List(32) { if (it in 8..12) 4f else if (it > 25) -3f else 0f }

    private fun near(a: List<Float>, b: List<Float>, room: Float) = a.zip(b).forEach { (x, y) -> assertEquals(x, y, room) }

    @Test fun `app novo abre plano`() {
        val m = LabsUpgrade.from(emptyMap<String, Any?>())
        assertTrue(EqCurve.isFlat(curve(m)))
        assertEquals("Plano", m["eq_name"])
        assertEquals(true, m["eq_on"])
        assertEquals("", m["eq_mine"])
    }

    @Test fun `estilo do app continua com o nome novo dele`() {
        val m = LabsUpgrade.from(mapOf("eq_preset" to "Mais graves", "eq_gains" to "6.0,5.0,4.0,2.0,0.0,0.0,0.0,0.0,0.0,0.0", "bass" to 400))
        assertEquals("Graves", m["eq_name"])
        assertEquals(EqPresets.all["Graves"], curve(m))
        assertEquals(400, m["bass"])
    }

    @Test fun `JM-1 de 10 pontos ganha a curva inteira`() {
        val gains = EqPresets.ten.map { EqCurve.tenth(HeadphoneFit.at(HeadphoneFit.JM1_FROM_HARMAN, it.toDouble())) }
        val m = LabsUpgrade.from(mapOf("eq_preset" to "JM-1", "eq_gains" to text(gains)))
        assertEquals("JM-1", m["eq_name"])
        assertEquals(EqPresets.all["JM-1"], curve(m))
    }

    @Test fun `as 32 bandas soam igual`() {
        val m = LabsUpgrade.from(mapOf("pro_eq" to true, "pro_gains" to text(hand32), "eq_enabled" to false, "bass" to 500))
        near(hand32, EqCurve.bands(curve(m)).toList(), 0.1f)
        assertEquals("Personalizado", m["eq_name"])
        assertEquals(true, m["eq_on"])
        // Com o equalizador simples desligado, o reforço não soava.
        assertEquals(0, m["bass"])
    }

    @Test fun `o fone sai do equalizador e continua corrigido`() {
        val m = LabsUpgrade.from(
            mapOf("pro_eq" to true, "pro_gains" to text(hand32), "hp_mine" to "Fone|in", "hp_target" to "Outro|over", "eq_gains" to text(hand10), "eq_preset" to "Personalizado"),
        )
        assertTrue(EqCurve.isFlat(curve(m)))
        assertEquals(hand32, curve(m, "hp_gains"))
        assertEquals("Fone|in", m["hp_mine"])
        assertEquals("Outro|over", m["hp_target"])
        // A curva que estava parada não se perde.
        assertEquals(listOf("Meu EQ de 10 bandas"), SavedEq.decode(m["eq_mine"] as String).map { it.name })
    }

    @Test fun `fone escolhido e desligado continua sem mexer no som`() {
        val m = LabsUpgrade.from(mapOf("pro_eq" to false, "pro_gains" to text(hand32), "hp_mine" to "Fone|in"))
        assertTrue(EqCurve.isFlat(curve(m, "hp_gains")))
        assertEquals("", m["hp_mine"])
        assertEquals("", m["eq_mine"])
    }

    @Test fun `os presets salvos dos dois equalizadores ficam`() {
        val m = LabsUpgrade.from(
            mapOf(
                "eq_saved" to "Ônibus\t${text(hand10)}\nRock\t${text(hand10)}",
                "pro_saved" to "ônibus\t${text(hand32)}",
                "pro_eq" to true, "pro_gains" to text(hand32), "pro_preset" to "ônibus",
            ),
        )
        val mine = SavedEq.decode(m["eq_mine"] as String)
        assertEquals(listOf("Ônibus", "Rock 2", "ônibus 2"), mine.map { it.name })
        assertEquals("ônibus 2", m["eq_name"])
        assertEquals(mine.last().gains, curve(m))
        near(EqCurve.through(EqPresets.ten, hand10), mine.first().gains, 0.05f)
    }

    @Test fun `estilo que saiu vira preset da pessoa`() {
        val m = LabsUpgrade.from(mapOf("eq_preset" to "Mais médios", "eq_gains" to "-2.0,-1.0,0.0,2.0,4.0,4.0,4.0,2.0,0.0,-1.0"))
        assertEquals("Mais médios", m["eq_name"])
        assertEquals(curve(m), SavedEq.decode(m["eq_mine"] as String).single().gains)
    }

    @Test fun `efeitos apagados abrem desligados e a velocidade fica`() {
        assertEquals(100, LabsUpgrade.from(mapOf("fx_fun" to 2, "fx_vintage" to 1))["fx_speed"])
        assertEquals(100, LabsUpgrade.from(mapOf("fx_fun" to 3, "fx_vintage" to 3))["fx_speed"])
        assertEquals(125, LabsUpgrade.from(mapOf("fx_fun" to 1, "fx_slowed" to true))["fx_speed"])
        assertEquals(90, LabsUpgrade.from(mapOf("fx_slowed" to true, "fx_slow_speed" to 90))["fx_speed"])
    }

    @Test fun `valor estragado nao derruba`() {
        val m = LabsUpgrade.from(mapOf("eq_gains" to 7, "pro_gains" to "a,b", "fx_fun" to "x", "eq_saved" to "sem tab"))
        assertTrue(EqCurve.isFlat(curve(m)))
    }

    @Test fun `a curva desenhada e a que soa`() {
        for (preset in EqPresets.all.values) {
            assertEquals(32, preset.size)
            val bands = EqCurve.bands(preset)
            for (i in 1..29) assertTrue(abs(HeadphoneFit.response(bands, EqCurve.hz[i]) - preset[i]) < 0.5)
        }
    }
}
