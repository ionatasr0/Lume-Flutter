# De onde vem o motor

Copiado de `ionatasr0/Lume-Player`, branch `main`, commit `d3ccef9`. O original não foi alterado.

| Aqui (`android_overlay/`) | No Lume (`app/src/main/`) |
|---|---|
| `cpp/lume/` | igual, sem mudanças |
| `kotlin/com/interbus/ondaplayer/engine/` | igual, menos `PcmOut.kt` |
| `kotlin/com/interbus/ondaplayer/playback/` | veja abaixo |
| `kotlin/com/interbus/ondaplayer/data/` | igual, só os arquivos que o motor e a biblioteca usam |
| `kotlin/com/interbus/ondaplayer/lyrics/` | igual, sem mudanças |
| `assets/fones.bin` | igual: medições de fones do projeto AutoEq (licença MIT, no texto ao lado) |
| `res/drawable/ntf_*.xml` | igual |

O pacote `com.interbus.ondaplayer.engine` não pode mudar de nome: o C++ procura os métodos por ele.

## O que mudou na cópia

- `engine/PcmOut.kt`: `underruns()`, a contagem de falhas de som do Android, para o Diagnóstico.
- `playback/OndaPlayer.kt`
  - `lastError`, `underruns` e `waitingFocus`, só para leitura.
  - Pausar durante uma ligação desiste de voltar sozinho e solta o foco de áudio.
- `playback/PlaybackService.kt`
  - A capa vem de `ArtSource` (a mesma busca do `ArtCache`, sem Compose).
  - Sem widgets e sem estatísticas de escuta.
  - Durante uma ligação o serviço continua em primeiro plano, para o Android 12+ não barrar a volta da música.
  - Ícone da notificação do Lume Mini.
- `playback/Playback.kt`: sem os três imports do Compose. `playback/Estado.kt` (novo) guarda os valores no lugar dele.

Para conferir: `diff -r` entre as pastas acima e as do Lume no commit indicado.

Álbuns, artistas e pastas também são agrupados pelo `data/Library.kt` do Lume; `Shelves.kt` só entrega o resultado para a tela.
