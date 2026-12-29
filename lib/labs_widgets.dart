import 'dart:math';

import 'package:flutter/material.dart';

import 'labs.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

/// Refaz só quando o valor escolhido muda: arrastar um controle não refaz a tela inteira.
class Pick<T> extends StatefulWidget {
  const Pick(this.of, this.builder, {super.key});

  final T Function(Labs labs) of;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<Pick<T>> createState() => _PickState<T>();
}

class _PickState<T> extends State<Pick<T>> {
  late T _value = widget.of(LabsLink.labs.value!);

  @override
  void initState() {
    super.initState();
    LabsLink.labs.addListener(_check);
  }

  @override
  void didUpdateWidget(Pick<T> old) {
    super.didUpdateWidget(old);
    _value = widget.of(LabsLink.labs.value!);
  }

  @override
  void dispose() {
    LabsLink.labs.removeListener(_check);
    super.dispose();
  }

  void _check() {
    final next = widget.of(LabsLink.labs.value!);
    if (next != _value) setState(() => _value = next);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _value);
}

/// Pílulas que descem de linha quando não cabem.
class Chips extends StatelessWidget {
  const Chips(this.children, {super.key, this.top = 10, this.bottom = 0});

  final List<Widget> children;
  final double top;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.only(top: top, bottom: bottom), child: Wrap(spacing: 8, runSpacing: 8, children: children));
}

/// Uma opção: na cor de destaque quando ligada.
class LabChip extends StatelessWidget {
  const LabChip(this.text, this.onTap, {super.key, this.on = false});

  final String text;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: on,
      child: TweenAnimationBuilder(
        tween: ColorTween(end: on ? c.accent : c.surface3),
        duration: const Duration(milliseconds: 180),
        builder: (context, color, child) => Tap(onTap: onTap, label: text, color: color!, press: 0.95, child: child!),
        child: Container(
          height: 44,
          constraints: const BoxConstraints(maxWidth: 268),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            widthFactor: 1,
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.button.copyWith(fontSize: 13, color: on ? c.accentInk : c.text)),
          ),
        ),
      ),
    );
  }
}

/// Botões do mesmo tamanho lado a lado, um ligado por vez.
class Choices extends StatelessWidget {
  const Choices(this.title, this.names, this.now, this.onPick, {super.key});

  /// Só para o leitor de tela: "Reverb: Baixo".
  final String title;
  final List<String> names;
  final int now;

  /// Nulo: apagados, sem responder ao toque.
  final ValueChanged<int>? onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Dim(
      onPick == null,
      child: Row(
        spacing: 6,
        children: [
          for (final (i, name) in names.indexed)
            Expanded(
              child: Semantics(
                selected: i == now,
                child: Tap(
                  onTap: onPick == null ? null : () => onPick!(i),
                  label: '$title: $name',
                  color: i == now ? c.accent : c.surface3,
                  press: 0.95,
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: c.button.weight(600).copyWith(fontSize: 13, color: i == now ? c.accentInk : c.text))),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Apagado enquanto não responde ao toque.
class Dim extends StatelessWidget {
  const Dim(this.off, {super.key, required this.child});

  final bool off;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(ignoring: off, child: AnimatedOpacity(opacity: off ? 0.45 : 1, duration: const Duration(milliseconds: 160), child: child));
}

class LabSwitch extends StatelessWidget {
  const LabSwitch(this.on, this.onChange, {super.key, this.label});

  final bool on;
  final ValueChanged<bool>? onChange;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      label: label,
      child: Switch(
        value: on,
        onChanged: onChange,
        activeTrackColor: c.accent,
        activeThumbColor: c.accentInk,
        inactiveTrackColor: c.surface3,
        inactiveThumbColor: c.soft,
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    );
  }
}

/// Controle deslizante com o valor na linha do título.
class LabSlider extends StatelessWidget {
  const LabSlider(this.title, this.shown, this.value, this.onChange, {super.key, this.hint, this.onEnd, this.semantics});

  final String title;
  final String shown;
  final double value;
  final ValueChanged<double> onChange;
  final ValueChanged<double>? onEnd;
  final String? hint;
  final String? semantics;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: c.body)),
              Text(shown, maxLines: 1, style: c.tiny.copyWith(color: c.accentOnBg)),
            ],
          ),
          if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint!, style: c.tiny)),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 4,
              thumbColor: c.text,
              activeTrackColor: c.accentOnBg,
              inactiveTrackColor: c.surface3,
              overlayColor: c.text.withValues(alpha: 0.12),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 0, pressedElevation: 0),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
              trackShape: const _EdgeTrack(),
            ),
            child: MergeSemantics(
              child: Semantics(
                label: title,
                child: Slider(value: value.clamp(0, 1), onChanged: onChange, onChangeEnd: onEnd, semanticFormatterCallback: (_) => shown),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// O trilho vai de ponta a ponta do cartão, com a bolinha sempre dentro.
class _EdgeTrack extends RoundedRectSliderTrackShape {
  const _EdgeTrack();

  @override
  Rect getPreferredRect({required RenderBox parentBox, Offset offset = Offset.zero, required SliderThemeData sliderTheme, bool isEnabled = false, bool isDiscrete = false}) =>
      Rect.fromLTWH(offset.dx + 10, offset.dy + (parentBox.size.height - 4) / 2, parentBox.size.width - 20, 4);
}

/// Uma barra de −12 a +12 dB. Arraste para cima ou para baixo; toque duplo zera.
class Band extends StatefulWidget {
  const Band({super.key, required this.name, required this.gain, required this.onChange, required this.onTouch, this.enabled = true, this.chosen = false, this.fader = false});

  final String name;
  final double gain;
  final ValueChanged<double> onChange;

  /// Um toque só escolhe a barra, sem mudar o valor.
  final VoidCallback onTouch;
  final bool enabled;
  final bool chosen;

  /// Puxador grande, do tamanho do dedo. Pegar nele não muda o valor: só arrastar muda.
  final bool fader;

  @override
  State<Band> createState() => _BandState();
}

class _BandState extends State<Band> {
  /// Do meio do puxador até a ponta dele.
  static double _edge(bool fader) => fader ? 34 : 11;
  bool _held = false;

  /// A que distância do meio do puxador o dedo pegou.
  double _grip = 0;
  bool _onKnob = false;

  double _at(double y) {
    final edge = _edge(widget.fader);
    return (12 - ((y - _grip - edge) / (context.size!.height - 2 * edge)).clamp(0.0, 1.0) * 24).roundToDouble();
  }

  double _fromKnob(double y) => y - (context.size!.height / 2 - widget.gain / 24 * (context.size!.height - 2 * _edge(widget.fader)));

  void _hold(bool on) => setState(() => _held = on);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final w = widget;
    final up = min(w.gain.roundToDouble() + 1, 12.0);
    final down = max(w.gain.roundToDouble() - 1, -12.0);
    return Semantics(
      container: true,
      slider: true,
      label: w.name,
      value: '${decibels(w.gain)} decibéis',
      increasedValue: '${decibels(up)} decibéis',
      decreasedValue: '${decibels(down)} decibéis',
      onIncrease: () => w.onChange(up),
      onDecrease: () => w.onChange(down),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => w.onChange(0),
        onTapDown: (_) => w.onTouch(),
        onVerticalDragDown: (d) => _onKnob = w.fader && _fromKnob(d.localPosition.dy).abs() <= _edge(true),
        onVerticalDragStart: (d) {
          // O dedo já andou um pouco até valer como arrasto: conta daqui, para o valor não pular.
          _grip = _onKnob ? _fromKnob(d.localPosition.dy) : 0;
          _hold(true);
          w.onTouch();
        },
        onVerticalDragUpdate: (d) => w.onChange(_at(d.localPosition.dy)),
        onVerticalDragEnd: (_) => _hold(false),
        onVerticalDragCancel: () => _held ? _hold(false) : null,
        // Trocar de preset leva as bolinhas até a curva nova; sob o dedo, sem atraso nenhum.
        child: TweenAnimationBuilder(
          tween: Tween<double>(end: w.gain),
          duration: _held ? Duration.zero : Motion.time(260),
          curve: Curves.fastOutSlowIn,
          builder: (context, gain, _) => CustomPaint(size: Size.infinite, painter: _BandPainter(gain, c, enabled: w.enabled, chosen: w.chosen, fader: w.fader)),
        ),
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter(this.gain, this.c, {required this.enabled, required this.chosen, required this.fader});

  final double gain;
  final Palette c;
  final bool enabled;
  final bool chosen;
  final bool fader;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = _BandState._edge(fader);
    final x = size.width / 2;
    final mid = size.height / 2;
    final y = mid - gain / 24 * (size.height - 2 * edge);
    final color = enabled ? c.accentOnBg : c.muted;
    final paint = Paint();
    void rail(double top, double bottom, Color color) =>
        canvas.drawRRect(RRect.fromLTRBR(x - 2, top, x + 2, bottom, const Radius.circular(2)), paint..color = color);
    rail(edge, size.height - edge, c.surface3);
    rail(min(y, mid), max(y, mid), color);
    if (!fader) {
      canvas.drawCircle(Offset(x, y), edge, paint..color = enabled && chosen ? c.text : color);
      return;
    }
    final half = min(22.0, size.width / 2 - 2);
    final knob = RRect.fromLTRBR(x - half, y - edge + 2, x + half, y + edge - 2, Radius.circular(half));
    final full = enabled && chosen;
    canvas.drawRRect(knob, paint..color = full ? c.accent : c.surface3);
    canvas.drawRRect(
      knob.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = full ? c.accent : color,
    );
    canvas.drawRRect(RRect.fromLTRBR(x - half * 0.55, y - 1.5, x + half * 0.55, y + 1.5, const Radius.circular(1.5)), paint..color = full ? c.accentInk : color);
  }

  @override
  bool shouldRepaint(_BandPainter old) => old.gain != gain || old.c != c || old.enabled != enabled || old.chosen != chosen || old.fader != fader;
}

/// O desenho de uma curva. Com [zone], a parte escolhida (de 0 a 1) fica destacada.
class CurvePainter extends CustomPainter {
  CurvePainter(this.gains, this.color, {this.stroke = 3, this.middle, this.zone, this.zoneColor});

  final List<double> gains;
  final Color color;
  final double stroke;
  final Color? middle;
  final (double, double)? zone;
  final Color? zoneColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    if (zone case (final from, final to)) {
      canvas.drawRRect(RRect.fromLTRBR(from * size.width, 0, to * size.width, size.height, const Radius.circular(10)), paint..color = zoneColor!);
    }
    final mid = size.height / 2;
    if (middle != null) {
      for (var x = 0.0; x < size.width; x += 8) {
        canvas.drawRect(Rect.fromLTWH(x, mid - 0.5, 3, 1), paint..color = middle!);
      }
    }
    final step = (size.width - 2 * stroke) / 31;
    Offset at(int i) => Offset(stroke + step * i, mid - gains[i] / 12 * (mid - stroke));
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    // Inclinação em cada ponto; zero nos picos, para a linha ficar redonda sem passar dos pontos.
    double tilt(int i) {
      if (i == 0 || i == 31) return 0;
      final before = at(i).dy - at(i - 1).dy, after = at(i + 1).dy - at(i).dy;
      return before * after <= 0 ? 0 : 2 * before * after / (before + after);
    }

    for (var i = 1; i < 32; i++) {
      final a = at(i - 1), b = at(i);
      path.cubicTo(a.dx + step / 3, a.dy + tilt(i - 1) / 3, b.dx - step / 3, b.dy - tilt(i) / 3, b.dx, b.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(CurvePainter old) => old.gains != gains || old.color != color || old.zone != zone || old.zoneColor != zoneColor || old.middle != middle;
}
