import 'dart:async';

import 'package:flutter/material.dart';

import 'labs_widgets.dart';
import 'player.dart';
import 'prefs.dart';
import 'settings_parts.dart';
import 'song.dart';
import 'theme.dart';

/// Ajustes › Reprodução.
class PlaybackSettings extends StatelessWidget {
  const PlaybackSettings({super.key, required this.player});

  final LumePlayer player;

  @override
  Widget build(BuildContext context) => PrefsBuilder(
        (context, prefs) => SettingsPage('Reprodução', [
          SettingsSection('Entre as músicas', SettingsGroup(fadeSliders(prefs)), note: 'É o mesmo fade do Labs. Mudou em um, muda no outro.'),
          SettingsSection(
            'Timer',
            SettingsGroup([
              _Timer(player),
              SwitchRow('Terminar a faixa atual', 'Quando o tempo acaba, espera a música chegar ao fim', prefs.timerFinish, (on) => PrefsLink.change({'timerFinish': on})),
            ]),
            note: 'É o mesmo timer do player. Ligou em um, aparece no outro.',
          ),
          SettingsSection(
            'No player',
            SettingsGroup([
              _Badge(player, prefs),
              SwitchRow('Nome do fone', 'Por onde o som está saindo', prefs.showPhone, (on) => PrefsLink.change({'showPhone': on})),
              SwitchRow('Tipo de arquivo', 'O formato, os bits e a taxa da música', prefs.showFile, (on) => PrefsLink.change({'showFile': on})),
            ]),
          ),
          SettingsSection('Decodificador', SettingsGroup(decoderChoices(prefs)), note: 'Você escolhe qual toca as suas músicas. Também dá para trocar no Labs.'),
          SettingsSection(
            'Volume',
            SettingsGroup([
              SwitchRow('Pausar no volume zero', 'Zerou o volume, a música para no ponto em que está', prefs.pauseAtZero, (on) => PrefsLink.change({'pauseAtZero': on})),
            ]),
          ),
        ]),
      );
}

class _Timer extends StatefulWidget {
  const _Timer(this.player);

  final LumePlayer player;

  @override
  State<_Timer> createState() => _TimerState();
}

class _TimerState extends State<_Timer> {
  static const _choices = [(null, 'Não'), (15, '15 min'), (30, '30 min'), (60, '1 hora')];
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    // A frase conta os minutos que faltam.
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => widget.player.sleepAt.value == null ? null : setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([widget.player.sleepAt, widget.player.sleepMinutes]),
        builder: (context, _) {
          final left = widget.player.sleepLeft;
          final chosen = widget.player.sleepMinutes.value;
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Chips(top: 0, [
                  for (final (minutes, name) in _choices) LabChip(name, () => widget.player.sleep(minutes), on: left == null ? minutes == null : minutes == chosen && minutes != null),
                ]),
                const SizedBox(height: 12),
                Text(
                  switch (left) { null => 'Sem hora para parar.', 0 => 'A música para no fim desta faixa.', final n => 'A música para daqui a $n min.' },
                  style: context.c.small,
                ),
              ],
            ),
          );
        },
      );
}

/// Como a linha do player vai ficar.
class _Badge extends StatelessWidget {
  const _Badge(this.player, this.prefs);

  final LumePlayer player;
  final Prefs prefs;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([player, player.output, player.heard]),
        builder: (context, _) {
          final song = player.current?.song;
          final heard = player.heard.value;
          final parts = [
            if (prefs.showPhone) player.output.value.name,
            if (prefs.showFile) song == null ? 'FLAC, 16 bits, 44,1 kHz' : fileLine(song, heard?.id == song.id ? heard!.file : null),
          ];
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(parts.isEmpty ? 'Nada aparece embaixo do nome' : parts.join('  |  '), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.c.small.copyWith(color: parts.isEmpty ? null : context.c.text)),
          );
        },
      );
}
