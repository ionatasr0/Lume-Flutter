package com.jonatas.lume.data

import java.util.Locale

/** Um preset salvo pela pessoa: o nome e a curva de 32 pontos, em dB. */
data class SavedEq(val name: String, val gains: List<Float>) {
    companion object {
        const val MAX_NAME = 30

        /** Cabem 30 novos; os que vieram dos dois equalizadores antigos nunca são cortados. */
        private const val MOST = 200

        fun clean(name: String): String = name.replace(Regex("[\\t\\r\\n]+"), " ").trim()

        /** Um por linha: nome, tab, ganhos separados por vírgula. */
        fun encode(items: List<SavedEq>): String = items.joinToString("\n") { clean(it.name) + "\t" + it.gains.joinToString(",") }

        /** Lê o que [encode] gravou; linhas estragadas ou com outro número de bandas são ignoradas. */
        fun decode(text: String?, bands: Int = EqCurve.SIZE): List<SavedEq> = text.orEmpty().lines().mapNotNull { line ->
            val tab = line.lastIndexOf('\t')
            if (tab <= 0) return@mapNotNull null
            val name = clean(line.substring(0, tab))
            val gains = line.substring(tab + 1).split(',').mapNotNull { it.trim().toFloatOrNull() }
            if (name.isEmpty() || gains.size != bands) null else SavedEq(name, gains.map { it.coerceIn(-EqPresets.MAX_DB, EqPresets.MAX_DB) })
        }.distinctBy { it.name.lowercase(Locale.ROOT) }.take(MOST)
    }
}
