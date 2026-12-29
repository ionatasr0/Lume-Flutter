package com.jonatas.lume.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AlbumRulesTest {
    private fun track(id: Long, album: String, artist: String, albumId: Long, folder: String = "/Music/a", year: Int = 2020, composer: String = "", disc: String = "") =
        Track(id, "Faixa $id", artist, album, albumId, 200_000, id.toInt(), year, folder, folder.substringAfterLast('/'), "audio/flac", 0, albumArtist = disc, composer = composer)

    private val byName = setOf(AlbumRule.Album, AlbumRule.Artist)
    private fun ids(rules: Set<AlbumRule>, vararg tracks: Track, pinned: Set<Long> = emptySet()) = AlbumRules.group(tracks.toList(), rules, pinned).map { it.albumId }

    @Test fun `disco em duas pastas vira um so`() =
        assertEquals(listOf(10L, 10L), ids(byName, track(1, "Mar", "Lia", 10, "/Music/Mar/CD1"), track(2, "mar ", "Lia feat. Caio", 20, "/Music/Mar/CD2")))

    @Test fun `mesmo nome de outro artista fica separado`() =
        assertEquals(listOf(10L, 20L), ids(byName, track(1, "Ao vivo", "Lia", 10), track(2, "Ao vivo", "Caio", 20, "/Music/b")))

    @Test fun `coletanea na mesma pasta continua junta`() =
        assertEquals(1, ids(byName, track(1, "Festa", "Lia", 10), track(2, "Festa", "Caio", 10), track(3, "Festa", "Bia", 10)).distinct().size)

    @Test fun `ano e compositor tambem separam`() {
        val a = track(1, "Mar", "Lia", 10, year = 2001, composer = "Rui")
        val b = track(2, "Mar", "Lia", 10, year = 2020, composer = "Ana")
        assertEquals(1, ids(byName, a, b).distinct().size)
        assertEquals(2, ids(byName + AlbumRule.Year, a, b).distinct().size)
        assertEquals(2, ids(setOf(AlbumRule.Composer), a, b).distinct().size)
    }

    @Test fun `nao mesclar separa por pasta e o numero novo e sempre o mesmo`() {
        val tracks = arrayOf(track(1, "Mar", "Lia", 10, "/Music/a"), track(2, "Mar", "Lia", 10, "/Music/b"))
        val first = ids(emptySet(), *tracks)
        assertNotEquals(first[0], first[1])
        assertTrue(10L in first)
        assertEquals(first, ids(emptySet(), *tracks))
    }

    @Test fun `a imagem escolhida para o album nao se perde ao juntar`() =
        assertEquals(listOf(20L, 20L), ids(byName, track(1, "Mar", "Lia", 10, "/Music/a"), track(2, "Mar", "Lia", 20, "/Music/b"), pinned = setOf(20L)))
}
