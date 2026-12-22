package com.jonatas.lume_mini

import android.app.Activity
import android.os.Build
import android.provider.MediaStore
import com.interbus.ondaplayer.data.LibraryRepository
import com.interbus.ondaplayer.data.LibraryState
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executor

/** "Mover de pasta" no player. O próprio Android pede a confirmação quando o arquivo é de outro app. */
class FileMover(private val activity: Activity, private val worker: Executor) {
    private var asking: Triple<Long, String, MethodChannel.Result>? = null

    /** Só as cópias feitas aqui podem ser desfeitas. */
    private val copies = HashSet<Long>()

    /** Para onde a faixa pode ir. Ler fora da thread principal. */
    fun places(id: Long): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 30) return mapOf("problem" to "Mover arquivos precisa do Android 11 ou mais novo.")
        val place = AudioFiles.place(activity, id) ?: return mapOf("problem" to "Não achei mais esse arquivo.")
        val library = (LibraryRepository.state.value as? LibraryState.Ready)?.library
        val all = library?.folders.orEmpty().mapNotNull { folder ->
            val path = if (folder.path.startsWith("/storage/")) folder.path else "/storage/emulated/0${folder.path}"
            path.takeIf { it.startsWith("${place.root}/") }?.removePrefix(place.root)?.trim('/')
        }
        return mapOf(
            "now" to place.relative,
            "folders" to (all.filter(AudioFiles::accepts) + "Music").distinctBy { it.lowercase() },
            "canReturn" to AudioFiles.accepts(place.relative),
            "whatsapp" to place.relative.contains("WhatsApp", ignoreCase = true),
        )
    }

    fun move(id: Long, to: String, result: MethodChannel.Result) = worker.execute {
        try {
            AudioFiles.move(activity, id, to)
            answer(result, null)
        } catch (_: SecurityException) {
            activity.runOnUiThread { ask(id, to, result) }
        } catch (e: Exception) {
            answer(result, e)
        }
    }

    private fun ask(id: Long, to: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 30 || asking != null) return result.error("lume", "O Android não deixou mover o arquivo.", null)
        asking = Triple(id, to, result)
        try {
            val request = MediaStore.createWriteRequest(activity.contentResolver, listOf(AudioFiles.uri(id)))
            activity.startIntentSenderForResult(request.intentSender, ASK, null, 0, 0, 0)
        } catch (e: Exception) {
            asking = null
            answer(result, e)
        }
    }

    fun onAnswer(request: Int, code: Int): Boolean {
        if (request != ASK) return false
        val (id, to, result) = asking ?: return true
        asking = null
        if (code != Activity.RESULT_OK) result.error("desistiu", null, null)
        else worker.execute { answer(result, runCatching { AudioFiles.move(activity, id, to) }.exceptionOrNull()) }
        return true
    }

    fun copy(id: Long, to: String, result: MethodChannel.Result) = worker.execute {
        val made = runCatching { AudioFiles.copy(activity, id, to) }
        activity.runOnUiThread {
            made.onSuccess {
                copies += it
                result.success(it)
            }.onFailure { result.error("lume", (it as? AudioFiles.Refused)?.message ?: "Não consegui copiar o arquivo.", null) }
        }
    }

    fun undoCopy(id: Long, result: MethodChannel.Result) {
        if (!copies.remove(id)) return result.error("lume", "Essa cópia não foi feita agora.", null)
        worker.execute {
            answer(result, runCatching { check(activity.contentResolver.delete(AudioFiles.uri(id), null, null) > 0) }.exceptionOrNull())
        }
    }

    private fun answer(result: MethodChannel.Result, error: Throwable?) = activity.runOnUiThread {
        if (error == null) result.success(null)
        else result.error("lume", (error as? AudioFiles.Refused)?.message ?: "O Android não deixou mexer no arquivo.", error.message)
    }

    private companion object {
        const val ASK = 75
    }
}
