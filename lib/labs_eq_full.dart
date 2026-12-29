import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'icons.dart';
import 'labs.dart';
import 'labs_eq.dart';
import 'labs_widgets.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

/// Como o app gira: junto com o celular, respeitando o giro automático do Android; de ponta-cabeça, não.
Future<void> freeTurn() => SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);

/// Por cima de tudo, até das abas e do player.
void openFullEq(BuildContext context) => Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: 'equalizador em tela cheia'),
        transitionDuration: Motion.time(260),
        reverseTransitionDuration: Motion.time(200),
        pageBuilder: (_, _, _) => const FullEq(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );

/// O equalizador em tela cheia: deitado, com todas as barras juntas, sem separar em partes.
class FullEq extends StatefulWidget {
  const FullEq({super.key});

  @override
  State<FullEq> createState() => _FullEqState();
}

class _FullEqState extends State<FullEq> {
  /// Continua igual ao abrir de novo. Começa pelas 32, que é para isso que a tela existe.
  static var _view = EqView.all;
  late int _chosen = _view.points.first;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    freeTurn();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// A barra mais perto da que estava escolhida.
  void _see(EqView view) => setState(() {
        _view = view;
        _chosen = view.points.reduce((a, b) => (b - _chosen).abs() < (a - _chosen).abs() ? b : a);
      });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.bg,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: LayoutBuilder(builder: (context, box) {
          // Em pé só em janela dividida, onde o Android não deixa girar.
          final wide = box.maxWidth >= 600;
          final views = EqViews(_view, _see);
          return Column(
            children: [
              Row(
                spacing: 8,
                children: [
                  Btn(Glyphs.close, 'Fechar', () => Navigator.pop(context)),
                  Expanded(child: _Now(_view, _chosen)),
                  if (wide) SizedBox(width: 300, child: views),
                  Pick((l) => l.eqLocked, (context, locked) {
                    void by(int db) => LabsLink.setBar(_view, _chosen, LabsLink.labs.value!.curve[_chosen].roundToDouble() + db);
                    return Row(
                      spacing: 8,
                      children: [
                        Btn(locked ? Glyphs.lock : Glyphs.unlock, locked ? 'Travado' : 'Travar', () => LabsLink.change({'eqLocked': !locked}), bg: locked ? c.accent : c.surface3, color: locked ? c.accentInk : c.text),
                        Dim(locked, child: Btn(Glyphs.minus, 'Diminuir', locked ? null : () => by(-1), bg: c.surface3)),
                        Dim(locked, child: Btn(Glyphs.plus, 'Aumentar', locked ? null : () => by(1), bg: c.surface3)),
                      ],
                    );
                  }),
                ],
              ),
              if (!wide) Padding(padding: const EdgeInsets.only(top: 8), child: views),
              const SizedBox(height: 8),
              Expanded(
                child: Pick(
                  (l) => (l.eqEnabled, l.eqLocked),
                  (context, now) => Dim(now.$2, child: EqBars(_view, _view.points, _chosen, (i) => setState(() => _chosen = i), on: now.$1, tall: true)),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

/// O preset de agora e a barra escolhida.
class _Now extends StatelessWidget {
  const _Now(this.view, this.point);

  final EqView view;
  final int point;

  @override
  Widget build(BuildContext context) => Pick((l) => (l.eqEnabled, l.preset, l.curve[point]), (context, now) {
        final (on, preset, gain) = now;
        final c = context.c;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${view.fullName(point)}, ${decibels(gain)} dB', maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body),
            Text(on ? preset : 'Desligado', maxLines: 1, overflow: TextOverflow.ellipsis, style: c.small),
          ],
        );
      });
}
