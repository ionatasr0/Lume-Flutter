import 'dart:math';

import 'package:flutter/material.dart';

import 'icons.dart';
import 'labs.dart';
import 'labs_eq.dart';
import 'labs_widgets.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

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

/// O equalizador em tela cheia, com puxadores do tamanho do dedo. As dez barras cabem na tela;
/// as 16 e as 32 rolam para o lado, sem encolher.
class FullEq extends StatefulWidget {
  const FullEq({super.key});

  @override
  State<FullEq> createState() => _FullEqState();
}

class _FullEqState extends State<FullEq> {
  /// Continua igual ao abrir de novo.
  static var _view = EqView.ten;
  static const _roomy = 48.0;
  late int _chosen = _view.points.first;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Troca o jeito de ver e fica na mesma parte do som.
  void _see(EqView view) {
    setState(() {
      _view = view;
      _chosen = view.points.reduce((a, b) => (b - _chosen).abs() < (a - _chosen).abs() ? b : a);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _show(view.points.indexOf(_chosen) / (view.points.length - 1));
    });
  }

  /// Leva as barras até este pedaço da curva, de 0 a 1.
  void _show(double part) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final all = p.maxScrollExtent + p.viewportDimension;
    _scroll.jumpTo((part.clamp(0.0, 1.0) * all - p.viewportDimension / 2).clamp(0.0, p.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final close = Btn(Glyphs.close, 'Fechar', () => Navigator.pop(context));
    final views = EqViews(_view, _see, of: const [EqView.ten, EqView.sixteen, EqView.all]);
    final save = Btn(Glyphs.floppy, 'Salvar como preset', () => saveEq(context), bg: c.surface3, size: 52);
    final onOff = Pick((l) => (l.eqEnabled, l.eqLocked), (context, now) {
      final (on, locked) = now;
      return Row(
        spacing: 10,
        children: [
          Btn(locked ? Glyphs.lock : Glyphs.unlock, locked ? 'Travado' : 'Travar', () => LabsLink.change({'eqLocked': !locked}), bg: locked ? c.accent : c.surface3, color: locked ? c.accentInk : c.text),
          LabSwitch(on, locked ? null : (v) => LabsLink.eq({'eqEnabled': v}), label: 'Equalizador'),
        ],
      );
    });
    return Material(
      color: c.bg,
      child: SafeArea(
        minimum: const EdgeInsets.all(8),
        child: LayoutBuilder(builder: (context, box) {
          final bars = Expanded(child: _bars());
          if (box.maxWidth >= 600 && box.maxHeight < 560) {
            // Deitado sobra pouca altura: tudo que não é barra fica numa linha só.
            return Column(
              spacing: 8,
              children: [
                Row(
                  spacing: 8,
                  children: [close, Expanded(child: _Step(_view, _chosen)), SizedBox(width: 252, child: views), save, onOff],
                ),
                bars,
              ],
            );
          }
          final room = box.maxHeight >= 560;
          return Column(
            spacing: 10,
            children: [
              Row(spacing: 8, children: [close, const Expanded(child: _Title()), onOff]),
              Row(spacing: 8, children: [Expanded(child: views), save]),
              if (room) const _Presets(),
              if (room) _Map(_scroll, _show),
              bars,
              _Step(_view, _chosen),
            ],
          );
        }),
      ),
    );
  }

  Widget _bars() => Pick(
        (l) => (l.eqEnabled, l.eqLocked),
        (context, now) => Dim(
          now.$2,
          child: LayoutBuilder(builder: (context, box) {
            final points = _view.points;
            final fits = box.maxWidth / points.length;
            return ListView.builder(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.zero,
              itemExtent: _view == EqView.ten ? fits : max(_roomy, fits),
              itemCount: points.length,
              itemBuilder: (context, i) => _Bar(_view, points[i], on: now.$1, chosen: points[i] == _chosen, onChoose: () => _chosen == points[i] ? null : setState(() => _chosen = points[i])),
            );
          }),
        ),
      );
}

/// Frequência, valor e o puxador.
class _Bar extends StatelessWidget {
  const _Bar(this.view, this.point, {required this.on, required this.chosen, required this.onChoose});

  final EqView view;
  final int point;
  final bool on;
  final bool chosen;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) => Pick((l) => l.curve[point], (context, gain) {
        final c = context.c;
        // Altura fixa: número encolhido não desalinha a barra dele das outras.
        Widget fit(String text, TextStyle style) => Container(
              height: 22,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              alignment: Alignment.center,
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: style)),
            );
        return Column(
          children: [
            fit(view.name(point), c.small.copyWith(color: chosen ? c.text : c.muted)),
            fit(decibels(gain), c.button.weight(600).copyWith(color: chosen ? c.accentOnBg : c.muted)),
            const SizedBox(height: 6),
            Expanded(
              child: Band(name: view.fullName(point), gain: gain, onChange: (db) => LabsLink.setBar(view, point, db), onTouch: onChoose, enabled: on, chosen: chosen, fader: true),
            ),
          ],
        );
      });
}

class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) => Pick((l) => (l.eqEnabled, l.preset), (context, now) {
        final c = context.c;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Equalizador', maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body),
            Text(now.$1 ? now.$2 : 'Desligado', maxLines: 1, overflow: TextOverflow.ellipsis, style: c.small),
          ],
        );
      });
}

/// Todos os presets numa linha que rola.
class _Presets extends StatelessWidget {
  const _Presets();

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: ValueListenableBuilder(
          valueListenable: LabsLink.saved,
          builder: (context, mine, _) => Pick((l) => (l.preset, l.eqLocked), (context, now) {
            final all = [...mine, ...LabsLink.presets];
            return Dim(
              now.$2,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                itemCount: all.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => LabChip(all[i].name, () => LabsLink.useEq(all[i]), on: all[i].name == now.$1),
              ),
            );
          }),
        ),
      );
}

/// A curva inteira, com o pedaço que está na tela destacado. Tocar ou arrastar leva até lá.
class _Map extends StatelessWidget {
  const _Map(this.scroll, this.onShow);

  final ScrollController scroll;
  final ValueChanged<double> onShow;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return LayoutBuilder(
      builder: (context, box) => Semantics(
        label: 'Curva do equalizador',
        image: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => onShow(d.localPosition.dx / box.maxWidth),
          onHorizontalDragUpdate: (d) => onShow(d.localPosition.dx / box.maxWidth),
          child: Pick(
              (l) => (l.curve, l.eqEnabled),
              (context, now) => ListenableBuilder(
                listenable: scroll,
                builder: (context, _) {
                  final p = scroll.hasClients && scroll.position.hasContentDimensions ? scroll.position : null;
                  final all = p == null ? 0 : p.maxScrollExtent + p.viewportDimension;
                  return CustomPaint(
                    size: const Size(double.infinity, 52),
                    painter: CurvePainter(
                      now.$1,
                      now.$2 ? c.accentOnBg : c.muted,
                      middle: c.faint,
                      zone: p == null || p.maxScrollExtent <= 0 ? null : (p.pixels / all, (p.pixels + p.viewportDimension) / all),
                      zoneColor: c.surface3,
                    ),
                  );
                },
              ),
            ),
        ),
      ),
    );
  }
}

/// A barra escolhida, de 1 em 1.
class _Step extends StatelessWidget {
  const _Step(this.view, this.point);

  final EqView view;
  final int point;

  @override
  Widget build(BuildContext context) => Pick((l) => (l.curve[point], l.eqLocked), (context, now) {
        final (gain, locked) = now;
        final c = context.c;
        Widget step(Glyph glyph, String label, int by) => Dim(
              locked,
              child: Btn(glyph, label, locked ? null : () => LabsLink.setBar(view, point, LabsLink.labs.value!.curve[point].roundToDouble() + by), bg: c.surface3, size: 52, iconSize: 24),
            );
        return Row(
          spacing: 8,
          children: [
            step(Glyphs.minus, 'Diminuir', -1),
            Expanded(
              child: Text('${view.fullName(point)}, ${decibels(gain)} dB', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: c.body),
            ),
            step(Glyphs.plus, 'Aumentar', 1),
          ],
        );
      });
}
