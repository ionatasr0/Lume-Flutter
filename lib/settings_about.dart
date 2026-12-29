import 'dart:math';

import 'package:flutter/material.dart';

import 'diagnosis_screen.dart';
import 'player.dart';
import 'prefs.dart';
import 'settings_library.dart';
import 'settings_parts.dart';
import 'shell.dart';
import 'song_store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Ajustes › Sobre e privacidade.
class AboutSettings extends StatefulWidget {
  const AboutSettings({super.key, required this.player, required this.store});

  final LumePlayer player;
  final SongStore store;

  @override
  State<AboutSettings> createState() => _AboutSettingsState();
}

class _AboutSettingsState extends State<AboutSettings> {
  /// Lida do próprio app instalado.
  String? _version;

  @override
  void initState() {
    super.initState();
    PrefsLink.version().then((v) => mounted ? setState(() => _version = v) : null);
  }

  Future<void> _github() async {
    if (!await PrefsLink.openGitHub() && mounted) say(context, 'Nenhum navegador abriu o link');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shell = Shell.of(context);
    return SettingsPage('Sobre e privacidade', [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        child: Row(
          spacing: 16,
          children: [
            const SizedBox.square(dimension: 72, child: CustomPaint(painter: _Icon())),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [Text('Lume Player', style: c.title), Text('${_version == null ? '' : 'Versão $_version, '}por JoojDevs', style: c.small)],
              ),
            ),
          ],
        ),
      ),
      const SettingsSection(
        'Seus dados',
        SettingsGroup([
          SettingsRow('O Lume é offline', 'Músicas, playlists, favoritas e o que você ouviu ficam no seu celular. Se o backup do Android estiver ligado, ele guarda uma cópia dos dados do app na sua conta Google.'),
          SettingsRow('Nada é coletado', 'O app não tem conta, anúncio nem estatística de uso. O dev não recebe nada.'),
        ]),
      ),
      SettingsSection(
        'O que usa internet',
        SettingsGroup([
          const SettingsRow(
            'Só as letras online',
            'Para achar a letra, o app envia o nome da faixa, o artista, o álbum e a duração para o LRCLIB e o Better Lyrics. Como em qualquer acesso à internet, eles também veem o seu IP. A letra achada fica salva no celular.',
          ),
          LinkRow('Desligar a internet', 'Troque a fonte das letras para Própria faixa', () => shell.openPage(LibrarySettings.route, LibrarySettings(store: widget.store))),
        ]),
      ),
      SettingsSection(
        'Dev',
        SettingsGroup([
          const SettingsRow('JoojDevs', 'Criação, design e código'),
          LinkRow('Código no GitHub', 'github.com/ionatasr0/Lume-Player', _github),
        ]),
      ),
      const SettingsSection(
        'Créditos',
        SettingsGroup([
          SettingsRow('Flutter', 'As telas do app'),
          SettingsRow('FFmpeg', 'As tabelas do formato WMA usadas pelo motor Lume, sob a licença LGPL 2.1 ou mais nova'),
          SettingsRow('LRCLIB e Better Lyrics', 'As letras online'),
          SettingsRow('AutoEq', 'As medições dos fones, sob a licença MIT'),
          SettingsRow('Jaudiotagger', 'A edição das informações das faixas, sob a licença LGPL'),
          SettingsRow('Bricolage Grotesque, Sora e Inter', 'As fontes, sob a licença SIL Open Font'),
        ]),
      ),
      SettingsSection(
        'Ajuda',
        SettingsGroup([LinkRow('Diagnóstico', 'Fluidez, motor e registro do app', () => shell.openPage('diagnostico', DiagnosisScreen(player: widget.player)))]),
      ),
    ]);
  }
}

/// O ícone do app (ic_mini_fg.xml), desenhado aqui: é um vetor do Android.
class _Icon extends CustomPainter {
  const _Icon();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20)));
    final paint = Paint()..color = const Color(0xFF000000);
    canvas.drawRect(Offset.zero & size, paint);
    const center = Offset(54, 54);
    // O Android mostra os 72 do meio de 108.
    canvas
      ..scale(size.width / 72)
      ..translate(-18, -18)
      ..translate(54, 54)
      ..scale(0.786)
      ..translate(-54, -54);
    for (final (radius, color) in const [(42.0, 0xFF0B4F7A), (33.0, 0xFF1585C4), (24.0, 0xFFD6F1FF)]) {
      canvas.drawCircle(center, radius, paint..color = Color(color));
    }
    paint.color = const Color(0xFF06324F);
    canvas
      ..translate(41, 39)
      ..scale(0.65, 0.646)
      ..drawRRect(RRect.fromLTRBR(19.5, 6, 24.5, 37, const Radius.circular(2.5)), paint)
      ..drawPath(
        Path()
          ..moveTo(22, 6)
          ..cubicTo(30, 8, 36, 14, 35, 24)
          ..cubicTo(32, 17, 28, 16, 22, 15)
          ..close(),
        paint,
      )
      ..translate(13, 37)
      ..rotate(-22 * pi / 180)
      ..drawOval(Rect.fromCenter(center: Offset.zero, width: 18, height: 14), paint);
  }

  @override
  bool shouldRepaint(_Icon old) => false;
}
