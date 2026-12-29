package com.jonatas.lume.data

import java.util.Locale

/**
 * Leva os ajustes do Labs antigo (até a 0.20) para o novo, uma vez só. Antes eram dois equalizadores, de 10 e de
 * 32 bandas, e o perfil do fone morava dentro do de 32. Agora é uma curva só, com o fone à parte.
 *
 * O som continua o mesmo. O que estava guardado sem tocar vira um preset, em vez de se perder.
 * Sem nada do Android: recebe o que estava salvo e devolve o que salvar.
 */
object LabsUpgrade {
    const val DONE = "eq_curve"

    private val renamed = mapOf("Mais graves" to "Graves", "Vocal" to "Voz", "Mais agudos" to "Agudos")
    private val gone = mapOf("Mais médios" to listOf(-2f, -1f, 0f, 2f, 4f, 4f, 4f, 2f, 0f, -1f))

    fun from(old: Map<String, Any?>): Map<String, Any> {
        fun on(key: String, now: Boolean = false) = old[key] as? Boolean ?: now
        fun n(key: String, now: Int = 0) = old[key] as? Int ?: now
        fun text(key: String) = old[key] as? String ?: ""
        fun numbers(key: String, size: Int) = text(key).split(',').mapNotNull { it.toFloatOrNull() }.takeIf { it.size == size } ?: List(size) { 0f }

        val mine = mutableListOf<SavedEq>()
        /** Guarda com um nome livre e diz qual ficou. */
        fun keep(name: String, curve: List<Float>): String {
            fun taken(n: String) = (EqPresets.all.keys + EqPresets.CUSTOM + mine.map { it.name }).any { it.lowercase(Locale.ROOT) == n.lowercase(Locale.ROOT) }
            val free = if (!taken(name)) name else generateSequence(2) { it + 1 }.map { "${name.take(SavedEq.MAX_NAME - 3)} $it" }.first { !taken(it) }
            mine += SavedEq(free, curve)
            return free
        }
        val names10 = SavedEq.decode(text("eq_saved"), 10).associate { it.name to keep(it.name, EqCurve.through(EqPresets.ten, it.gains)) }
        val names32 = SavedEq.decode(text("pro_saved")).associate { it.name to keep(it.name, EqCurve.shown(it.gains)) }

        val phone = text("hp_mine").isNotBlank()
        val pro = on("pro_eq")
        val eq = on("eq_enabled", true)
        val gains10 = numbers("eq_gains", 10)
        val gains32 = numbers("pro_gains", 32)
        val app10 = text("eq_preset").let { renamed[it] ?: it }
        val app32 = text("pro_preset").let { renamed[it] ?: it }
        // Um estilo do app continua sendo ele; a JM-1 de 10 pontos ganha a curva inteira.
        val jm1 = EqPresets.ten.map { EqCurve.tenth(HeadphoneFit.at(HeadphoneFit.JM1_FROM_HARMAN, it.toDouble())) }
        val curve10 = if (app10 == "JM-1" && gains10 == jm1) EqPresets.all.getValue(app10) else EqCurve.through(EqPresets.ten, gains10)
        val curve32 = EqPresets.all[app32]?.takeIf { it == gains32 } ?: EqCurve.shown(gains32)

        /** O nome do que estava no equalizador de 10. */
        fun name10(): String {
            val name = text("eq_preset").ifEmpty { EqPresets.FLAT }
            return when {
                name in names10 -> names10.getValue(name)
                EqPresets.all[app10] == curve10 -> app10
                gone[name] == gains10 -> keep(name, curve10)
                EqCurve.isFlat(curve10) -> EqPresets.FLAT
                else -> EqPresets.CUSTOM
            }
        }
        val curve: List<Float>
        val name: String
        if (pro && !phone) {
            curve = curve32
            name = names32[text("pro_preset")] ?: when {
                EqPresets.all[app32] == curve32 -> app32
                EqCurve.isFlat(curve32) -> EqPresets.FLAT
                else -> EqPresets.CUSTOM
            }
        } else if (!pro) {
            curve = curve10
            name = name10()
        } else {
            // O perfil do fone tomava o lugar do equalizador.
            curve = EqCurve.flat
            name = EqPresets.FLAT
        }
        // As curvas feitas à mão que não estavam tocando.
        if (pro && !EqCurve.isFlat(curve10) && name10() == EqPresets.CUSTOM) keep("Meu EQ de 10 bandas", curve10)
        if (!pro && !phone && !EqCurve.isFlat(curve32) && text("pro_preset") !in names32 && EqPresets.all[app32] != curve32) keep("Meu EQ de 32 bandas", curve32)

        // Festa ao lado, Imersivo e os Retrô não existem mais: quem tinha um ligado abre com ele desligado.
        val speed = when {
            n("fx_fun") == 1 -> 125
            on("fx_slowed") -> n("fx_slow_speed", 85).coerceIn(50, 100)
            else -> 100
        }
        val fits = phone && pro
        return mapOf(
            DONE to curve.joinToString(","),
            "eq_name" to name,
            "eq_on" to (eq || (pro && !phone)),
            "eq_mine" to SavedEq.encode(mine),
            // O reforço de graves só valia com o equalizador simples ligado.
            "bass" to if (eq) n("bass") else 0,
            "fx_speed" to speed,
            "hp_gains" to (if (fits) gains32 else EqCurve.flat).joinToString(","),
            // Um perfil escolhido, mas com o Modo Pro desligado, não mexia no som.
            "hp_mine" to if (fits) text("hp_mine") else "",
            "hp_target" to if (fits) text("hp_target") else "",
        )
    }
}
