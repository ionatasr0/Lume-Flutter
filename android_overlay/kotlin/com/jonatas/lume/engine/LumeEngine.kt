package com.jonatas.lume.engine

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow


/** O que o motor está fazendo agora — mostrado no player. */
data class EngineStatus(
    val active: Boolean = false,
    val bitsPerSample: Int = 0,
    val sampleRate: Int = 0,
    val channels: Int = 0,
    val floatOutput: Boolean = false,
    val codec: String = "FLAC",
    val kbps: Int = 0,
)

/** Estado do Lume. Não existe mais interruptor: o Lume é o único decodificador. */
object LumeEngine {
    private val _status = MutableStateFlow(EngineStatus())
    val status: StateFlow<EngineStatus> = _status

    internal fun report(status: EngineStatus) {
        _status.value = status
    }

    fun clear() {
        _status.value = EngineStatus()
    }
}
