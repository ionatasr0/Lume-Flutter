import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'player.dart';
import 'theme.dart';
import 'widgets.dart';

void openQueue(BuildContext context, LumePlayer player) {
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => QueueScreen(player: player)));
}

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key, required this.player});

  final LumePlayer player;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListenableBuilder(listenable: player, builder: (context, _) => _content(context)),
        ),
      );

  Widget _content(BuildContext context) {
    final now = player.current;
    final upcoming = player.upcoming;
    final first = player.index + 1;
    final total = Duration(milliseconds: upcoming.fold(0, (sum, e) => sum + e.song.durationMs));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Row(
            children: [
              Btn(Icons.keyboard_arrow_down_rounded, 'Voltar ao player', () => Navigator.pop(context), iconSize: 28),
              Expanded(child: Text('Fila', textAlign: TextAlign.center, style: inter(26, weight: 800))),
              TextButton(
                onPressed: upcoming.isEmpty ? null : player.clearUpcoming,
                child: Text('Limpar', style: inter(13, weight: 600, color: upcoming.isEmpty ? Lume.muted : Lume.text)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (now != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Cover(now.song, size: 62),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Tocando agora', style: inter(11, weight: 600, color: Lume.accent)),
                        TwoLines(now.song.title, now.song.artist),
                      ],
                    ),
                  ),
                  Icon(player.audio.playing ? Icons.graphic_eq_rounded : Icons.pause_rounded, color: Lume.accent, size: 20),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('A seguir', style: inter(21, weight: 800)),
                      Text(
                        '${upcoming.length == 1 ? '1 faixa' : '${upcoming.length} faixas'}${total.inMinutes > 0 ? ' · ${_long(total)}' : ''}',
                        style: inter(12, color: Lume.muted),
                      ),
                    ],
                  ),
                ),
                _toggle(Icons.shuffle_rounded, 'Aleatório', player.shuffled, player.toggleShuffle),
                const SizedBox(width: 8),
                _toggle(player.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded, 'Repetir', player.loop != LoopMode.off, player.cycleRepeat),
              ],
            ),
          ),
          Expanded(
            child: upcoming.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text('A fila está vazia. Use “Tocar a seguir” ou “Adicionar à fila” no menu ⋮ de qualquer música.', style: inter(13, color: Lume.muted, height: 1.5)),
                  )
                : ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    itemExtent: 60,
                    itemCount: upcoming.length,
                    onReorder: (from, to) {
                      if (to > from) to -= 1;
                      player.move(first + from, first + to);
                    },
                    itemBuilder: (context, i) {
                      final e = upcoming[i];
                      return Material(
                        key: ValueKey(e.key),
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => player.jumpTo(first + i),
                          child: Row(
                            children: [
                              Cover(e.song, size: 48),
                              const SizedBox(width: 12),
                              Expanded(child: TwoLines(e.song.title, e.song.artist)),
                              Btn(Icons.close_rounded, 'Tirar da fila', () => player.removeAt(first + i), color: Lume.muted, size: 40, iconSize: 18),
                              ReorderableDragStartListener(
                                index: i,
                                child: Semantics(
                                  label: 'Arraste para mudar a ordem',
                                  child: const SizedBox.square(dimension: 44, child: Icon(Icons.drag_indicator_rounded, color: Lume.soft, size: 20)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _long(Duration d) => d.inHours > 0 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes} min';

  Widget _toggle(IconData icon, String label, bool on, VoidCallback tap) => Btn(
        icon,
        label,
        tap,
        color: on ? Lume.accent : Lume.soft,
        bg: on ? Lume.accent.withValues(alpha: 0.18) : Colors.white.withValues(alpha: 0.08),
        iconSize: 20,
      );
}
