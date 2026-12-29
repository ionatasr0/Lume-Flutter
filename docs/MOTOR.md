# De onde vem o motor

Copiado do Lume em Kotlin, commit `d3ccef9` de `ionatasr0/Lume-Player`, hoje na branch `arquivo/lume-kotlin`.

A saída de áudio (AAudio) veio depois, da branch `claude/cool-goldberg-0tfygc` do Lume, commit `7d6cf6f`, que não entrou na `main` em Kotlin: veja [SAIDA-AAUDIO.md](SAIDA-AAUDIO.md).

| Aqui (`android_overlay/`) | No Lume (`app/src/main/`) |
|---|---|
| `cpp/lume/` | igual, menos o que está abaixo |
| `kotlin/com/jonatas/lume/engine/` | igual à branch do AAudio, mais a contagem de falhas de som |
| `kotlin/com/jonatas/lume/playback/` | veja abaixo |
| `kotlin/com/jonatas/lume/data/` | igual, só os arquivos que o motor e a biblioteca usam |
| `kotlin/com/jonatas/lume/lyrics/` | igual, sem mudanças |
| `assets/fones.bin` | igual: medições de fones do projeto AutoEq (licença MIT, no texto ao lado) |
| `res/drawable/ntf_*.xml` | igual |

Na 0.15 os pacotes, as classes e a biblioteca nativa ganharam os nomes do Lume, então a comparação com o original é arquivo por arquivo.

O nome do pacote `com.jonatas.lume.engine` também está no C++ (`LumeBridge.cpp` e `OutputBridge.cpp`) e no `proguard-rules.pro`: mudou em um, mude nos três.

Os arquivos guardados no aparelho mudaram de nome junto. `LumeApp.kt` renomeia os antigos na primeira abertura.

## O que mudou na cópia

- `cpp/lume/decoders/Ac3Core`, `Ac3Decoder` e `ac3_tables.inc` (0.22.0): Dolby Digital e Dolby Digital Plus em M4A, escritos a partir da norma ETSI TS 102 366. Do Atmos toca a base 5.1, misturada em estéreo; a posição dos objetos é ignorada. O acoplamento avançado (E.2.5) usa só as amplitudes, e o encobrimento de pré-ruído (E.2.7) não é feito. Na 0.22.0 ficou mudo no celular: `std::polar` com raio negativo dá NaN na biblioteca do Android. Por isso o motor também é testado com o NDK (`test/android.sh`).
- `engine/`: a taxa média (`kbps`) acompanha o que o motor conta do arquivo.
- `engine/PcmOut.kt`, `AAudioSink.kt`, `TrackSink.kt` e `cpp/lume/output/`: `underruns()`, a contagem de falhas de som, e `api`, a saída que abriu, para o Diagnóstico.
- `playback/LumePlayer.kt`
  - `lastError`, `underruns` e `waitingFocus`, só para leitura.
  - Pausar durante uma ligação desiste de voltar sozinho e solta o foco de áudio.
- `playback/PlaybackService.kt`
  - A capa vem de `ArtSource` (a mesma busca do `ArtCache`, sem Compose).
  - Sem widgets e sem estatísticas de escuta.
  - Durante uma ligação o serviço continua em primeiro plano, para o Android 12+ não barrar a volta da música.
  - Ícone da notificação do Lume Player.
- `playback/Playback.kt`: sem os três imports do Compose. `playback/Estado.kt` (novo) guarda os valores no lugar dele.

Álbuns, artistas e pastas também são agrupados pelo `data/Library.kt` do Lume; `Shelves.kt` só entrega o resultado para a tela.
