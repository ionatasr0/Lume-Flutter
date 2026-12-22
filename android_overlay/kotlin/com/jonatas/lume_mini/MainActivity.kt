package com.jonatas.lume_mini

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import com.interbus.ondaplayer.data.HomeSort
import com.interbus.ondaplayer.data.LibraryRepository
import com.interbus.ondaplayer.data.LibraryState
import com.interbus.ondaplayer.data.OndaSettings
import com.interbus.ondaplayer.data.ThemeChoice
import com.interbus.ondaplayer.data.UserStore
import com.interbus.ondaplayer.data.lossless
import com.interbus.ondaplayer.data.sortKey
import com.interbus.ondaplayer.playback.OutputRoute
import com.interbus.ondaplayer.playback.Playback
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.text.Normalizer
import java.util.Locale
import java.util.concurrent.Executors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** A ponte entre o Flutter e o Android: músicas, capas, detalhes do arquivo e saída de som. */
class MainActivity : FlutterActivity() {
    // Prioridade baixa: carregar capa nunca passa na frente do som.
    private val worker = Executors.newFixedThreadPool(2) { job ->
        Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
            job.run()
        }, "lume-capas")
    }
    private val prefs by lazy { getSharedPreferences("lume_mini", MODE_PRIVATE) }
    private val main = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var bridge: PlayerBridge? = null
    private var pending: MethodChannel.Result? = null
    private val accents = Regex("\\p{M}+")

    override fun onCreate(savedInstanceState: Bundle?) {
        BlackBox.install(applicationContext)
        OndaSettings.init(this)
        UserStore.init(this)
        OutputRoute.init(this)
        super.onCreate(savedInstanceState)
        // Pede a taxa mais alta da tela, na mesma resolução.
        val mode = window.decorView.display?.mode ?: @Suppress("DEPRECATION") windowManager.defaultDisplay.mode
        @Suppress("DEPRECATION")
        val best = windowManager.defaultDisplay.supportedModes
            .filter { it.physicalWidth == mode.physicalWidth && it.physicalHeight == mode.physicalHeight }
            .maxByOrNull { it.refreshRate }
        if (best != null) window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = PlayerBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lume/library").setMethodCallHandler { call, result ->
            when (call.method) {
                "permission" -> askPermission(result)
                "songs" -> songs(result)
                "art" -> {
                    val id = call.argument<Number>("id")!!.toLong()
                    val px = call.argument<Int>("px")!!
                    val modified = call.argument<Number>("modified")?.toLong() ?: 0L
                    background(result) { artBytes(id, px, modified) }
                }
                "backdrop" -> {
                    val id = call.argument<Number>("id")!!.toLong()
                    background(result) { Backdrop.of(this, id) }
                }
                "look" -> result.success(look())
                "setLook" -> {
                    setLook(call)
                    result.success(null)
                }
                "report" -> background(result) { BlackBox.report(applicationContext) }
                "looseScroll" -> result.success(prefs.getBoolean("loose_scroll", false))
                "setLooseScroll" -> {
                    prefs.edit().putBoolean("loose_scroll", call.argument<Boolean>("on") == true).apply()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            val value = runCatching(work)
            main.post {
                value.fold(
                    { result.success(it) },
                    { result.error("lume", it.message, null) },
                )
            }
        }
    }

    private val readPermission: String
        get() = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO else Manifest.permission.READ_EXTERNAL_STORAGE

    private fun askPermission(result: MethodChannel.Result) {
        if (checkSelfPermission(readPermission) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        pending?.success(false)
        pending = result
        val wanted = if (Build.VERSION.SDK_INT >= 33) {
            arrayOf(readPermission, Manifest.permission.POST_NOTIFICATIONS)
        } else {
            arrayOf(readPermission)
        }
        requestPermissions(wanted, 71)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 71) return
        pending?.success(checkSelfPermission(readPermission) == PackageManager.PERMISSION_GRANTED)
        pending = null
    }

    /** A biblioteca do Lume: inclui WMA e APE, que o Android nem sempre reconhece. */
    private fun songs(result: MethodChannel.Result) {
        val before = LibraryRepository.state.value
        LibraryRepository.start(this, true)
        scope.launch {
            val ready = LibraryRepository.state.first { it is LibraryState.Ready && it !== before } as LibraryState.Ready
            result.success(
                withContext(Dispatchers.Default) {
                    ready.library.tracks.sortedBy { it.title.sortKey() }.map {
                        mapOf(
                            "id" to it.id, "title" to it.title, "artist" to it.artist, "album" to it.album, "albumId" to it.albumId,
                            "durationMs" to it.durationMs, "format" to it.format,
                            // Um .m4a pode ser AAC ou ALAC: até o motor abrir, vale o nome do arquivo.
                            "m4a" to (it.format == "AAC" && ("mp4" in it.mimeType || "m4a" in it.mimeType)), "lossless" to it.lossless,
                            "added" to it.dateAdded, "year" to it.year, "folder" to it.folderPath, "folderName" to it.folderName,
                            "words" to "${it.title} ${it.artist} ${it.album}".fold(),
                            // Trocar a capa muda o tamanho do arquivo: serve para saber que a miniatura guardada ficou velha.
                            "modified" to (it.dateAdded xor it.sizeBytes), "uri" to it.uri.toString(),
                        )
                    }
                },
            )
        }
    }

    /** Sem acento e em minúsculas, para a busca não refazer isso a cada letra digitada. */
    private fun String.fold(): String =
        Normalizer.normalize(lowercase(Locale.ROOT), Normalizer.Form.NFD).replace(accents, "")

    override fun onStop() {
        super.onStop()
        OndaSettings.flushLabs()
    }

    override fun onDestroy() {
        bridge?.close()
        scope.cancel()
        if (!isChangingConfigurations) Playback.release()
        super.onDestroy()
    }

    /** Miniaturas ficam guardadas em disco; arquivo vazio quer dizer "não tem capa". */
    private fun artBytes(id: Long, px: Int, modified: Long): ByteArray? {
        if (px > 400) return ArtSource.decode(this, id, px)?.let(::jpeg)
        val file = File(File(cacheDir, "capas").apply { mkdirs() }, "m_${id}_${modified}_$px.jpg")
        if (file.exists()) return file.readBytes().takeIf { it.isNotEmpty() }
        val bytes = ArtSource.decode(this, id, px)?.let(::jpeg)
        runCatching {
            val part = File(file.path + ".${Process.myTid()}")
            part.writeBytes(bytes ?: ByteArray(0))
            part.renameTo(file)
        }
        return bytes
    }

    private fun jpeg(bitmap: Bitmap): ByteArray {
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
        return out.toByteArray()
    }

    /** As escolhas de aparência ficam no mesmo lugar e com as mesmas chaves do Lume. */
    private fun look(): Map<String, Any> = OndaSettings.appearance.value.let {
        mapOf(
            "theme" to it.theme.key, "accent" to it.accent, "cols" to it.trackCols,
            "sort" to it.homeSort.key, "desc" to it.homeSortDesc,
        )
    }

    private fun setLook(call: MethodCall) = OndaSettings.updateAppearance { now ->
        now.copy(
            theme = ThemeChoice.entries.first { it.key == call.argument<String>("theme") },
            accent = call.argument<Number>("accent")!!.toInt(),
            trackCols = call.argument<Int>("cols")!!,
            homeSort = HomeSort.fromKey(call.argument<String>("sort")),
            homeSortDesc = call.argument<Boolean>("desc") == true,
        )
    }
}
