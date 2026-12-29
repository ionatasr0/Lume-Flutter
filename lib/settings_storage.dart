import 'package:flutter/material.dart';

import 'dialogs.dart';
import 'library.dart';
import 'look.dart';
import 'prefs.dart';
import 'rest.dart';
import 'settings_parts.dart';
import 'song.dart';
import 'song_store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Ajustes › Armazenamento.
class StorageSettings extends StatefulWidget {
  const StorageSettings({super.key, required this.store});

  final SongStore store;

  @override
  State<StorageSettings> createState() => _StorageSettingsState();
}

class _StorageSettingsState extends State<StorageSettings> {
  Space? _space;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _measure(PrefsLink.space());
  }

  Future<void> _measure(Future<Space?> asking) async {
    final now = await asking;
    if (mounted) setState(() => _space = now);
  }

  Future<void> _backup() async {
    setState(() => _busy = true);
    final ok = await PrefsLink.backup();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok != null) say(context, ok ? 'Backup salvo' : 'Não consegui gravar o backup nesse lugar');
  }

  Future<void> _restore() async {
    final sure = await askYes(
      context,
      'Restaurar um backup?',
      'Os ajustes ficam como estavam no backup. As playlists e favoritas dele entram junto das que você já tem, e nenhuma some.',
      yes: 'Escolher arquivo',
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    final back = await PrefsLink.restore();
    if (back != null && back.ok) await _apply();
    if (!mounted) return;
    setState(() => _busy = false);
    if (back == null) return;
    say(
      context,
      back.ok
          ? 'Backup restaurado: ${plural(back.playlists, 'playlist', 'playlists')} e ${plural(back.favorites, 'favorita', 'favoritas')}'
          : 'Esse arquivo não é um backup do Lume. Nada mudou',
    );
  }

  /// O que só é lido na abertura do app.
  Future<void> _apply() async {
    await Look.reload();
    Rest.auto.value = await Library.autoRest();
    Rest.amoled.value = await Library.amoledRest();
    await widget.store.load();
  }

  static String _when(DateTime? at) {
    if (at == null) return 'Nenhum ainda';
    final now = DateTime.now();
    if (now.difference(at).inMinutes < 2) return 'Agora mesmo';
    String two(int n) => n.toString().padLeft(2, '0');
    final time = '${two(at.hour)}:${two(at.minute)}';
    return DateUtils.isSameDay(now, at) ? 'Hoje, $time' : '${two(at.day)}/${two(at.month)}/${at.year}, $time';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final space = _space;
    final total = space == null ? 0 : space.covers + space.lyrics;
    return SettingsPage('Armazenamento', [
      SettingsSection(
        'Backup e restauração',
        SettingsGroup([
          PrefsBuilder((context, prefs) => SettingsRow('Último backup', _when(prefs.lastBackup))),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SettingsButton('Fazer backup', _busy ? null : _backup, main: true),
                SettingsButton('Restaurar', _busy ? null : _restore),
              ],
            ),
          ),
        ]),
        note: 'Guarda playlists, favoritas, pastas ocultadas e ajustes em um arquivo que você leva para outro celular. As músicas não vão junto.',
      ),
      SettingsSection(
        'Espaço usado pelo Lume',
        SettingsGroup([
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(space == null ? '…' : _size(total), style: c.title.copyWith(fontSize: 28)),
                Text('em arquivos temporários', style: c.small),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 8,
                    child: ColoredBox(
                      color: c.surface3,
                      child: total == 0
                          ? const SizedBox.expand()
                          : Row(
                              children: [
                                Expanded(flex: 1 + space!.covers * 1000 ~/ total, child: ColoredBox(color: c.accentOnBg, child: const SizedBox.expand())),
                                Expanded(flex: 1 + space.lyrics * 1000 ~/ total, child: ColoredBox(color: c.text, child: const SizedBox.expand())),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _Row(c.accentOnBg, 'Cache de capas', space?.covers, () {
            Library.forgetMosaics();
            _measure(PrefsLink.clearCovers());
          }),
          _Row(c.text, 'Letras online', space?.lyrics, () => _measure(PrefsLink.clearLyrics())),
        ]),
        note: 'Limpar não apaga nenhuma música. As capas são refeitas a partir dos arquivos, e as letras são buscadas de novo quando precisar.',
      ),
    ]);
  }
}

String _size(int bytes) => bytes < 1024 ? '0 KB' : fileSize(bytes);

class _Row extends StatelessWidget {
  const _Row(this.color, this.name, this.bytes, this.onClear);

  final Color color;
  final String name;
  final int? bytes;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          spacing: 12,
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [Text(name, style: context.c.body), Text(bytes == null ? '…' : _size(bytes!), style: context.c.small)]),
            ),
            SettingsButton('Limpar', (bytes ?? 0) == 0 ? null : onClear, label: 'Limpar ${name.toLowerCase()}'),
          ],
        ),
      );
}
