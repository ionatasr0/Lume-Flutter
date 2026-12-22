import 'package:flutter/material.dart';

import 'art.dart';
import 'icons.dart';
import 'player.dart';
import 'slide.dart';
import 'song.dart';
import 'theme.dart';
import 'tracks_screen.dart';
import 'widgets.dart';

/// A fila: tocando agora e "A seguir", com arrastar para mudar a ordem.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key, required this.player, required this.slide});

  final LumePlayer player;
  final Slide slide;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black,
        child: ListenableBuilder(
          listenable: Listenable.merge([player, slide]),
          // Fechada, não monta nada: uma fila de mil faixas não pesa em quem está na lista.
          builder: (context, _) => player.current == null || !slide.shown ? const SizedBox.expand() : _content(context, player.current!.song),
        ),
      );

  Widget _content(BuildContext context, Song now) {
    final c = context.c;
    final upcoming = player.upcoming;
    final total = Duration(milliseconds: upcoming.fold(0, (sum, e) => sum + e.song.durationMs));
    final padding = MediaQuery.viewPaddingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRect(child: Transform.scale(scale: 1.35, child: ArtFader(song: now, load: Artwork.backdrop, duration: const Duration(milliseconds: 600), solid: true))),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.4, 1],
                    colors: [Color(0xB30B0B0A), Color(0xEB0B0B0A), Color(0xFF000000)],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, padding.top, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DragDown(
                slide: slide,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 14),
                  child: Row(
                    children: [
                      SizedBox(width: 88, child: Align(alignment: Alignment.centerLeft, child: Btn(Glyphs.chevronDown, 'Voltar ao player', slide.close, iconSize: 22))),
                      Expanded(child: Text('Fila', textAlign: TextAlign.center, style: c.title.copyWith(fontSize: 26))),
                      SizedBox(
                        width: 88,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Tap(
                            onTap: upcoming.isEmpty ? null : player.clearUpcoming,
                            label: 'Tirar da fila as músicas que vêm a seguir',
                            color: Colors.white.withValues(alpha: 0.08),
                            child: SizedBox(
                              height: 44,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: Center(widthFactor: 1, child: Text('Limpar', style: c.button.copyWith(fontSize: 13, color: upcoming.isEmpty ? c.faint : c.text))),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _nowCard(c, now),
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('A seguir', style: c.title.copyWith(fontSize: 21)),
                          Text(
                            [if (player.origin.isNotEmpty) 'de ${player.origin}', plural(upcoming.length, 'faixa', 'faixas'), if (total > Duration.zero) _long(total)].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: c.tiny,
                          ),
                        ],
                      ),
                    ),
                    _toggle(c, Glyphs.shuffle, 'Aleatório', player.shuffled, player.toggleShuffle),
                    const SizedBox(width: 8),
                    _toggle(
                      c,
                      player.loop == Loop.one ? Glyphs.repeatOne : Glyphs.repeat,
                      player.loop == Loop.one ? 'Repetir faixa' : 'Repetir fila',
                      player.loop != Loop.off,
                      player.cycleRepeat,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: upcoming.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Text('A fila está vazia. Use “A seguir” ou “Fila” no menu ⋮ de qualquer música.', style: c.small.copyWith(height: 1.5)),
                      )
                    : Rolling(builder: (context, physics) => _list(c, upcoming, physics, padding.bottom)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _nowCard(Palette c, Song now) => Container(
        constraints: const BoxConstraints(minHeight: 88),
        padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: Corner.card),
        child: Row(
          children: [
            SizedBox.square(dimension: 62, child: Cover(now, px: 320)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tocando agora', style: c.tiny.copyWith(fontSize: 11, color: c.accent)),
                  Text(now.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: c.cardTitle),
                  Text(now.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.small.copyWith(color: Colors.white.withValues(alpha: 0.78))),
                ],
              ),
            ),
            Drawn(player.playing ? Glyphs.wave : Glyphs.pause, size: 20, color: c.accent),
          ],
        ),
      );

  Widget _list(Palette c, List<QueueEntry> upcoming, ScrollPhysics? physics, double bottom) => ReorderableListView.builder(
        physics: physics,
        buildDefaultDragHandles: false,
        itemExtent: 60,
        padding: EdgeInsets.only(bottom: bottom + 12),
        itemCount: upcoming.length,
        onReorderItem: player.move,
        // O item no dedo é pintado fora desta tela: precisa levar as cores escuras junto.
        proxyDecorator: (child, _, _) => Tinted(palette: c, child: Material(color: c.surface2, borderRadius: Corner.control, child: child)),
        itemBuilder: (context, i) {
          final e = upcoming[i];
          return Tap(
            key: ValueKey(e.key),
            onTap: () => player.jumpTo(e),
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Row(
                children: [
                  SizedBox.square(dimension: 48, child: Cover(e.song)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body),
                        Text(e.song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.tiny),
                      ],
                    ),
                  ),
                  Btn(Glyphs.close, 'Tirar da fila', () => player.remove(e), color: c.muted, iconSize: 16),
                  ReorderableDragStartListener(
                    index: i,
                    child: Semantics(
                      label: 'Arraste para mudar a ordem',
                      child: SizedBox.square(dimension: 44, child: Center(child: Drawn(Glyphs.grip, size: 18, color: c.soft))),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  String _long(Duration d) => d.inHours > 0 ? '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')} min' : '${d.inMinutes} min';

  Widget _toggle(Palette c, Glyph glyph, String label, bool on, VoidCallback tap) =>
      Btn(glyph, label, tap, color: on ? c.accent : c.soft, bg: on ? c.accent.withValues(alpha: 0.18) : Colors.white.withValues(alpha: 0.08), iconSize: 18);
}
