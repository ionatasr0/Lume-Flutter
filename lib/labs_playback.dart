import 'package:flutter/material.dart';

import 'labs.dart';
import 'labs_screen.dart';
import 'labs_widgets.dart';
import 'player.dart';
import 'settings_parts.dart';
import 'theme.dart';

/// Labs › Reprodução. Os fades e o decodificador são os mesmos dos Ajustes.
class LabsPlaybackPage extends StatelessWidget {
  const LabsPlaybackPage({super.key, required this.player});

  final LumePlayer player;

  @override
  Widget build(BuildContext context) => LabsPage('Reprodução', player, [
        PrefsBuilder(
          (context, prefs) => SettingsSection(
            'Entre as músicas',
            SettingsGroup([
              ...fadeSliders(prefs),
              Pick((l) => l.on('skipSilence'), (context, on) => SwitchRow('Pular silêncios', 'Corta trechos mudos no começo e no fim', on, (v) => LabsLink.change({'skipSilence': v}))),
            ]),
            note: 'O fade também aparece nos Ajustes. Mudou em um, muda no outro.',
          ),
        ),
        SettingsSection('Saída USB', SettingsGroup([_BitPerfect(player)])),
        PrefsBuilder(
          (context, prefs) => SettingsSection(
            'Motor e decodificador',
            SettingsGroup([
              ValueListenableBuilder(
                valueListenable: player.heard,
                builder: (context, heard, _) => SettingsRow(
                  'Tocando agora',
                  heard == null
                      ? 'Toque uma música para ver o formato'
                      : [heard.file.codec, if (heard.file.bits > 0) '${heard.file.bits} bits', '${heard.file.rate} Hz'].join(', '),
                  trailing: heard == null ? null : Text(prefs.system ? 'Android' : 'Lume', style: context.c.button.weight(600).copyWith(color: context.c.accentOnBg)),
                ),
              ),
              ...decoderChoices(prefs),
            ]),
            note: 'Você escolhe qual toca as suas músicas. Também dá para trocar nos Ajustes.',
          ),
        ),
      ]);
}

/// Bit perfect, com o motivo quando está ligado e o Android não confirmou.
class _BitPerfect extends StatelessWidget {
  const _BitPerfect(this.player);

  final LumePlayer player;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: player.output,
        builder: (context, output, _) => Pick((l) => l.bitPerfect, (context, on) {
          final c = context.c;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchRow(
                'Bit perfect',
                !on
                    ? 'Com DAC ou fone USB, entrega o som do arquivo sem mexer em nada'
                    : output.bitPerfect
                        ? 'Confirmado: o Android entrega o som sem converter'
                        : LabsLink.sdk < 34
                            ? 'Ligado, mas precisa do Android 14 ou mais novo'
                            : output.kind == 'usb'
                                ? 'Ligado, mas o Android não confirmou neste aparelho USB'
                                : 'Ligado, esperando um DAC ou fone USB',
                on,
                (v) => LabsLink.change({'bitPerfect': v}),
                beta: true,
              ),
              if (on)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    '${output.bitPerfect ? 'Agora' : 'Quando começar a valer'}, equalização, efeitos, fades e perfil do fone ficam em pausa.',
                    style: c.small.copyWith(color: c.accentOnBg, height: 1.45),
                  ),
                ),
            ],
          );
        }),
      );
}
