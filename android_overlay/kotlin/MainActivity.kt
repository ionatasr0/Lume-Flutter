package com.jonatas.lume_mini

import android.Manifest
import android.content.ContentUris
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.MediaStore
import android.util.Size
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/** A ponte entre o Flutter e o Android: músicas, capas, detalhes do arquivo e saída de som. */
class MainActivity : AudioServiceActivity() {
    // Prioridade baixa: carregar capa nunca passa na frente do som.
    private val worker = Executors.newFixedThreadPool(2) { job ->
        Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
            job.run()
        }, "lume-capas")
    }
    private val prefs by lazy { getSharedPreferences("lume_mini", MODE_PRIVATE) }
    private val main = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        BlackBox.install(applicationContext)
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lume/library").setMethodCallHandler { call, result ->
            when (call.method) {
                "permission" -> askPermission(result)
                "songs" -> background(result) { songs() }
                "art" -> {
                    val id = call.argument<Number>("id")!!.toLong()
                    val albumId = call.argument<Number>("albumId")!!.toLong()
                    val px = call.argument<Int>("px")!!
                    val modified = call.argument<Number>("modified")?.toLong() ?: 0L
                    background(result) { artBytes(id, albumId, px, modified) }
                }
                "color" -> {
                    val id = call.argument<Number>("id")!!.toLong()
                    val albumId = call.argument<Number>("albumId")!!.toLong()
                    background(result) { art(id, albumId, 64)?.let(::tint) }
                }
                "details" -> {
                    val id = call.argument<Number>("id")!!.toLong()
                    background(result) { details(id) }
                }
                "output" -> result.success(output())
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

    private fun songUri(id: Long): Uri = ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id)

    private fun songs(): List<Map<String, Any?>> {
        val columns = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.DATE_MODIFIED,
        )
        val out = ArrayList<Map<String, Any?>>()
        contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            columns,
            "${MediaStore.Audio.Media.IS_MUSIC} != 0",
            null,
            "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC",
        )?.use { c ->
            while (c.moveToNext()) {
                val id = c.getLong(0)
                out.add(
                    mapOf(
                        "id" to id,
                        "title" to c.getString(1),
                        "artist" to c.getString(2),
                        "albumId" to c.getLong(3),
                        "durationMs" to c.getLong(4),
                        "mime" to c.getString(5),
                        "modified" to c.getLong(6),
                        "uri" to songUri(id).toString(),
                    ),
                )
            }
        }
        return out
    }

    private fun art(id: Long, albumId: Long, px: Int): Bitmap? {
        if (Build.VERSION.SDK_INT >= 29) {
            return runCatching { contentResolver.loadThumbnail(songUri(id), Size(px, px), null) }.getOrNull()
        }
        val uri = ContentUris.withAppendedId(Uri.parse("content://media/external/audio/albumart"), albumId)
        return runCatching { contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it) } }.getOrNull()
    }

    /** Miniaturas ficam guardadas em disco; arquivo vazio quer dizer "não tem capa". */
    private fun artBytes(id: Long, albumId: Long, px: Int, modified: Long): ByteArray? {
        if (px > 200) return art(id, albumId, px)?.let(::jpeg)
        val file = File(File(cacheDir, "capas").apply { mkdirs() }, "${id}_${modified}_$px.jpg")
        if (file.exists()) return file.readBytes().takeIf { it.isNotEmpty() }
        val bytes = art(id, albumId, px)?.let(::jpeg)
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

    /** Cor média da capa, escurecida, pro fundo do player. */
    private fun tint(bitmap: Bitmap): Int {
        val one = Bitmap.createScaledBitmap(bitmap, 1, 1, true)
        val hsv = FloatArray(3)
        Color.colorToHSV(one.getPixel(0, 0), hsv)
        hsv[1] = (hsv[1] * 1.3f).coerceAtMost(0.75f)
        hsv[2] = hsv[2].coerceAtMost(0.24f)
        return Color.HSVToColor(hsv)
    }

    private fun details(id: Long): Map<String, Any?> {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(this, songUri(id))
            var rate: Int? = null
            var bits: Int? = null
            if (Build.VERSION.SDK_INT >= 31) {
                rate = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_SAMPLERATE)?.toIntOrNull()
                bits = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITS_PER_SAMPLE)?.toIntOrNull()
            }
            val bitrate = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITRATE)?.toIntOrNull()
            mapOf("rate" to rate, "bits" to bits, "bitrate" to bitrate)
        } finally {
            retriever.release()
        }
    }

    private fun output(): Map<String, String> {
        val manager = getSystemService(AUDIO_SERVICE) as AudioManager
        val devices = manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        devices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP }?.let {
            return mapOf("kind" to "bluetooth", "name" to it.productName.toString())
        }
        val wired = devices.any {
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES || it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_USB_HEADSET
        }
        return if (wired) mapOf("kind" to "wired", "name" to "Fone com fio") else mapOf("kind" to "speaker", "name" to "Alto-falante")
    }
}
