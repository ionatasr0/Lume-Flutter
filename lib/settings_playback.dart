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
              _Normalize(player, prefs.normalize),
              SwitchRow('Pausar no volume zero', 'Zerou o volume, a música para no ponto em que está', prefs.pauseAtZero, (on) => PrefsLink.change({'pauseAtZero': on})),
            ]),
          ),
        ]),
      );
}

/// Músicas no mesmo volume, pelo que está escrito no arquivo de cada uma.
class _Normalize extends StatefulWidget {
  const _Normalize(this.player, this.mode);

  final LumePlayer player;
  final String mode;

  @override
  State<_Normalize> createState() => _NormalizeState();
}

class _NormalizeState extends State<_Normalize> {
  static const _choices = [('off', 'Desligada'), ('track', 'Por música'), ('album', 'Por álbum')];
  Object? _asked;
  String? _now;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_ask);
    _ask();
  }

  @override
  void didUpdateWidget(_Normalize old) {
    super.didUpdateWidget(old);
    _ask();
  }

  @override
  void dispose() {
    widget.player.removeListener(_ask);
    super.dispose();
  }

  Future<void> _ask() async {
    final id = widget.player.current?.song.id;
    final asked = (id, widget.mode);
    if (asked == _asked) return;
    _asked = asked;
    _now = null;
    if (id == null || widget.mode == 'off') return;
    // A escolha nova precisa chegar ao Kotlin antes da pergunta.
    await PrefsLink.settled;
    final db = await PrefsLink.gain(id);
    if (!mounted || asked != _asked) return;
    setState(() => _now = switch (db) {
          null => 'A música de agora não traz esse volume no arquivo: toca como está.',
          < -0.05 => 'A música de agora toca ${(-db).toStringAsFixed(1).replaceAll('.', ',')} dB mais baixa.',
          _ => 'A música de agora já é baixa: toca como está.',
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Normalização de volume', style: c.body),
          Chips([for (final (key, name) in _choices) LabChip(name, () => PrefsLink.change({'normalize': key}), on: key == widget.mode)]),
          const SizedBox(height: 12),
          Text(
            switch (widget.mode) {
              'off' => 'Cada música toca no volume em que foi gravada.',
              'album' => 'Abaixa os álbuns mais altos e mantém a diferença entre as faixas de cada um. Vale para arquivos com ReplayGain.',
              _ => 'Abaixa as músicas mais altas para ficarem parecidas com as outras. Vale para arquivos com ReplayGain.',
            },
            style: c.small.copyWith(height: 1.45),
          ),
          if (_now != null && widget.mode != 'off') Padding(padding: const EdgeInsets.only(top: 8), child: Text(_now!, style: c.small.copyWith(height: 1.45, color: c.text))),
        ],
      ),
    );
  }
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
