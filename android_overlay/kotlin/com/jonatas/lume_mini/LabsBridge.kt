package com.jonatas.lume_mini

import android.content.Context
import android.os.Build
import com.jonatas.lume.data.EqCurve
import com.jonatas.lume.data.EqPresets
import com.jonatas.lume.data.HeadphoneDb
import com.jonatas.lume.data.LabsConfig
import com.jonatas.lume.data.LumeSettings
import com.jonatas.lume.data.SavedEq
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Os ajustes do Labs para a tela do Flutter. Quem aplica no som é o PlaybackService do Lume, que escuta o LumeSettings. */
class LabsBridge(private val context: Context, messenger: BinaryMessenger) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val calls = MethodChannel(messenger, "lume/labs")
    private val states = EventChannel(messenger, "lume/labs/state")
    private var watching: Job? = null

    init {
        calls.setMethodCallHandler(::handle)
        states.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                watching?.cancel()
                // O que não muda vai uma vez só.
                sink.success(mapOf("sdk" to Build.VERSION.SDK_INT, "presets" to EqPresets.all.map { (name, curve) -> mapOf("name" to name, "gains" to numbers(curve)) }))
                watching = scope.launch {
                    launch {
                        combine(LumeSettings.labs, LumeSettings.playback) { _, _ -> now() }
                            .collect { sink.success(mapOf("labs" to it)) }
                    }
                    launch {
                        LumeSettings.myEqs.collect { sink.success(mapOf("saved" to pack(it))) }
                    }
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
        scope.cancel()
    }

    @Suppress("UNCHECKED_CAST")
    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "set" -> {
                val changes = call.arguments as Map<String, Any?>
                LumeSettings.updateLabs { merge(it, changes) }
                (changes["bitPerfect"] as? Boolean)?.let { on -> LumeSettings.updatePlayback { it.copy(bitPerfect = on) } }
                result.success(now())
            }
            "saved" -> {
                val items = (call.arguments as List<Map<String, Any?>>).map { SavedEq(it["name"] as String, floats(it["gains"])!!) }
                LumeSettings.setMyEqs(items.filter { it.gains.size == EqCurve.SIZE })
                result.success(null)
            }
            "phones" -> scope.launch {
                val all = HeadphoneDb.load(context)
                val query = call.argument<String>("query").orEmpty()
                val found = withContext(Dispatchers.Default) { HeadphoneDb.search(all, query) }
                val typical = if (query.isBlank()) all.filter { it.typical } else emptyList()
                result.success((typical + found).map { mapOf("name" to it.name, "type" to it.type, "source" to it.source) })
            }
            // Sem "mine", o perfil sai.
            "phone" -> scope.launch {
                val mine = call.argument<String>("mine").orEmpty()
                val target = call.argument<String>("target").orEmpty()
                val all = HeadphoneDb.load(context)
                val entry = HeadphoneDb.find(all, mine)
                if (entry != null) {
                    val gains = HeadphoneDb.gains(entry, HeadphoneDb.find(all, target), 100)
                    LumeSettings.updateLabs { it.copy(hpMine = mine, hpTarget = target, hpAmount = 100, hpGains = gains) }
                } else if (mine.isEmpty()) {
                    LumeSettings.updateLabs { it.copy(hpMine = "", hpTarget = "", hpGains = EqCurve.flat) }
                }
                result.success(entry != null || mine.isEmpty())
            }
            else -> result.notImplemented()
        }
    }

    private fun now() = pack(LumeSettings.labs.value) + ("bitPerfect" to LumeSettings.playback.value.bitPerfect)

    private fun numbers(gains: List<Float>) = DoubleArray(gains.size) { gains[it].toDouble() }

    private fun floats(value: Any?): List<Float>? = when (value) {
        is DoubleArray -> value.map { it.toFloat() }
        is List<*> -> value.map { (it as Number).toFloat() }
        else -> null
    }

    private fun pack(items: List<SavedEq>) = items.map { mapOf("name" to it.name, "gains" to numbers(it.gains)) }

    private fun pack(c: LabsConfig): Map<String, Any?> = mapOf(
        "eqEnabled" to c.eqEnabled, "eqLocked" to c.eqLocked, "preset" to c.preset, "curve" to numbers(c.curve), "bass" to c.bass,
        "skipSilence" to c.skipSilence, "speed" to c.speed, "keepPitch" to c.keepPitch, "reverb" to c.reverb, "wide" to c.wide, "spin" to c.spin,
        "reverbSize" to c.reverbSize, "reverbDamp" to c.reverbDamp, "reverbPreDelay" to c.reverbPreDelay, "reverbType" to c.reverbType,
        "spinSpeed" to c.spinSpeed, "spinDepth" to c.spinDepth, "crossfeed" to c.crossfeed,
        "night" to c.night, "width" to c.width, "karaoke" to c.karaoke,
        "echo" to c.echo, "echoTime" to c.echoTime, "echoFeedback" to c.echoFeedback,
        "chorus" to c.chorus, "exciter" to c.exciter, "deEsser" to c.deEsser, "toneBass" to c.toneBass, "toneTreble" to c.toneTreble,
        "hpMine" to c.hpMine, "hpTarget" to c.hpTarget, "hpAmount" to c.hpAmount,
    )

    /** Só o que veio muda; o resto fica como está. */
    private fun merge(c: LabsConfig, m: Map<String, Any?>): LabsConfig {
        fun n(key: String, now: Int) = (m[key] as? Number)?.toInt() ?: now
        fun on(key: String, now: Boolean) = m[key] as? Boolean ?: now
        fun text(key: String, now: String) = m[key] as? String ?: now
        return c.copy(
            eqEnabled = on("eqEnabled", c.eqEnabled), eqLocked = on("eqLocked", c.eqLocked), preset = text("preset", c.preset),
            curve = floats(m["curve"])?.takeIf { it.size == EqCurve.SIZE } ?: c.curve, bass = n("bass", c.bass),
            skipSilence = on("skipSilence", c.skipSilence), speed = n("speed", c.speed).coerceIn(50, 200), keepPitch = on("keepPitch", c.keepPitch),
            reverb = n("reverb", c.reverb), wide = n("wide", c.wide), spin = on("spin", c.spin),
            reverbSize = n("reverbSize", c.reverbSize), reverbDamp = n("reverbDamp", c.reverbDamp), reverbPreDelay = n("reverbPreDelay", c.reverbPreDelay),
            reverbType = n("reverbType", c.reverbType), spinSpeed = n("spinSpeed", c.spinSpeed), spinDepth = n("spinDepth", c.spinDepth),
            crossfeed = n("crossfeed", c.crossfeed), night = n("night", c.night), width = n("width", c.width),
            karaoke = on("karaoke", c.karaoke), echo = n("echo", c.echo), echoTime = n("echoTime", c.echoTime), echoFeedback = n("echoFeedback", c.echoFeedback),
            chorus = n("chorus", c.chorus), exciter = n("exciter", c.exciter), deEsser = n("deEsser", c.deEsser),
            toneBass = n("toneBass", c.toneBass), toneTreble = n("toneTreble", c.toneTreble),
        )
    }
}
