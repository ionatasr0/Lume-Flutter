import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'library.dart';
import 'player.dart';
import 'song.dart';
import 'theme.dart';

class Cover extends StatefulWidget {
  const Cover(this.song, {super.key, required this.size, this.radius = 8, this.large = false});

  final Song song;
  final double size;
  final double radius;
  final bool large;

  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> {
  Uint8List? _bytes;
  ArtTicket? _ticket;
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(Cover old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id) {
      _forget();
      _load();
    }
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  void _forget() {
    _delay?.cancel();
    _ticket?.cancel();
  }

  void _load() {
    final song = widget.song;
    if (widget.large) {
      // A capa anterior fica até a nova chegar, sem piscar.
      Library.large(song).then((b) {
        if (mounted && song.id == widget.song.id) setState(() => _bytes = b);
      });
      return;
    }
    _bytes = Library.small(song);
    if (Library.hasSmall(song)) return;
    // Passando voando, nem pede.
    _delay = Timer(const Duration(milliseconds: 50), () {
      _ticket = Library.askSmall(song, (b) {
        if (mounted && song.id == widget.song.id) setState(() => _bytes = b);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final empty = ColoredBox(
      color: Lume.solid,
      child: Icon(Icons.music_note_rounded, color: Lume.muted, size: widget.size * 0.45),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox.square(
        dimension: widget.size,
        child: bytes == null
            ? empty
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                cacheWidth: widget.large ? 800 : 132,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => empty,
              ),
      ),
    );
  }
}

/// Refaz só o que está dentro dele enquanto a música anda, umas 5 vezes por segundo.
class PositionBuilder extends StatefulWidget {
  const PositionBuilder({super.key, required this.player, required this.builder});

  final LumePlayer player;
  final Widget Function(BuildContext context, Duration position) builder;

  @override
  State<PositionBuilder> createState() => _PositionBuilderState();
}

class _PositionBuilderState extends State<PositionBuilder> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_refresh);
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (widget.player.playing && (state == null || state == AppLifecycleState.resumed)) _refresh();
    });
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _timer.cancel();
    widget.player.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.player.position);
}

/// Botão de ícone padrão: quadrado de cantos redondos, 44 de lado.
class Btn extends StatelessWidget {
  const Btn(this.icon, this.label, this.onTap, {super.key, this.color = Lume.text, this.bg = Colors.transparent, this.size = 44, this.iconSize = 22});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final Color bg;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox.square(dimension: size, child: Icon(icon, color: color, size: iconSize)),
          ),
        ),
      );
}

/// Título e artista, uma linha cada.
class TwoLines extends StatelessWidget {
  const TwoLines(this.title, this.subtitle, {super.key, this.titleColor = Lume.text});

  final String title;
  final String subtitle;
  final Color titleColor;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(14, weight: 600, color: titleColor, height: 1.4)),
          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(12.5, color: Lume.muted, height: 1.4)),
        ],
      );
}

void trackMenu(BuildContext context, LumePlayer player, Song song) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Lume.solid,
    builder: (sheet) {
      Widget option(IconData icon, String label, VoidCallback run) => ListTile(
            leading: Icon(icon, color: Lume.text),
            title: Text(label, style: inter(15, weight: 500)),
            onTap: () {
              Navigator.pop(sheet);
              run();
            },
          );
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(children: [Cover(song, size: 44), const SizedBox(width: 12), Expanded(child: TwoLines(song.title, song.artist))]),
            ),
            option(Icons.playlist_play_rounded, 'Tocar a seguir', () => player.playNext(song)),
            option(Icons.playlist_add_rounded, 'Adicionar à fila', () => player.addToQueue(song)),
          ],
        ),
      );
    },
  );
}
