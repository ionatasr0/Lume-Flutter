package com.jonatas.lume.data

import java.util.Locale

/** O que precisa ser igual para duas faixas ficarem no mesmo álbum. */
enum class AlbumRule(val key: String) {
    Album("album"),
    Artist("artista"),
    Composer("compositor"),
    Year("ano");

    companion object {
        fun fromKey(k: String): AlbumRule? = entries.firstOrNull { it.key == k }
    }
}

/**
 * Ajustes › Biblioteca e tags › Juntar em um álbum quando for igual. Só muda o número do álbum de cada
 * faixa no Lume; as tags dos arquivos ficam como estão. Sem Android aqui dentro: dá para testar no JVM.
 */
object AlbumRules {
    /**
     * [pinned]: álbuns com imagem escolhida pela pessoa. O grupo que contém um deles fica com o número dele,
     * para a imagem não se perder; senão, com o menor número que o Android deu às faixas.
     */
    fun group(tracks: List<Track>, rules: Set<AlbumRule>, pinned: Set<Long> = emptySet()): List<Track> {
        val artists = if (AlbumRule.Artist in rules) discArtists(tracks) else emptyMap()
        val groups = LinkedHashMap<String, ArrayList<Track>>()
        val keys = tracks.map { t ->
            if (rules.isEmpty()) "${t.folderPath}\n${t.album.plain()}" else buildString {
                if (AlbumRule.Album in rules) append(t.album.plain())
                append('\n')
                if (AlbumRule.Artist in rules) append(artistOf(t, artists))
                append('\n')
                if (AlbumRule.Composer in rules) append(t.composer.plain())
                append('\n')
                if (AlbumRule.Year in rules) append(t.year)
            }
        }
        tracks.forEachIndexed { i, t -> groups.getOrPut(keys[i]) { ArrayList() } += t }
        val taken = HashSet<Long>()
        // Quem tem imagem escolhida pega o número primeiro. Um número só pode servir a um grupo.
        val ids = HashMap<String, Long>()
        for ((key, list) in groups) list.map { it.albumId }.filter { it in pinned }.minOrNull()?.let { if (taken.add(it)) ids[key] = it }
        for ((key, list) in groups) {
            if (key in ids) continue
            ids[key] = list.map { it.albumId }.distinct().sorted().firstOrNull(taken::add) ?: own(key, taken)
        }
        return tracks.mapIndexed { i, t -> ids.getValue(keys[i]).let { if (it == t.albumId) t else t.copy(albumId = it) } }
    }

    /** O Android deu o mesmo número a dois álbuns que aqui são separados: um deles ganha um próprio, sempre o mesmo. */
    private fun own(key: String, taken: MutableSet<Long>): Long {
        var id = key.fold(1125899906842597L) { h, c -> 31 * h + c.code } or Long.MIN_VALUE
        while (!taken.add(id)) id++
        return id
    }

    /** Pasta e álbum → quem mais aparece ali. Numa coletânea sem artista do disco, as faixas continuam juntas. */
    private fun discArtists(tracks: List<Track>): Map<Pair<String, String>, String> =
        tracks.filter { it.albumArtist.isEmpty() }.groupBy { it.folderPath to it.album.plain() }
            .mapValues { (_, list) -> list.groupingBy { it.artist.lead() }.eachCount().maxWith(compareBy({ it.value }, { it.key })).key }

    private fun artistOf(t: Track, discs: Map<Pair<String, String>, String>): String =
        if (t.albumArtist.isNotEmpty()) t.albumArtist.lead() else discs.getValue(t.folderPath to t.album.plain())

    /** "Marés feat. Lina Prado" e "Marés; Lina Prado" são discos de Marés. */
    private val guests = Regex("""\s*(;|,|/|\b(feat|ft|featuring|part|com|with)\b).*""", RegexOption.IGNORE_CASE)

    private fun String.lead(): String = replace(guests, "").ifBlank { this }.plain()
    private fun String.plain(): String = trim().lowercase(Locale.ROOT)
}
