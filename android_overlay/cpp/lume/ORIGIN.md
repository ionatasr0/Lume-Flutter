# Núcleo de som do Lume Player

Base do aplicativo: commit 2578756ba11fae04a82eb1e37c374d2a87c96894 do Lume-Player.

Origem nativa [PlayerMusica 0.3.1](https://github.com/ionatasr0/PlayerMusica/tree/374367a9d7372d216841626cd1d1f89307d14df4/app/src/main/cpp). As referências e atribuições dos decodificadores e tabelas ficam nos respectivos arquivos.

Desde a etapa 1 de "Motor sem helper" o Lume é o único decodificador, sem interruptor. LumeSource abre o descritor local. LumeBridge chama o modo síncrono de pm::Engine. Cada fonte tem decodificador, buffer circular e posição próprios. A taxa de saída da ponte acompanha a da fonte. O modo de leitura não inicia uma segunda thread de reprodução, não aplica fades e não abre saída de áudio: isso fica em output/, separado do motor. A saída do Lume controla os efeitos e o volume. A conversão de multicanal para estéreo é a do Lume.

Desde a etapa 3 o app não usa Media3: a fila, o relógio, as transições, o foco de áudio e a sessão de mídia são do LumePlayer e do PlaybackService. A leitura das tags de normalização usa o arquivo original. Esta integração não comprova Bit-Perfect.

O Lume é o decodificador padrão. Em Ajustes › Reprodução a pessoa pode escolher "Sistema" (SystemDecoder.kt, MediaExtractor e MediaCodec); os dois entregam o mesmo PCM estéreo, e o app nunca troca um pelo outro sozinho: se o escolhido não abrir ou não ler uma faixa, o erro sobe ao usuário. Uma thread de áudio própria lê esse PCM, aplica os efeitos do Lume e o entrega à saída (PcmOut.kt), que toca por AAudio em C++ (output/). As formas de onda também são lidas pelo Lume. Nada do Media3 participa da reprodução.

A biblioteca lê as tags de WMA e APE diretamente nos cabeçalhos. A duração ASF pode diferir em milissegundos da saída efetiva. O seek WMA Lossless ainda pode percorrer a faixa desde o início.

O teste de host test/PullTest.cpp gera seus próprios dados temporários (o trecho Dolby de test/dolby.inc é um seno codificado só para ele) e é executado no workflow. No Android, validar a faixa WMA Lossless estéreo 16 bits, um álbum FLAC contínuo, avançar e voltar com letras, fila, controles da tela de bloqueio, troca de saída e ajustes do Labs.

test/output.sh testa a saída no host: test/OutputTest.cpp cobre bytes iguais, velocidade, volume e posição; test/AAudioOutTest.cpp roda output/AAudioOut.cpp contra um AAudio de mentira.
