import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'art.dart';
import 'song.dart';

/// Onde a capa e o nome ficaram neste quadro. O layout escreve; o fundo, pintado depois, lê.
class CoverPlace {
  Rect cover = Rect.zero;
  double title = 0;
}

/// O fundo do descanso: as cores da borda da capa continuam para fora dela, então o céu segue azul e o
/// preto segue preto. Com [amoled], preto de verdade, com os pontos da tela apagados.
class RestGlow extends StatelessWidget {
  const RestGlow({super.key, required this.song, required this.place, required this.amoled});

  final Song song;
  final CoverPlace place;
  final bool amoled;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    if (amoled) return CustomPaint(size: Size.infinite, painter: _Dark(screen));
    return ArtFader(
      song: song,
      load: Artwork.edges,
      duration: const Duration(milliseconds: 600),
      appear: true,
      solid: true,
      draw: (canvas, image, tone, alpha) => _paint(canvas, screen, image, tone, alpha),
    );
  }

  void _paint(Canvas canvas, Size screen, ui.Image image, Color? tone, double alpha) {
    final whole = Size(image.width.toDouble(), image.height.toDouble());
    final cover = Alignment.center.inscribe(applyBoxFit(BoxFit.contain, whole, place.cover.size).destination, place.cover);
    if (cover.isEmpty) return;
    final area = Offset.zero & screen;
    canvas.saveLayer(area, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
    canvas.drawRect(area, Paint()..color = Colors.black);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    // Só a beirada da capa, espelhada e esticada até a borda da tela: na emenda a cor é a mesma.
    void flipped(Rect from, Rect to, {required bool vertical}) {
      canvas
        ..save()
        ..translate(to.center.dx, to.center.dy)
        ..scale(vertical ? 1 : -1, vertical ? -1 : 1)
        ..drawImageRect(image, from, Rect.fromCenter(center: Offset.zero, width: to.width, height: to.height), paint)
        ..restore();
    }

    const slice = 0.08;
    final w = whole.width, h = whole.height;
    if (cover.left > 0) {
      flipped(Rect.fromLTWH(0, 0, w * 0.1, h), Rect.fromLTRB(0, cover.top, cover.left + 1, cover.bottom), vertical: false);
      flipped(Rect.fromLTWH(w * 0.9, 0, w * 0.1, h), Rect.fromLTRB(cover.right - 1, cover.top, screen.width, cover.bottom), vertical: false);
    }
    flipped(Rect.fromLTWH(0, 0, w, h * slice), Rect.fromLTRB(0, 0, screen.width, cover.top + 1), vertical: true);
    flipped(Rect.fromLTWH(0, h * (1 - slice), w, h * slice), Rect.fromLTRB(0, cover.bottom - 1, screen.width, screen.height), vertical: true);

    // Longe da capa, a cor puxa para o tom vivo da moldura dela: um céu azul não desbota em cinza. Só muda
    // a cor, nunca o brilho: preto continua preto.
    if (tone != null) {
      final hue = HSLColor.fromColor(tone.withValues(alpha: 1));
      final vivid = hue.withSaturation(hue.saturation < 0.08 ? hue.saturation : hue.saturation + (1 - hue.saturation) * 0.35).toColor();
      void tint(Rect band, Alignment from, Alignment to) {
        if (band.height < 1) return;
        canvas.drawRect(
          band,
          Paint()
            ..blendMode = BlendMode.color
            ..shader = LinearGradient(begin: from, end: to, stops: const [0, 0.25, 1], colors: [vivid.withValues(alpha: 0), vivid.withValues(alpha: 0.8), vivid.withValues(alpha: 0.9)]).createShader(band),
        );
      }

      tint(Rect.fromLTRB(0, 0, screen.width, cover.top), Alignment.bottomCenter, Alignment.topCenter);
      tint(Rect.fromLTRB(0, cover.bottom, screen.width, screen.height), Alignment.topCenter, Alignment.bottomCenter);
    }

    // Escurece só o que o texto claro precisa: numa capa escura a cor quase não muda.
    final light = tone?.a ?? 0;
    final need = (1 - 0.3 / max(light, 0.01)).clamp(0.12, 0.72);
    final below = Rect.fromLTRB(0, cover.bottom, screen.width, screen.height);
    if (below.height > 1) {
      final title = ((place.title - 6 - below.top) / below.height).clamp(0.04, 0.9);
      canvas.drawRect(
        below,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, title, 1],
            colors: [Colors.transparent, Colors.black.withValues(alpha: need), Colors.black.withValues(alpha: max(need, 0.86))],
          ).createShader(below),
      );
    }
    final above = Rect.fromLTRB(0, 0, screen.width, cover.top);
    if (above.height > 1) {
      canvas.drawRect(
        above,
        Paint()..shader = const LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.transparent, Color(0x73000000)]).createShader(above),
      );
    }
    canvas.restore();
  }
}

class _Dark extends CustomPainter {
  const _Dark(this.screen);

  final Size screen;

  // Com folga: a tela inteira anda uns pontos para os lados.
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect((Offset.zero & screen).inflate(60), Paint()..color = Colors.black);

  @override
  bool shouldRepaint(_Dark old) => old.screen != screen;
}
