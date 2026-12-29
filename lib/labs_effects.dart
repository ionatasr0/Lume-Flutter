import 'package:flutter/material.dart';

import 'labs.dart';
import 'labs_screen.dart';
import 'labs_widgets.dart';
import 'player.dart';
import 'settings_parts.dart';
import 'theme.dart';
import 'widgets.dart';

/// Labs › Efeitos.
class EffectsPage extends StatelessWidget {
  const EffectsPage({super.key, required this.player});

  final LumePlayer player;

  void _off(BuildContext context) {
    final before = LabsLink.effectsOff();
    say(context, 'Efeitos desligados.', undo: () => LabsLink.change(before));
  }

  @override
  Widget build(BuildContext context) => LabsPage('Efeitos', player, [
        const SizedBox(height: 22),
        SettingsGroup([
          Pick((l) => l.effects.join(', '), (context, names) {
            final n = names.isEmpty ? 0 : LabsLink.labs.value!.effects.length;
            return SettingsRow(
              switch (n) { 0 => 'Nenhum efeito ligado', 1 => '1 efeito ligado', _ => '$n efeitos ligados' },
              n == 0 ? 'A música toca como foi gravada' : names,
              trailing: SettingsButton('Desligar tudo', n == 0 ? null : () => _off(context)),
            );
          }),
        ]),
        SettingsSection(
          'Velocidade',
          SettingsGroup([
            const _Speeds(),
            Pick(
              (l) => (l.speed, l.on('keepPitch')),
              (context, now) => StepSlider(
                'Velocidade',
                now.$1,
                (v) => LabsLink.change({'speed': v}),
                min: 50,
                max: 200,
                step: 5,
                shown: times,
                about: (v) => v == 100 ? 'Do jeito que foi gravada' : now.$2 ? 'Só a velocidade muda, a voz continua igual' : 'Velocidade e tom mudam juntos',
              ),
            ),
            Pick(
              (l) => l.on('keepPitch'),
              (context, on) => SwitchRow('Manter o tom', 'Acelera ou desacelera sem deixar a voz fina ou grossa', on, (v) => LabsLink.change({'keepPitch': v})),
            ),
          ]),
        ),
        SettingsSection(
          'Espaço',
          SettingsGroup([
            const LevelRow('reverb', 'Reverb', 'Como se tocasse em uma sala grande', [20, 45, 70], along: {'reverbType': 0, 'reverbSize': 60, 'reverbDamp': 40, 'reverbPreDelay': 20}),
            const LevelRow('echo', 'Eco', 'O som repete e vai sumindo', [15, 30, 50], along: {'echoTime': 320, 'echoFeedback': 35}),
            const LevelRow('wide', 'Surround', 'Abre o som para os lados', [35, 65, 100]),
            Pick(
              (l) => l.on('spin'),
              (context, on) => SwitchRow('Surround giratório 8D', 'O som gira em volta da cabeça. Use fone.', on, (v) => LabsLink.change({'spin': v, if (v) ...const {'spinSpeed': 35, 'spinDepth': 100}})),
            ),
          ]),
        ),
        const SettingsSection(
          'Som',
          SettingsGroup([
            LevelRow('toneBass', 'Grave', 'Mais peso', [3, 6, 9]),
            LevelRow('toneTreble', 'Agudo', 'Mais ponta', [3, 6, 9]),
            LevelRow('exciter', 'Brilho', 'Mais ar e detalhe lá em cima', [30, 60, 90]),
            LevelRow('deEsser', 'Menos "S"', 'Suaviza vozes e gravações estridentes', [30, 60, 90]),
            LevelRow('chorus', 'Chorus', 'Engorda o som, como mais gente tocando', [30, 60, 90]),
            LevelRow('night', 'Volume noturno', 'O baixinho sobe e o alto desce', [1, 2], names: ['Não', 'Leve', 'Forte']),
          ]),
        ),
      ]);
}

/// Os quatro jeitos prontos, dois por linha. Todos mudam o tom junto.
class _Speeds extends StatelessWidget {
  const _Speeds();

  static const _all = [(100, 'Normal', 'Original'), (85, 'Slowed', '0,85×, mais grave'), (115, 'Speed up', '1,15×, mais agudo'), (125, 'Nightcore', '1,25×, mais agudo')];

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Pick((l) => (l.speed, l.on('keepPitch')), (context, now) {
          final c = context.c;
          Widget button((int, String, String) it) {
            final (speed, name, about) = it;
            final on = now.$1 == speed && (speed == 100 || !now.$2);
            final ink = on ? c.accentInk : c.text;
            return Expanded(
              child: Semantics(
                selected: on,
                child: Tap(
                  onTap: () => LabsLink.change({'speed': speed, 'keepPitch': false}),
                  label: '$name, $about',
                  color: on ? c.accent : c.surface3,
                  press: 0.97,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 58),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2,
                      children: [
                        Text(name, textAlign: TextAlign.center, style: c.button.weight(600).copyWith(color: ink)),
                        Text(about, textAlign: TextAlign.center, style: c.tiny.copyWith(color: on ? ink : c.muted)),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return Column(
            spacing: 6,
            children: [
              for (var i = 0; i < 4; i += 2)
                IntrinsicHeight(child: Row(spacing: 6, crossAxisAlignment: CrossAxisAlignment.stretch, children: [button(_all[i]), button(_all[i + 1])])),
            ],
          );
        }),
      );
}
