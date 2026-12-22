import 'package:flutter/material.dart';

import 'diagnosis_screen.dart';
import 'diary.dart';
import 'library.dart';
import 'player.dart';
import 'player_screen.dart';
import 'song.dart';
import 'theme.dart';
import 'widgets.dart';

class TracksScreen extends StatefulWidget {
  const TracksScreen({super.key, required this.player});

  final LumePlayer player;

  @override
  State<TracksScreen> createState() => _TracksScreenState();
}

class _TracksScreenState extends State<TracksScreen> {
  List<Song>? _songs;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _songs = null;
      _problem = null;
    });
    try {
      if (!await Library.permission()) {
        setState(() => _problem = 'Preciso da permissão de músicas pra mostrar suas faixas. Se o Android não perguntar de novo, libere nos ajustes do app.');
        return;
      }
      final songs = await Library.songs();
      widget.player.learn(songs);
      if (mounted) setState(() => _songs = songs);
    } catch (e) {
      if (mounted) setState(() => _problem = 'Não consegui ler as músicas: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final songs = _songs;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(child: Text('Faixas', style: inter(30, weight: 800).copyWith(letterSpacing: -0.6))),
                  Btn(Icons.monitor_heart_outlined, 'Diagnóstico', () => openDiagnosis(context, widget.player)),
                  Btn(Icons.refresh_rounded, 'Procurar músicas de novo', _load),
                ],
              ),
            ),
            if (songs != null && songs.isNotEmpty) _actions(songs),
            Expanded(child: _list(songs)),
          ],
        ),
      ),
      bottomNavigationBar: ListenableBuilder(listenable: widget.player, builder: (context, _) => MiniPlayer(player: widget.player)),
    );
  }

  Widget _actions(List<Song> songs) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Row(
          children: [
            FilledButton.icon(
              onPressed: () => widget.player.playSongs(songs, from: 'Faixas'),
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text('Tocar', style: inter(14, weight: 700, color: Lume.accentInk)),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            ),
            const SizedBox(width: 8),
            Btn(Icons.shuffle_rounded, 'Aleatório', () => widget.player.playSongs(songs, from: 'Faixas', shuffle: true), bg: Lume.solid, iconSize: 20),
            const Spacer(),
            Text(songs.length == 1 ? '1 faixa' : '${songs.length} faixas', style: inter(13, weight: 500, color: Lume.muted)),
          ],
        ),
      );

  Widget _list(List<Song>? songs) {
    if (_problem != null || (songs != null && songs.isEmpty)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_problem ?? 'Nenhuma música encontrada no aparelho.', textAlign: TextAlign.center, style: inter(14, color: Lume.soft, height: 1.5)),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: _load, child: const Text('Tentar de novo')),
            ],
          ),
        ),
      );
    }
    if (songs == null) return const Center(child: CircularProgressIndicator());
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollStartNotification) Smooth.scrolling = true;
        if (n is ScrollEndNotification) Smooth.scrolling = false;
        return false;
      },
      child: ValueListenableBuilder(
        valueListenable: Lab.looseScroll,
        builder: (context, loose, _) => _rows(songs, loose),
      ),
    );
  }

  Widget _rows(List<Song> songs, bool loose) {
    return ListView.builder(
      physics: loose ? const BouncingScrollPhysics() : null,
      itemExtent: 58,
      itemCount: songs.length,
      itemBuilder: (context, i) {
        final song = songs[i];
        return InkWell(
          onTap: () => widget.player.playSongs(songs, from: 'Faixas', start: i),
          onLongPress: () => trackMenu(context, widget.player, song),
          child: Padding(
            padding: const EdgeInsets.only(left: 16, right: 6),
            child: Row(
              children: [
                Cover(song, size: 44),
                const SizedBox(width: 12),
                // Só o nome muda de cor quando a faixa atual troca; a lista não é refeita.
                Expanded(
                  child: ListenableBuilder(
                    listenable: widget.player,
                    builder: (context, _) => TwoLines(
                      song.title,
                      song.artist,
                      titleColor: widget.player.current?.song.id == song.id ? Lume.accent : Lume.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(song.format, style: inter(12, weight: 500, color: Lume.muted)),
                Btn(Icons.more_vert_rounded, 'Opções de ${song.title}', () => trackMenu(context, widget.player, song), color: Lume.muted, size: 40, iconSize: 18),
              ],
            ),
          ),
        );
      },
    );
  }
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.player});

  final LumePlayer player;

  @override
  Widget build(BuildContext context) {
    final entry = player.current;
    if (entry == null) return const SizedBox.shrink();
    final song = entry.song;
    return Material(
      color: Lume.solid,
      child: SafeArea(
        top: false,
        child: InkWell(
          onTap: () => openPlayer(context, player),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PositionBuilder(
                player: player,
                builder: (context, now) {
                  final total = player.duration.inMilliseconds;
                  final value = total > 0 ? (now.inMilliseconds / total).clamp(0.0, 1.0) : 0.0;
                  return LinearProgressIndicator(value: value, minHeight: 2, backgroundColor: Lume.line);
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Cover(song, size: 44),
                    const SizedBox(width: 12),
                    Expanded(child: TwoLines(song.title, song.artist)),
                    Btn(player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, player.playing ? 'Pausar' : 'Tocar', player.toggle, iconSize: 28),
                    Btn(Icons.skip_next_rounded, 'Próxima', player.skipToNext, iconSize: 28),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
