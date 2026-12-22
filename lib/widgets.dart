import 'package:flutter/material.dart';

import 'library.dart';
import 'player.dart';
import 'song.dart';
import 'theme.dart';

class Cover extends StatefulWidget {
  const Cover(this.song, {super.key, required this.size, this.radius = 8, this.px = 144});

  final Song song;
  final double size;
  final double radius;
  final int px;

  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> {
  late Future<dynamic> _future = Library.art(widget.song, widget.px);

  @override
  void didUpdateWidget(Cover old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id || old.px != widget.px) _future = Library.art(widget.song, widget.px);
  }

  @override
  Widget build(BuildContext context) {
    final empty = ColoredBox(
      color: Lume.solid,
      child: Icon(Icons.music_note_rounded, color: Lume.muted, size: widget.size * 0.45),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox.square(
        dimension: widget.size,
        child: FutureBuilder(
          future: _future,
          builder: (context, snap) {
            final bytes = snap.data;
            if (bytes == null) return empty;
            return Image.memory(bytes, fit: BoxFit.cover, cacheWidth: widget.px, gaplessPlayback: true, errorBuilder: (_, _, _) => empty);
          },
        ),
      ),
    );
  }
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
