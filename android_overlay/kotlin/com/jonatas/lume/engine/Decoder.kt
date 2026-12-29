package com.jonatas.lume.engine

import android.content.Context
import android.net.Uri

/** Um arquivo aberto, lido em blocos de PCM estéreo. Tudo na thread de áudio. */
internal interface Decoder {
    val system: Boolean
    val rate: Int
    /** Precisão do arquivo; 0 quando o formato não tem uma (MP3, AAC…). */
    val bits: Int
    /** Taxa média do som, sem capa nem tags; 0 quando não dá para saber. */
    val kbps: Int
    val frames: Long
    /** Os mesmos nomes nos dois decodificadores: "FLAC", "ALAC", "AAC", "Opus"… */
    val codec: String
    /** PCM em float de 32 bits; senão, em 16 bits. */
    val wide: Boolean

    fun seek(frame: Long): Boolean

    /** Bytes escritos em [into]; 0 no fim da faixa, negativo se deu erro. */
    fun read(into: ByteArray): Int
    fun close()
}

/** O motor próprio do app, em C++. */
internal class LumeDecoder private constructor(private val handle: Long, info: LongArray) : Decoder {
    override val system = false
    override val rate = info[0].toInt()
    override val bits = info[2].toInt()
    override val frames = info[3]
    override val kbps = info[4].toInt()
    override val codec: String = LumeNative.codec(handle)
    override val wide = bits > 16 || bits == 0

    override fun seek(frame: Long) = LumeNative.seek(handle, frame)
    override fun read(into: ByteArray) = LumeNative.read(handle, into, wide)
    override fun close() = LumeNative.close(handle)

    companion object {
        fun open(context: Context, uri: Uri): LumeDecoder? {
            if (!LumeNative.available) return null
            val handle = runCatching { context.contentResolver.openFileDescriptor(uri, "r")?.use { LumeNative.open(it.fd) } }.getOrNull() ?: 0L
            if (handle == 0L) return null
            return LumeDecoder(handle, LumeNative.info(handle)).takeIf { it.rate > 0 && it.frames > 0 } ?: run { LumeNative.close(handle); null }
        }
    }
}
