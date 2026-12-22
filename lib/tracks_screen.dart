import 'package:flutter/material.dart';

import 'diary.dart';
import 'dock.dart';
import 'icons.dart';
import 'look.dart';
import 'menu.dart';
import 'motion.dart';
import 'player.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'song.dart';
import 'song_row.dart';
import 'song_store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Faixas: filtros por pasta, Tocar, Aleatório e Organizar (ordem e lista, 2×2, 3×3 ou 4×4).
class TracksScreen extends StatefulWidget {
  const TracksScreen({super.key, required this.player, required this.store});

  final LumePlayer player;
  final SongStore store;

  @override
  State<TracksScreen> createState() => _TracksScreenState();
}

class _TracksScreenState extends State<TracksScreen> with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late final _clock = AnimationController(vsync: this, duration: Duration(milliseconds: (Enter.seconds * 1000).round()));
  String? _folder;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_arrived);
    _arrived();
  }

  void _arrived() {
    if (widget.store.state == StoreState.ready && _clock.isDismissed) _clock.forward();
  }

  @override
  void dispose() {
    widget.store.removeListener(_arrived);
    _clock.dispose();
    super.dispose();
  }

  // A lista pronta fica guardada: só é refeita quando muda a biblioteca, a pasta ou a ordem.
  List<Song> _made = const [];
  Object? _madeFrom;

  List<Song> _arranged() {
    final Look(:sort, :descending) = Look.now;
    final songs = widget.store.songs;
    final from = (songs, _folder, sort, descending);
    if (from == _madeFrom) return _made;
    _madeFrom = from;
    return _made = arrange(_folder == null ? songs : [for (final s in songs) if (s.folder == _folder) s], sort, descending: descending);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, Look.now]),
      builder: (context, _) => switch (widget.store.state) {
        StoreState.loading => Center(child: CircularProgressIndicator(color: context.c.accentOnBg)),
        StoreState.denied => _Welcome(onAllow: widget.store.load),
        StoreState.failed => _Problem(widget.store.problem, onRetry: widget.store.load),
        StoreState.ready => _library(context),
      },
    );
  }

  Widget _library(BuildContext context) {
    final songs = _arranged();
    final folders = widget.store.folders;
    if (_folder != null && folders.every((f) => f.path != _folder)) _folder = null;
    final from = folders.where((f) => f.path == _folder).firstOrNull?.name ?? 'Todas as músicas';
    final columns = Look.now.columns;

    void play(int start) => widget.player.playSongs(songs, start: start, from: from);
    // Só os primeiros entram em cascata, e só na abertura do app.
    Widget enter(int i, Widget child) => _clock.isCompleted ? child : Enter(clock: _clock, index: i, child: child);

    final Widget body;
    if (columns == 1) {
      body = SliverFixedExtentList.builder(
        itemExtent: SongRow.heightOf(context),
        itemCount: songs.length,
        itemBuilder: (context, i) {
          final row = SongRow(player: widget.player, song: songs[i], onTap: () => play(i));
          return i < 14 ? enter(i, row) : row;
        },
      );
    } else {
      final width = (MediaQuery.sizeOf(context).width - 40 - 14 * (columns - 1)) / columns;
      body = SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 14,
            mainAxisSpacing: 18,
            mainAxisExtent: width + SongTile.textHeight(context, small: columns == 4),
          ),
          itemCount: songs.length,
          itemBuilder: (context, i) {
            final tile = SongTile(player: widget.player, song: songs[i], small: columns == 4, onTap: () => play(i));
            return i < 8 ? enter(2 + i ~/ 2, tile) : tile;
          },
        ),
      );
    }
    return Rolling(
      builder: (context, physics) => CustomScrollView(
        physics: physics,
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverToBoxAdapter(
              child: enter(
                0,
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Row(
                    children: [
                      Expanded(child: Text('Faixas', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.c.pageTitle)),
                      Btn(Glyphs.search, 'Buscar', () => Shell.of(context).openPage(SearchScreen(player: widget.player, store: widget.store)), iconSize: 22),
                      Btn(Glyphs.sliders, 'Ajustes', () => Shell.of(context).openPage(SettingsScreen(player: widget.player, store: widget.store)), iconSize: 22),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (songs.isEmpty && widget.store.songs.isEmpty)
            const SliverToBoxAdapter(child: _Empty())
          else
            SliverToBoxAdapter(
              child: enter(
                1,
                Column(
                  children: [
                    // Com uma pasta só, o filtro seria igual a "Tudo".
                    if (folders.length > 1) _FolderTabs(folders, _folder, (path) => setState(() => _folder = path)),
                    Padding(
                      padding: EdgeInsets.fromLTRB(20, 12, 20, columns == 1 ? 6 : 18),
                      child: Row(
                        children: [
                          MainAction('Tocar', Glyphs.play, () => play(0)),
                          const SizedBox(width: 8),
                          Btn(Glyphs.shuffle, 'Aleatório', () => widget.player.playSongs(songs, shuffle: true, from: from), bg: context.c.surface2),
                          const Spacer(),
                          Builder(
                            builder: (context) => TextAction('Organizar', () => _organize(context), glyph: columns == 1 ? Glyphs.rows : Glyphs.grid),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          body,
          SliverToBoxAdapter(child: SizedBox(height: Dock.space(context, withTabs: true))),
        ],
      ),
    );
  }
}

/// A lista na ordem escolhida. Nome ignora traços e aspas do começo, como no Lume.
List<Song> arrange(List<Song> songs, SongSort sort, {required bool descending}) {
  final names = <int, String>{};
  String name(Song s) => names[s.id] ??= s.title.toLowerCase().replaceFirst(RegExp(r'''^[- "'(]+'''), '');
  // A posição original desempata: a ordenação do Dart não garante isso sozinha.
  final order = List.generate(songs.length, (i) => i);
  order.sort((a, b) {
    final by = switch (sort) {
      SongSort.nome => name(songs[a]).compareTo(name(songs[b])),
      SongSort.recentes => songs[a].added.compareTo(songs[b].added),
      SongSort.ano => songs[a].year.compareTo(songs[b].year),
    };
    return by != 0 ? by : a.compareTo(b);
  });
  return [for (final i in descending ? order.reversed : order) songs[i]];
}

/// O menu fica aberto enquanto se escolhe, para combinar ordem e visual de uma vez.
void _organize(BuildContext anchor) => showLumeMenu(
      anchor,
      (context) => ListenableBuilder(
        listenable: Look.now,
        builder: (context, _) {
          final look = Look.now;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const MenuLabel('Ordenar por'),
              MenuSegments([for (final s in SongSort.values) s.label], look.sort.index, (i) {
                // Nome começa em A→Z; datas começam pelo mais novo.
                final sort = SongSort.values[i];
                look.change(sort: sort, descending: sort != SongSort.nome);
              }),
              const SizedBox(height: 6),
              MenuSegments(const ['Crescente', 'Decrescente'], look.descending ? 1 : 0, (i) => look.change(descending: i == 1)),
              const MenuLabel('Visual'),
              MenuGrids(look.columns, (n) => look.change(columns: n)),
            ],
          );
        },
      ),
    );

/// Uma lista que rola: mede os quadros e respeita a escolha de rolagem do Diagnóstico.
class Rolling extends StatefulWidget {
  const Rolling({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollPhysics? physics) builder;

  @override
  State<Rolling> createState() => _RollingState();
}

class _RollingState extends State<Rolling> {
  Measure? _measure;

  void _stop() {
    if (_measure case final m?) Smooth.end(m);
    _measure = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis != Axis.vertical) return false;
          if (n is ScrollStartNotification) _measure ??= Smooth.begin('Rolagem');
          if (n is ScrollEndNotification) _stop();
          return false;
        },
        child: ValueListenableBuilder(
          valueListenable: Lab.looseScroll,
          builder: (context, loose, _) => widget.builder(context, loose ? const BouncingScrollPhysics() : null),
        ),
      );
}

/// Filtros de pasta em abas de texto, com um traço embaixo da escolhida.
class _FolderTabs extends StatelessWidget {
  const _FolderTabs(this.folders, this.current, this.onPick);

  final List<({String path, String name})> folders;
  final String? current;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget tab(String label, String? path) {
      final on = path == current;
      return Semantics(
        selected: on,
        child: Tap(
          onTap: () => onPick(path),
          label: label,
          radius: BorderRadius.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: c.accentOnBg.withValues(alpha: on ? 1 : 0)))),
              child: Center(
                widthFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 180),
                    style: c.button.weight(600).copyWith(color: on ? c.text : c.muted),
                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      height: 44,
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.surface3))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        child: Row(children: [tab('Tudo', null), for (final f in folders) tab(f.name, f.path)]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Drawn(Glyphs.note, size: 40, color: context.c.muted),
            const SizedBox(height: 12),
            Text('Nenhuma música encontrada no aparelho.', textAlign: TextAlign.center, style: context.c.body),
            const SizedBox(height: 6),
            Text('Coloque músicas na pasta Música ou Download e elas aparecem aqui.', textAlign: TextAlign.center, style: context.c.small),
          ],
        ),
      );
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Drawn(Glyphs.note, size: 72, color: context.c.accentOnBg),
            const SizedBox(height: 20),
            Text('Bem-vindo ao Lume.', textAlign: TextAlign.center, style: context.c.pageTitle),
            const SizedBox(height: 12),
            Text(
              'Para tocar suas músicas, o Lume precisa ler os arquivos de áudio do aparelho. Nada sai do seu celular. '
              'Se o Android não perguntar de novo, libere nos ajustes do app.',
              textAlign: TextAlign.center,
              style: context.c.small.copyWith(fontSize: 13.8),
            ),
            const SizedBox(height: 28),
            MainAction('Permitir acesso às músicas', null, onAllow),
          ],
        ),
      );
}

class _Problem extends StatelessWidget {
  const _Problem(this.text, {required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(text, textAlign: TextAlign.center, style: context.c.small),
            const SizedBox(height: 16),
            MainAction('Tentar de novo', Glyphs.refresh, onRetry),
          ],
        ),
      );
}
