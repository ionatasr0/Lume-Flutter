import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'lyrics.dart';
import 'lyrics_feed.dart';
import 'player.dart';
import 'song.dart';
import 'theme.dart';
import 'widgets.dart';

/// A prévia da letra embaixo do nome: o verso de agora e o próximo, uma linha cada. No descanso,
/// só o de agora, maior e em até duas linhas. Sem letra com tempo, não ocupa lugar.
class LyricsGlimpse extends StatefulWidget {
  const LyricsGlimpse({super.key, required this.player, required this.song, required this.feed, required this.rest, required this.onOpen});

  final LumePlayer player;
  final Song song;
  final LyricsFeed feed;
  final Animation<double> rest;
  final VoidCallback onOpen;

  @override
  State<LyricsGlimpse> createState() => _LyricsGlimpseState();
}

class _LyricsGlimpseState extends State<LyricsGlimpse> with SingleTickerProviderStateMixin {
  late final _room = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  Lyrics? _lyrics;
  bool _visible = false;
  bool _watching = false;

  int _at = -1;
  Widget? _built;

  @override
  void initState() {
    super.initState();
    widget.feed.addListener(_changed);
    _read();
    // Voltando de Letras a letra já está aqui: o lugar dela também.
    if (_lyrics != null) _room.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    _watch();
  }

  @override
  void didUpdateWidget(LyricsGlimpse old) {
    super.didUpdateWidget(old);
    _read();
  }

  @override
  void dispose() {
    widget.feed.removeListener(_changed);
    if (_watching) widget.player.unwatch();
    _room.dispose();
    super.dispose();
  }

  void _changed() => setState(_read);

  static bool _sung(LyricRow r) => !r.pause && r.text.trim().isNotEmpty;

  void _read() {
    final lyrics = widget.feed.answerFor(widget.song.id)?.lyrics;
    final next = lyrics != null && LyricsLink.config.value.synced && lyrics.rows.any(_sung) ? lyrics : null;
    if (next != _lyrics) _at = -1;
    _lyrics = next;
    // Trocou a música: o lugar só fecha se a nova não tiver letra. Senão o nome subiria e desceria à toa.
    if (next != null) {
      _room.forward();
    } else if (!widget.feed.loadingFor(widget.song.id)) {
      _room.reverse();
    }
    _watch();
  }

  /// Com verso na tela, o relógio se acerta com o motor mais vezes.
  void _watch() {
    final watch = _visible && _lyrics != null;
    if (watch == _watching) return;
    _watching = watch;
    watch ? widget.player.watch() : widget.player.unwatch();
  }

  /// Na mesma antecipação do painel Letras. O acerto com o motor às vezes recua uns milissegundos:
  /// o verso espera, em vez de voltar.
  int _row(Lyrics lyrics, int now) {
    final i = lyrics.rowAt(now + Lyrics.early);
    return i == _at - 1 && lyrics.rows[_at].at - (now + Lyrics.early) < 120 ? _at : i;
  }

  @override
  Widget build(BuildContext context) {
    _built = null;
    final c = context.c;
    final scaler = MediaQuery.textScalerOf(context);
    return PositionBuilder(
      player: widget.player,
      every: const Duration(milliseconds: 120),
      builder: (context, now) {
        final lyrics = _lyrics;
        final at = lyrics == null ? -1 : _row(lyrics, now.inMilliseconds);
        // O mesmo verso devolve o mesmo desenho: nada é refeito.
        if (_built case final built? when at == _at) return built;
        _at = at;
        return _built = _build(c, scaler, lyrics, at);
      },
    );
  }

  Widget _build(Palette c, TextScaler scaler, Lyrics? lyrics, int at) {
    final rows = lyrics?.rows ?? const <LyricRow>[];
    final now = at >= 0 && _sung(rows[at]) ? rows[at].text : null;
    final next = rows.skip(at + 1).where(_sung).firstOrNull?.text;
    final key = ValueKey((widget.song.id, lyrics?.source, at));
    final lines = AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 180),
      layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [...before, ?now]),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: CurvedAnimation(parent: animation, curve: Curves.fastOutSlowIn).drive(Tween(begin: Offset(0, child.key == key ? 0.22 : -0.22), end: Offset.zero)),
          child: child,
        ),
      ),
      child: _Lines(key: key, now: now, next: next, rest: widget.rest, scaler: scaler, style: c.title.weight(700), ink: c.text),
    );
    return AnimatedBuilder(
      animation: Listenable.merge([_room, widget.rest]),
      child: Tap(
        onTap: widget.onOpen,
        label: ['Letra', ?now ?? next, 'Abrir a letra completa'].join('. '),
        child: lines,
      ),
      builder: (context, child) {
        final open = Curves.fastOutSlowIn.transform(_room.value);
        if (open == 0) return const SizedBox(width: double.infinity);
        final t = Curves.easeInOutCubic.transform(widget.rest.value);
        final height = lerpDouble(_Lines.first(scaler, 0) + _Lines.second(scaler), 2 * _Lines.first(scaler, 1), t)!;
        final gap = lerpDouble(8, 16, t)!;
        return ClipRect(
          clipBehavior: open == 1 ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment: Alignment.topLeft,
            heightFactor: open,
            child: Opacity(opacity: open, child: Padding(padding: EdgeInsets.only(top: gap), child: SizedBox(width: double.infinity, height: height, child: child))),
          ),
        );
      },
    );
  }
}

class _Lines extends StatelessWidget {
  const _Lines({super.key, required this.now, required this.next, required this.rest, required this.scaler, required this.style, required this.ink});

  final String? now;
  final String? next;
  final Animation<double> rest;
  final TextScaler scaler;
  final TextStyle style;
  final Color ink;

  static const _height = 1.36;
  static double _size(double t) => lerpDouble(19, 22, t)!;
  static double first(TextScaler scaler, double t) => scaler.scale(_size(t)) * _height;
  static double second(TextScaler scaler) => scaler.scale(14) * 1.6;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: rest,
        builder: (context, _) {
          final t = Curves.easeInOutCubic.transform(rest.value);
          final size = _size(t);
          final big = style.copyWith(fontSize: size, height: _height, letterSpacing: -0.01 * size);
          Widget line(String text, TextStyle style, int lines) => Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: style);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              if (now != null) ...[
                // O próximo já saiu quando a segunda linha chega. Uma linha vira duas por baixo dela mesma: as palavras que já estavam ali não saem do lugar.
                if (t < 1) Positioned(top: 0, left: 0, right: 0, child: Opacity(opacity: min(1, (1 - t) / 0.35), child: line(now!, big, 1))),
                if (t > 0.25) Positioned(top: 0, left: 0, right: 0, child: Opacity(opacity: min(1, (t - 0.25) / 0.4), child: line(now!, big, 2))),
              ],
              if (next != null && t < 0.25)
                Positioned(
                  top: first(scaler, t),
                  left: 0,
                  right: 0,
                  child: Opacity(opacity: 1 - 4 * t, child: line(next!, style.copyWith(fontSize: 14, height: 1.6, letterSpacing: 0, color: ink.withValues(alpha: 0.55)), 1)),
                ),
            ],
          );
        },
      );
}
