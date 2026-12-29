import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'art.dart';
import 'diary.dart';
import 'flight.dart';
import 'icons.dart';
import 'landscape.dart';
import 'lyrics_feed.dart';
import 'lyrics_glimpse.dart';
import 'lyrics_panel.dart';
import 'menu.dart';
import 'motion.dart';
import 'player.dart';
import 'playlist_dialogs.dart';
import 'prefs.dart';
import 'rest.dart';
import 'shell.dart';
import 'slide.dart';
import 'song.dart';
import 'song_info.dart';
import 'sound_path.dart';
import 'theme.dart';
import 'widgets.dart';
import 'wallpaper.dart';

/// O cinza claro do que é secundário por cima da capa.
const _soft = Color(0xFFC9C6BE);
Color _on(double alpha) => Colors.white.withValues(alpha: alpha);

/// O player: a capa logo abaixo da barra de cima, dissolvida num fundo feito dela mesma, desfocado.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.player, required this.slide, required this.spots, required this.rest});

  final LumePlayer player;
  final Slide slide;
  final CoverSpots spots;
  final Rest rest;

  /// Onde a capa começa: logo embaixo da barra de cima.
  static double coverTop(BuildContext context) => MediaQuery.viewPaddingOf(context).top + 60;

  /// O respiro entre os botões e o que o Android ocupa embaixo, nos gestos ou nos três botões.
  static double foot(BuildContext context) => MediaQuery.viewPaddingOf(context).bottom + 20;

  /// Quanto ocupa tudo que fica embaixo da capa, com o tamanho de letra que a pessoa escolheu.
  static double _lower(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LyricsGlimpse.room(scaler) + 16 + scaler.scale(27) * 1.2 + 3 + scaler.scale(15) * 1.4 + SoundLine.height + 44 + 32 + scaler.scale(12) * 1.3 + 16 + 60 + foot(context);
  }

  /// Quadrada, da largura da tela; em tela baixa, só o que sobra em cima dos controles.
  static Size coverSize(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Size(screen.width, (screen.height - coverTop(context) - _lower(context)).clamp(100.0, screen.width));
  }

  /// Deitado, a capa ocupa a altura toda do lado esquerdo, ao lado da câmera.
  static Rect _side(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final insets = MediaQuery.viewPaddingOf(context);
    return Rect.fromLTWH(insets.left, 0, min(screen.height, (screen.width - insets.horizontal) * 0.46), screen.height);
  }

  static Rect coverRect(BuildContext context) => landscape(context) ? _side(context) : Offset(0, coverTop(context)) & coverSize(context);

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

/// A barra de cima do player. Fica por cima da capa, também enquanto ela voa, e leva o player para baixo.
class PlayerTopBar extends StatelessWidget {
  const PlayerTopBar({super.key, required this.player, required this.slide, required this.rest, required this.openQueue});

  final LumePlayer player;
  final Slide slide;
  final Animation<double> rest;
  final VoidCallback openQueue;

  @override
  Widget build(BuildContext context) {
    final bar = Material(
      type: MaterialType.transparency,
      child: ListenableBuilder(
        listenable: player,
        builder: (context, _) => switch (player.current?.song) { null => const SizedBox.shrink(), final song => _bar(context, song) },
      ),
    );
    final wide = landscape(context);
    final insets = MediaQuery.viewPaddingOf(context);
    return Padding(
      // Deitado, só em cima do lado direito: a capa fica livre.
      padding: wide ? EdgeInsets.only(left: PlayerScreen._side(context).right, right: insets.right) : EdgeInsets.zero,
      child: DragDown(
      slide: slide,
      child: AnimatedBuilder(
        animation: Listenable.merge([slide.position, rest]),
        // Só aparece quando a capa, no caminho dela, já passou por aqui. No descanso, some.
        builder: (context, child) => Opacity(opacity: ((slide.position.value - 0.6) / 0.35).clamp(0.0, 1.0) * max(0, 1 - rest.value * 1.8), child: child),
        // A barra tem altura fixa: a letra cresce até onde cabe.
        child: RepaintBoundary(child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: bar)),
      ),
      ),
    );
  }

  Widget _bar(BuildContext context, Song song) {
    final c = context.c;
    // No "repetir uma", a próxima é ela mesma.
    final next = player.loop == Loop.one ? song : player.upcoming.firstOrNull?.song;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, MediaQuery.viewPaddingOf(context).top + 8, 14, 8),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: Btn(Glyphs.chevronDown, 'Fechar player', slide.close, iconSize: 22)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Tocando de', maxLines: 1, style: c.tiny.copyWith(color: _soft)),
                  Text(player.origin.isEmpty ? song.album : player.origin, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.button.weight(600)),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 92,
            child: Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: Tap(
                onTap: openQueue,
                label: 'Abrir a fila',
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (next == null) Drawn(Glyphs.queue, size: 22, color: c.text) else SizedBox.square(dimension: 30, child: Cover(next, radius: 8)),
                        const SizedBox(width: 8),
                        Flexible(child: Text('Fila', maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: c.button)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerScreenState extends State<PlayerScreen> {
  /// A letra no lugar da capa.
  bool _lyrics = false;
  bool _volume = false;
  late final _feed = LyricsFeed(widget.player);

  Animation<double> get _rest => widget.rest.progress;

  @override
  void initState() {
    super.initState();
    widget.spots.onCover = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _feed.visible = TickerMode.valuesOf(context).enabled;
  }

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  void _showLyrics(bool on) {
    if (on == _lyrics) return;
    final measure = Smooth.begin('Trocar capa e letra no player');
    Timer(const Duration(milliseconds: 360), () => Smooth.end(measure));
    setState(() => _lyrics = on);
    widget.spots.onCover = !on;
    widget.rest.onCover = !on;
  }

  void _sleep() {
    if (!widget.player.playing) return say(context, 'O descanso entra com a música tocando');
    // O descanso é com a capa.
    _showLyrics(false);
    widget.rest.enter();
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black,
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.player, PrefsLink.prefs]),
          builder: (context, _) {
            final entry = widget.player.current;
            return entry == null ? const SizedBox.expand() : _screen(context, entry.song);
          },
        ),
      );

  Widget _screen(BuildContext context, Song song) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: Wallpaper(song: song)),
        // No jeito AMOLED o descanso apaga o fundo.
        AnimatedBuilder(
          animation: _rest,
          builder: (context, _) => _rest.value == 0 || !Rest.amoled.value ? const SizedBox.expand() : ColoredBox(color: Colors.black.withValues(alpha: Curves.easeInOut.transform(_rest.value))),
        ),
        DragDown(
          slide: widget.slide,
          child: _Drifting(
            rest: widget.rest,
            child: landscape(context) ? _lying(context, song) : _standing(context, song),
          ),
        ),
      ],
    );
  }

  /// A capa ou, no lugar dela, a letra. Só aqui troca: o resto fica onde está.
  Widget _art(Song song, {required Widget cover, required EdgeInsets room}) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 340),
        switchInCurve: const Interval(0.18, 1, curve: Curves.fastOutSlowIn),
        switchOutCurve: const Interval(0.5, 1),
        layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [...before, ?now]),
        child: KeyedSubtree(
          key: ValueKey(_lyrics),
          child: _lyrics ? Padding(padding: room, child: LyricsPanel(player: widget.player, song: song, feed: _feed)) : cover,
        ),
      );

  Widget _cover(Song song) => Landing(slide: widget.slide, spots: widget.spots, child: RepaintBoundary(child: _RestingCover(song: song, rest: _rest)));

  Widget _standing(BuildContext context, Song song) => Column(
        children: [
          Expanded(
            child: _art(
              song,
              room: EdgeInsets.fromLTRB(24, PlayerScreen.coverTop(context), 24, 0),
              cover: CustomSingleChildLayout(
                delegate: _CoverPlace(widget.rest, MediaQuery.viewPaddingOf(context).top, PlayerScreen.coverTop(context), PlayerScreen.coverSize(context)),
                child: _cover(song),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, PlayerScreen.foot(context)),
            // Tela baixa com letra grande: encolhe junto, em vez de passar da borda.
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: max(200, MediaQuery.sizeOf(context).height - PlayerScreen.coverTop(context) - PlayerScreen.foot(context) - 100)),
              child: LayoutBuilder(builder: (context, box) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.bottomCenter, child: SizedBox(width: box.maxWidth, child: _controls(context, song)))),
            ),
          ),
        ],
      );

  /// Deitado: a capa ou a letra à esquerda; à direita, tudo o que se toca.
  Widget _lying(BuildContext context, Song song) {
    final padding = MediaQuery.viewPaddingOf(context);
    final side = PlayerScreen._side(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fromRect(
          rect: side,
          child: _art(song, room: EdgeInsets.fromLTRB(20, padding.top + 8, 0, 0), cover: _SideCover(rest: widget.rest, child: _cover(song))),
        ),
        Positioned(
          left: side.right + 24,
          right: padding.right + 24,
          top: padding.top + 56,
          bottom: padding.bottom + 8,
          child: LayoutBuilder(
            // Tela baixa ou letra grande: tudo encolhe junto, em vez de passar da borda.
            builder: (context, box) => FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(width: max(box.maxWidth, MediaQuery.textScalerOf(context).scale(320)), child: _controls(context, song, low: true)),
            ),
          ),
        ),
      ],
    );
  }

  /// Do verso até os cinco botões, sempre nas mesmas alturas. [low]: mais junto, para o celular deitado.
  Widget _controls(BuildContext context, Song song, {bool low = false}) {
    final clock = widget.slide.clock;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Enter(clock: clock, distance: 30, child: _names(context, song, low: low)),
        Enter(
          clock: clock,
          index: 1,
          distance: 30,
          child: Column(
            children: [
              Fold(
                _rest,
                child: Column(children: [
                  SoundLine(player: widget.player, song: song),
                  ListenableBuilder(listenable: widget.player.volume, builder: (context, _) => _icons(context, song)),
                ]),
              ),
              SeekBar(player: widget.player, song: song, rest: _rest),
            ],
          ),
        ),
        Fold(_rest, child: Padding(padding: EdgeInsets.only(top: low ? 4 : 16), child: Enter(clock: clock, index: 2, distance: 30, child: _Buttons(widget.player)))),
      ],
    );
  }

  Widget _names(BuildContext context, Song song, {required bool low}) {
    final c = context.c;
    final error = widget.player.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // O erro usa o lugar do verso: nada muda de altura.
        if (error != null)
          SizedBox(
            height: LyricsGlimpse.room(MediaQuery.textScalerOf(context)),
            child: Align(alignment: Alignment.bottomLeft, child: Text(error, maxLines: 2, overflow: TextOverflow.ellipsis, style: c.small.copyWith(color: const Color(0xFFFFB4AB)))),
          )
        else
          // Com a letra aberta em pé, o lugar do verso é dela. Deitado ela fica ao lado: nada muda.
          Align(
            alignment: Alignment.bottomLeft,
            heightFactor: _lyrics && !low ? 0 : 1,
            child: LyricsGlimpse(player: widget.player, song: song, feed: _feed, rest: _rest, hidden: _lyrics, onOpen: () => _showLyrics(true)),
          ),
        SizedBox(height: low ? 6 : 16),
        AnimatedSwitcher(
          duration: Motion.time(320),
          reverseDuration: Motion.time(180),
          layoutBuilder: (now, before) => Stack(alignment: Alignment.centerLeft, children: [...before, ?now]),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: CurvedAnimation(parent: animation, curve: Curves.fastOutSlowIn)
                  .drive(Tween(begin: Offset(child.key == ValueKey(song.id) ? 1 / 8 : -1 / 8, 0), end: Offset.zero)),
              child: child,
            ),
          ),
          child: Column(
            key: ValueKey(song.id),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Marquee(song.title, style: c.title.copyWith(fontSize: 27, height: 1.2, letterSpacing: -0.02 * 27)),
              const SizedBox(height: 3),
              Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body.weight(400).copyWith(fontSize: 15, height: 1.4, color: _soft)),
            ],
          ),
        ),
      ],
    );
  }

  /// Só desenhos: Labs e volume de um lado; do outro, letra, descanso, coração e ⋯, que dão lugar ao volume.
  Widget _icons(BuildContext context, Song song) {
    final c = context.c;
    final player = widget.player;
    // Aparelho de volume fixo não tem o que controlar.
    final hasVolume = player.volume.value.max > 0;
    final sliding = _volume && hasVolume;
    // O desenho dos ícones encosta na margem do texto; a área do dedo passa um pouco dela.
    return SizedBox(
      height: 44,
      child: LayoutBuilder(
        builder: (context, box) => OverflowBox(
          minWidth: box.maxWidth + 20,
          maxWidth: box.maxWidth + 20,
          child: Row(
            children: [
              Btn(Glyphs.flask, 'Labs', Shell.of(context).openLabs, iconSize: 24),
              if (hasVolume) Btn(Glyphs.volume, sliding ? 'Fechar o volume' : 'Volume', () => setState(() => _volume = !_volume), iconSize: 24, color: sliding ? c.accent : null),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  layoutBuilder: (now, before) => Stack(alignment: Alignment.centerRight, children: [...before, ?now]),
                  child: sliding ? VolumeBar(player: player) : _rightIcons(context, song),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rightIcons(BuildContext context, Song song) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Btn(Glyphs.lyrics, _lyrics ? 'Fechar a letra' : 'Letras', () => _showLyrics(!_lyrics), iconSize: 24, color: _lyrics ? context.c.accent : null),
          Btn(Glyphs.moon, 'Modo de descanso', _sleep, iconSize: 24, color: widget.player.playing ? null : _on(0.4)),
          ValueListenableBuilder(
            valueListenable: widget.player.favorites,
            builder: (context, favorites, _) {
              final liked = favorites.contains(song.id);
              return Btn(liked ? Glyphs.heartFilled : Glyphs.heart, liked ? 'Remover das favoritas' : 'Favoritar', () => widget.player.favorite(song), iconSize: 24, color: liked ? context.c.accent : null);
            },
          ),
          Builder(builder: (context) => Btn(Glyphs.more, 'Mais opções', () => _more(context), iconSize: 24)),
        ],
      );

  void _more(BuildContext anchor) {
    final shell = Shell.of(anchor);
    final song = widget.player.current?.song;
    showLumeMenu(
      anchor,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TimerMenu(player: widget.player),
          if (song != null) ...[
            const MenuDivider(),
            MenuItem('Adicionar à playlist', Glyphs.plus, () {
              Navigator.pop(context);
              pickPlaylist(shell, song);
            }),
            MenuItem('Informações da música', Glyphs.info, () {
              Navigator.pop(context);
              showSongInfo(shell, song);
            }),
            ...fileItems(context, shell, song),
            ...placeItems(context, shell, song),
            deleteItem(context, shell, song),
          ],
        ],
      ),
    );
  }

}

/// No jeito AMOLED, a tela inteira anda uns pontos de vez em quando.
class _Drifting extends StatelessWidget {
  const _Drifting({required this.rest, required this.child});

  final Rest rest;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: rest.care,
        child: child,
        builder: (context, child) {
          final d = rest.drift;
          return Transform.translate(offset: Offset(10 * d.x, 12 * d.y), child: child);
        },
      );
}

/// A capa fica logo embaixo da barra de cima. No descanso, vai inteira para o meio do espaço que sobra.
class _CoverPlace extends SingleChildLayoutDelegate {
  _CoverPlace(this.rest, this.inset, this.top, this.cover) : super(relayout: rest.care);

  final Rest rest;
  final double inset;
  final double top;
  final Size cover;

  Rect _rect(Size size) {
    final t = Curves.easeInOutCubic.transform(rest.progress.value);
    final room = max(size.height - 20 - inset, 80.0);
    // No jeito AMOLED a capa passeia: menor que a tela para não ser cortada, e solta na altura.
    final loose = Rest.amoled.value;
    final side = loose ? min(size.width - 28, room - 24) : min(size.width, room);
    final free = (room - side) / 2;
    return Rect.lerp(
      Rect.fromLTWH(0, top, cover.width, cover.height),
      Rect.fromLTWH((size.width - side) / 2, inset + free + (loose ? max(0, free - 12) * rest.drift.cover : 0), side, side),
      t,
    )!;
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints.tight(_rect(box.biggest).size);

  @override
  Offset getPositionForChild(Size size, Size child) => _rect(size).topLeft;

  @override
  bool shouldRelayout(_CoverPlace old) => old.inset != inset || old.top != top || old.cover != cover;
}

/// Deitado a capa já está no lugar; só no jeito AMOLED ela encolhe um pouco, para poder passear.
class _SideCover extends StatelessWidget {
  const _SideCover({required this.rest, required this.child});

  final Rest rest;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: rest.care,
        child: child,
        builder: (context, child) => Padding(padding: EdgeInsets.all(Rest.amoled.value ? 16 * Curves.easeInOutCubic.transform(rest.progress.value) : 0), child: child),
      );
}

/// A capa de sempre, com as bordas dissolvidas; no descanso, a inteira e nítida surge por cima dela.
class _RestingCover extends StatefulWidget {
  const _RestingCover({required this.song, required this.rest});

  final Song song;
  final Animation<double> rest;

  @override
  State<_RestingCover> createState() => _RestingCoverState();
}

class _RestingCoverState extends State<_RestingCover> with SingleTickerProviderStateMixin {
  /// A inteira só é aberta quando precisa; até ela chegar, a de sempre fica.
  late final _arrived = AnimationController(vsync: this, duration: const Duration(milliseconds: 240));

  @override
  void initState() {
    super.initState();
    widget.rest.addStatusListener(_left);
  }

  void _left(AnimationStatus status) {
    if (status.isDismissed) _arrived.value = 0;
  }

  @override
  void dispose() {
    widget.rest.removeStatusListener(_left);
    _arrived.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final soft = ArtFader(song: widget.song, token: Artwork.shape, load: Artwork.cover, duration: const Duration(milliseconds: 420));
    final whole = ArtFader(song: widget.song, load: Artwork.whole, duration: const Duration(milliseconds: 420), fit: BoxFit.contain, onShown: (_) => _arrived.forward());
    return AnimatedBuilder(
      animation: Listenable.merge([widget.rest, _arrived]),
      builder: (context, _) {
        final resting = widget.rest.value > 0;
        final t = min(widget.rest.value, _arrived.value);
        return LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              // Só sai quando a inteira já cobre tudo: capa que não é quadrada deixa faixas dos lados.
              Opacity(opacity: 1 - ((t - 0.6) / 0.4).clamp(0.0, 1.0), child: soft),
              if (resting)
                Opacity(
                  opacity: Curves.easeIn.transform(t),
                  child: OverflowBox(minWidth: box.maxWidth, maxWidth: box.maxWidth, minHeight: box.maxWidth, maxHeight: box.maxWidth, child: whole),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Timer para dormir, dentro do menu ⋯.
class _TimerMenu extends StatefulWidget {
  const _TimerMenu({required this.player});

  final LumePlayer player;

  @override
  State<_TimerMenu> createState() => _TimerMenuState();
}

class _TimerMenuState extends State<_TimerMenu> {
  static const _minutes = [15, 30, 45, 60, 90];
  bool _open = false;

  void _set(int? minutes) {
    widget.player.sleep(minutes);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: widget.player.sleepAt,
        builder: (context, at, _) {
          final left = widget.player.sleepLeft;
          final labels = [for (final m in _minutes) '$m', if (at != null) 'Desligar'];
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MenuItem(
                'Timer para dormir',
                Glyphs.timer,
                () => setState(() => _open = !_open),
                trailing: switch (left) { null => 'Desligado', 0 => 'Fim da faixa', _ => '$left min' },
                open: _open,
              ),
              if (_open) ...[
                const MenuLabel('Parar daqui a quantos minutos'),
                for (var row = 0; row < labels.length; row += 3)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: MenuSegments(labels.sublist(row, min(row + 3, labels.length)), -1, (i) => _set(row + i < _minutes.length ? _minutes[row + i] : null)),
                  ),
              ],
            ],
          );
        },
      );
}

/// Por onde o som sai e qual é o arquivo, encostados na direita: "Alto-falante | FLAC, 24 bits, 88,2 kHz".
class SoundLine extends StatelessWidget {
  const SoundLine({super.key, required this.player, required this.song});

  final LumePlayer player;
  final Song song;

  static const _bar = 15.0;

  /// Sem o fone nem o arquivo (Ajustes › Reprodução › No player), sobra só um respiro.
  static double get height => PrefsLink.now.showPhone || PrefsLink.now.showFile ? 45 : 14;

  @override
  Widget build(BuildContext context) {
    final Prefs(:showPhone, :showFile) = PrefsLink.now;
    if (!showPhone && !showFile) return SizedBox(height: height);
    final c = context.c;
    final style = c.small.copyWith(height: 17 / 13, color: _soft);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ListenableBuilder(
        listenable: Listenable.merge([player.output, player.heard]),
        builder: (context, _) {
          final (kind: _, :name, :bitPerfect) = player.output.value;
          final heard = player.heard.value;
          final file = heard?.id == song.id ? heard!.file : null;
          return LayoutBuilder(
            builder: (context, box) {
              // O nome do fone sai sempre inteiro, com a marca. Se faltar espaço, quem encurta é o arquivo.
              final painter = TextPainter(textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), maxLines: 1);
              double width(String text) => (painter
                    ..text = TextSpan(text: text, style: style)
                    ..layout())
                  .width;
              final full = fileLine(song, file);
              final room = box.maxWidth - (showPhone ? _bar : 0) - (bitPerfect ? width('Bit perfect') + _bar : 0);
              final text = (showPhone ? width(name) : 0) + width(full) < room ? full : shortFileLine(song, file);
              painter.dispose();
              final bar = Container(margin: const EdgeInsets.symmetric(horizontal: 7), width: 1, height: 12, color: _on(0.35));
              return Tap(
                onTap: () => showSoundPath(Shell.of(context), player, song),
                label: 'Caminho do som: ${[if (showPhone) name, if (showFile) full].join(', ')}',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (showPhone) Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
                    if (bitPerfect) ...[if (showPhone) bar, Text('Bit perfect', style: style.copyWith(color: c.accent))],
                    if (showFile) ...[if (showPhone || bitPerfect) bar, Text(text, maxLines: 1, style: style)],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// O volume de mídia do celular, no lugar dos ícones da direita. Anda nos degraus que o Android tem.
class VolumeBar extends StatefulWidget {
  const VolumeBar({super.key, required this.player});

  final LumePlayer player;

  @override
  State<VolumeBar> createState() => _VolumeBarState();
}

class _VolumeBarState extends State<VolumeBar> with SingleTickerProviderStateMixin {
  late final _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 160));

  /// Onde o dedo está; nulo sem dedo, e aí vale o do Android.
  double? _at;

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  void _move(double x, double width) {
    final (:level, :max) = widget.player.volume.value;
    setState(() => _at = ((x - 7) / (width - 14)).clamp(0.0, 1.0));
    final wanted = (_at! * max).round();
    if (wanted != level) widget.player.setVolume(wanted);
  }

  void _drop() {
    _grow.reverse();
    setState(() => _at = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 10),
      child: ValueListenableBuilder(
        valueListenable: widget.player.volume,
        builder: (context, volume, _) {
          final (:level, :max) = volume;
          String text(int level) => level <= 0 ? 'Mudo' : '${(level * 100 / max).round()}%';
          final more = min(level + 1, max), less = level > 0 ? level - 1 : 0;
          return Row(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => Semantics(
                    container: true,
                    slider: true,
                    label: 'Volume do celular',
                    value: text(level),
                    increasedValue: text(more),
                    decreasedValue: text(less),
                    onIncrease: () => widget.player.setVolume(more),
                    onDecrease: () => widget.player.setVolume(less),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) {
                        _move(d.localPosition.dx, box.maxWidth);
                        _drop();
                      },
                      onHorizontalDragStart: (d) {
                        _grow.forward();
                        _move(d.localPosition.dx, box.maxWidth);
                      },
                      onHorizontalDragUpdate: (d) => _move(d.localPosition.dx, box.maxWidth),
                      onHorizontalDragEnd: (_) => _drop(),
                      onHorizontalDragCancel: _drop,
                      child: CustomPaint(size: Size(box.maxWidth, 44), painter: _SeekPainter(_at ?? level / max, _grow, kAlwaysDismissedAnimation, _on(0.22), c.text, c.text)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 44,
                child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(text(level), maxLines: 1, style: c.body.copyWith(fontSize: 13))),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Aleatório, anterior, tocar, próxima e repetir.
class _Buttons extends StatelessWidget {
  const _Buttons(this.player);

  final LumePlayer player;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Btn(Glyphs.shuffle, player.shuffled ? 'Aleatório, ligado' : 'Aleatório, desligado', player.toggleShuffle, iconSize: 21, color: player.shuffled ? c.accent : _soft),
        Btn(Glyphs.previous, 'Anterior', player.skipToPrevious, iconSize: 26),
        Btn(
          player.playing ? Glyphs.pause : Glyphs.play,
          player.playing ? 'Pausar' : 'Tocar',
          player.toggle,
          size: 60,
          iconSize: 26,
          bg: c.text,
          color: const Color(0xFF17191C),
          round: true,
        ),
        Btn(Glyphs.next, 'Próxima', player.skipToNext, iconSize: 26),
        Btn(
          player.loop == Loop.one ? Glyphs.repeatOne : Glyphs.repeat,
          switch (player.loop) { Loop.off => 'Repetir, desligado', Loop.one => 'Repetir uma', Loop.all => 'Repetir todas' },
          player.cycleRepeat,
          iconSize: 21,
          color: player.loop == Loop.off ? _soft : c.accent,
        ),
      ],
    );
  }
}

/// Um fio até onde a música tocou e uma bolinha que cresce enquanto o dedo arrasta.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, required this.player, required this.song, this.small = false, this.rest = kAlwaysDismissedAnimation});

  final LumePlayer player;
  final Song song;

  /// A da janelinha: mais baixa, com as cores do tema e o tempo total à direita.
  final bool small;

  /// No descanso ficam só o fio e o quanto já tocou.
  final Animation<double> rest;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> with SingleTickerProviderStateMixin {
  late final _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 160));
  double? _at;

  @override
  void didUpdateWidget(SeekBar old) {
    super.didUpdateWidget(old);
    // A música trocou com o dedo na barra: soltar não pode pular na outra.
    if (old.song.id != widget.song.id) _drop();
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  void _drop() {
    _at = null;
    _grow.reverse();
  }

  void _move(Offset local, double width) => setState(() => _at = (local.dx / width).clamp(0.0, 1.0));

  void _commit() {
    final at = _at;
    if (at == null) return;
    widget.player.seek(widget.player.duration * at);
    setState(_drop);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final small = widget.small;
    final numbers = small ? c.numbers : c.numbers.weight(400).copyWith(height: 1.3, color: _soft);
    return LayoutBuilder(
      builder: (context, box) => PositionBuilder(
        player: widget.player,
        every: const Duration(milliseconds: 250),
        builder: (context, now) {
          final total = widget.player.duration;
          final value = _at ?? (total > Duration.zero ? (now.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0) : 0.0);
          final shown = total * value;
          const step = Duration(seconds: 10);
          final later = shown + step < total ? shown + step : total;
          final sooner = shown > step ? shown - step : Duration.zero;
          return Column(
            children: [
              Semantics(
                container: true,
                slider: true,
                label: 'Posição da música',
                value: '${clock(shown)} de ${clock(total)}',
                increasedValue: clock(later),
                decreasedValue: clock(sooner),
                onIncrease: () => widget.player.seek(later),
                onDecrease: () => widget.player.seek(sooner),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    _move(d.localPosition, box.maxWidth);
                    _commit();
                  },
                  onHorizontalDragStart: (d) {
                    _grow.forward();
                    _move(d.localPosition, box.maxWidth);
                  },
                  onHorizontalDragUpdate: (d) => _move(d.localPosition, box.maxWidth),
                  onHorizontalDragEnd: (_) => _commit(),
                  onHorizontalDragCancel: _commit,
                  child: RepaintBoundary(
                    child: CustomPaint(size: Size(box.maxWidth, small ? 28 : 32), painter: _SeekPainter(value, _grow, widget.rest, small ? c.text.withValues(alpha: 0.2) : _on(0.22), small ? c.accentOnBg : c.accent, c.text)),
                  ),
                ),
              ),
              Fold(
                widget.rest,
                child: Padding(
                  padding: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [Text(clock(shown), style: numbers), Text(small ? clock(total) : '−${clock(total - shown)}', style: numbers)],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SeekPainter extends CustomPainter {
  _SeekPainter(this.value, this.grow, this.rest, this.track, this.active, this.thumb) : super(repaint: Listenable.merge([grow, rest]));

  final double value;
  final Animation<double> grow;
  final Animation<double> rest;
  final Color track;
  final Color active;
  final Color thumb;

  @override
  void paint(Canvas canvas, Size size) {
    final thumbs = 1 - rest.value;
    final r = (7 + 3 * grow.value) * thumbs;
    final h = 4 + 2 * grow.value;
    final width = size.width - 2 * r;
    final y = size.height / 2;
    void line(double w, Color color) =>
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(r, y - h / 2, w, h), Radius.circular(h / 2)), Paint()..color = color);
    line(width, track);
    line(width * value, active);
    if (thumbs > 0) canvas.drawCircle(Offset(r + width * value, y), r, Paint()..color = thumb);
  }

  @override
  bool shouldRepaint(_SeekPainter old) => old.value != value || old.active != active;
}
