import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'diary.dart';
import 'library.dart';
import 'lyrics.dart';
import 'player.dart';
import 'slide.dart';

/// O modo de descanso do player: sem toque por um tempo, ficam só a capa, o nome, a barra e o verso.
///
/// Aqui moram as regras de quando entra e sai. O desenho segue [progress], de 0 (normal) a 1.
class Rest extends ChangeNotifier {
  Rest(TickerProvider vsync, {required this.player, required this.slide, required this.queue})
      : progress = AnimationController(vsync: vsync, duration: const Duration(milliseconds: 620), reverseDuration: const Duration(milliseconds: 420)) {
    _watched = Listenable.merge([player, slide, queue, auto])..addListener(_check);
    progress.addStatusListener((_) => _settle());
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
    _life = AppLifecycleListener(onHide: () => _set(() => _awake = false), onShow: () => _set(() => _awake = true));
  }

  static const wait = Duration(seconds: 8);

  /// Entra sozinho. Desligado nos Ajustes, só pela lua.
  static final auto = ValueNotifier(true);

  static void setAuto(bool on) {
    auto.value = on;
    Library.setAutoRest(on);
  }

  final LumePlayer player;
  final Slide slide;
  final Slide queue;
  final AnimationController progress;
  late final Listenable _watched;
  late final AppLifecycleListener _life;

  Timer? _timer;
  final _fingers = <int>{};

  bool on = false;

  /// Segura os toques: no descanso e até a tela voltar inteira, sem dedo nenhum nela. O toque que
  /// acorda, ou o segundo de um toque duplo, não aciona nada.
  bool blocking = false;

  bool _awake = true;
  bool _onCover = true;
  bool _inFront = true;
  bool _spoken = false;
  bool _still = false;

  /// Tocando, com o player parado cobrindo a tela no painel da capa, e nada aberto por cima dele.
  bool get ready => player.playing && player.current != null && slide.covering && !queue.shown && _onCover && _inFront && _awake;

  void _set(VoidCallback change) {
    change();
    _check();
  }

  set onCover(bool value) => _set(() => _onCover = value);

  /// [inFront]: nenhum menu, folha ou aviso aberto. [spoken]: leitor de tela ligado, que toca sem a tela
  /// saber; aí só a lua entra. [still]: a pessoa pediu ao Android para tirar as animações.
  void surroundings({required bool inFront, required bool spoken, required bool still}) => _set(() {
        _inFront = inFront;
        _spoken = spoken;
        _still = still;
      });

  void _touched(PointerEvent e) {
    if (e is PointerDownEvent) {
      _fingers.add(e.pointer);
      if (on) leave();
      _timer?.cancel();
      _timer = null;
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _fingers.remove(e.pointer);
      _settle();
      _check();
    }
  }

  void _check() {
    // O aviso pode vir no meio de uma montagem, quando ninguém pode ser refeito.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _gone ? null : _check());
      return;
    }
    if (!ready) leave();
    if (ready && !on && auto.value && !_spoken && _fingers.isEmpty) {
      _timer ??= Timer(wait, enter);
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void enter() {
    _timer?.cancel();
    _timer = null;
    if (on || !ready) return;
    on = blocking = true;
    LyricsLink.keepScreenOn(this, true);
    Library.hideStatusBar(true);
    notifyListeners();
    _run(1);
  }

  void leave() {
    if (!on) return;
    on = false;
    LyricsLink.keepScreenOn(this, false);
    Library.hideStatusBar(false);
    notifyListeners();
    _run(0);
  }

  Future<void> _run(double to) async {
    if (_still || !_awake) {
      progress.value = to;
      return _settle();
    }
    final measure = Smooth.begin('Modo de descanso');
    await (to == 1 ? progress.forward() : progress.reverse()).orCancel.catchError((Object _) {});
    Smooth.end(measure);
  }

  void _settle() {
    if (!blocking || on || _fingers.isNotEmpty || !progress.isDismissed) return;
    blocking = false;
    notifyListeners();
  }

  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    _timer?.cancel();
    _watched.removeListener(_check);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
    _life.dispose();
    if (on) {
      LyricsLink.keepScreenOn(this, false);
      Library.hideStatusBar(false);
    }
    progress.dispose();
    super.dispose();
  }
}

/// Por cima do player: conta ao [Rest] o que há em volta e segura os toques durante o descanso.
class RestGuard extends StatefulWidget {
  const RestGuard(this.rest, {super.key});

  final Rest rest;

  @override
  State<RestGuard> createState() => _RestGuardState();
}

class _RestGuardState extends State<RestGuard> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.rest.surroundings(
      inFront: ModalRoute.isCurrentOf(context) ?? true,
      spoken: MediaQuery.accessibleNavigationOf(context),
      still: MediaQuery.disableAnimationsOf(context),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.rest,
        builder: (context, _) => widget.rest.blocking
            ? Semantics(
                button: true,
                label: 'Sair do descanso',
                onTap: widget.rest.leave,
                child: const Listener(behavior: HitTestBehavior.opaque, child: SizedBox.expand()),
              )
            : const SizedBox.shrink(),
      );
}

/// Some e devolve o lugar conforme [rest] anda. Parado em 0, é como se não existisse.
class Fold extends StatelessWidget {
  const Fold(this.rest, {super.key, this.sideways = false, required this.child});

  final Animation<double> rest;
  final bool sideways;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: rest,
        child: child,
        builder: (context, child) {
          final t = rest.value;
          final left = 1 - Curves.easeInOutCubic.transform(t);
          return ClipRect(
            clipBehavior: t == 0 ? Clip.none : Clip.hardEdge,
            child: Align(
              alignment: sideways ? Alignment.centerLeft : Alignment.topCenter,
              widthFactor: sideways ? left : null,
              heightFactor: sideways ? null : left,
              // Some antes de o espaço acabar: nada aparece espremido.
              child: Opacity(opacity: max(0, 1 - t * 1.8), child: child),
            ),
          );
        },
      );
}

/// A barra de status some no descanso, mas o conteúdo não pode subir para o lugar dela: o recuo de
/// cima fica no maior valor já visto para este tamanho de janela.
class SteadyInsets extends StatefulWidget {
  const SteadyInsets({super.key, required this.child});

  final Widget child;

  @override
  State<SteadyInsets> createState() => _SteadyInsetsState();
}

class _SteadyInsetsState extends State<SteadyInsets> {
  Size? _size;
  double _top = 0;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    _top = data.size == _size ? max(_top, data.viewPadding.top) : data.viewPadding.top;
    _size = data.size;
    return MediaQuery(
      data: data.copyWith(padding: data.padding.copyWith(top: _top), viewPadding: data.viewPadding.copyWith(top: _top)),
      child: widget.child,
    );
  }
}
