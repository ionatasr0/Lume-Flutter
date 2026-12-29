import 'package:flutter/material.dart';

import 'icons.dart';
import 'labs_widgets.dart';
import 'library.dart';
import 'lyrics.dart';
import 'prefs.dart';
import 'settings_parts.dart';
import 'song.dart';
import 'song_store.dart';
import 'theme.dart';

/// Ajustes › Biblioteca e tags.
class LibrarySettings extends StatelessWidget {
  const LibrarySettings({super.key, required this.store});

  static const route = 'biblioteca';
  final SongStore store;

  /// Um ajuste que muda quais músicas aparecem ou como elas se juntam.
  Future<void> _change(Map<String, Object?> changes) async {
    await PrefsLink.change(changes);
    await store.load();
  }

  static String _joined(Set<AlbumRule> rules) {
    if (rules.isEmpty) return 'Cada pasta vira um álbum separado, mesmo com o nome igual.';
    final names = [for (final r in AlbumRule.values) if (rules.contains(r)) r.label.toLowerCase()];
    final list = names.length == 1 ? names.first : '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
    final many = names.length > 1 || rules.contains(AlbumRule.compositor);
    return 'Faixas com $list ${many ? 'iguais' : 'igual'} ficam juntas em um álbum só.';
  }

  @override
  Widget build(BuildContext context) => SettingsPage('Biblioteca e tags', [
        SettingsSection(
          'Pastas',
          PrefsBuilder((context, prefs) => SettingsGroup([
                _Check(store),
                _Folders(store),
                StepSlider(
                  'Ignorar áudios curtos',
                  prefs.shortSeconds,
                  (v) => _change({'shortSeconds': v}),
                  max: 120,
                  step: 5,
                  shown: (v) => v == 0 ? 'Desligado' : '$v s',
                  about: (v) => v == 0 ? 'Todos os áudios entram na lista' : 'Menos de $v segundos não entra na lista',
                ),
              ])),
          note: 'Ocultar só tira da lista. O arquivo continua no celular.',
        ),
        SettingsSection(
          'Juntar em um álbum quando for igual',
          PrefsBuilder((context, prefs) {
            final rules = prefs.merge;
            void set(Set<AlbumRule> next) => _change({'merge': [for (final r in AlbumRule.values) if (next.contains(r)) r.name]});
            return SettingsGroup([
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Chips(top: 0, [
                      for (final r in AlbumRule.values) LabChip(r.label, () => set(rules.contains(r) ? rules.difference({r}) : {...rules, r}), on: rules.contains(r)),
                      LabChip('Não mesclar', () => set(const {}), on: rules.isEmpty),
                    ]),
                    const SizedBox(height: 12),
                    Text(_joined(rules), style: context.c.small.copyWith(height: 1.45)),
                  ],
                ),
              ),
            ]);
          }),
        ),
        SettingsSection(
          'Capas',
          PrefsBuilder((context, prefs) => SettingsGroup([
                SwitchRow('Usar imagem da pasta', 'folder.png, albumart.jpg e parecidas, quando a faixa não tem capa própria', prefs.folderArt, (on) => _change({'folderArt': on})),
              ])),
        ),
        const SettingsSection('Letras', _LyricsCard()),
      ]);
}

/// Procura músicas e imagens novas e conta o que achou.
class _Check extends StatefulWidget {
  const _Check(this.store);

  final SongStore store;

  @override
  State<_Check> createState() => _CheckState();
}

class _CheckState extends State<_Check> {
  bool _busy = false;
  bool _done = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    await PrefsLink.lookAgain();
    Library.forgetEmptyArt();
    await widget.store.load();
    if (mounted) setState(() {
        _busy = false;
        _done = true;
      });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final songs = plural(widget.store.songs.length, 'música', 'músicas');
          return SettingsRow(
            'Verificar pastas',
            _busy
                ? 'Procurando…'
                : widget.store.state != StoreState.ready
                    ? 'Não consegui ler as músicas. Tente de novo'
                    : _done
                        ? 'Tudo em dia, $songs'
                        : '$songs na biblioteca',
            trailing: SettingsButton('Verificar', _busy ? null : _run, label: 'Verificar pastas agora'),
          );
        },
      );
}

/// As pastas que têm música, cada uma com o botão de tirar ou devolver à lista.
class _Folders extends StatefulWidget {
  const _Folders(this.store);

  final SongStore store;

  @override
  State<_Folders> createState() => _FoldersState();
}

class _FoldersState extends State<_Folders> {
  List<FolderChoice> _folders = const [];
  bool _open = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.store.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final now = await PrefsLink.folders();
    if (mounted) setState(() => _folders = now);
  }

  Future<void> _hide(FolderChoice folder) async {
    final now = await PrefsLink.hideFolder(folder.path, hide: !folder.hidden);
    if (mounted) setState(() => _folders = now);
    await widget.store.load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final hidden = _folders.where((f) => f.hidden).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: _open,
          child: SettingsRow(
            'Pastas ocultadas',
            hidden == 0 ? 'Nenhuma' : plural(hidden, 'pasta fora da lista', 'pastas fora da lista'),
            onTap: () => setState(() => _open = !_open),
            trailing: RotatedBox(quarterTurns: _open ? 2 : 0, child: Drawn(Glyphs.chevronDown, size: 18, color: c.faint)),
          ),
        ),
        if (_open)
          for (final f in _folders)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                spacing: 12,
                children: [
                  Drawn(Glyphs.folder, size: 20, color: f.hidden ? c.faint : c.soft),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body.copyWith(fontSize: 14, color: f.hidden ? c.muted : c.text)),
                        Text(f.hidden ? 'Fora da lista, ${plural(f.count, 'música', 'músicas')}' : plural(f.count, 'música', 'músicas'), maxLines: 1, overflow: TextOverflow.ellipsis, style: c.small),
                      ],
                    ),
                  ),
                  SettingsButton(f.hidden ? 'Mostrar' : 'Ocultar', () => _hide(f), label: '${f.hidden ? 'Mostrar' : 'Ocultar'} ${f.name}'),
                ],
              ),
            ),
      ],
    );
  }
}

class _LyricsCard extends StatelessWidget {
  const _LyricsCard();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: LyricsLink.config,
        builder: (context, cfg, _) {
          final c = context.c;
          return SettingsGroup([
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Fonte preferida', style: c.body),
                  Chips(top: 10, [
                    LabChip('Online', () => LyricsLink.save(cfg.change(online: true)), on: cfg.online),
                    LabChip('Própria faixa', () => LyricsLink.save(cfg.change(online: false)), on: !cfg.online),
                  ]),
                  const SizedBox(height: 12),
                  Text(
                    cfg.online
                        ? 'Busca a letra na internet. Sem conexão, usa a que está na faixa.'
                        : 'Usa só a letra que está no arquivo ou ao lado dele. O Lume não acessa a internet.',
                    style: c.small.copyWith(height: 1.45),
                  ),
                ],
              ),
            ),
            SwitchRow('Palavra por palavra', 'Quando a letra tiver esse tempo marcado', cfg.word, (on) => LyricsLink.save(cfg.change(word: on))),
            StepSlider(
              'Tamanho do texto',
              cfg.size,
              (v) => LyricsLink.save(cfg.change(size: v)),
              min: LyricsConfig.smallest,
              max: LyricsConfig.biggest,
              shown: (v) => '$v',
              below: (context, v) {
                final style = c.title.weight(700).copyWith(fontSize: v.toDouble(), height: 1.3);
                return Padding(
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [Text('Este verso está tocando', style: style), Text('e este vem logo depois', style: style.copyWith(color: c.text.withValues(alpha: 0.42)))],
                  ),
                );
              },
            ),
          ]);
        },
      );
}
