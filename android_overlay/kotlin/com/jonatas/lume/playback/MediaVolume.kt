package com.jonatas.lume.playback

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.os.Build
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.flow.distinctUntilChanged

/** O volume de mídia do celular, o mesmo dos botões do lado. */
object MediaVolume {
    /** [max] zero: o aparelho tem volume fixo e não há o que controlar. */
    data class Level(val level: Int, val max: Int)

    private fun audio(context: Context) = context.getSystemService(AudioManager::class.java)

    fun now(context: Context): Level = audio(context).let {
        if (it.isVolumeFixed) Level(0, 0) else Level(it.getStreamVolume(AudioManager.STREAM_MUSIC), it.getStreamMaxVolume(AudioManager.STREAM_MUSIC))
    }

    fun set(context: Context, level: Int) = audio(context).let {
        // O modo Não perturbe de alguns aparelhos recusa a mudança: a tela continua com o valor de verdade.
        try {
            it.setStreamVolume(AudioManager.STREAM_MUSIC, level.coerceIn(0, it.getStreamMaxVolume(AudioManager.STREAM_MUSIC)), 0)
        } catch (_: SecurityException) {
        }
    }

    /** O de agora e cada mudança, venha dos botões, do painel do Android, do fone ou daqui. */
    fun watch(context: Context): Flow<Level> = callbackFlow {
        val app = context.applicationContext
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                trySend(now(app))
            }
        }
        val changes = IntentFilter("android.media.VOLUME_CHANGED_ACTION").apply {
            // Trocou de fone: cada saída tem o próprio volume.
            addAction(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
            addAction("android.media.STREAM_DEVICES_CHANGED_ACTION")
        }
        if (Build.VERSION.SDK_INT >= 33) app.registerReceiver(receiver, changes, Context.RECEIVER_NOT_EXPORTED) else app.registerReceiver(receiver, changes)
        trySend(now(app))
        awaitClose { app.unregisterReceiver(receiver) }
    }.conflate().distinctUntilChanged()
}
