package com.jonatas.lume.data

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONArray
import org.json.JSONObject

/** [missing]: faixas de uma playlist carregada de arquivo que ainda não estão neste aparelho. */
data class Playlist(val id: Long, val name: String, val trackIds: List<Long>, val missing: List<MissingTrack> = emptyList(), val cover: String? = null)

data class UserData(
    val favorites: Set<Long> = emptySet(),
    val favoriteFolders: Set<String> = emptySet(),
    val playCounts: Map<Long, Int> = emptyMap(),
    val recent: List<Long> = emptyList(),
    val playlists: List<Playlist> = emptyList(),
    val favoritePlaylists: Set<Long> = emptySet(),
    /** Favoritas de um backup que ainda não estão neste aparelho. */
    val missingFavorites: List<MissingTrack> = emptyList(),
)

/** O que é do usuário: favoritas, pastas favoritadas, contagem de plays, recentes e playlists. */
object UserStore {
    private lateinit var prefs: SharedPreferences
    private val _data = MutableStateFlow(UserData())
    val data: StateFlow<UserData> = _data
    private var ready = false

    /** Arquivo de preferências, para o backup. */
    const val PREFS = "lume_user"

    /** Relê do disco (depois de importar um backup). */
    @Synchronized
    fun reload(context: Context) {
        // Uma gravação ainda na fila não pode passar por cima do que acabou de ser importado.
        pending.set(null)
        flush()
        ready = false
        init(context)
    }

    /** Espera a última gravação chegar às preferências (backup). Não chamar na thread principal. */
    fun flush() {
        runCatching { writer.submit {}.get(2, java.util.concurrent.TimeUnit.SECONDS) }
    }

    @Synchronized
    fun init(context: Context) {
        if (ready) return
        prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        PlaylistBackup.attach(context)
        _data.value = read()
        ready = true
    }

    private fun read(): UserData {
        val favs = prefs.getStringSet("favorites", emptySet()).orEmpty().mapNotNull { it.toLongOrNull() }.toSet()
        val folders = prefs.getStringSet("favorite_folders", emptySet()).orEmpty().toSet()
        val counts = HashMap<Long, Int>()
        runCatching {
            val o = JSONObject(prefs.getString("play_counts", "{}") ?: "{}")
            o.keys().forEach { k -> k.toLongOrNull()?.let { counts[it] = o.optInt(k) } }
        }
        val recent = runCatching {
            val a = JSONArray(prefs.getString("recent", "[]") ?: "[]")
            List(a.length()) { a.getLong(it) }
        }.getOrDefault(emptyList())
        val playlists = runCatching {
            val a = JSONArray(prefs.getString("playlists", "[]") ?: "[]")
            List(a.length()) { i ->
                val o = a.getJSONObject(i)
                val t = o.getJSONArray("tracks")
                Playlist(o.getLong("id"), o.getString("name"), List(t.length()) { t.getLong(it) }, unpack(o.optJSONArray("missing")), o.optString("cover").ifEmpty { null })
            }
        }.getOrDefault(emptyList())
        val favLists = prefs.getStringSet("favorite_playlists", emptySet()).orEmpty().mapNotNull { it.toLongOrNull() }.toSet()
        val missing = runCatching { unpack(JSONArray(prefs.getString("missing_favorites", "[]") ?: "[]")) }.getOrDefault(emptyList())
        return UserData(favs, folders, counts, recent, playlists, favLists, missing)
    }

    /** O jeito de guardar uma faixa que não está neste aparelho, aqui e no backup. */
    internal fun pack(list: List<MissingTrack>) = JSONArray().apply {
        list.forEach { m -> put(JSONObject().put("p", m.path).put("t", m.title).put("a", m.artist).put("d", m.durationMs)) }
    }

    internal fun unpack(a: JSONArray?): List<MissingTrack> = if (a == null) emptyList() else List(a.length()) { j ->
        val x = a.getJSONObject(j)
        MissingTrack(x.optString("p"), x.optString("t"), x.optString("a"), x.optLong("d", -1L))
    }

    /** Grava num fio próprio: montar o JSON das contagens a cada música não trava a tela. */
    private val writer = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "lume-user-store").apply { isDaemon = true } }
    private val pending = java.util.concurrent.atomic.AtomicReference<UserData?>(null)

    @Synchronized
    private fun update(block: (UserData) -> UserData) {
        if (!ready) return
        val next = block(_data.value)
        if (next == _data.value) return
        _data.value = next
        // Vários toques seguidos viram uma gravação só, sempre com o estado mais novo.
        if (pending.getAndSet(next) == null) writer.execute { pending.getAndSet(null)?.let(::persist) }
    }

    private fun persist(next: UserData) {
        val counts = JSONObject().apply { next.playCounts.forEach { (k, v) -> put(k.toString(), v) } }
        val recent = JSONArray().apply { next.recent.forEach { put(it) } }
        val playlists = JSONArray().apply {
            next.playlists.forEach { p ->
                val o = JSONObject().put("id", p.id).put("name", p.name).put("tracks", JSONArray().apply { p.trackIds.forEach { put(it) } })
                if (p.cover != null) o.put("cover", p.cover)
                if (p.missing.isNotEmpty()) o.put("missing", pack(p.missing))
                put(o)
            }
        }
        prefs.edit()
            .putStringSet("favorites", next.favorites.map { it.toString() }.toSet())
            .putStringSet("favorite_folders", next.favoriteFolders)
            .putString("play_counts", counts.toString())
            .putString("recent", recent.toString())
            .putString("playlists", playlists.toString())
            .putStringSet("favorite_playlists", next.favoritePlaylists.map { it.toString() }.toSet())
            .putString("missing_favorites", pack(next.missingFavorites).toString())
            .apply()
        // Backup automático em .m3u8 (só regrava se as playlists mudaram).
        runCatching { PlaylistBackup.onPersisted(next.playlists) }
    }

    fun toggleFavorite(id: Long) = update { d ->
        d.copy(favorites = if (id in d.favorites) d.favorites - id else d.favorites + id)
    }

    fun toggleFolder(path: String) = update { d ->
        d.copy(favoriteFolders = if (path in d.favoriteFolders) d.favoriteFolders - path else d.favoriteFolders + path)
    }

    fun toggleFavoritePlaylist(id: Long) = update { d ->
        d.copy(favoritePlaylists = if (id in d.favoritePlaylists) d.favoritePlaylists - id else d.favoritePlaylists + id)
    }

    /** A faixa mudou de armazenamento e ganhou outro número: tudo o que era dela vai junto. */
    fun renumber(old: Long, new: Long) = update { d ->
        fun List<Long>.swapped() = map { if (it == old) new else it }.distinct()
        d.copy(
            favorites = if (old in d.favorites) d.favorites - old + new else d.favorites,
            playCounts = d.playCounts[old]?.let { d.playCounts - old + (new to it) } ?: d.playCounts,
            recent = d.recent.swapped(),
            playlists = d.playlists.map { if (old in it.trackIds) it.copy(trackIds = it.trackIds.swapped()) else it },
        )
    }

    fun markPlayed(id: Long) = update { d ->
        d.copy(
            playCounts = d.playCounts + (id to (d.playCounts[id] ?: 0) + 1),
            recent = (listOf(id) + d.recent.filter { it != id }).take(100),
        )
    }

    fun createPlaylist(name: String, firstTrack: Long? = null): Long {
        val id = System.currentTimeMillis()
        update { d -> d.copy(playlists = d.playlists + Playlist(id, name.trim().ifEmpty { "Nova playlist" }, listOfNotNull(firstTrack))) }
        return id
    }

    /** Salva nome e músicas (na ordem) de uma playlist; [id] nulo cria uma nova. Devolve o id. */
    fun savePlaylist(id: Long?, name: String, tracks: List<Long>, cover: String? = null): Long {
        val pid = id ?: System.currentTimeMillis()
        update { d ->
            val clean = name.trim().ifEmpty { d.playlists.firstOrNull { it.id == pid }?.name ?: "Nova playlist" }
            if (d.playlists.any { it.id == pid }) d.copy(playlists = d.playlists.map { if (it.id == pid) it.copy(name = clean, trackIds = tracks.distinct(), cover = cover) else it })
            else d.copy(playlists = d.playlists + Playlist(pid, clean, tracks.distinct(), cover = cover))
        }
        return pid
    }

    fun addToPlaylist(playlistId: Long, trackId: Long) = update { d ->
        d.copy(playlists = d.playlists.map { if (it.id == playlistId && trackId !in it.trackIds) it.copy(trackIds = it.trackIds + trackId) else it })
    }

    fun removeFromPlaylist(playlistId: Long, trackId: Long) = update { d ->
        d.copy(playlists = d.playlists.map { if (it.id == playlistId) it.copy(trackIds = it.trackIds - trackId) else it })
    }

    fun renamePlaylist(playlistId: Long, name: String) = update { d ->
        d.copy(playlists = d.playlists.map { if (it.id == playlistId) it.copy(name = name.trim().ifEmpty { it.name }) else it })
    }

    /** Playlist vinda de um arquivo .m3u8: as faixas achadas entram, as que faltam ficam marcadas. */
    fun importPlaylist(name: String, tracks: List<Long>, missing: List<MissingTrack>): Long {
        val id = System.currentTimeMillis()
        update { d -> d.copy(playlists = d.playlists + Playlist(id, name.trim().ifEmpty { "Playlist restaurada" }, tracks.distinct(), missing)) }
        return id
    }

    /** Uma playlist como está no backup. */
    class Restored(val name: String, val starred: Boolean, val cover: String?, val tracks: List<MissingTrack>)

    /**
     * Junta o que veio do backup ao que já existe: nada daqui se perde. Playlist com o mesmo nome fica na ordem
     * do backup, com as faixas que só ela tinha depois. O que não está no aparelho espera em [resolveMissing].
     */
    fun restore(favorites: List<MissingTrack>, folders: Set<String>, playlists: List<Restored>, lib: Library?) = update { d ->
        val matcher = lib?.let(PlaylistFiles::Matcher)
        fun split(list: List<MissingTrack>): Pair<List<Long>, List<MissingTrack>> {
            val found = list.map { it to matcher?.find(it.entry())?.id }
            return found.mapNotNull { it.second }.distinct() to found.filter { it.second == null }.map { it.first }
        }
        val (liked, waiting) = split(favorites)
        val now = d.playlists.toMutableList()
        val starred = HashSet(d.favoritePlaylists)
        var id = maxOf(System.currentTimeMillis(), (now.maxOfOrNull { it.id } ?: 0L) + 1)
        for (p in playlists) {
            val (ids, missing) = split(p.tracks)
            val at = now.indexOfFirst { it.name.equals(p.name, ignoreCase = true) }
            val mine = now.getOrNull(at)
            val next = if (mine == null) Playlist(id++, p.name, ids, missing, p.cover)
            else mine.copy(trackIds = (ids + mine.trackIds).distinct(), missing = (missing + mine.missing).distinct(), cover = mine.cover ?: p.cover)
            if (at < 0) now.add(next) else now[at] = next
            if (p.starred) starred += next.id
        }
        d.copy(
            favorites = d.favorites + liked, missingFavorites = (d.missingFavorites + waiting).distinct(),
            favoriteFolders = d.favoriteFolders + folders, playlists = now, favoritePlaylists = starred,
        )
    }

    private fun MissingTrack.entry() = PlaylistFiles.Entry(path, title, artist, durationMs)

    /** Quando músicas novas chegam ao aparelho, as ausentes que passaram a existir entram na playlist. */
    fun resolveMissing(lib: Library) = update { d ->
        if (d.missingFavorites.isEmpty() && d.playlists.none { it.missing.isNotEmpty() }) return@update d
        val matcher = PlaylistFiles.Matcher(lib)
        val favorites = d.missingFavorites.associateWith { matcher.find(it.entry()) }
        d.copy(favorites = d.favorites + favorites.values.mapNotNull { it?.id }, missingFavorites = favorites.filterValues { it == null }.keys.toList(), playlists = d.playlists.map { p ->
            if (p.missing.isEmpty()) p else {
                val found = ArrayList<Long>()
                val still = ArrayList<MissingTrack>()
                for (x in p.missing) {
                    val t = matcher.find(x.entry())
                    if (t == null) still.add(x)
                    else if (t.id !in p.trackIds && t.id !in found) found.add(t.id)
                }
                if (found.isEmpty() && still.size == p.missing.size) p else p.copy(trackIds = p.trackIds + found, missing = still)
            }
        })
    }

    /** "Tirar da lista" no aviso de ausentes. */
    fun clearMissing(playlistId: Long) = update { d ->
        d.copy(playlists = d.playlists.map { if (it.id == playlistId) it.copy(missing = emptyList()) else it })
    }

    /** Ajustes › Rede e privacidade: apaga o que alimenta o "Tocadas recentemente" e as mais tocadas. */
    fun clearHistory() = update { d -> d.copy(playCounts = emptyMap(), recent = emptyList()) }

    fun deletePlaylist(playlistId: Long) = update { d ->
        PlaylistCovers.delete(d.playlists.firstOrNull { it.id == playlistId }?.cover)
        d.copy(playlists = d.playlists.filterNot { it.id == playlistId }, favoritePlaylists = d.favoritePlaylists - playlistId)
    }
}
