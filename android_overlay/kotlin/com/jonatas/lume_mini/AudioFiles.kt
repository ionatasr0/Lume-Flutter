package com.jonatas.lume_mini

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.storage.StorageManager
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit

/**
 * Guardar, copiar e mudar arquivos de música de pasta. Sem o "Acesso a todos os arquivos", só pelo
 * MediaStore: dentro de Music e parecidas, no mesmo armazenamento. Com ele, para qualquer pasta e entre a
 * memória e o cartão. No mesmo armazenamento a faixa mantém o número; entre armazenamentos ela ganha outro.
 *
 * As pastas vêm como "Music/Rock" na memória interna e "/storage/1A2B-3C4D/Music/Rock" no cartão.
 */
object AudioFiles {
    /** Onde entra o que chega de outros apps: a mesma pasta do Lume. */
    private const val RECEIVED = "Music/Lume Recebidas"

    /** O Android só aceita música dentro destas pastas. */
    private val allowed = setOf("music", "podcasts", "audiobooks", "recordings", "ringtones", "alarms", "notifications")

    private const val INTERNAL = "/storage/emulated/0"

    /** A pessoa ligou o "Acesso a todos os arquivos" para o Lume. */
    fun anywhere() = Build.VERSION.SDK_INT >= 30 && Environment.isExternalStorageManager()

    /** A raiz do armazenamento e o caminho dentro dela. */
    fun split(folder: String): Pair<String, String> {
        if (!folder.startsWith("/storage/") || folder.startsWith(INTERNAL)) return INTERNAL to folder.removePrefix(INTERNAL).trim('/')
        val card = folder.removePrefix("/storage/").substringBefore('/')
        return "/storage/$card" to folder.removePrefix("/storage/$card").trim('/')
    }

    fun join(root: String, relative: String) = if (root == INTERNAL) relative else "$root/$relative".trimEnd('/')

    /** Raízes montadas (memória interna e cartões) e o nome de cada uma no MediaStore. */
    private fun volumes(context: Context): Map<String, String> {
        val out = linkedMapOf(INTERNAL to MediaStore.VOLUME_EXTERNAL_PRIMARY)
        if (Build.VERSION.SDK_INT >= 30) {
            context.getSystemService(StorageManager::class.java).storageVolumes.forEach {
                val path = it.directory?.path
                val name = it.mediaStoreVolumeName
                if (!it.isPrimary && it.state == Environment.MEDIA_MOUNTED && path != null && name != null) out[path] = name
            }
        }
        return out
    }

    /**
     * Pastas que fazem sentido como destino, mesmo vazias: Music, Download e as de dentro delas, e as que a
     * pessoa criou no cartão. As que já têm música vêm da biblioteca.
     */
    fun folders(context: Context): List<String> {
        val out = ArrayList<String>()
        fun walk(root: String, relative: String, deep: Int) {
            if (out.size >= 300) return
            out += join(root, relative)
            if (deep > 0) inside(File(root, relative)).forEach { walk(root, "$relative/$it", deep - 1) }
        }
        for (root in volumes(context).keys) {
            walk(root, "Music", 2)
            if (!anywhere()) continue
            val top = inside(File(root))
            top.firstOrNull { it.equals("Download", ignoreCase = true) }?.let { walk(root, it, 1) }
            if (root != INTERNAL) top.filterNot { it.lowercase() in setOf("music", "download") }.forEach { walk(root, it, 1) }
        }
        return out
    }

    private fun inside(folder: File): List<String> = runCatching {
        folder.listFiles { f -> f.isDirectory && !f.name.startsWith(".") && f.name != "Android" && f.name != "LOST.DIR" }.orEmpty().map { it.name }.sorted()
    }.getOrDefault(emptyList())

    fun accepts(relative: String) = relative.substringBefore('/').lowercase() in allowed

    class Place(val name: String, val mime: String?, val relative: String, val volume: String, val file: File) {
        /** A raiz do armazenamento onde o arquivo mora (memória interna ou cartão). */
        val root: String get() = file.parent.orEmpty().removeSuffix(relative).trimEnd('/')
        val folder: String get() = join(root, relative)
    }

    @Suppress("DEPRECATION")
    fun place(context: Context, id: Long): Place? {
        if (Build.VERSION.SDK_INT < 29) return null
        val columns = arrayOf(
            MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.MIME_TYPE, MediaStore.MediaColumns.RELATIVE_PATH,
            MediaStore.MediaColumns.VOLUME_NAME, MediaStore.MediaColumns.DATA,
        )
        return context.contentResolver.query(uri(id), columns, null, null, null)?.use { c ->
            if (!c.moveToFirst()) null
            else Place(c.getString(0), c.getString(1), c.getString(2).orEmpty().trim('/'), c.getString(3), File(c.getString(4)))
        }
    }

    fun uri(id: Long): Uri = ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id)

    /** O que explicar para a pessoa, já em palavras. */
    class Refused(message: String) : Exception(message)

    /** Só dá com o "Acesso a todos os arquivos". */
    class NeedsAccess : Exception()

    private fun checkFree(place: Place, root: String, to: String) {
        if (".." in to.split('/')) throw Refused("Essa pasta não existe.")
        if (!File(root).exists()) throw Refused("O cartão SD não está no celular.")
        if (File("$root/$to", place.name).exists()) throw Refused("Já existe um arquivo com esse nome em ${to.substringAfterLast('/').ifEmpty { "lá" }}.")
    }

    /** Dá para mudar sem a permissão grande: pasta de música, no mesmo armazenamento. */
    fun simple(place: Place, folder: String): Boolean = split(folder).let { (root, to) -> root == place.root && accepts(to) }

    /** Devolve o número da faixa depois da mudança. Lança SecurityException se o Android ainda precisa perguntar para a pessoa. */
    fun move(context: Context, id: Long, folder: String): Long {
        val place = place(context, id) ?: throw Refused("Não achei mais esse arquivo.")
        val (root, to) = split(folder)
        checkFree(place, root, to)
        if (anywhere()) return moveAnywhere(context, id, place, File("$root/$to"), root)
        if (!simple(place, folder)) throw NeedsAccess()
        val changed = context.contentResolver.update(uri(id), ContentValues().apply { put(MediaStore.MediaColumns.RELATIVE_PATH, "$to/") }, null, null)
        if (changed <= 0) throw Refused("O Android não moveu o arquivo.")
        return id
    }

    private fun moveAnywhere(context: Context, id: Long, place: Place, folder: File, root: String): Long {
        val target = File(folder, place.name)
        ready(folder)
        if (root == place.root) {
            if (!place.file.renameTo(target)) throw Refused("O Android não moveu o arquivo.")
            // O MediaStore costuma acompanhar a mudança e manter o número; se não, o arquivo é lido de novo.
            return if (place(context, id)?.file == target) id else scan(context, target) ?: id
        }
        // Outro armazenamento: copia, confere e só então apaga o original.
        duplicate(place.file, target)
        val new = scan(context, target)
        if (new == null || !place.file.delete()) {
            discard(context, target)
            throw Refused("Não consegui terminar a mudança. A música continua onde estava.")
        }
        scan(context, place.file)
        return new
    }

    private fun ready(folder: File) {
        if (!folder.isDirectory && !folder.mkdirs()) throw Refused("Não consegui criar essa pasta.")
    }

    /** Copia para um arquivo provisório: se algo falhar no meio, não sobra música cortada com o nome certo. */
    private fun duplicate(from: File, target: File) {
        val part = File(target.parentFile, ".${target.name}.lume")
        try {
            if (target.parentFile!!.usableSpace < from.length() + (4 shl 20)) throw Refused("Não tem espaço para essa música lá.")
            from.inputStream().use { input ->
                FileOutputStream(part).use { output ->
                    input.copyTo(output, 256 * 1024)
                    output.fd.sync()
                }
            }
            if (part.length() != from.length() || !part.renameTo(target)) throw Refused("Não consegui copiar o arquivo inteiro.")
            target.setLastModified(from.lastModified())
        } catch (e: Exception) {
            part.delete()
            throw e as? Refused ?: Refused("Não consegui copiar o arquivo.")
        }
    }

    private fun discard(context: Context, file: File) {
        file.delete()
        scan(context, file)
    }

    /** O Android lê o arquivo e diz o número dele; nulo se não deu ou se o arquivo não existe mais. */
    private fun scan(context: Context, file: File): Long? {
        val answer = CompletableFuture<Uri?>()
        MediaScannerConnection.scanFile(context.applicationContext, arrayOf(file.path), null) { _, uri -> answer.complete(uri) }
        return runCatching { answer.get(20, TimeUnit.SECONDS)?.let(ContentUris::parseId) }.getOrNull()
    }

    fun copy(context: Context, id: Long, folder: String): Long {
        val place = place(context, id) ?: throw Refused("Não achei mais esse arquivo.")
        val (root, to) = split(folder)
        checkFree(place, root, to)
        if (anywhere()) {
            val target = File("$root/$to", place.name)
            ready(target.parentFile!!)
            duplicate(place.file, target)
            return scan(context, target) ?: run {
                discard(context, target)
                throw Refused("O Android não reconheceu a cópia.")
            }
        }
        if (!accepts(to)) throw NeedsAccess()
        val volume = volumes(context)[root] ?: throw Refused("O cartão SD não está no celular.")
        return write(context, uri(id), place.name, place.mime, to, volume)
    }

    /** Guarda na biblioteca um arquivo que veio de outro app. Android 10 ou mais novo. */
    fun import(context: Context, from: Uri, name: String, mime: String?): Long {
        if (Build.VERSION.SDK_INT < 29) throw Refused("Guardar arquivos de outros apps precisa do Android 10 ou mais novo.")
        return write(context, from, name, mime, RECEIVED, MediaStore.VOLUME_EXTERNAL_PRIMARY)
    }

    private fun write(context: Context, from: Uri, name: String, mime: String?, to: String, volume: String): Long {
        val resolver = context.contentResolver
        val ext = name.substringAfterLast('.', "").lowercase()
        // O tipo vem da extensão: se não combinasse, o Android trocaria o nome do arquivo.
        val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)?.takeIf { it.startsWith("audio/") }
            ?: mime?.takeIf { it.startsWith("audio/") && it != "audio/*" } ?: "audio/x-${ext.ifEmpty { "music" }}"
        val target = resolver.insert(
            MediaStore.Audio.Media.getContentUri(volume),
            ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, type)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "$to/")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            },
        ) ?: throw Refused("O Android não deixou criar o arquivo.")
        try {
            resolver.openInputStream(from)!!.use { input -> resolver.openOutputStream(target)!!.use { input.copyTo(it, 256 * 1024) } }
            resolver.update(target, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            runCatching { resolver.delete(target, null, null) }
            throw Refused("Não consegui copiar o arquivo. Veja se sobra espaço no celular.")
        }
        return ContentUris.parseId(target)
    }
}
