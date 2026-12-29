package com.jonatas.lume_mini

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.jonatas.lume.data.AlbumRule
import com.jonatas.lume.data.Backup
import com.jonatas.lume.data.LibraryRepository
import com.jonatas.lume.data.LumeSettings
import com.jonatas.lume.playback.ReplayGain
import com.jonatas.lume.data.NormalizeMode
import com.jonatas.lume.data.LibraryState
import com.jonatas.lume.data.LumeTab
import com.jonatas.lume.data.PlaybackConfig
import com.jonatas.lume.data.TabsConfig
import com.jonatas.lume.lyrics.LyricsRepository
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** A tela Ajustes do Flutter. Quem guarda é o LumeSettings; o Labs mostra e muda os mesmos valores por aqui. */
class SettingsBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val calls = MethodChannel(messenger, "lume/settings")
    private val states = EventChannel(messenger, "lume/settings/state")
    private val prefs = activity.getSharedPreferences("lume_mini", Activity.MODE_PRIVATE)
    private var watching: Job? = null
    private var picking: MethodChannel.Result? = null

    init {
        calls.setMethodCallHandler(::handle)
        states.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                watching?.cancel()
                watching = scope.launch {
                    combine(LumeSettings.tabs, LumeSettings.appearance, LumeSettings.playback, LumeSettings.library) { _, _, _, _ -> now() }
                        .distinctUntilChanged().collect { sink.success(it) }
                }
            }

            override fun onCancel(arguments: Any?) {
                watching?.cancel()
            }
        })
    }

    fun close() {
        calls.setMethodCallHandler(null)
        states.setStreamHandler(null)
        picking?.success(null)
        picking = null
        scope.cancel()
    }

    private fun now(): Map<String, Any> {
        val tabs = LumeSettings.tabs.value
        val play = LumeSettings.playback.value
        val library = LumeSettings.library.value
        return mapOf(
            "tabs" to tabs.order.map { it.key }, "hiddenTabs" to tabs.hidden.map { it.key },
            "animations" to LumeSettings.appearance.value.animations,
            "shortSeconds" to library.shortSeconds, "merge" to library.merge.map { it.key }, "folderArt" to library.folderArt,
            "fadeIn" to play.fadeIn, "fadeOut" to play.fadeOut, "timerFinish" to play.timerFinish,
            "showPhone" to play.showPhone, "showFile" to play.showFile, "system" to play.systemDecoder, "pauseAtZero" to play.pauseAtZero, "normalize" to play.normalize.key,
            "lastBackup" to prefs.getLong(LAST_BACKUP, 0L),
        )
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "set" -> {
                @Suppress("UNCHECKED_CAST")
                change(call.arguments as Map<String, Any?>)
                result.success(now())
            }
            "folders" -> scope.launch { result.success(withContext(Dispatchers.Default) { folders() }) }
            "hideFolder" -> scope.launch {
                withContext(Dispatchers.Default) { LibraryRepository.hideFolder(call.argument<String>("path")!!, call.argument<Boolean>("hide")!!) }
                result.success(folders())
            }
            // Pode ter chegado imagem na pasta de quem estava sem capa.
            "look" -> scope.launch {
                withContext(Dispatchers.IO) {
                    ArtSource.forgetFolders()
                    covers.listFiles()?.filter { it.length() == 0L }?.forEach { it.delete() }
                }
                result.success(null)
            }
            "space" -> scope.launch { result.success(space()) }
            "clear" -> scope.launch {
                withContext(Dispatchers.IO) {
                    // As duas pastas só têm o que o app refaz ou busca de novo; música nenhuma passa por aqui.
                    if (call.argument<String>("what") == "covers") covers.listFiles()?.forEach { it.delete() } else LyricsRepository.clearSaved(activity)
                }
                result.success(space())
            }
            // Quanto a normalização mexe nesta música; nulo se o arquivo não diz.
            "gain" -> scope.launch {
                result.success(withContext(Dispatchers.IO) {
                    val track = (LibraryRepository.state.value as? LibraryState.Ready)?.library?.byId?.get(call.argument<Number>("id")!!.toLong())
                    track?.let { ReplayGain.decibels(activity, it.uri, LumeSettings.playback.value.normalize)?.toDouble() }
                })
            }
            "version" -> result.success(activity.packageManager.getPackageInfo(activity.packageName, 0).versionName)
            "github" -> result.success(runCatching { activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(GITHUB))) }.isSuccess)
            "backup" -> pick(BACKUP, result, Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/json")
                .putExtra(Intent.EXTRA_TITLE, "Lume ${SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(Date())}.json"))
            "restore" -> pick(RESTORE, result, Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"))
            else -> result.notImplemented()
        }
    }

    private fun change(m: Map<String, Any?>) {
        fun on(key: String, now: Boolean) = m[key] as? Boolean ?: now
        fun n(key: String, now: Int) = (m[key] as? Number)?.toInt() ?: now
        fun keys(key: String) = (m[key] as? List<*>)?.filterIsInstance<String>()
        if ("tabs" in m || "hiddenTabs" in m) LumeSettings.updateTabs {
            TabsConfig(
                keys("tabs")?.let(TabsConfig::of) ?: it.order,
                // Faixas é a tela inicial e não sai da barra.
                keys("hiddenTabs")?.mapNotNull(LumeTab::fromKey)?.toSet()?.minus(LumeTab.Inicio) ?: it.hidden,
            )
        }
        if ("animations" in m) LumeSettings.updateAppearance { it.copy(animations = on("animations", it.animations)) }
        if (listOf("shortSeconds", "merge", "folderArt").any(m::containsKey)) LumeSettings.updateLibrary {
            it.copy(
                shortSeconds = n("shortSeconds", it.shortSeconds).coerceIn(0, 120),
                merge = keys("merge")?.mapNotNull(AlbumRule::fromKey)?.toSet() ?: it.merge,
                folderArt = on("folderArt", it.folderArt),
            )
        }
        if (listOf("fadeIn", "fadeOut", "timerFinish", "showPhone", "showFile", "system", "pauseAtZero", "normalize").any(m::containsKey)) LumeSettings.updatePlayback {
            it.copy(
                fadeIn = n("fadeIn", it.fadeIn).coerceIn(0, PlaybackConfig.MAX_FADE), fadeOut = n("fadeOut", it.fadeOut).coerceIn(0, PlaybackConfig.MAX_FADE),
                timerFinish = on("timerFinish", it.timerFinish), showPhone = on("showPhone", it.showPhone), showFile = on("showFile", it.showFile),
                systemDecoder = on("system", it.systemDecoder), pauseAtZero = on("pauseAtZero", it.pauseAtZero),
                normalize = (m["normalize"] as? String)?.let(NormalizeMode::fromKey) ?: it.normalize,
            )
        }
    }

    private fun folders() = LibraryRepository.folderChoices().map { mapOf("path" to it.path, "name" to it.name, "count" to it.count, "hidden" to it.hidden) }

    private val covers get() = File(activity.cacheDir, "capas")

    private suspend fun space() = withContext(Dispatchers.IO) {
        mapOf("covers" to (covers.listFiles()?.sumOf { it.length() } ?: 0L), "lyrics" to LyricsRepository.savedBytes(activity))
    }

    private fun pick(code: Int, result: MethodChannel.Result, intent: Intent) {
        picking?.success(null)
        picking = result
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, code)
        } catch (_: android.content.ActivityNotFoundException) {
            picking = null
            result.error("lume", "O Android não abriu o seletor de arquivos.", null)
        }
    }

    /** Nulo se a pessoa desistiu; falso ou o motivo, se não deu. */
    fun onPicked(requestCode: Int, data: Intent?): Boolean {
        if (requestCode != BACKUP && requestCode != RESTORE) return false
        val result = picking ?: return true
        picking = null
        val uri = data?.data
        if (uri == null) {
            result.success(null)
            return true
        }
        scope.launch {
            if (requestCode == BACKUP) {
                val ok = withContext(Dispatchers.IO) { Backup.write(activity, uri) }
                if (ok) prefs.edit().putLong(LAST_BACKUP, System.currentTimeMillis()).apply()
                result.success(mapOf("ok" to ok, "state" to now()))
            } else {
                val back = withContext(Dispatchers.IO) { Backup.read(activity, uri) }
                result.success(mapOf("ok" to (back != null), "playlists" to back?.playlists, "favorites" to back?.favorites, "state" to now()))
            }
        }
        return true
    }

    private companion object {
        const val BACKUP = 84
        const val RESTORE = 85
        const val LAST_BACKUP = "last_backup"
        const val GITHUB = "https://github.com/ionatasr0/Lume-Player"
    }
}
