import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dock.dart';
import 'icons.dart';
import 'landscape.dart';
import 'library.dart';
import 'move_sheet.dart';
import 'playlist_dialogs.dart';
import 'playlists.dart';
import 'shell.dart';
import 'shelves.dart';
import 'song.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Tray { none, playlists, folders }

/// Onde a música pode ser solta. [playlist] nulo é "Nova playlist"; [folder] é mudar de pasta: para [to]
/// ou, sem ele, para a folha com todas.
typedef _Spot = ({int? playlist, bool folder, Folder? to});

/// Levar uma música com o dedo: na aba Playlists abre uma bandeja com as listas; na aba Pastas, a mudança
/// de pasta. Nas telas sem a barra, a bandeja já abre com as duas coisas.
class SongDrag extends ChangeNotifier {
  SongDrag(this._shell);

  final ShellState _shell;

  Song? song;

  /// Nas grades vai só a capa; nas listas, a linha.
  bool square = false;
  Size size = Size.zero;

  /// Onde está o dedo, na tela.
  final at = ValueNotifier(Offset.zero);
  _Tray _tray = _Tray.none;
  _Spot? _over;
  List<_Spot> _spots = const [];

  /// As pastas que aparecem na tela e recebem a música direto (os filtros de Faixas).
  final _drops = <_FolderDropState>{};

  static const _width = 236.0;
  static const _label = 22.0;
  static const _chip = 46.0;
  static const _gap = 4.0;

  bool get _wide => landscape(_shell.context);

  MediaQueryData get _screen => MediaQuery.of(_shell.context);

  /// Onde a aba está; nulo se ela não aparece, por outra tela estar por cima ou por estar escondida nos Ajustes.
  Rect? _tab(LumeTab tab) {
    final tabs = _shell.tabs.value;
    final index = tabs.indexOf(tab);
    if (!_shell.showsTabs || index < 0) return null;
    if (_wide) {
      final rail = Rail.area(_screen);
      final each = (rail.height - 12) / tabs.length;
      return Rect.fromLTWH(0, rail.top + 6 + each * index, rail.right, each);
    }
    final Size(:width, :height) = _screen.size;
    final each = (width - 12) / tabs.length;
    return Rect.fromLTRB(6 + each * index, height - _screen.viewPadding.bottom - Dock.tabs, 6 + each * (index + 1), height);
  }

  Rect get _trayArea {
    final Size(:width, :height) = _screen.size;
    final tab = _tab(_tray == _Tray.folders ? LumeTab.pastas : LumeTab.playlists);
    final tall = 16 + _label + _spots.length * (_chip + _gap);
    if (_wide) {
      final insets = _screen.viewPadding;
      // Ao lado da aba; nas telas sem abas, no canto, longe do miniplayer.
      final top = ((tab?.center.dy ?? height / 2) - tall / 2).clamp(insets.top + 8, max(insets.top + 8, height - insets.bottom - 8 - tall)).toDouble();
      return Rect.fromLTWH(tab == null ? width - insets.right - _width - 12 : tab.right + 8, top, _width, tall);
    }
    final center = (tab?.center.dx ?? width / 2).clamp(_width / 2 + 8, width - _width / 2 - 8);
    return Rect.fromLTWH(center - _width / 2, (tab == null ? height - 200 : tab.top - 8) - tall, _width, tall);
  }

  Rect _spotArea(int i) {
    final tray = _trayArea;
    return Rect.fromLTWH(tray.left + 8, tray.top + 8 + _label + _gap + i * (_chip + _gap), _width - 16, _chip);
  }

  void begin(Song song, {required bool square, required Size size, required Offset at}) {
    this.song = song;
    this.square = square;
    this.size = size;
    _tray = _Tray.none;
    _over = null;
    move(at);
    notifyListeners();
  }

  void move(Offset to) {
    at.value = to;
    final before = (_tray, _over);
    final (lists, folders) = (_tab(LumeTab.playlists), _tab(LumeTab.pastas));
    if (lists == null && folders == null) {
      _open(_inFolder ? _Tray.folders : _Tray.playlists);
    } else if (lists?.contains(to) ?? false) {
      _open(_Tray.playlists);
    } else if (folders?.contains(to) ?? false) {
      _open(_Tray.folders);
    } else if (_tray != _Tray.none) {
      // Vale até a barra, para o dedo poder subir sem a bandeja fechar no caminho.
      final area = _trayArea.inflate(24);
      if (!_way(area).contains(to)) _tray = _Tray.none;
    }
    _over = null;
    if (_tray != _Tray.none) {
      for (var i = 0; i < _spots.length; i++) {
        if (_spotArea(i).contains(to)) _over = _spots[i];
      }
    } else if (_shell.showsTabs && _shell.tab.value == LumeTab.faixas) {
      final drop = _drops.where((d) => d.holds(to)).firstOrNull;
      if (drop != null) _over = (playlist: null, folder: true, to: drop.widget.folder);
    }
    if (before == (_tray, _over)) return;
    if (_over != null || before.$1 != _tray && _tray != _Tray.none) HapticFeedback.selectionClick();
    notifyListeners();
  }

  /// Da bandeja até a barra.
  Rect _way(Rect area) => _wide ? Rect.fromLTRB(0, area.top, area.right, area.bottom) : Rect.fromLTRB(area.left, area.top, area.right, (_tab(LumeTab.pastas) ?? _tab(LumeTab.playlists))!.top + 1);

  void _open(_Tray tray) {
    if (_tray == tray) return;
    _tray = tray;
    final all = Playlists.all.value;
    List<_Spot> lists(int most) => [for (final p in all.skip(max(0, all.length - most))) (playlist: p.id, folder: false, to: null), (playlist: null, folder: false, to: null)];
    const sheet = (playlist: null, folder: true, to: null);
    _spots = switch (tray) {
      _Tray.none => const [],
      // As cinco mais novas, como no Lume; as outras estão em "Adicionar à playlist", no menu.
      _Tray.playlists => [...lists(_most), if (_tab(LumeTab.pastas) == null) sheet],
      // Sem a aba delas à mão, as playlists continuam ali embaixo das pastas.
      _Tray.folders when _tab(LumeTab.playlists) == null => [for (final f in _folders((_room - 4).clamp(1, 4))) (playlist: null, folder: true, to: f), sheet, ...lists(2)],
      _Tray.folders => [for (final f in _folders((_room - 1).clamp(1, 5))) (playlist: null, folder: true, to: f), sheet],
    };
  }

  bool get _inFolder => _shell.topPage?.startsWith('pasta ') ?? false;

  /// Destinos mais prováveis: as favoritas e depois as que têm mais músicas, sem a pasta onde ela já está.
  List<Folder> _folders(int most) {
    final shelves = _shell.widget.store.shelves;
    final starred = _shell.widget.player.starred.value;
    final now = song == null ? null : shelves.folderOf(song!)?.path;
    final all = [...shelves.folders.where((f) => f.path != now && f.target.isNotEmpty)]
      ..sort((a, b) => starred.contains(a.path) == starred.contains(b.path) ? b.songs.length.compareTo(a.songs.length) : (starred.contains(a.path) ? -1 : 1));
    return all.take(most).toList();
  }

  /// Quantas linhas cabem na altura da tela.
  int get _room {
    final MediaQueryData(:size, :viewPadding) = _screen;
    final free = _wide ? size.height - viewPadding.vertical - 32 : size.height - viewPadding.top - (_shell.showsTabs ? viewPadding.bottom + Dock.tabs + 8 : 200) - 24;
    return (free - 16 - _label) ~/ (_chip + _gap);
  }

  /// Deitado, só as que cabem na altura.
  int get _most {
    if (!_wide) return 5;
    final Size(:height) = _screen.size;
    final room = height - _screen.viewPadding.vertical - 32 - _label;
    return (room ~/ (_chip + _gap) - (_tab(LumeTab.playlists) == null || _tab(LumeTab.pastas) == null ? 2 : 1)).clamp(1, 5);
  }

  void cancel() {
    if (song == null) return;
    song = null;
    _tray = _Tray.none;
    _over = null;
    notifyListeners();
  }

  void drop() {
    final (song, over, onFolders) = (this.song, _over, _tab(LumeTab.pastas)?.contains(at.value) ?? false);
    cancel();
    if (song == null || (over == null && !onFolders)) return;
    if (over?.to case final to?) {
      moveTo(_shell, song, to.target);
    } else if (over == null || over.folder) {
      showMove(_shell, song);
    } else if (over.playlist case final id?) {
      addToPlaylist(_shell.context, id, song);
    } else {
      createPlaylistWith(_shell.context, song);
    }
  }

  @override
  void dispose() {
    at.dispose();
    super.dispose();
  }
}

/// Uma pasta na tela que recebe a música solta em cima dela.
class FolderDrop extends StatefulWidget {
  const FolderDrop({super.key, required this.folder, required this.builder});

  final Folder folder;

  /// [over]: a música está em cima.
  final Widget Function(BuildContext context, bool over) builder;

  @override
  State<FolderDrop> createState() => _FolderDropState();
}

class _FolderDropState extends State<FolderDrop> {
  late final _drag = Shell.of(context).songDrag;

  @override
  void initState() {
    super.initState();
    _drag._drops.add(this);
  }

  @override
  void dispose() {
    _drag._drops.remove(this);
    super.dispose();
  }

  bool holds(Offset at) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    return (Offset.zero & box.size).contains(box.globalToLocal(at));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _drag, builder: (context, _) => widget.builder(context, _drag._over?.to?.path == widget.folder.path && _drag._tray == _Tray.none));
}

/// Segurar e soltar chama [onHold]; segurar e mexer leva a música com o dedo.
class SongHold extends StatefulWidget {
  const SongHold({super.key, required this.song, this.square = false, required this.onHold, required this.child});

  final Song song;
  final bool square;
  final VoidCallback onHold;
  final Widget child;

  @override
  State<SongHold> createState() => _SongHoldState();
}

class _SongHoldState extends State<SongHold> {
  late final _drag = Shell.of(context).songDrag;
  bool _held = false;
  bool _going = false;

  void _start(LongPressStartDetails d) {
    HapticFeedback.mediumImpact();
    _going = false;
    setState(() => _held = true);
  }

  void _move(LongPressMoveUpdateDetails d) {
    if (_going) return _drag.move(d.globalPosition);
    if (d.offsetFromOrigin.distance < 24) return;
    _going = true;
    final Size(:width, :height) = context.size!;
    final side = width.clamp(0.0, 150.0);
    _drag.begin(widget.song, square: widget.square, size: widget.square ? Size.square(side) : Size(width.clamp(0.0, 340.0), height), at: d.globalPosition);
  }

  void _end() {
    final going = _going;
    _reset();
    going ? _drag.drop() : widget.onHold();
  }

  void _cancel() {
    if (!_held) return;
    if (_going) _drag.cancel();
    _reset();
  }

  void _reset() {
    _going = false;
    setState(() => _held = false);
  }

  @override
  void dispose() {
    // A lista mudou com o dedo no meio do caminho: a música não pode ficar pendurada na tela.
    if (_going) Future.microtask(_drag.cancel);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onLongPressStart: _start,
        onLongPressMoveUpdate: _move,
        onLongPressEnd: (_) => _end(),
        onLongPressCancel: _cancel,
        child: AnimatedScale(scale: _held ? 0.97 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
      );
}

/// Por cima de tudo: a bandeja e a música no dedo.
class SongDragLayer extends StatelessWidget {
  const SongDragLayer(this.drag, {super.key});

  final SongDrag drag;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: ListenableBuilder(
            listenable: drag,
            builder: (context, _) {
              final song = drag.song;
              if (song == null) return const SizedBox.shrink();
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (drag._tray != _Tray.none) Positioned.fromRect(key: ValueKey(drag._tray), rect: drag._trayArea, child: _TrayBox(drag)),
                  ValueListenableBuilder(
                    valueListenable: drag.at,
                    child: RepaintBoundary(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 140),
                        transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: ScaleTransition(scale: animation.drive(Tween(begin: 0.7, end: 1.0)), child: child)),
                        // Com a bandeja aberta vai só a capinha: o nome da playlist embaixo do dedo tem que aparecer.
                        child: drag._tray == _Tray.none && drag._over == null
                            ? Transform.scale(key: const ValueKey(false), scale: 1.06, child: _ghost(context, song))
                            : Center(key: const ValueKey(true), child: SizedBox.square(dimension: 40, child: Cover(song, radius: 12))),
                      ),
                    ),
                    builder: (context, at, child) => Positioned.fromRect(rect: Rect.fromCenter(center: at, width: drag.size.width, height: drag.size.height), child: child!),
                  ),
                ],
              );
            },
          ),
        ),
      );

  Widget _ghost(BuildContext context, Song song) {
    final c = context.c;
    if (drag.square) return Opacity(opacity: 0.96, child: Cover(song, px: Library.tile, radius: drag.size.width < 100 ? 12 : 18));
    return Container(
      padding: const EdgeInsets.only(left: 8, right: 12),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: c.line),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Row(
        children: [
          SizedBox.square(dimension: 42, child: Cover(song)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body),
                Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.tiny),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrayBox extends StatelessWidget {
  const _TrayBox(this.drag);

  final SongDrag drag;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final box = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.25,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(c.float, c.bg),
          borderRadius: const BorderRadius.all(Radius.circular(24)),
          border: Border.all(color: c.line),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: SongDrag._label,
                child: Padding(padding: const EdgeInsets.only(left: 8), child: Text(drag._tray == _Tray.folders ? 'Soltar para mudar de pasta' : 'Soltar numa playlist', maxLines: 1, overflow: TextOverflow.ellipsis, style: c.tiny)),
              ),
              for (final spot in drag._spots) ...[const SizedBox(height: SongDrag._gap), _spot(c, spot)],
            ],
          ),
        ),
      ),
    );
    return TweenAnimationBuilder(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      child: RepaintBoundary(child: box),
      builder: (context, t, child) => Opacity(opacity: t, child: Transform.scale(scale: 0.92 + 0.08 * t, alignment: Alignment.bottomCenter, child: child)),
    );
  }

  Widget _spot(Palette c, _Spot spot) {
    final on = drag._over == spot;
    final list = spot.playlist == null ? null : Playlists.find(spot.playlist!);
    final ink = on ? c.accentInk : c.text;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: SongDrag._chip,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: on ? c.accent : c.surface2, borderRadius: const BorderRadius.all(Radius.circular(16))),
      child: Row(
        children: [
          if (list == null) ...[Drawn(spot.folder ? Glyphs.folder : Glyphs.plus, size: 18, color: on ? c.accentInk : c.accentOnBg), const SizedBox(width: 10)],
          Expanded(child: Text(list?.name ?? spot.to?.name ?? (!spot.folder ? 'Nova playlist' : drag._tray == _Tray.folders ? 'Outra pasta…' : 'Mover de pasta'), maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body.copyWith(color: ink))),
          if (spot.to?.where.place == sdCard) Padding(padding: const EdgeInsets.only(left: 8), child: Text('SD', style: c.tiny.copyWith(color: on ? c.accentInk : null))),
          if (list != null) Padding(padding: const EdgeInsets.only(left: 8), child: Text(list.ids.contains(drag.song?.id) ? 'já está' : '${list.ids.length}', style: c.tiny.copyWith(color: on ? c.accentInk : null))),
        ],
      ),
    );
  }
}
