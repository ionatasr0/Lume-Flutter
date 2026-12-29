package com.jonatas.lume.data

import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Base64
import java.io.File
import org.json.JSONArray
import org.json.JSONObject

/**
 * Ajustes › Armazenamento › Backup: playlists, favoritas, pastas ocultadas e ajustes num arquivo só.
 *
 * As faixas vão pelo caminho, título, artista e duração, e não pelo número que o Android dá a elas: em outro
 * celular o número é outro. O que não estiver lá na hora de restaurar espera a música chegar.
 */
object Backup {
    private const val KIND = "lume-player-backup"
    private const val VERSION = 1
    private const val MAX_BYTES = 64 * 1024 * 1024
    private const val MAX_COVER = 4 * 1024 * 1024
    private const val COVERS = "playlist_covers"

    /** Os arquivos de ajustes que vão junto, e o que em cada um só vale neste aparelho. */
    private val files = mapOf(
        LumeSettings.PREFS to setOf("lib_hidden_tracks", "onboarded_v1"),
        "lume_folder_sort" to emptySet(),
        "lume_mini" to emptySet(),
    )

    /** Do "lume_mini" só vão as escolhas da pessoa. */
    private val miniKeys = setOf("auto_rest", "amoled_rest", "loose_scroll")

    class Restored(val playlists: Int, val favorites: Int)

    private fun travels(file: String, key: String) = key !in files.getValue(file) && (file != "lume_mini" || key in miniKeys)

    fun write(context: Context, uri: Uri): Boolean = runCatching {
        LumeSettings.flushLabs()
        UserStore.flush()
        val text = make(context).toString()
        context.contentResolver.openOutputStream(uri, "wt")!!.use { it.write(text.toByteArray(Charsets.UTF_8)) }
    }.isSuccess

    private fun make(context: Context): JSONObject {
        val user = UserStore.data.value
        val lib = LibraryRepository.everything()
        fun tracks(ids: Iterable<Long>) = ids.mapNotNull { lib?.byId?.get(it) }.map { MissingTrack(PlaylistFiles.relativePath(it.dataPath), it.title, it.artist, it.durationMs) }
        val settings = JSONObject()
        for (file in files.keys) {
            val all = JSONObject()
            context.getSharedPreferences(file, Context.MODE_PRIVATE).all.filterKeys { travels(file, it) }.forEach { (key, value) -> value?.let { pack(it) }?.let { all.put(key, it) } }
            settings.put(file, all)
        }
        return JSONObject()
            .put("kind", KIND).put("version", VERSION).put("made", System.currentTimeMillis())
            .put("favorites", UserStore.pack(tracks(user.favorites) + user.missingFavorites))
            .put("folders", JSONArray(user.favoriteFolders.toList()))
            .put("playlists", JSONArray().apply {
                user.playlists.forEach { p ->
                    val cover = p.cover?.let(::File)?.takeIf { it.length() in 1..MAX_COVER }?.readBytes()
                    put(
                        JSONObject().put("name", p.name).put("starred", p.id in user.favoritePlaylists)
                            .put("tracks", UserStore.pack(tracks(p.trackIds) + p.missing))
                            .apply { if (cover != null) put("cover", Base64.encodeToString(cover, Base64.NO_WRAP)) },
                    )
                }
            })
            .put("settings", settings)
    }

    /** Um valor e o tipo dele: número inteiro e longo não podem se misturar na volta. */
    private fun pack(value: Any): JSONArray? = when (value) {
        is Boolean -> JSONArray().put("b").put(value)
        is Int -> JSONArray().put("i").put(value)
        is Long -> JSONArray().put("l").put(value)
        is Float -> JSONArray().put("f").put(value.toDouble())
        is String -> JSONArray().put("s").put(value)
        is Set<*> -> JSONArray().put("set").put(JSONArray(value.toList()))
        else -> null
    }

    private fun SharedPreferences.Editor.unpack(key: String, a: JSONArray) {
        when (a.getString(0)) {
            "b" -> putBoolean(key, a.getBoolean(1))
            "i" -> putInt(key, a.getInt(1))
            "l" -> putLong(key, a.getLong(1))
            "f" -> putFloat(key, a.getDouble(1).toFloat())
            "s" -> putString(key, a.getString(1))
            "set" -> a.getJSONArray(1).let { list -> putStringSet(key, List(list.length()) { list.getString(it) }.toSet()) }
        }
    }

    /** Nulo se o arquivo não é um backup do Lume ou está estragado: aí nada muda. */
    fun read(context: Context, uri: Uri): Restored? {
        val root = runCatching {
            val bytes = context.contentResolver.openInputStream(uri)!!.use { it.readNBytesUpTo(MAX_BYTES + 1) }
            if (bytes.size > MAX_BYTES) null else JSONObject(String(bytes, Charsets.UTF_8))
        }.getOrNull()?.takeIf { it.optString("kind") == KIND && it.optInt("version") in 1..VERSION } ?: return null
        // Primeiro lê tudo, depois muda: um arquivo cortado no meio não deixa metade de cada coisa.
        val favorites: List<MissingTrack>
        val folders: Set<String>
        val playlists: List<UserStore.Restored>
        val made = ArrayList<File>()
        try {
            favorites = UserStore.unpack(root.getJSONArray("favorites"))
            folders = root.getJSONArray("folders").let { a -> List(a.length()) { a.getString(it) }.toSet() }
            playlists = root.getJSONArray("playlists").let { a ->
                List(a.length()) { i ->
                    val p = a.getJSONObject(i)
                    val cover = p.optString("cover").takeIf { it.isNotEmpty() }?.let { cover(context, it, i) }?.also(made::add)
                    UserStore.Restored(p.getString("name"), p.optBoolean("starred"), cover?.path, UserStore.unpack(p.getJSONArray("tracks")))
                }
            }
            if (!settings(context, root.getJSONObject("settings"))) throw IllegalArgumentException()
        } catch (_: Exception) {
            made.forEach { it.delete() }
            return null
        }
        UserStore.restore(favorites, folders, playlists, LibraryRepository.everything())
        val used = UserStore.data.value.playlists.mapNotNull { it.cover }.toSet()
        made.filter { it.path !in used }.forEach { it.delete() }
        return Restored(playlists.size, favorites.size)
    }

    private fun java.io.InputStream.readNBytesUpTo(limit: Int): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val part = ByteArray(64 * 1024)
        while (out.size() < limit) {
            val n = read(part)
            if (n < 0) break
            out.write(part, 0, n)
        }
        return out.toByteArray()
    }

    private fun cover(context: Context, text: String, index: Int): File? {
        val bytes = Base64.decode(text, Base64.DEFAULT)
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, size)
        if (size.outWidth <= 0 || bytes.size > MAX_COVER) return null
        return File(File(context.filesDir, COVERS).apply { mkdirs() }, "cover_${System.currentTimeMillis()}_$index.jpg").apply { writeBytes(bytes) }
    }

    /** Troca os ajustes pelos do backup. Um valor de tipo errado derrubaria o app na abertura: aí volta ao que era. */
    private fun settings(context: Context, from: JSONObject): Boolean {
        LumeSettings.flushLabs()
        fun prefs(file: String) = context.getSharedPreferences(file, Context.MODE_PRIVATE)
        val before = files.keys.associateWith { prefs(it).all.toMap() }
        fun fill(file: String, fill: SharedPreferences.Editor.() -> Unit) = prefs(file).edit().apply {
            before.getValue(file).keys.filter { travels(file, it) }.forEach(::remove)
            fill()
        }.commit()
        return try {
            for (file in files.keys) {
                val all = from.optJSONObject(file) ?: continue
                fill(file) { all.keys().asSequence().filter { travels(file, it) }.forEach { unpack(it, all.getJSONArray(it)) } }
            }
            miniKeys.forEach { prefs("lume_mini").getBoolean(it, false) }
            prefs("lume_folder_sort").all.forEach { (key, value) -> require(if (key.startsWith("desc:")) value is Boolean else value is String) }
            LumeSettings.reload(context)
            LibraryRepository.refilter()
            true
        } catch (_: Exception) {
            for ((file, all) in before) fill(file) { all.filterKeys { travels(file, it) }.forEach { (key, value) -> value?.let(::pack)?.let { unpack(key, it) } } }
            LumeSettings.reload(context)
            false
        }
    }
}
