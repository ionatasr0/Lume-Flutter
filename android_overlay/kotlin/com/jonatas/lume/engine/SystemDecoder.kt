package com.jonatas.lume.engine

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.SystemClock
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * O decodificador que já vem no Android, para quem escolher "Sistema". Entrega o mesmo PCM estéreo que o
 * motor Lume; por isso equalizador, efeitos, fades e o resto do caminho são os mesmos.
 *
 * O que cada aparelho abre muda: APE e quase sempre WMA ficam de fora.
 */
internal class SystemDecoder private constructor(
    private val extractor: MediaExtractor,
    private val codecApi: MediaCodec,
    track: MediaFormat,
    mime: String,
    bytes: Long,
) : Decoder {
    override val system = true
    private val info = MediaCodec.BufferInfo()
    private var inputDone = false
    private var outputDone = false

    /** O pedaço já decodificado que ainda não foi entregue. */
    private var ready: ByteBuffer? = null
    private var readyIndex = -1

    /** Depois de pular: o que vier antes deste ponto é jogado fora. O Android só pula para começos de bloco. */
    private var wantedUs = -1L

    // O formato de saída só é certo depois do primeiro pedaço (o HE-AAC, por exemplo, dobra a taxa).
    private var outRate = track.int(MediaFormat.KEY_SAMPLE_RATE, 0)
    private var outChannels = track.int(MediaFormat.KEY_CHANNEL_COUNT, 0)
    private var encoding = AudioFormat.ENCODING_PCM_16BIT

    init {
        takeFormat(codecApi.outputFormat)
        if (!fill()) check(outputDone) { "Sem som" }
    }

    override val rate = outRate
    override val codec = name(mime, track)
    override val bits = if (codec == "FLAC" || codec == "ALAC" || codec == "WAV") {
        track.int(BITS, 0).takeIf { it > 0 } ?: if (encoding == AudioFormat.ENCODING_PCM_16BIT) 16 else 24
    } else 0
    override val frames = (if (track.containsKey(MediaFormat.KEY_DURATION)) track.getLong(MediaFormat.KEY_DURATION) else 0L) * rate / 1_000_000L
    // Nem todo formato traz a taxa (o Opus não traz); aí vale o tamanho do arquivo dividido pela duração.
    override val kbps = track.int(MediaFormat.KEY_BIT_RATE, 0).takeIf { it > 0 }?.let { (it + 500) / 1000 }
        ?: if (frames > 0 && bytes > 0) (bytes * 8 * rate / frames / 1000).toInt() else 0
    override val wide = encoding != AudioFormat.ENCODING_PCM_16BIT
    private val channels = outChannels

    override fun seek(frame: Long): Boolean = runCatching {
        release()
        wantedUs = frame * 1_000_000L / rate
        extractor.seekTo(wantedUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        codecApi.flush()
        inputDone = false
        outputDone = false
    }.isSuccess

    override fun read(into: ByteArray): Int = try {
        val out = ByteBuffer.wrap(into).order(ByteOrder.LITTLE_ENDIAN)
        val step = if (wide) 8 else 4
        while (out.remaining() >= step && fill()) copy(ready!!, out, step)
        if (out.position() == 0 && !outputDone) -1 else out.position()
    } catch (_: IllegalStateException) {
        // Inclui o CodecException: o decodificador do aparelho desistiu do arquivo.
        -1
    }

    override fun close() {
        release()
        runCatching { codecApi.release() }
        extractor.release()
    }

    private fun release() {
        ready = null
        if (readyIndex >= 0) runCatching { codecApi.releaseOutputBuffer(readyIndex, false) }
        readyIndex = -1
    }

    /** Garante um pedaço com som em [ready]. Falso no fim da faixa ou se o decodificador parou de responder. */
    private fun fill(): Boolean {
        ready?.let { if (it.remaining() >= frameBytes()) return true }
        release()
        val limit = SystemClock.elapsedRealtime() + PATIENCE_MS
        while (!outputDone && SystemClock.elapsedRealtime() < limit) {
            feed()
            when (val at = codecApi.dequeueOutputBuffer(info, 10_000L)) {
                MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> takeFormat(codecApi.outputFormat)
                MediaCodec.INFO_TRY_AGAIN_LATER -> Unit
                else -> if (at >= 0) {
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                    readyIndex = at
                    val piece = codecApi.getOutputBuffer(at)!!.order(ByteOrder.nativeOrder())
                    piece.position(info.offset).limit(info.offset + info.size)
                    skipTo(piece)
                    if (piece.remaining() >= frameBytes()) {
                        ready = piece
                        return true
                    }
                    release()
                }
            }
        }
        return false
    }

    private fun skipTo(piece: ByteBuffer) {
        if (wantedUs < 0) return
        val early = ((wantedUs - info.presentationTimeUs) * outRate / 1_000_000L).coerceAtLeast(0L)
        val here = piece.remaining() / frameBytes()
        if (early < here) wantedUs = -1L
        piece.position(piece.position() + minOf(early, here.toLong()).toInt() * frameBytes())
    }

    private fun feed() {
        while (!inputDone) {
            val at = codecApi.dequeueInputBuffer(0L)
            if (at < 0) return
            val size = extractor.readSampleData(codecApi.getInputBuffer(at)!!, 0)
            if (size < 0) {
                inputDone = true
                codecApi.queueInputBuffer(at, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            } else {
                codecApi.queueInputBuffer(at, 0, size, extractor.sampleTime, 0)
                extractor.advance()
            }
        }
    }

    private fun takeFormat(f: MediaFormat) {
        outRate = f.int(MediaFormat.KEY_SAMPLE_RATE, outRate)
        outChannels = f.int(MediaFormat.KEY_CHANNEL_COUNT, outChannels)
        encoding = f.int(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
    }

    private fun sampleBytes() = when (encoding) {
        AudioFormat.ENCODING_PCM_16BIT -> 2
        PCM_24 -> 3
        else -> 4
    }

    private fun frameBytes() = sampleBytes() * outChannels.coerceAtLeast(1)

    private fun sample(b: ByteBuffer, at: Int): Float = when (encoding) {
        AudioFormat.ENCODING_PCM_16BIT -> b.getShort(at) / 32768f
        AudioFormat.ENCODING_PCM_FLOAT -> b.getFloat(at)
        PCM_24 -> ((b.get(at).toInt() and 0xFF) or ((b.get(at + 1).toInt() and 0xFF) shl 8) or (b.get(at + 2).toInt() shl 16)) / 8388608f
        else -> b.getInt(at) / 2147483648f
    }

    /** Mono vira dois lados iguais; acima de dois canais, a mesma mistura do motor Lume (Engine.cpp). */
    private fun copy(from: ByteBuffer, to: ByteBuffer, step: Int) {
        val size = sampleBytes()
        val frame = size * channels
        val count = minOf(from.remaining() / frame, to.remaining() / step)
        var at = from.position()
        if (channels == 2 && encoding == AudioFormat.ENCODING_PCM_16BIT) {
            repeat(count) {
                to.putShort(from.getShort(at)).putShort(from.getShort(at + 2))
                at += frame
            }
        } else repeat(count) {
            var left = sample(from, at)
            var right = if (channels > 1) sample(from, at + size) else left
            if (channels > 2) {
                sample(from, at + 2 * size).let { left += CENTER * it; right += CENTER * it }
                for (c in 4 until channels) sample(from, at + c * size).let { if (c % 2 == 0) left += CENTER * it else right += CENTER * it }
                left *= 0.6f
                right *= 0.6f
            }
            if (step == 8) to.putFloat(left).putFloat(right)
            else to.putShort(short(left)).putShort(short(right))
            at += frame
        }
        from.position(at)
    }

    private fun short(v: Float) = (v * 32768f).toInt().coerceIn(-32768, 32767).toShort()

    companion object {
        /** AudioFormat.ENCODING_PCM_24BIT_PACKED e "bits-per-sample", que só têm nome nas versões novas. */
        private const val PCM_24 = 21
        private const val BITS = "bits-per-sample"
        private const val CENTER = 0.7071f
        private const val PATIENCE_MS = 3_000L

        fun open(context: Context, uri: Uri): SystemDecoder? {
            val extractor = MediaExtractor()
            var codec: MediaCodec? = null
            return try {
                extractor.setDataSource(context, uri, null)
                val at = (0 until extractor.trackCount).first { extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true }
                val format = extractor.getTrackFormat(at)
                val mime = format.getString(MediaFormat.KEY_MIME)!!
                extractor.selectTrack(at)
                // Mais de 16 bits: pede float. Quem não sabe fazer entrega 16 e diz isso no formato de saída.
                if (format.int(BITS, 16) > 16) format.setInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_FLOAT)
                codec = MediaCodec.createDecoderByType(mime)
                codec.configure(format, null, null, 0)
                codec.start()
                val bytes = runCatching { context.contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize } }.getOrNull() ?: 0L
                SystemDecoder(extractor, codec, format, mime, bytes).takeIf { it.rate > 0 && it.frames > 0 && it.channels > 0 }
            } catch (_: Exception) {
                null
            }.also {
                if (it == null) {
                    runCatching { codec?.release() }
                    extractor.release()
                }
            }
        }

        private fun MediaFormat.int(key: String, otherwise: Int) = if (containsKey(key)) getInteger(key) else otherwise

        private fun name(mime: String, track: MediaFormat) = when (mime) {
            MediaFormat.MIMETYPE_AUDIO_FLAC -> "FLAC"
            MediaFormat.MIMETYPE_AUDIO_MPEG -> "MP3"
            MediaFormat.MIMETYPE_AUDIO_VORBIS -> "Vorbis"
            MediaFormat.MIMETYPE_AUDIO_OPUS -> "Opus"
            MediaFormat.MIMETYPE_AUDIO_RAW -> if (track.int(MediaFormat.KEY_PCM_ENCODING, 0) == AudioFormat.ENCODING_PCM_FLOAT) "WAV float" else "WAV"
            MediaFormat.MIMETYPE_AUDIO_AAC -> "AAC"
            "audio/alac" -> "ALAC"
            "audio/ac3" -> "Dolby Digital"
            "audio/eac3", "audio/eac3-joc" -> "Dolby Digital Plus"
            "audio/x-ms-wma" -> "WMA"
            else -> mime.substringAfter('/').removePrefix("x-").uppercase()
        }
    }
}
