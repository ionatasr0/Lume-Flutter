import 'package:flutter/material.dart';

import 'diary.dart';
import 'motion.dart';

/// Uma tela que sobe de baixo por cima de tudo (player e fila) e pode descer com o dedo.
///
/// Fica sempre montada: abrir é só mover uma tela pronta, sem construir nada no quadro do toque.
class Slide extends ChangeNotifier {
  Slide(TickerProvider vsync, this.name, {required SpringDescription enter, required SpringDescription exit})
      : _enter = enter,
        _exit = exit,
        position = AnimationController.unbounded(vsync: vsync),
        clock = AnimationController(vsync: vsync, duration: Duration(milliseconds: (Enter.seconds * 1000).round())) {
    position.addListener(_moved);
  }

  /// Como aparece na medição do Diagnóstico.
  final String name;
  final SpringDescription _enter;
  final SpringDescription _exit;
  static final _back = Motion.spring(0.8, 500);

  /// 0 = fora da tela, 1 = no lugar.
  final AnimationController position;

  /// Tempo desde a abertura, para os controles entrarem em cascata.
  final AnimationController clock;

  bool isOpen = false;

  /// Alguma parte aparece.
  bool shown = false;

  /// Parada cobrindo tudo: o que está atrás não precisa ser desenhado.
  bool covering = false;

  /// Com o dedo a tela cola: nada de mola até soltar.
  bool _held = false;

  void _moved() => _set(shown: position.value > 0, covering: !_held && isOpen && position.value >= 1 && !position.isAnimating);

  void _set({required bool shown, required bool covering}) {
    if (this.shown == shown && this.covering == covering) return;
    this.shown = shown;
    this.covering = covering;
    notifyListeners();
  }

  void open() {
    if (isOpen) return;
    isOpen = true;
    _held = false;
    if (!shown) clock.forward(from: 0);
    // Já entra na tela agora, um tantinho, para montar o desenho antes da mola correr.
    if (position.value <= 0) position.value = 0.0001;
    notifyListeners();
    _animate(position.animateWith(Motion.run(_enter, position.value, 1, position.velocity)), 1);
  }

  void close() {
    if (!isOpen) return;
    isOpen = false;
    _held = false;
    _set(shown: shown, covering: false);
    notifyListeners();
    _animate(position.animateWith(Motion.run(_exit, position.value, 0, position.velocity)), 0);
  }

  Future<void> _animate(TickerFuture run, double end) async {
    final measure = Smooth.begin(name);
    try {
      await run.orCancel;
      position.value = end;
      _moved();
    } on TickerCanceled {
      // Outra animação ou o dedo assumiu.
    } finally {
      Smooth.end(measure);
    }
  }

  void dragStart() {
    if (!isOpen) return;
    _held = true;
    position.stop();
    _moved();
  }

  void drag(double fraction) {
    if (_held) position.value = (position.value - fraction).clamp(0.0, 1.0);
  }

  /// Passou de 22% da tela ou foi um arremesso ([fling]): termina de descer de onde o dedo soltou.
  void dragEnd({required bool fling}) {
    if (!_held) return;
    _held = false;
    if (fling || position.value < 0.78) {
      isOpen = false;
      notifyListeners();
      _animate(position.animateTo(0, duration: const Duration(milliseconds: 180), curve: Curves.fastOutSlowIn), 0);
    } else {
      _animate(position.animateWith(Motion.run(_back, position.value, 1)), 1);
    }
  }

  @override
  void dispose() {
    position.dispose();
    clock.dispose();
    super.dispose();
  }
}

class SlideOver extends StatelessWidget {
  const SlideOver({super.key, required this.slide, required this.child});

  final Slide slide;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: slide,
        child: SlideTransition(
          // A mola passa um fiapo do ponto; a tela para na borda.
          position: slide.position.drive(_Offset()),
          // Toque em parte vazia não pode chegar no que está atrás.
          child: RepaintBoundary(child: GestureDetector(behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTap: () {}, child: child)),
        ),
        builder: (context, child) => Offstage(offstage: !slide.shown, child: TickerMode(enabled: slide.shown, child: child!)),
      );
}

class _Offset extends Animatable<Offset> {
  @override
  Offset transform(double t) => Offset(0, 1 - t.clamp(0.0, 1.0));
}

/// Descer com o dedo a partir de [child].
class DragDown extends StatelessWidget {
  const DragDown({super.key, required this.slide, required this.child});

  final Slide slide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) => slide.dragStart(),
      onVerticalDragUpdate: (d) => slide.drag(d.delta.dy / height),
      onVerticalDragEnd: (d) => slide.dragEnd(fling: d.velocity.pixelsPerSecond.dy * dpr > 1400),
      onVerticalDragCancel: () => slide.dragEnd(fling: false),
      child: child,
    );
  }
}
