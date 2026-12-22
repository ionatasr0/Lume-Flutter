import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'library.dart';
import 'player.dart';
import 'queue_screen.dart';
import 'song.dart';
import 'theme.dart';
import 'widgets.dart';

void openPlayer(BuildContext context, LumePlayer player) {
  Navigator.push(
    context,
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => PlayerScreen(player: player),
      transitionsBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key, required this.player});

  final LumePlayer player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final entry = player.current;
          if (entry == null) return const Scaffold();
          return Scaffold(body: _Body(player: player, song: entry.song));
        },
      );
}

class _Body extends StatefulWidget {
  const _Body({required this.player, required this.song});

  final LumePlayer player;
  final Song song;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  Color _tint = Lume.bg;

  @override
  void initState() {
    super.initState();
    _loadTint();
  }

  @override
  void didUpdateWidget(_Body old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id) _loadTint();
  }

  Future<void> _loadTint() async {
    final id = widget.song.id;
    final color = await Library.color(widget.song);
    if (mounted && id == widget.song.id) setState(() => _tint = color == null ? Lume.bg : Color(color));
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final song = widget.song;
    final next = player.upcoming.isEmpty ? null : player.upcoming.first.song;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, 0.52, 1], colors: [Lume.bg, _tint, Lume.bg]),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  SizedBox(width: 92, child: Align(alignment: Alignment.centerLeft, child: Btn(Icons.keyboard_arrow_down_rounded, 'Fechar player', () => Navigator.pop(context), iconSize: 28))),
                  Expanded(
                    child: Column(
                      children: [
                        Text('Tocando de', style: inter(12, color: Lume.muted)),
                        Text('Faixas', style: inter(14, weight: 600)),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 92,
                    height: 44,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => openQueue(context, player),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (next != null) Cover(next, size: 32, radius: 6) else const Icon(Icons.queue_music_rounded, size: 22),
                          const SizedBox(width: 8),
                          Text('Fila', style: inter(14, weight: 600)),
                          const SizedBox(width: 6),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // A capa começa abaixo da barra e só esmaece nas bordas: nada de véu no rosto de ninguém.
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final side = box.biggest.shortestSide;
                  return Center(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, 0.07, 0.72, 1],
                        colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
                      ).createShader(rect),
                      child: Cover(song, size: side, radius: 0, large: true),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(23, weight: 800, height: 1.3).copyWith(letterSpacing: -0.4)),
                  Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(15, color: Lume.soft, height: 1.45)),
                  if (player.error != null) Text(player.error!, style: inter(13, color: const Color(0xFFFFB4AB))),
                  const SizedBox(height: 12),
                  SoundLine(player: player, song: song),
                  const SizedBox(height: 8),
                  SeekBar(player: player, song: song),
                  const SizedBox(height: 4),
                  _controls(player),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls(LumePlayer player) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Btn(Icons.shuffle_rounded, player.shuffled ? 'Aleatório, ligado' : 'Aleatório, desligado', player.toggleShuffle, color: player.shuffled ? Lume.accent : Lume.soft),
          Btn(Icons.skip_previous_rounded, 'Anterior', player.skipToPrevious, size: 56, iconSize: 36),
          Semantics(
            button: true,
            label: player.audio.playing ? 'Pausar' : 'Tocar',
            child: Material(
              color: Lume.text,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: player.toggle,
                child: SizedBox.square(dimension: 76, child: Icon(player.audio.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Lume.bg, size: 40)),
              ),
            ),
          ),
          Btn(Icons.skip_next_rounded, 'Próxima', player.skipToNext, size: 56, iconSize: 36),
          Btn(
            player.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            player.loop == LoopMode.off ? 'Repetir, desligado' : 'Repetir, ligado',
            player.cycleRepeat,
            color: player.loop == LoopMode.off ? Lume.soft : Lume.accent,
          ),
        ],
      );
}

/// Fone de um lado, arquivo do outro, sempre os dois juntos.
class SoundLine extends StatefulWidget {
  const SoundLine({super.key, required this.player, required this.song});

  final LumePlayer player;
  final Song song;

  @override
  State<SoundLine> createState() => _SoundLineState();
}

class _SoundLineState extends State<SoundLine> with WidgetsBindingObserver {
  String _output = '';
  String _numbers = '';
  bool _speaker = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void didUpdateWidget(SoundLine old) {
    super.didUpdateWidget(old);
    // Só quando troca a música: abrir o arquivo à toa disputa o cartão com o som.
    if (old.song.id != widget.song.id) _refresh();
  }

  Future<void> _refresh() async {
    final song = widget.song;
    final output = await Library.output();
    final details = await Library.details(song).catchError((Object _) => <String, Object?>{});
    if (!mounted || song.id != widget.song.id) return;
    final numbers = fileNumbers(
      rate: (details['rate'] as num?)?.toInt(),
      bits: (details['bits'] as num?)?.toInt(),
      bitrate: (details['bitrate'] as num?)?.toInt(),
      format: song.format,
    );
    setState(() {
      _output = output['name'] ?? '';
      _speaker = output['kind'] == 'speaker';
      _numbers = numbers;
    });
  }

  @override
  Widget build(BuildContext context) => Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Icon(_speaker ? Icons.speaker_rounded : Icons.headphones_rounded, size: 16, color: Lume.accent),
            const SizedBox(width: 8),
            Expanded(child: Text(_output, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(12.5, weight: 600))),
            const SizedBox(width: 12),
            Text('${widget.song.format} $_numbers'.trim(), style: inter(12, color: Lume.soft)),
          ],
        ),
      );
}

class SeekBar extends StatefulWidget {
  const SeekBar({super.key, required this.player, required this.song});

  final LumePlayer player;
  final Song song;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
        stream: widget.player.audio.positionStream,
        initialData: widget.player.audio.position,
        builder: (context, snap) {
          final total = widget.song.durationMs.toDouble().clamp(1.0, double.infinity);
          final at = (_drag ?? snap.data!.inMilliseconds.toDouble()).clamp(0.0, total);
          final position = Duration(milliseconds: at.round());
          return Column(
            children: [
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 4,
                  thumbColor: Lume.text,
                  activeTrackColor: Lume.accent,
                  inactiveTrackColor: Colors.white.withValues(alpha: 0.22),
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                  trackShape: const RectangularSliderTrackShape(),
                ),
                child: SizedBox(
                  height: 36,
                  child: Slider(
                    value: at,
                    max: total,
                    padding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _drag = v),
                    onChangeEnd: (v) async {
                      await widget.player.seek(Duration(milliseconds: v.round()));
                      if (mounted) setState(() => _drag = null);
                    },
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(clock(position), style: inter(12.5, weight: 500, color: Lume.soft)),
                  Text('−${clock(Duration(milliseconds: total.round()) - position)}', style: inter(12.5, weight: 500, color: Lume.soft)),
                ],
              ),
            ],
          );
        },
      );
}
