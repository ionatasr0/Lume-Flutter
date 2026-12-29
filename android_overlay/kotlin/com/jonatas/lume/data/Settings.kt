package com.jonatas.lume.data

import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * As abas da barra. O Início não pode ser desligado. Álbuns e Artistas saíram da barra: agora
 * são modos do próprio Início (Álbuns / Faixas / Artistas), e o Labs ganhou o lugar.
 */
enum class LumeTab(val key: String, val label: String) {
    Inicio("inicio", "Faixas"),
    Colecao("colecao", "Coleção"),
    Pastas("pastas", "Pastas"),
    Playlists("playlists", "Playlists"),
    Labs("labs", "Labs");

    companion object {
        fun fromKey(k: String): LumeTab? = entries.firstOrNull { it.key == k }
    }
}

data class TabsConfig(
    val order: List<LumeTab> = LumeTab.entries,
    val hidden: Set<LumeTab> = emptySet(),
) {
    companion object {
        /** A ordem guardada, sem repetir nem perder aba. A Coleção não era guardada: ficava sempre depois de Faixas. */
        fun of(keys: List<String>): List<LumeTab> {
            val order = keys.mapNotNull(LumeTab::fromKey).distinct().toMutableList()
            if (LumeTab.Colecao !in order && LumeTab.Inicio in order) order.add(order.indexOf(LumeTab.Inicio) + 1, LumeTab.Colecao)
            return (order + LumeTab.entries).distinct()
        }
    }
}

/** Os ajustes do Labs. */
data class LabsConfig(
    val eqEnabled: Boolean = true,
    /** Travado: as barras, os presets e o reforço de graves não respondem ao toque. */
    val eqLocked: Boolean = false,
    val preset: String = EqPresets.FLAT,
    /** A curva do equalizador, em dB nas 32 frequências de [EqCurve.hz]. É uma só, em qualquer jeito de ver. */
    val curve: List<Float> = EqCurve.flat,
    val bass: Int = 0,
    val skipSilence: Boolean = false,
    /** Velocidade em % (85 = 0,85×). O tom muda junto, a não ser com [keepPitch]. */
    val speed: Int = 100,
    val keepPitch: Boolean = false,
    /** Reverb, 0 a 100. */
    val reverb: Int = 0,
    /** Surround, 0 a 100: abre o som para os lados. */
    val wide: Int = 0,
    /** Surround giratório 8D: o som gira em volta da cabeça. */
    val spin: Boolean = false,
    /** Reverb: sala (0 quarto … 100 catedral), abafamento (0 … 100) e pré-delay em ms. */
    val reverbSize: Int = 60,
    val reverbDamp: Int = 40,
    val reverbPreDelay: Int = 20,
    /** 8D: velocidade do giro e intensidade, 0 a 100. */
    val spinSpeed: Int = 35,
    val spinDepth: Int = 100,
    /** Crossfeed para fone: 0 desligado, 1 suave, 2 médio, 3 forte. */
    val crossfeed: Int = 0,
    /** Volume noturno: 0 desligado, 1 leve, 2 forte. */
    val night: Int = 0,
    /** Largura estéreo em %: 0 mono, 100 normal, 200 bem aberto. */
    val width: Int = 100,
    /** Karaokê: tira a voz do centro. */
    val karaoke: Boolean = false,
    /** Tipo do reverb: 0 placa (estúdio), 1 salão de concerto. */
    val reverbType: Int = 0,
    /** Eco: quantidade 0 a 100, tempo em ms (60 a 800) e repetições 0 a 85. */
    val echo: Int = 0,
    val echoTime: Int = 320,
    val echoFeedback: Int = 35,
    /** Chorus, exciter e de-esser: 0 a 100. */
    val chorus: Int = 0,
    val exciter: Int = 0,
    val deEsser: Int = 0,
    /** Tom: grave e agudo em dB, de -12 a +12. */
    val toneBass: Int = 0,
    val toneTreble: Int = 0,
    /** Perfil do fone (AutoEq): o meu fone e o fone a imitar ("" = som neutro), chaves "nome|tipo", e a intensidade. */
    val hpMine: String = "",
    val hpTarget: String = "",
    val hpAmount: Int = 100,
    /** A correção do fone nas 32 bandas do motor. Soma com o equalizador, sem mexer na curva dele. */
    val hpGains: List<Float> = EqCurve.flat,
)

/** Ajustes › Biblioteca e tags › Letras. */
data class LyricsConfig(
    /** Palavra por palavra quando a letra tiver tempo por palavra; senão, linha por linha. */
    val wordByWord: Boolean = true,
    val glow: Boolean = true,
    /** Tamanho do texto, igual em todas as linhas para a rolagem não pular. */
    val size: Int = 24,
    /**
     * Fonte preferida. Ligado: online, e sem conexão a da faixa. Desligado: só a letra que está na faixa
     * ou ao lado dela, e o app não acessa a internet.
     */
    val online: Boolean = true,
) {
    companion object {
        val SIZES = 16..56
    }
}

object LumeSettings {
    private lateinit var prefs: SharedPreferences
    private var ready = false
    private val _labs = MutableStateFlow(LabsConfig())
    val labs: StateFlow<LabsConfig> = _labs

    /** Os presets salvos pela pessoa. Ficam fora do LabsConfig: salvar um não mexe no som. */
    private val _myEqs = MutableStateFlow(emptyList<SavedEq>())
    val myEqs: StateFlow<List<SavedEq>> = _myEqs
    private val labsHandler by lazy { Handler(Looper.getMainLooper()) }
    private var labsDirty = false
    private val saveLabs = Runnable { flushLabs() }
    private val _tabs = MutableStateFlow(TabsConfig())
    val tabs: StateFlow<TabsConfig> = _tabs
    private val _lyrics = MutableStateFlow(LyricsConfig())
    val lyrics: StateFlow<LyricsConfig> = _lyrics

    /** Fim do timer de dormir (epoch ms) ou null. */
    private val _sleepAt = MutableStateFlow<Long?>(null)
    val sleepAt: StateFlow<Long?> = _sleepAt

    /** Tutorial de boas-vindas já visto. Falso na primeira abertura; "Ver o tutorial" em Ajustes volta a ligar. */
    private val _onboarded = MutableStateFlow(true)
    val onboarded: StateFlow<Boolean> = _onboarded
    fun setOnboarded(done: Boolean) {
        _onboarded.value = done
        if (ready) prefs.edit().putBoolean("onboarded_v1", done).apply()
    }

    private val _appearance = MutableStateFlow(AppearanceConfig())
    val appearance: StateFlow<AppearanceConfig> = _appearance
    private val _playback = MutableStateFlow(PlaybackConfig())
    val playback: StateFlow<PlaybackConfig> = _playback
    private val _library = MutableStateFlow(LibraryConfig())
    val library: StateFlow<LibraryConfig> = _library
    private val _lightMode = MutableStateFlow(LightMode.Auto)
    val lightMode: StateFlow<LightMode> = _lightMode

    /** Lume Vault trancado. Não é salvo: tranca de novo quando o app sai da tela. */
    private val _vaultLocked = MutableStateFlow(true)
    val vaultLocked: StateFlow<Boolean> = _vaultLocked

    /** Arquivo de preferências, para o backup. */
    const val PREFS = "lume_settings"

    /** Relê tudo do disco (depois de importar um backup). */
    @Synchronized
    fun reload(context: Context) {
        if (labsDirty) labsHandler.removeCallbacks(saveLabs)
        labsDirty = false
        ready = false
        init(context)
    }

    @Synchronized
    fun init(context: Context) {
        if (ready) return
        prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        _onboarded.value = prefs.getBoolean("onboarded_v1", false)
        // A "Mini imersiva" é a nova capa padrão. Quem ficou com a "Imersiva" só porque era o padrão
        // antigo (o valor é gravado junto com qualquer ajuste de aparência) passa a ela uma vez;
        // depois disso a escolha da pessoa é respeitada.
        if (!prefs.getBoolean("cover_mini_migrated", false)) {
            val edit = prefs.edit().putBoolean("cover_mini_migrated", true)
            if (prefs.getString("look_player_cover", null) == "imersiva") edit.putString("look_player_cover", "mini")
            edit.apply()
        }
        // Faixas passou a ser a primeira opção do Início (uma vez só; depois vale a escolha do usuário).
        if (!prefs.getBoolean("home_faixas_migrated", false)) {
            prefs.edit().putBoolean("home_faixas_migrated", true).putString("look_home_view", "faixas").apply()
        }
        _appearance.value = AppearanceConfig(
            theme = ThemeChoice.fromKey(prefs.getString("look_theme", null)),
            accent = prefs.getInt("look_accent", ACCENT_DEFAULT).let { if (it == ACCENT_OLD_GREEN) ACCENT_DEFAULT else it },
            colecaoView = HomeView.fromKey(prefs.getString("look_colecao", "albuns")).let { if (it == HomeView.Artistas) it else HomeView.Albuns },
            blur = BlurLevel.fromKey(prefs.getString("look_blur", null)),
            animations = prefs.getBoolean("look_anim", true),
            welcome = prefs.getBoolean("look_welcome", false),
            name = prefs.getString("look_name", "").orEmpty(),
            playerCover = PlayerCoverStyle.fromKey(prefs.getString("look_player_cover", null)),
            retroSleeve = prefs.getBoolean("look_retro_sleeve", true),
            albumCols = prefs.getInt("look_cols_albums", 2).coerceIn(2, 4),
            trackCols = prefs.getInt("look_cols_tracks", 1).coerceIn(1, 4),
            artistCols = prefs.getInt("look_cols_artists", 3).coerceIn(2, 4),
            homeSort = HomeSort.fromKey(prefs.getString("look_home_sort", null)),
            homeSortDesc = prefs.getBoolean("look_home_desc", true),
            seekStyle = SeekStyle.fromKey(prefs.getString("look_seek", null)),
            headphoneBrand = prefs.getBoolean("look_headphone_brand", false),
            collectionCols = prefs.getInt("look_cols_collection", 1).coerceIn(1, 4),
        )
        val oldFade = prefs.getInt("fade_seconds", 6)
        _playback.value = PlaybackConfig(
            resume = prefs.getBoolean("play_resume", true),
            pauseOnDisconnect = prefs.getBoolean("play_noisy", true),
            // Até a 0.17 os dois fades dividiam os mesmos segundos e cada um tinha uma chave.
            fadeIn = prefs.getInt("play_fade_in_s", if (prefs.getBoolean("play_fade_in", false)) oldFade else 0).coerceIn(0, PlaybackConfig.MAX_FADE),
            fadeOut = prefs.getInt("play_fade_out_s", if (prefs.getBoolean("fade_out", false)) oldFade else 0).coerceIn(0, PlaybackConfig.MAX_FADE),
            normalize = NormalizeMode.fromKey(prefs.getString("play_normalize", null)),
            defaultTimer = prefs.getInt("play_timer", 30),
            labsStartFlat = prefs.getBoolean("labs_start_flat", false),
            bitPerfect = prefs.getBoolean("play_bit_perfect", false),
            timerFinish = prefs.getBoolean("play_timer_finish", true),
            showPhone = prefs.getBoolean("play_show_phone", true),
            showFile = prefs.getBoolean("play_show_file", true),
            systemDecoder = prefs.getBoolean("play_system_decoder", false),
            pauseAtZero = prefs.getBoolean("play_pause_zero", true),
        )
        _library.value = LibraryConfig(
            shortSeconds = prefs.getInt("lib_short_s", if (prefs.getBoolean("lib_skip_short", true)) 30 else 0).coerceIn(0, 120),
            whatsapp = prefs.getBoolean("lib_whatsapp", false),
            ignored = prefs.getStringSet("lib_ignored", emptySet()).orEmpty().toSet(),
            vault = prefs.getStringSet("lib_vault", emptySet()).orEmpty().toSet(),
            hideDuplicates = prefs.getBoolean("lib_hide_dupes", false),
            hiddenTracks = prefs.getStringSet("lib_hidden_tracks", emptySet()).orEmpty().mapNotNull { it.toLongOrNull() }.toSet(),
            merge = prefs.getString("lib_merge", null)?.split(',')?.mapNotNull(AlbumRule::fromKey)?.toSet() ?: LibraryConfig().merge,
            folderArt = prefs.getBoolean("lib_folder_art", true),
        )
        _lightMode.value = LightMode.fromKey(prefs.getString("perf_light", null))
        if (!prefs.contains(LabsUpgrade.DONE)) {
            prefs.edit().apply {
                for ((key, value) in LabsUpgrade.from(prefs.all)) when (value) {
                    is Boolean -> putBoolean(key, value)
                    is Int -> putInt(key, value)
                    else -> putString(key, value as String)
                }
            }.apply()
        }
        fun bands(key: String) = prefs.getString(key, null)?.split(',')?.mapNotNull { it.toFloatOrNull() }?.takeIf { it.size == EqCurve.SIZE } ?: EqCurve.flat
        _labs.value = LabsConfig(
            eqEnabled = prefs.getBoolean("eq_on", true),
            eqLocked = prefs.getBoolean("eq_locked", false),
            preset = prefs.getString("eq_name", null) ?: EqPresets.FLAT,
            curve = bands(LabsUpgrade.DONE),
            bass = prefs.getInt("bass", 0),
            skipSilence = prefs.getBoolean("skip_silence", false),
            speed = prefs.getInt("fx_speed", 100),
            keepPitch = prefs.getBoolean("fx_keep_pitch", false),
            reverb = prefs.getInt("fx_reverb", 0),
            wide = prefs.getInt("fx_wide", 0),
            spin = prefs.getBoolean("fx_surround", false),
            reverbSize = prefs.getInt("fx_rev_size", 60),
            reverbDamp = prefs.getInt("fx_rev_damp", 40),
            reverbPreDelay = prefs.getInt("fx_rev_pre", 20),
            spinSpeed = prefs.getInt("fx_8d_speed", 35),
            spinDepth = prefs.getInt("fx_8d_depth", 100),
            crossfeed = prefs.getInt("fx_crossfeed", 0),
            night = prefs.getInt("fx_night", 0),
            width = prefs.getInt("fx_width", 100),
            karaoke = prefs.getBoolean("fx_karaoke", false),
            reverbType = prefs.getInt("fx_rev_type", 0),
            echo = prefs.getInt("fx_echo", 0),
            echoTime = prefs.getInt("fx_echo_time", 320),
            echoFeedback = prefs.getInt("fx_echo_fb", 35),
            chorus = prefs.getInt("fx_chorus", 0),
            exciter = prefs.getInt("fx_exciter", 0),
            deEsser = prefs.getInt("fx_deesser", 0),
            toneBass = prefs.getInt("fx_tone_bass", 0),
            toneTreble = prefs.getInt("fx_tone_treble", 0),
            hpMine = prefs.getString("hp_mine", "") ?: "",
            hpTarget = prefs.getString("hp_target", "") ?: "",
            hpAmount = prefs.getInt("hp_amount", 100),
            hpGains = bands("hp_gains"),
        )
        val order = TabsConfig.of(prefs.getString("tabs_order", null)?.split(',').orEmpty())
        val hidden = prefs.getString("tabs_hidden", "")!!.split(',').mapNotNull { LumeTab.fromKey(it) }.toSet() - LumeTab.Inicio
        _tabs.value = TabsConfig(order, hidden)
        _lyrics.value = LyricsConfig(
            wordByWord = prefs.getBoolean("lyrics_word", true),
            glow = prefs.getBoolean("lyrics_glow", true),
            size = prefs.getInt("lyrics_size_sp", when (prefs.getString("lyrics_size", null)) { "p" -> 20; "g" -> 28; else -> 24 })
                .coerceIn(LyricsConfig.SIZES.first, LyricsConfig.SIZES.last),
            // Antes eram uma pergunta e duas chaves. Quem disse não, ou desligou uma delas, fica só com a da faixa.
            online = prefs.getBoolean(
                "lyrics_online",
                prefs.getBoolean("lyrics_src_online", true) && prefs.getBoolean("network_allowed", !prefs.getBoolean("lyrics_online_asked", false)),
            ),
        )
        _myEqs.value = SavedEq.decode(prefs.getString("eq_mine", null))
        // Audio Lab › "Ao abrir o app: sempre Plano". Só na memória: o último preset continua salvo.
        if (_playback.value.labsStartFlat) {
            _labs.value = _labs.value.copy(preset = EqPresets.FLAT, curve = EqCurve.flat, bass = 0)
        }
        ready = true
    }

    fun updateAppearance(block: (AppearanceConfig) -> AppearanceConfig) {
        val next = block(_appearance.value)
        _appearance.value = next
        if (!ready) return
        prefs.edit()
            .putString("look_theme", next.theme.key)
            .putInt("look_accent", next.accent)
            .putString("look_colecao", next.colecaoView.key)
            .putString("look_blur", next.blur.key)
            .putBoolean("look_anim", next.animations)
            .putBoolean("look_welcome", next.welcome)
            .putString("look_name", next.name)
            .putString("look_player_cover", next.playerCover.key)
            .putBoolean("look_retro_sleeve", next.retroSleeve)
            .putInt("look_cols_albums", next.albumCols)
            .putInt("look_cols_tracks", next.trackCols)
            .putInt("look_cols_artists", next.artistCols)
            .putString("look_home_sort", next.homeSort.key)
            .putBoolean("look_home_desc", next.homeSortDesc)
            .putString("look_seek", next.seekStyle.key)
            .putBoolean("look_headphone_brand", next.headphoneBrand)
            .putInt("look_cols_collection", next.collectionCols)
            .apply()
    }

    fun updatePlayback(block: (PlaybackConfig) -> PlaybackConfig) {
        val next = block(_playback.value)
        _playback.value = next
        if (!ready) return
        prefs.edit()
            .putBoolean("play_resume", next.resume)
            .putBoolean("play_noisy", next.pauseOnDisconnect)
            .putInt("play_fade_in_s", next.fadeIn)
            .putInt("play_fade_out_s", next.fadeOut)
            .putString("play_normalize", next.normalize.key)
            .putInt("play_timer", next.defaultTimer)
            .putBoolean("labs_start_flat", next.labsStartFlat)
            .putBoolean("play_bit_perfect", next.bitPerfect)
            .putBoolean("play_timer_finish", next.timerFinish)
            .putBoolean("play_show_phone", next.showPhone)
            .putBoolean("play_show_file", next.showFile)
            .putBoolean("play_system_decoder", next.systemDecoder)
            .putBoolean("play_pause_zero", next.pauseAtZero)
            .apply()
    }

    fun updateLibrary(block: (LibraryConfig) -> LibraryConfig) {
        val next = block(_library.value)
        _library.value = next
        LibraryRepository.refilter()
        if (!ready) return
        prefs.edit()
            .putInt("lib_short_s", next.shortSeconds)
            .putString("lib_merge", next.merge.joinToString(",") { it.key })
            .putBoolean("lib_folder_art", next.folderArt)
            .putBoolean("lib_whatsapp", next.whatsapp)
            .putStringSet("lib_ignored", next.ignored)
            .putStringSet("lib_vault", next.vault)
            .putBoolean("lib_hide_dupes", next.hideDuplicates)
            .putStringSet("lib_hidden_tracks", next.hiddenTracks.map { it.toString() }.toSet())
            .apply()
    }

    fun setLightMode(mode: LightMode) {
        _lightMode.value = mode
        if (!ready) return
        prefs.edit().putString("perf_light", mode.key).apply()
    }

    fun setVaultLocked(locked: Boolean) {
        if (_vaultLocked.value == locked) return
        _vaultLocked.value = locked
        LibraryRepository.refilter()
    }

    fun updateLyrics(block: (LyricsConfig) -> LyricsConfig) {
        val next = block(_lyrics.value)
        _lyrics.value = next
        if (!ready) return
        prefs.edit()
            .putBoolean("lyrics_word", next.wordByWord)
            .putBoolean("lyrics_glow", next.glow)
            .putInt("lyrics_size_sp", next.size)
            .putBoolean("lyrics_online", next.online)
            .apply()
    }

    @Synchronized
    fun updateLabs(block: (LabsConfig) -> LabsConfig) {
        val previous = _labs.value
        val next = block(previous)
        if (next == previous) return
        _labs.value = next
        if (!ready) return
        labsDirty = true
        labsHandler.removeCallbacks(saveLabs)
        labsHandler.postDelayed(saveLabs, 250)
    }

    @Synchronized
    internal fun flushLabs() {
        if (!ready || !labsDirty) return
        labsHandler.removeCallbacks(saveLabs)
        labsDirty = false
        val next = _labs.value
        prefs.edit()
            .putBoolean("eq_on", next.eqEnabled)
            .putBoolean("eq_locked", next.eqLocked)
            .putString("eq_name", next.preset)
            .putString(LabsUpgrade.DONE, next.curve.joinToString(","))
            .putInt("bass", next.bass)
            .putBoolean("skip_silence", next.skipSilence)
            .putInt("fx_speed", next.speed)
            .putBoolean("fx_keep_pitch", next.keepPitch)
            .putInt("fx_reverb", next.reverb)
            .putInt("fx_wide", next.wide)
            .putBoolean("fx_surround", next.spin)
            .putInt("fx_rev_size", next.reverbSize)
            .putInt("fx_rev_damp", next.reverbDamp)
            .putInt("fx_rev_pre", next.reverbPreDelay)
            .putInt("fx_8d_speed", next.spinSpeed)
            .putInt("fx_8d_depth", next.spinDepth)
            .putInt("fx_crossfeed", next.crossfeed)
            .putInt("fx_night", next.night)
            .putInt("fx_width", next.width)
            .putBoolean("fx_karaoke", next.karaoke)
            .putInt("fx_rev_type", next.reverbType)
            .putInt("fx_echo", next.echo)
            .putInt("fx_echo_time", next.echoTime)
            .putInt("fx_echo_fb", next.echoFeedback)
            .putInt("fx_chorus", next.chorus)
            .putInt("fx_exciter", next.exciter)
            .putInt("fx_deesser", next.deEsser)
            .putInt("fx_tone_bass", next.toneBass)
            .putInt("fx_tone_treble", next.toneTreble)
            .putString("hp_mine", next.hpMine)
            .putString("hp_target", next.hpTarget)
            .putInt("hp_amount", next.hpAmount)
            .putString("hp_gains", next.hpGains.joinToString(","))
            .apply()
    }

    @Synchronized
    fun setMyEqs(items: List<SavedEq>) {
        if (items == _myEqs.value) return
        _myEqs.value = items
        if (ready) prefs.edit().putString("eq_mine", SavedEq.encode(items)).apply()
    }

    fun updateTabs(block: (TabsConfig) -> TabsConfig) {
        val next = block(_tabs.value).let { it.copy(hidden = it.hidden - LumeTab.Inicio) }
        _tabs.value = next
        if (!ready) return
        prefs.edit()
            .putString("tabs_order", next.order.joinToString(",") { it.key })
            .putString("tabs_hidden", next.hidden.joinToString(",") { it.key })
            .apply()
    }

    fun setSleepTimer(minutes: Int?) {
        _sleepAt.value = minutes?.let { System.currentTimeMillis() + it * 60_000L }
    }
}
