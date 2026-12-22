import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'icons.dart';
import 'motion.dart';
import 'player.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

/// A base do app: um bloco sólido com o miniplayer e as abas, só ícones. Nas telas abertas por cima
/// das abas, sobra o miniplayer num cartão solto.
class Dock extends StatefulWidget {
  const Dock({super.key, required this.player, required this.showTabs});

  final LumePlayer player;
  final bool showTabs;

  static const mini = 62.0;
  static const tabs = 53.0;

  /// Espaço que as páginas deixam livre embaixo.
  static double space(BuildContext context, {bool withTabs = false}) => MediaQuery.viewPaddingOf(context).bottom + mini + (withTabs ? tabs : 12) + 12;

  @override
  State<Dock> createState() => _DockState();
}

class _DockState extends State<Dock> with SingleTickerProviderStateMixin {
  /// Na abertura do app a base sobe de baixo e os ícones estouram um depois do outro.
  late final _entrance = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..forward();
  static final _rise = Motion.run(Motion.spring(0.78, 260), 0, 1);
  static final _pop = Motion.run(Motion.spring(0.55, 420), 0, 1);

  double _at(double delay, SpringSimulation spring) {
    if (_entrance.isCompleted) return 1;
    final t = _entrance.value * 1.5 - delay;
    return t <= 0 ? 0 : spring.x(t);
  }

  double pop(int index) => _at(0.43 + index * 0.05, _pop);

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final mini = ValueListenableBuilder(
      valueListenable: widget.player.nowId,
      builder: (context, id, _) => AnimatedSize(
        duration: const Duration(milliseconds: 320),
        curve: SpringCurve(Motion.soft, 0.32),
        alignment: Alignment.topCenter,
        child: id == null ? const SizedBox(width: double.infinity) : MiniPlayer(player: widget.player, flat: widget.showTabs),
      ),
    );
    if (!widget.showTabs) {
      return DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.bg.withValues(alpha: 0), c.bg.withValues(alpha: 0.85)])),
        child: Padding(padding: EdgeInsets.fromLTRB(12, 6, 12, 6 + inset), child: mini),
      );
    }
    return AnimatedBuilder(
      animation: _entrance,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        excludeFromSemantics: true,
        child: ColoredBox(
          color: c.surface,
          child: Padding(
            padding: EdgeInsets.only(bottom: inset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                mini,
                SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: c.line)),
                SizedBox(height: Dock.tabs - 1, child: _Tabs(entrance: _entrance, pop: pop)),
              ],
            ),
          ),
        ),
      ),
      builder: (context, child) => FractionalTranslation(translation: Offset(0, (1 - _at(0.25, _rise)) * 1.4), child: child),
    );
  }
}

class _Tabs extends StatefulWidget {
  const _Tabs({required this.entrance, required this.pop});

  final Animation<double> entrance;
  final double Function(int) pop;

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  static const _tabs = LumeTab.values;

  /// O dedo arrastando pela barra vai trocando de aba.
  void _dragTo(double x, double width) {
    final shell = Shell.of(context);
    final tab = _tabs[(x / (width / _tabs.length)).floor().clamp(0, _tabs.length - 1)];
    if (tab == shell.tab.value) return;
    HapticFeedback.selectionClick();
    shell.goTo(tab);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shell = Shell.of(context);
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onHorizontalDragStart: (d) => _dragTo(d.localPosition.dx, box.maxWidth),
        onHorizontalDragUpdate: (d) => _dragTo(d.localPosition.dx, box.maxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              for (final (i, tab) in _tabs.indexed)
                Expanded(
                  child: ValueListenableBuilder(
                    valueListenable: shell.tab,
                    builder: (context, now, child) => Semantics(selected: now == tab, child: child),
                    child: Tap(
                      onTap: () => shell.goTo(tab),
                      label: tab.label,
                      radius: const BorderRadius.all(Radius.circular(17)),
                      child: SizedBox.expand(
                        child: AnimatedBuilder(
                          // A cor acompanha o arrastar das páginas.
                          animation: Listenable.merge([shell.pages, widget.entrance]),
                          builder: (context, _) {
                            final page = shell.pages.hasClients && shell.pages.position.haveDimensions ? shell.pages.page! : shell.tab.value.index.toDouble();
                            final near = (1 - (page - i).abs()).clamp(0.0, 1.0);
                            final pop = widget.pop(i);
                            return Center(
                              child: Transform.scale(
                                scale: (1 + 0.1 * near) * (0.3 + 0.7 * pop),
                                child: Drawn(tab.glyph, color: Color.lerp(c.muted, c.accentOnBg, near)!.withValues(alpha: pop.clamp(0.0, 1.0))),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A faixa atual: a linha no topo é o progresso. Tocar ou puxar para cima abre o player.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.player, required this.flat});

  final LumePlayer player;

  /// Dentro da base sólida; senão, um cartão solto.
  final bool flat;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> with SingleTickerProviderStateMixin {
  static final _spring = Motion.spring(0.86, 380);
  late final _lift = AnimationController.unbounded(vsync: this);
  double _pulled = 0;

  @override
  void dispose() {
    _lift.dispose();
    super.dispose();
  }

  void _release() {
    if (_pulled < -40) Shell.of(context).openPlayer();
    _pulled = 0;
    _lift.animateWith(Motion.run(_spring, _lift.value, 0));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final player = widget.player;
    final flat = widget.flat;
    final color = flat ? c.surface : Color.alphaBlend(c.float, c.bg);
    const corner = BorderRadius.all(Radius.circular(22));
    final progress = PositionBuilder(
      player: player,
      every: const Duration(milliseconds: 500),
      builder: (context, now) {
        final total = player.duration.inMilliseconds;
        return CustomPaint(
          size: const Size(double.infinity, 2),
          painter: _ProgressPainter(total > 0 ? (now.inMilliseconds / total).clamp(0.0, 1.0) : 0, c.line, c.accentOnBg),
        );
      },
    );
    final body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (d) {
        _pulled = (_pulled + d.delta.dy).clamp(double.negativeInfinity, 0);
        _lift.value = (_pulled * 0.5).clamp(-28.0, 0.0);
      },
      onVerticalDragEnd: (_) => _release(),
      onVerticalDragCancel: _release,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: Shell.of(context).openPlayer,
          borderRadius: flat ? null : corner,
          child: SizedBox(
            height: flat ? Dock.mini : 58,
            child: Stack(
              children: [
                Positioned(left: flat ? 0 : 18, right: flat ? 0 : 18, top: flat ? 0 : null, bottom: flat ? null : 0, child: RepaintBoundary(child: progress)),
                // A altura é fixa: letra maior que isso não caberia.
                Padding(
                  padding: EdgeInsets.only(left: flat ? 16 : 10, right: 6),
                  child: ListenableBuilder(listenable: player, builder: (context, _) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.4, child: Builder(builder: (context) => _content(context, color)))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      label: 'Abrir o player',
      container: true,
      child: AnimatedBuilder(
        animation: _lift,
        builder: (context, child) => Transform.translate(offset: Offset(0, _lift.value), child: child),
        child: DecoratedBox(
          decoration: flat
              ? BoxDecoration(color: color)
              : BoxDecoration(
                  color: color,
                  borderRadius: corner,
                  border: Border.all(color: c.line),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))],
                ),
          child: body,
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Color back) {
    final c = context.c;
    final player = widget.player;
    final song = player.current?.song;
    if (song == null) return const SizedBox.expand();
    return Row(
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            reverseDuration: const Duration(milliseconds: 160),
            switchInCurve: Curves.fastOutSlowIn,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              // Só a que chega desliza; a que sai apenas some.
              child: child.key == ValueKey(player.nowId.value)
                  ? SlideTransition(position: animation.drive(Tween(begin: const Offset(0.1, 0), end: Offset.zero)), child: child)
                  : child,
            ),
            child: Row(
              key: ValueKey(song.id),
              children: [
                SizedBox.square(dimension: 44, child: Cover(song)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Esfumado na borda direita: um degradê da cor do fundo, sem camada extra.
                      Stack(
                        children: [
                          Marquee(song.title, style: c.body, wait: const Duration(seconds: 2)),
                          Positioned.fill(
                            left: null,
                            child: IgnorePointer(
                              child: SizedBox(
                                width: 20,
                                child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [back.withValues(alpha: 0), back]))),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.small),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
        Btn(player.playing ? Glyphs.pause : Glyphs.play, player.playing ? 'Pausar' : 'Tocar', player.toggle, iconSize: 22),
        Btn(Glyphs.next, 'Próxima', player.skipToNext),
      ],
    );
  }
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter(this.value, this.back, this.front);

  final double value;
  final Color back;
  final Color front;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = back);
    canvas.drawRect(Offset.zero & Size(size.width * value, size.height), Paint()..color = front);
  }

  @override
  bool shouldRepaint(_ProgressPainter old) => old.value != value || old.front != front || old.back != back;
}
