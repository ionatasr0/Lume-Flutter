import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dialogs.dart';
import 'icons.dart';
import 'landscape.dart';
import 'library.dart';
import 'menu.dart';
import 'sheet.dart';
import 'shell.dart';
import 'shelves.dart';
import 'song.dart';
import 'theme.dart';
import 'widgets.dart';

/// "Mover de pasta", no menu do player.
void showMove(ShellState shell, Song song) => showSheet(shell, _MoveSheet(shell, song));

String _nameOf(String path) => path.split('/').last;

bool _onCard(String path) => path.startsWith('/storage/');

/// "Cartão SD › Music › Rock".
String _human(String path) => _onCard(path) ? [sdCard, ...path.split('/').skip(3)].join(' › ') : path.split('/').join(' › ');

const _accessWhy = 'Para mexer em qualquer pasta e no cartão SD, o Android pede o "Acesso a todos os arquivos". Ligue a chave do Lume na próxima tela e volte.';

/// Solta numa pasta: muda na hora, sem abrir a folha.
Future<void> moveTo(ShellState shell, Song song, String to) async {
  final places = await Library.places(song, brief: true);
  if (!shell.mounted) return;
  if (places.problem case final problem?) return say(shell.context, problem);
  if (places.now.toLowerCase() == to.toLowerCase()) return say(shell.context, 'Ela já está em ${_nameOf(to)}.');
  // Entre a memória e o cartão o arquivo é copiado: pode levar alguns segundos.
  if (_onCard(to) || _onCard(places.now)) say(shell.context, 'Movendo para ${_nameOf(to)}…');
  final int? made;
  try {
    made = await Library.moveFile(song.id, to);
  } on PlatformException catch (e) {
    if (!shell.mounted) return;
    if (e.code == 'acesso') {
      if (await askYes(shell.context, 'Falta uma permissão', _accessWhy, yes: 'Abrir ajustes', color: shell.context.c.accentOnBg)) await Library.openAccess();
      return;
    }
    return say(shell.context, e.code == 'desistiu' ? 'Você não confirmou no aviso do Android. Nada mudou.' : e.message ?? 'O Android não deixou mover o arquivo.');
  }
  if (shell.mounted) _moved(shell, places, made ?? song.id, to);
}

/// Avisa e deixa desfazer. [id] é o número da faixa no lugar novo.
void _moved(ShellState shell, Places places, int id, String to, {bool copy = false}) {
  shell.widget.store.load();
  say(
    shell.context,
    '${copy ? 'Copiada' : 'Movida'} para ${_nameOf(to)}',
    undo: !copy && !places.canReturn
        ? null
        : () async {
            try {
              await (copy ? Library.undoCopy(id) : Library.moveFile(id, places.now));
              shell.widget.store.load();
            } on PlatformException catch (e) {
              if (shell.mounted) say(shell.context, e.message ?? 'Não consegui desfazer.');
            }
          },
  );
}

class _MoveSheet extends StatefulWidget {
  const _MoveSheet(this.shell, this.song);

  final ShellState shell;
  final Song song;

  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  Places? _places;
  List<String> _folders = const [];
  String? _to;
  bool _copy = false;
  bool _naming = false;
  bool _busy = false;
  String? _trouble;
  final _name = TextEditingController();
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _read();
    // Voltou dos ajustes do Android: a permissão pode ter mudado.
    _life = AppLifecycleListener(onShow: () => _places?.anywhere == false ? _read() : null);
  }

  Future<void> _read() async {
    final places = await Library.places(widget.song);
    if (!mounted) return;
    setState(() {
      _places = places;
      _trouble = null;
      // Memória interna primeiro, depois o cartão.
      _folders = [...places.folders.where((f) => f.toLowerCase() != places.now.toLowerCase())]
        ..sort((a, b) => _onCard(a) == _onCard(b) ? fold(_nameOf(a)).compareTo(fold(_nameOf(b))) : (_onCard(a) ? 1 : -1));
    });
  }

  @override
  void dispose() {
    _life.dispose();
    _name.dispose();
    super.dispose();
  }

  String? get _badName {
    final name = _name.text.trim();
    if (name.isEmpty) return '';
    if (RegExp(r'[/\\\\:*?"<>|]').hasMatch(name) || name.startsWith('.')) return 'Sem / \\ : * ? " < > | nem ponto no começo.';
    return null;
  }

  /// A pasta nova fica em Music, no mesmo armazenamento da pasta escolhida.
  String get _newIn => _to != null && _onCard(_to!) ? '${_to!.split('/').take(3).join('/')}/Music' : 'Music';

  /// A pasta nasce quando a música chega nela.
  void _create() {
    if (_badName != null) return;
    final path = '$_newIn/${_name.text.trim()}';
    final same = _folders.where((f) => f.toLowerCase() == path.toLowerCase()).firstOrNull;
    setState(() {
      if (same == null) _folders = [path, ..._folders];
      _to = same ?? path;
      _naming = false;
      _name.clear();
    });
  }

  Future<void> _go() async {
    final (to, copy, shell, song, places) = (_to!, _copy, widget.shell, widget.song, _places!);
    setState(() {
      _busy = true;
      _trouble = null;
    });
    final int? made;
    try {
      made = await Library.moveFile(song.id, to, copy: copy);
    } on PlatformException catch (e) {
      if (!mounted) return;
      return setState(() {
        _busy = false;
        _trouble = e.code == 'acesso' ? 'Para essa pasta falta liberar o acesso a todos os arquivos, ali em cima.' : e.code == 'desistiu' ? 'Você não confirmou no aviso do Android. Nada mudou.' : e.message ?? 'O Android não deixou mover o arquivo.';
      });
    }
    if (mounted) Navigator.pop(context);
    if (!shell.mounted) return;
    _moved(shell, places, made ?? song.id, to, copy: copy);
  }

  String get _notice {
    final places = _places!;
    if (_copy) return 'O original continua onde está. A cópia ocupa mais espaço.';
    return [
      if (places.whatsapp) 'O áudio deixa de aparecer na conversa do WhatsApp.',
      if (!places.anywhere) 'O Android pode pedir sua confirmação.',
      if (!places.canReturn) 'Dessa pasta não dá para desfazer depois.',
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final places = _places;
    final twice = {for (final f in _folders) if (_folders.where((o) => _nameOf(o) == _nameOf(f)).length > 1) f};
    final now = places == null || places.now.isEmpty ? '' : ', agora em ${_nameOf(places.now)}';
    // Deitado, com o teclado aberto, não sobra altura para nada: a folha inteira rola.
    final wide = landscape(context);
    final sheet = Padding(
      padding: EdgeInsets.fromLTRB(20, 22, 20, 16 + MediaQuery.viewPaddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Mover para', style: c.title),
          const SizedBox(height: 2),
          Text('${widget.song.title}$now', maxLines: 2, overflow: TextOverflow.ellipsis, style: c.small),
          const SizedBox(height: 16),
          if (places == null)
            const SizedBox(height: 120)
          else if (places.problem case final problem?)
            Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(problem, style: c.body.weight(400)))
          else ...[
            if (!places.anywhere) _access(c),
            if (wide)
              for (final f in _folders) Padding(padding: const EdgeInsets.only(bottom: 6), child: _row(c, f, twice.contains(f)))
            else
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: max(300, MediaQuery.sizeOf(context).height * 0.42)),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: _folders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) => _row(c, _folders[i], twice.contains(_folders[i])),
                ),
              ),
            ),
            const SizedBox(height: 6),
            if (_naming) _newFolder(c) else Align(alignment: Alignment.centerLeft, child: TextAction('Nova pasta', () => setState(() => _naming = true), glyph: Glyphs.plus, color: c.accentOnBg)),
            const SizedBox(height: 10),
            MenuSegments(const ['Mover', 'Copiar'], _copy ? 1 : 0, (i) => setState(() => _copy = i == 1)),
            const SizedBox(height: 10),
            Text(_trouble ?? _notice, style: c.small.copyWith(color: _trouble == null ? c.soft : dangerRed)),
          ],
          const SizedBox(height: 16),
          Row(
            spacing: 10,
            children: [
              Expanded(child: Pill('Cancelar', null, () => Navigator.pop(context), bg: c.surface2, ink: c.text, height: 48)),
              if (places != null && places.problem == null)
                Expanded(
                  child: Opacity(
                    opacity: _to == null || _busy ? 0.45 : 1,
                    child: IgnorePointer(
                      ignoring: _to == null || _busy,
                      child: Pill(_busy ? (_copy ? 'Copiando…' : 'Movendo…') : (_copy ? 'Copiar aqui' : 'Mover aqui'), null, _go, bg: c.accent, ink: c.accentInk, height: 48),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return wide ? SingleChildScrollView(child: sheet) : sheet;
  }

  Widget _access(Palette c) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_accessWhy, style: c.small),
            const SizedBox(height: 4),
            TextAction('Liberar todas as pastas', Library.openAccess, glyph: Glyphs.folder, color: c.accentOnBg),
          ],
        ),
      );

  Widget _row(Palette c, String path, bool twice) {
    final on = path == _to;
    return Semantics(
      selected: on,
      child: Tap(
        onTap: () => setState(() => _to = path),
        label: _nameOf(path),
        color: on ? c.surface3 : c.surface2,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                Drawn(Glyphs.folder, size: 20, color: on ? c.accentOnBg : c.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_nameOf(path), maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body),
                      // Duas com o mesmo nome: diz de onde é cada uma.
                      if (twice || _onCard(path)) Text(_human(path), maxLines: 1, overflow: TextOverflow.ellipsis, style: c.tiny),
                    ],
                  ),
                ),
                if (on) Drawn(Glyphs.check, size: 18, color: c.accentOnBg),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _newFolder(Palette c) => ListenableBuilder(
        listenable: _name,
        builder: (context, _) {
          final bad = _badName;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _name,
                      autofocus: true,
                      maxLength: 60,
                      onSubmitted: (_) => _create(),
                      style: c.body,
                      cursorColor: c.accentOnBg,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: _onCard(_newIn) ? 'Nome da pasta no cartão' : 'Nome da pasta',
                        hintStyle: c.body.copyWith(color: c.muted),
                        filled: true,
                        fillColor: c.surface2,
                        border: const OutlineInputBorder(borderRadius: Corner.control, borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Opacity(opacity: bad == null ? 1 : 0.45, child: IgnorePointer(ignoring: bad != null, child: MainAction('Criar', null, _create))),
                ],
              ),
              if (bad != null && bad.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(bad, style: c.tiny.copyWith(color: dangerRed))),
            ],
          );
        },
      );
}
