package com.jonatas.lume_mini

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import com.jonatas.lume.data.LibraryRepository
import com.jonatas.lume.data.LibraryState
import com.jonatas.lume.data.UserStore
import com.jonatas.lume.lyrics.LyricsRepository
import com.jonatas.lume.playback.Playback
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executor

/** Mover, copiar e excluir o arquivo de uma música. O próprio Android pede a confirmação. */
class FileMover(private val activity: Activity, private val worker: Executor) {
    /** A pergunta que está na tela: quem espera a resposta e o que fazer se for sim. */
    private var asking: Pair<MethodChannel.Result, () -> Unit>? = null

    /** Só as cópias feitas aqui podem ser desfeitas. */
    private val copies = HashSet<Long>()

    /** Para onde a faixa pode ir. Ler fora da thread principal. */
    fun places(id: Long, brief: Boolean): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 30) return mapOf("problem" to "Mover arquivos precisa do Android 11 ou mais novo.")
        val place = AudioFiles.place(activity, id) ?: return mapOf("problem" to "Não achei mais esse arquivo.")
        val library = (LibraryRepository.state.value as? LibraryState.Ready)?.library
        val anywhere = AudioFiles.anywhere()
        val used = if (brief) emptyList() else library?.folders.orEmpty().map { AudioFiles.split(it.path).let { (root, to) -> AudioFiles.join(root, to) } }.filter { it.isNotEmpty() }
        return mapOf(
            "now" to place.folder,
            "folders" to if (brief) emptyList() else (used + AudioFiles.folders(activity)).distinctBy { it.lowercase() },
            "anywhere" to anywhere,
            "canReturn" to (anywhere || AudioFiles.accepts(place.relative)),
            "whatsapp" to place.relative.contains("WhatsApp", ignoreCase = true),
        )
    }

    fun move(id: Long, to: String, result: MethodChannel.Result) = worker.execute {
        try {
            moved(id, AudioFiles.move(activity, id, to), result)
        } catch (_: SecurityException) {
            activity.runOnUiThread { ask(id, to, result) }
        } catch (e: Exception) {
            answer(result, e)
        }
    }

    private fun ask(id: Long, to: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 30 || asking != null) return result.error("lume", "O Android não deixou mover o arquivo.", null)
        confirm(result, { MediaStore.createWriteRequest(activity.contentResolver, listOf(AudioFiles.uri(id))) }) {
            worker.execute {
                runCatching { AudioFiles.move(activity, id, to) }.fold({ moved(id, it, result) }, { answer(result, it) })
            }
        }
    }

    /** Se a faixa trocou de número, playlists, favoritas, contagens, letra e fila vão com ela. */
    private fun moved(old: Long, new: Long, result: MethodChannel.Result) = activity.runOnUiThread {
        if (new != old) {
            UserStore.renumber(old, new)
            LyricsRepository.shift(old).takeIf { it != 0L }?.let { LyricsRepository.setShift(activity, new, it) }
            Playback.renumber(old, new, AudioFiles.uri(new))
        }
        result.success(new)
    }

    /** A tela do Android onde se liga o "Acesso a todos os arquivos". */
    fun openAccess() {
        if (Build.VERSION.SDK_INT < 30) return
        runCatching {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:${activity.packageName}")))
        }.onFailure { runCatching { activity.startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)) } }
    }

    /** Apaga o arquivo do aparelho. Quem apaga é o Android, depois do sim; aqui a faixa só sai de onde estava. */
    fun delete(id: Long, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 30) return result.error("lume", "Excluir arquivos precisa do Android 11 ou mais novo.", null)
        if (asking != null) return result.error("lume", "O Android ainda espera outra resposta.", null)
        confirm(result, { MediaStore.createDeleteRequest(activity.contentResolver, listOf(AudioFiles.uri(id))) }) {
            Playback.removeEverywhere(id)
            val data = UserStore.data.value
            if (id in data.favorites) UserStore.toggleFavorite(id)
            data.playlists.filter { id in it.trackIds }.forEach { UserStore.removeFromPlaylist(it.id, id) }
            result.success(null)
        }
    }

    private fun confirm(result: MethodChannel.Result, request: () -> PendingIntent, yes: () -> Unit) {
        asking = result to yes
        try {
            activity.startIntentSenderForResult(request().intentSender, ASK, null, 0, 0, 0)
        } catch (e: Exception) {
            asking = null
            answer(result, e)
        }
    }

    fun onAnswer(request: Int, code: Int): Boolean {
        if (request != ASK) return false
        val (result, yes) = asking ?: return true
        asking = null
        if (code != Activity.RESULT_OK) result.error("desistiu", null, null)
        else yes()
        return true
    }

    fun copy(id: Long, to: String, result: MethodChannel.Result) = worker.execute {
        val made = runCatching { AudioFiles.copy(activity, id, to) }
        activity.runOnUiThread {
            made.onSuccess {
                copies += it
                result.success(it)
            }.onFailure {
                if (it is AudioFiles.NeedsAccess) result.error("acesso", null, null)
                else result.error("lume", (it as? AudioFiles.Refused)?.message ?: "Não consegui copiar o arquivo.", null)
            }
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
        else if (error is AudioFiles.NeedsAccess) result.error("acesso", null, null)
        else result.error("lume", (error as? AudioFiles.Refused)?.message ?: "O Android não deixou mexer no arquivo.", error.message)
    }

    private companion object {
        const val ASK = 75
    }
}
